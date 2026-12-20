import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/story_page_splitter.dart';
import '../utils/local_story_cache.dart';
import 'flux_image_service.dart';

class StoryCoverService {
  static const String castReferenceStorageKey = '__cast_ref__';
  static final Map<String, Uint8List> memoryCache = {};
  static final Map<String, Uint8List> castReferenceMemoryCache = {};
  static final Map<String, Uint8List> ttsMemoryCache = {};

  static String normalizePromptKey(String prompt) => prompt.trim().toLowerCase();

  /// Restores locally cached story cover bytes into [memoryCache] for offline display,
  /// and best-effort downloads uncached HTTP cover URLs in the background for next offline open.
  static Future<bool> hydrateCoversFromLocalCache(
    List<Map<String, dynamic>> stories, {
    VoidCallback? onNetworkCached,
  }) async {
    bool updatedAny = false;
    final List<MapEntry<String, String>> pendingRemoteCovers = [];

    for (final s in stories) {
      final storyId = (s['id'] ?? '').toString().trim();
      if (storyId.isEmpty) continue;
      final coverUrl = resolveFirstSceneCoverUrl(s) ?? '';
      if (memoryCache.containsKey(storyId)) {
        final existing = await LocalStoryCache.loadImageBytes('cover:$storyId');
        if (existing == null || existing.isEmpty) {
          await LocalStoryCache.saveImageBytes('cover:$storyId', memoryCache[storyId]!);
        }
        continue;
      }
      Uint8List? bytes = await LocalStoryCache.loadImageBytes('cover:$storyId');
      if ((bytes == null || bytes.isEmpty) && coverUrl.isNotEmpty) {
        bytes = await LocalStoryCache.loadImageBytes(coverUrl);
      }
      if (bytes != null && bytes.isNotEmpty) {
        memoryCache[storyId] = bytes;
        updatedAny = true;
      } else if (coverUrl.startsWith('http://') || coverUrl.startsWith('https://')) {
        pendingRemoteCovers.add(MapEntry(storyId, coverUrl));
      }
    }

    if (pendingRemoteCovers.isNotEmpty) {
      Future(() async {
        bool downloadedAny = false;
        const int batchSize = 4;
        for (int i = 0; i < pendingRemoteCovers.length; i += batchSize) {
          final end = (i + batchSize) > pendingRemoteCovers.length
              ? pendingRemoteCovers.length
              : i + batchSize;
          final batch = pendingRemoteCovers.sublist(i, end);
          final results = await Future.wait(
            batch.map((entry) async {
              if (memoryCache.containsKey(entry.key)) return false;
              final bytes = await FluxImageService().loadCachedOrFetch(
                entry.value,
                promptKey: 'cover:${entry.key}',
              );
              if (bytes != null && bytes.isNotEmpty) {
                memoryCache[entry.key] = bytes;
                return true;
              }
              return false;
            }),
          );
          if (results.any((ok) => ok)) {
            downloadedAny = true;
            onNetworkCached?.call();
          }
        }
        if (downloadedAny) {
          onNetworkCached?.call();
        }
      });
    }

    return updatedAny;
  }

  /// Safely parses `stories.page_tts_audio` (jsonb) into a normalized-spoken-text -> audio URL/data-URI map.
  static Map<String, String> parsePageTtsAudio(dynamic raw) {
    final Map<String, String> result = {};
    if (raw == null) return result;
    dynamic decoded = raw;
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(raw);
      } catch (_) {
        return result;
      }
    }
    if (decoded is Map) {
      decoded.forEach((k, v) {
        final key = normalizePromptKey(k.toString());
        final val = v?.toString().trim() ?? '';
        if (key.isNotEmpty && val.isNotEmpty) {
          result[key] = val;
        }
      });
    }
    return result;
  }

  /// Queries `public.story_character_voices` in Supabase for all Azure Neural Voices
  /// previously assigned to characters in earlier stories of this parent account (`parentId`),
  /// ordered newest-to-oldest so new stories rotate to unused voices.
  static Future<List<String>> fetchParentUsedVoices(String parentId) async {
    if (parentId.trim().isEmpty) return const [];
    final List<String> usedVoices = [];
    final Set<String> seen = {};
    try {
      final rows = await Supabase.instance.client
          .from('story_character_voices')
          .select('voice_name, created_at')
          .eq('parent_id', parentId)
          .order('created_at', ascending: false)
          .limit(60);
      for (final row in rows) {
        final v = row['voice_name']?.toString().trim() ?? '';
        if (v.isNotEmpty && seen.add(v)) {
          usedVoices.add(v);
        }
      }
    } catch (e) {
      debugPrint('⚠️ [StoryCoverService] fetchParentUsedVoices query note: $e');
    }
    return usedVoices;
  }

  /// Persists each character's locked voice assignment into `public.story_character_voices`
  /// in Supabase for the parent account so future stories avoid reusing the same voices.
  static Future<void> saveCharacterVoiceRecords({
    required String parentId,
    required String storyId,
    required String storyTitle,
    required Map<String, dynamic> voiceCast,
  }) async {
    if (parentId.isEmpty || storyId.isEmpty || voiceCast.isEmpty) return;
    final rawChars = voiceCast['characters'];
    final rawGenders = voiceCast['genders'];
    if (rawChars is! Map || rawChars.isEmpty) return;

    final List<Map<String, dynamic>> rows = [];
    rawChars.forEach((k, v) {
      final charName = k.toString().trim();
      final voiceName = v?.toString().trim() ?? '';
      if (charName.isNotEmpty && voiceName.isNotEmpty) {
        final gender = (rawGenders is Map ? rawGenders[k]?.toString() : null) ?? 'male';
        rows.add({
          'parent_id': parentId,
          'story_id': storyId,
          'story_title': storyTitle,
          'character_name': charName,
          'character_gender': gender,
          'voice_name': voiceName,
        });
      }
    });

    if (rows.isEmpty) return;
    try {
      await Supabase.instance.client
          .from('story_character_voices')
          .upsert(rows, onConflict: 'story_id,character_name');
      debugPrint(
        '✅ [StoryCoverService] Saved ${rows.length} character voice records to public.story_character_voices for story $storyId',
      );
    } catch (e) {
      debugPrint('⚠️ [StoryCoverService] Failed to upsert story_character_voices: $e');
    }
  }

  static String _cleanChoiceOptionText(String raw) {
    var t = raw.trim();
    final match = RegExp(r'^(option|choice)?\s*\d+[\s:.-]+', caseSensitive: false).firstMatch(t);
    if (match != null) {
      t = t.substring(match.end).trim();
    }
    return t;
  }

  /// Parses multi-round follow-up choice stages (`content.choice_stages`) safely.
  static List<List<Map<String, dynamic>>> parseChoiceStages(dynamic raw) {
    if (raw is! List) return const [];
    final stages = <List<Map<String, dynamic>>>[];
    for (final stage in raw) {
      if (stage is List) {
        final normalized = <Map<String, dynamic>>[];
        for (final item in stage) {
          if (item is Map) {
            normalized.add(Map<String, dynamic>.from(item));
          }
        }
        if (normalized.isNotEmpty) {
          stages.add(normalized);
        }
      }
    }
    return stages;
  }

  /// Collects every exact spoken sub-page string (intro sub-pages, crossroads prompt sub-pages,
  /// and choice continuation sub-pages across all stages) using `StoryPageSplitter.splitIntoPages(..., maxWords: 19)`
  /// so all TTS audio tracks can be pre-synthesized and saved to Supabase at story creation time.
  static List<String> collectAllSpokenPages({
    required List<dynamic> introductionPages,
    required List<Map<String, dynamic>> choices,
    List<List<Map<String, dynamic>>> choiceStages = const [],
  }) {
    final List<String> introSubPages = [];

    void collectSplitPages(dynamic item, List<String> target) {
      if (item == null) return;
      if (item is Map) {
        if (item['introduction_pages'] is List) {
          for (final sub in item['introduction_pages']) {
            collectSplitPages(sub, target);
          }
          return;
        }
        final text = (item['page_text'] ?? item['text'] ?? item['content'])?.toString().trim() ?? '';
        if (text.isNotEmpty) {
          target.addAll(StoryPageSplitter.splitIntoPages(text, maxWords: 19));
        }
      } else if (item is List) {
        for (final sub in item) {
          collectSplitPages(sub, target);
        }
      } else {
        final str = item.toString().trim();
        if (str.isNotEmpty) {
          target.addAll(StoryPageSplitter.splitIntoPages(str, maxWords: 19));
        }
      }
    }

    for (final page in introductionPages) {
      collectSplitPages(page, introSubPages);
    }

    final List<String> allSpokenTexts = [];
    final Set<String> seenKeys = {};

    void addSpoken(String text) {
      final trimmed = text.trim();
      final key = normalizePromptKey(trimmed);
      if (key.isNotEmpty && seenKeys.add(key)) {
        allSpokenTexts.add(trimmed);
      }
    }

    void addCrossroadsVariant(String basePage, List<Map<String, dynamic>> stageChoices) {
      if (basePage.isEmpty || stageChoices.isEmpty) return;
      final buffer = StringBuffer(basePage);
      buffer.write(' So, what should happen next? ');
      for (int i = 0; i < stageChoices.length; i++) {
        final choice = stageChoices[i];
        final rawChoice = choice['text'] ?? choice['option_text'] ?? '';
        final clean = _cleanChoiceOptionText(rawChoice.toString());
        final optionPhrase = i == 0 ? '$clean. ' : 'Or, $clean. ';
        buffer.write(optionPhrase);
      }
      addSpoken(buffer.toString().trim());
    }

    for (final p in introSubPages) {
      addSpoken(p);
    }

    // Crossroads 1 spoken variant of the last intro sub-page
    if (introSubPages.isNotEmpty && choices.isNotEmpty) {
      addCrossroadsVariant(introSubPages.last, choices);
    }

    final allStages = <List<Map<String, dynamic>>>[
      if (choices.isNotEmpty) choices,
      ...choiceStages.where((s) => s.isNotEmpty),
    ];

    for (int stageIdx = 0; stageIdx < allStages.length; stageIdx++) {
      final stage = allStages[stageIdx];
      final nextStage = stageIdx + 1 < allStages.length ? allStages[stageIdx + 1] : null;
      for (final choice in stage) {
        final List<String> branchSubPages = [];
        collectSplitPages(choice['continuation_pages'] ?? choice['continuation'], branchSubPages);
        for (final bp in branchSubPages) {
          addSpoken(bp);
        }
        if (branchSubPages.isNotEmpty && nextStage != null && nextStage.isNotEmpty) {
          addCrossroadsVariant(branchSubPages.last, nextStage);
        }
      }
    }

    return allSpokenTexts;
  }

  /// Extracts the normalized prompt key of Scene 1 from `stories.content`.
  static String? extractFirstScenePromptKey(dynamic rawContent) {
    if (rawContent == null) return null;
    dynamic decoded = rawContent;
    if (rawContent is String && rawContent.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(rawContent);
      } catch (_) {
        return null;
      }
    }
    List<dynamic>? pages;
    if (decoded is Map) {
      if (decoded['introduction_pages'] is List) {
        pages = List<dynamic>.from(decoded['introduction_pages']);
      } else if (decoded['pages'] is List) {
        pages = List<dynamic>.from(decoded['pages']);
      } else if (decoded['scenes'] is List) {
        pages = List<dynamic>.from(decoded['scenes']);
      }
    } else if (decoded is List) {
      pages = List<dynamic>.from(decoded);
    }
    if (pages == null || pages.isEmpty) return null;
    for (final first in pages) {
      String raw = '';
      if (first is Map) {
        raw = first['image_prompt']?.toString() ??
            first['page_text']?.toString() ??
            first['text']?.toString() ??
            '';
      } else if (first is String) {
        raw = first;
      }
      final norm = normalizePromptKey(raw);
      if (norm.isNotEmpty) return norm;
    }
    return null;
  }

  /// Resolves the first scene's image URL/data-URI/asset for a generated story so
  /// Scene 1 is always used as the cover image (never a cast sheet or later scene).
  static String? resolveFirstSceneCoverUrl(
    Map<String, dynamic> story, {
    Map<String, String>? parsedPageImages,
  }) {
    final pageImages = parsedPageImages ?? parsePageImages(story['page_images']);

    final firstKey = extractFirstScenePromptKey(story['content']);
    if (firstKey != null && firstKey != castReferenceStorageKey) {
      final exact = pageImages[firstKey]?.trim() ?? '';
      if (exact.isNotEmpty && !exact.contains('_cast_ref')) {
        return exact;
      }
    }

    for (final entry in pageImages.entries) {
      if (entry.key == castReferenceStorageKey) continue;
      final url = entry.value.trim();
      if (url.isNotEmpty &&
          !url.contains('_cast_ref') &&
          url.contains('_scene_0.')) {
        return url;
      }
    }

    final rawCover = story['cover_image']?.toString().trim() ?? '';
    if (rawCover.isNotEmpty && !rawCover.contains('_cast_ref')) {
      return rawCover;
    }

    for (final entry in pageImages.entries) {
      if (entry.key == castReferenceStorageKey) continue;
      final url = entry.value.trim();
      if (url.isNotEmpty && !url.contains('_cast_ref')) {
        return url;
      }
    }

    return null;
  }

  /// Safely parses `stories.page_images` (jsonb) into a normalized-prompt -> URL map.
  static Map<String, String> parsePageImages(dynamic raw) {
    final Map<String, String> result = {};
    if (raw == null) return result;
    dynamic decoded = raw;
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(raw);
      } catch (_) {
        return result;
      }
    }
    if (decoded is Map) {
      decoded.forEach((k, v) {
        final key = normalizePromptKey(k.toString());
        final val = v?.toString().trim() ?? '';
        if (key.isNotEmpty && val.isNotEmpty) {
          result[key] = val;
        }
      });
    }
    return result;
  }

  /// Safely parses `stories.voice_cast` (jsonb) into a Map<String, dynamic>.
  static Map<String, dynamic>? parseVoiceCast(dynamic raw) {
    if (raw == null) return null;
    dynamic decoded = raw;
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(raw);
      } catch (_) {
        return null;
      }
    }
    if (decoded is Map && decoded.isNotEmpty) {
      return Map<String, dynamic>.from(decoded);
    }
    return null;
  }

  static Future<String> _uploadSceneImage({
    required SupabaseClient client,
    required String path,
    required Uint8List imageBytes,
  }) async {
    try {
      await client.storage.from('story-covers').uploadBinary(
            path,
            imageBytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );
      return client.storage.from('story-covers').getPublicUrl(path);
    } catch (storageErr) {
      debugPrint('⚠️ [StoryCoverService] Storage upload failed ($path), using base64 fallback: $storageErr');
      return 'data:image/jpeg;base64,${base64Encode(imageBytes)}';
    }
  }

  static Future<String> _uploadPageTtsAudio({
    required SupabaseClient client,
    required String path,
    required Uint8List audioBytes,
  }) async {
    try {
      await client.storage.from('story-tts').uploadBinary(
            path,
            audioBytes,
            fileOptions: const FileOptions(
              contentType: 'audio/mpeg',
              upsert: true,
            ),
          );
      return client.storage.from('story-tts').getPublicUrl(path);
    } catch (storageErr) {
      debugPrint('⚠️ [StoryCoverService] TTS Storage upload failed ($path), using base64 fallback: $storageErr');
      return 'data:audio/mp3;base64,${base64Encode(audioBytes)}';
    }
  }

  static Future<void> _runInBatches<T>(
    List<T> items,
    int batchSize,
    Future<void> Function(T item) worker,
  ) async {
    for (int i = 0; i < items.length; i += batchSize) {
      final end = (i + batchSize < items.length) ? i + batchSize : items.length;
      await Future.wait(items.sublist(i, end).map(worker));
    }
  }

  /// Uploads ALL generated scene images (`story-covers`) and pre-synthesized TTS MP3 audio (`story-tts`)
  /// for a story to Supabase Storage in bounded parallel batches and saves `cover_image`,
  /// `page_images`, `page_tts_audio`, `voice_cast`, and `public.story_character_voices` permanently.
  static Future<Map<String, String>> saveAllStoryAssets({
    required String storyId,
    required List<String> allPrompts,
    required Map<int, Uint8List> preloadedImages,
    Uint8List? castReferenceBytes,
    Map<String, dynamic>? voiceCast,
    Map<String, Uint8List>? preloadedTtsAudio,
    Map<String, String>? outSavedTtsUrls,
    String? storyTitle,
  }) async {
    final Map<String, String> pageImageUrls = {};
    final Map<String, String> pageTtsUrls = {};
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null || storyId.isEmpty) return pageImageUrls;

    if (castReferenceBytes != null && castReferenceBytes.isNotEmpty) {
      castReferenceMemoryCache[storyId] = castReferenceBytes;
    }

    String? coverUrl;
    String? firstSceneKey;
    final List<({String key, String path, Uint8List bytes})> imageJobs = [];
    final Set<String> seenImageKeys = {};

    for (int i = 0; i < allPrompts.length; i++) {
      final bytes = preloadedImages[i];
      final rawPrompt = allPrompts[i];
      if (bytes == null || bytes.isEmpty || rawPrompt.trim().isEmpty) continue;

      final key = normalizePromptKey(rawPrompt);
      if (!seenImageKeys.add(key)) continue;

      if (firstSceneKey == null) {
        firstSceneKey = key;
        memoryCache[storyId] = bytes;
      }
      imageJobs.add((
        key: key,
        path: '${user.id}/${storyId}_scene_$i.jpg',
        bytes: bytes,
      ));
    }

    if (castReferenceBytes != null && castReferenceBytes.isNotEmpty) {
      imageJobs.add((
        key: castReferenceStorageKey,
        path: '${user.id}/${storyId}_cast_ref.jpg',
        bytes: castReferenceBytes,
      ));
    }

    // Fallback if preloadedImages had entries whose index fell outside allPrompts
    if (firstSceneKey == null && preloadedImages.isNotEmpty) {
      final firstEntry = preloadedImages.entries.first;
      memoryCache[storyId] = firstEntry.value;
      coverUrl = await _uploadSceneImage(
        client: client,
        path: '${user.id}/$storyId.jpg',
        imageBytes: firstEntry.value,
      );
    }

    final List<({String key, String path, Uint8List bytes})> ttsJobs = [];
    final Set<String> seenTtsKeys = {};
    if (preloadedTtsAudio != null && preloadedTtsAudio.isNotEmpty) {
      int ttsIdx = 0;
      for (final entry in preloadedTtsAudio.entries) {
        final key = normalizePromptKey(entry.key);
        final audioBytes = entry.value;
        if (key.isEmpty || audioBytes.isEmpty || !seenTtsKeys.add(key)) continue;
        ttsMemoryCache[key] = audioBytes;
        ttsJobs.add((
          key: key,
          path: '${user.id}/${storyId}_tts_${ttsIdx}_${key.hashCode.abs()}.mp3',
          bytes: audioBytes,
        ));
        ttsIdx++;
      }
    }

    await Future.wait([
      _runInBatches(imageJobs, 6, (job) async {
        await LocalStoryCache.saveImageBytes(job.key, job.bytes);
        if (job.key == firstSceneKey) {
          await LocalStoryCache.saveImageBytes('cover:$storyId', job.bytes);
        }
        final url = await _uploadSceneImage(
          client: client,
          path: job.path,
          imageBytes: job.bytes,
        );
        if (url.startsWith('http://') || url.startsWith('https://')) {
          await LocalStoryCache.saveImageBytes(url, job.bytes);
        }
        pageImageUrls[job.key] = url;
      }),
      _runInBatches(ttsJobs, 6, (job) async {
        await LocalStoryCache.saveAudioBytes(job.key, job.bytes);
        final url = await _uploadPageTtsAudio(
          client: client,
          path: job.path,
          audioBytes: job.bytes,
        );
        if (url.startsWith('http://') || url.startsWith('https://')) {
          await LocalStoryCache.saveAudioBytes(url, job.bytes);
        }
        pageTtsUrls[job.key] = url;
        outSavedTtsUrls?[job.key] = url;
      }),
    ]);

    if (firstSceneKey != null) {
      coverUrl ??= pageImageUrls[firstSceneKey];
    }

    final Map<String, dynamic> updatePayload = {};
    if (coverUrl != null) updatePayload['cover_image'] = coverUrl;
    if (pageImageUrls.isNotEmpty) updatePayload['page_images'] = pageImageUrls;
    if (pageTtsUrls.isNotEmpty) updatePayload['page_tts_audio'] = pageTtsUrls;
    if (voiceCast != null && voiceCast.isNotEmpty) updatePayload['voice_cast'] = voiceCast;

    if (updatePayload.isNotEmpty) {
      try {
        await client
            .from('stories')
            .update(updatePayload)
            .eq('id', storyId);
        debugPrint(
          '✅ [StoryCoverService] Persisted story $storyId assets '
          '(${pageImageUrls.length} scenes, ${pageTtsUrls.length} TTS audio tracks, voice_cast: ${voiceCast != null})',
        );
      } catch (dbErr) {
        debugPrint('⚠️ [StoryCoverService] Failed to persist story assets: $dbErr');
      }
    }

    if (voiceCast != null && voiceCast.isNotEmpty) {
      await saveCharacterVoiceRecords(
        parentId: user.id,
        storyId: storyId,
        storyTitle: (storyTitle != null && storyTitle.trim().isNotEmpty)
            ? storyTitle.trim()
            : 'StoryNest Adventure',
        voiceCast: voiceCast,
      );
    }

    return pageImageUrls;
  }

  /// Uploads and merges an incremental batch of background-generated scene images and TTS MP3s
  /// into `existingPageImages` and `existingPageTtsAudio`, persisting the accumulated maps to Supabase.
  static Future<void> mergeStoryAssetBatch({
    required String storyId,
    required List<({int index, String prompt, Uint8List bytes})> newImages,
    required Map<String, Uint8List> newTtsAudio,
    required Map<String, String> accumulatedPageImages,
    required Map<String, String> accumulatedPageTtsAudio,
  }) async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null || storyId.isEmpty) return;

    final Map<String, String> batchImages = {};
    final Map<String, String> batchTts = {};
    final List<Future<void>> tasks = [];
    String? sceneZeroUrl;

    for (final img in newImages) {
      final key = normalizePromptKey(img.prompt);
      if (key.isEmpty || img.bytes.isEmpty) continue;
      if (img.index == 0) {
        memoryCache[storyId] = img.bytes;
      }
      final path = '${user.id}/${storyId}_scene_${img.index}.jpg';
      tasks.add(() async {
        await LocalStoryCache.saveImageBytes(key, img.bytes);
        if (img.index == 0) {
          await LocalStoryCache.saveImageBytes('cover:$storyId', img.bytes);
        }
        final url = await _uploadSceneImage(
          client: client,
          path: path,
          imageBytes: img.bytes,
        );
        if (url.startsWith('http://') || url.startsWith('https://')) {
          await LocalStoryCache.saveImageBytes(url, img.bytes);
        }
        batchImages[key] = url;
        if (img.index == 0) {
          sceneZeroUrl = url;
        }
      }());
    }

    for (final entry in newTtsAudio.entries) {
      final key = normalizePromptKey(entry.key);
      if (key.isEmpty || entry.value.isEmpty) continue;
      ttsMemoryCache[key] = entry.value;
      final path = '${user.id}/${storyId}_tts_${key.hashCode.abs()}.mp3';
      tasks.add(() async {
        await LocalStoryCache.saveAudioBytes(key, entry.value);
        final url = await _uploadPageTtsAudio(
          client: client,
          path: path,
          audioBytes: entry.value,
        );
        if (url.startsWith('http://') || url.startsWith('https://')) {
          await LocalStoryCache.saveAudioBytes(url, entry.value);
        }
        batchTts[key] = url;
      }());
    }

    if (tasks.isEmpty) return;
    await Future.wait(tasks);

    accumulatedPageImages.addAll(batchImages);
    accumulatedPageTtsAudio.addAll(batchTts);

    final Map<String, dynamic> updatePayload = {};
    if (batchImages.isNotEmpty) {
      updatePayload['page_images'] = Map<String, String>.from(accumulatedPageImages);
      final existingSceneZero = accumulatedPageImages.entries
          .where((e) => e.key != castReferenceStorageKey && e.value.contains('_scene_0.'))
          .map((e) => e.value)
          .firstOrNull;
      final coverCandidate = sceneZeroUrl ?? existingSceneZero;
      if (coverCandidate != null && coverCandidate.isNotEmpty) {
        updatePayload['cover_image'] = coverCandidate;
      }
    }
    if (batchTts.isNotEmpty) {
      updatePayload['page_tts_audio'] = Map<String, String>.from(accumulatedPageTtsAudio);
    }

    if (updatePayload.isNotEmpty) {
      try {
        await client.from('stories').update(updatePayload).eq('id', storyId);
      } catch (dbErr) {
        debugPrint('⚠️ [StoryCoverService] Incremental merge failed for $storyId: $dbErr');
      }
    }
  }

  /// Uploads and merges a single synthesized page TTS audio track into `stories.page_tts_audio`
  /// so legacy stories cache their audio in Supabase after the first play and never synthesize again.
  static Future<String?> saveSinglePageTtsAudio({
    required String storyId,
    required String spokenText,
    required Uint8List audioBytes,
    required Map<String, String> existingPageTtsAudio,
  }) async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    final key = normalizePromptKey(spokenText);
    if (user == null || storyId.isEmpty || key.isEmpty || audioBytes.isEmpty) {
      return null;
    }

    ttsMemoryCache[key] = audioBytes;
    await LocalStoryCache.saveAudioBytes(key, audioBytes);
    final path = '${user.id}/${storyId}_tts_${key.hashCode.abs()}.mp3';
    final url = await _uploadPageTtsAudio(
      client: client,
      path: path,
      audioBytes: audioBytes,
    );
    if (url.startsWith('http://') || url.startsWith('https://')) {
      await LocalStoryCache.saveAudioBytes(url, audioBytes);
    }

    final merged = Map<String, String>.from(existingPageTtsAudio);
    merged[key] = url;

    try {
      await client
          .from('stories')
          .update({'page_tts_audio': merged})
          .eq('id', storyId);
      debugPrint('✅ [StoryCoverService] Saved single page TTS audio for story $storyId');
    } catch (dbErr) {
      debugPrint('⚠️ [StoryCoverService] Failed to save single page TTS audio: $dbErr');
    }

    return url;
  }

  /// Uploads and merges a single lazily-generated scene image into `stories.page_images`
  /// so it stays permanently identical on future opens.
  static Future<String?> saveSinglePageImage({
    required String storyId,
    required String prompt,
    required Uint8List imageBytes,
    required Map<String, String> existingPageImages,
    bool setCoverIfMissing = false,
  }) async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    final key = normalizePromptKey(prompt);
    if (user == null || storyId.isEmpty || key.isEmpty || imageBytes.isEmpty) {
      return null;
    }

    await LocalStoryCache.saveImageBytes(key, imageBytes);
    if (setCoverIfMissing) {
      await LocalStoryCache.saveImageBytes('cover:$storyId', imageBytes);
    }
    final path = '${user.id}/${storyId}_scene_${key.hashCode.abs()}.jpg';
    final url = await _uploadSceneImage(
      client: client,
      path: path,
      imageBytes: imageBytes,
    );
    if (url.startsWith('http://') || url.startsWith('https://')) {
      await LocalStoryCache.saveImageBytes(url, imageBytes);
    }

    final merged = Map<String, String>.from(existingPageImages);
    merged[key] = url;

    final Map<String, dynamic> updatePayload = {'page_images': merged};
    if (setCoverIfMissing) {
      memoryCache[storyId] = imageBytes;
      updatePayload['cover_image'] = url;
    }

    try {
      await client.from('stories').update(updatePayload).eq('id', storyId);
      debugPrint('✅ [StoryCoverService] Saved single scene image for story $storyId');
    } catch (dbErr) {
      debugPrint('⚠️ [StoryCoverService] Failed to save single scene image: $dbErr');
    }

    return url;
  }

  /// Saves or locks `voice_cast` on `public.stories` and `public.story_character_voices`
  /// so the story keeps the same voices forever.
  static Future<void> saveVoiceCast({
    required String storyId,
    required Map<String, dynamic> voiceCast,
    String? storyTitle,
  }) async {
    if (storyId.isEmpty || voiceCast.isEmpty) return;
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;
    try {
      await client
          .from('stories')
          .update({'voice_cast': voiceCast})
          .eq('id', storyId);
      await saveCharacterVoiceRecords(
        parentId: user.id,
        storyId: storyId,
        storyTitle: (storyTitle != null && storyTitle.trim().isNotEmpty)
            ? storyTitle.trim()
            : 'StoryNest Adventure',
        voiceCast: voiceCast,
      );
      debugPrint('✅ [StoryCoverService] Locked voice_cast in DB for story $storyId');
    } catch (dbErr) {
      debugPrint('⚠️ [StoryCoverService] Failed to save voice_cast: $dbErr');
    }
  }

  /// Uploads the story's first scene image to Supabase Storage (`story-covers`)
  /// and saves its URL (or base64 fallback) to `stories.cover_image`.
  static Future<String?> saveStoryCover({
    required String storyId,
    required Uint8List imageBytes,
  }) async {
    memoryCache[storyId] = imageBytes;
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return null;

    final coverValue = await _uploadSceneImage(
      client: client,
      path: '${user.id}/$storyId.jpg',
      imageBytes: imageBytes,
    );

    try {
      await client
          .from('stories')
          .update({'cover_image': coverValue})
          .eq('id', storyId);
      debugPrint('✅ [StoryCoverService] Saved cover image for story $storyId');
    } catch (dbErr) {
      debugPrint('⚠️ [StoryCoverService] Failed to update stories.cover_image: $dbErr');
    }

    return coverValue;
  }

  /// Resolves the best cover graphic for a story (memory cache -> network URL ->
  /// data URI -> asset path -> themed default fallback).
  static Widget buildCoverWidget({
    required Map<String, dynamic> story,
    BoxFit fit = BoxFit.cover,
    int? cacheWidth = 420,
  }) {
    final storyId = (story['id'] ?? '').toString();

    Widget buildFallback() {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF140F2D),
              Color(0xFF2E0836),
            ],
          ),
        ),
        child: const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: Color(0xFFFDE047),
            ),
          ),
        ),
      );
    }

    // 1. Instant in-memory cache
    final cachedBytes = memoryCache[storyId];
    if (cachedBytes != null && cachedBytes.isNotEmpty) {
      return Image.memory(
        cachedBytes,
        fit: fit,
        cacheWidth: cacheWidth,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => buildFallback(),
      );
    }

    // 2. First scene image from page_images / persisted cover_image
    final rawCover = resolveFirstSceneCoverUrl(story) ?? '';
    if (rawCover.isNotEmpty) {
      if (rawCover.startsWith('http://') || rawCover.startsWith('https://')) {
        return Image.network(
          rawCover,
          fit: fit,
          cacheWidth: cacheWidth,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return Container(
              color: const Color(0xFF2E0836),
              child: const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Color(0xFFFDE047),
                  ),
                ),
              ),
            );
          },
          errorBuilder: (_, __, ___) => buildFallback(),
        );
      }

      if (rawCover.startsWith('data:image/')) {
        final commaIdx = rawCover.indexOf(',');
        if (commaIdx != -1) {
          try {
            final bytes = base64Decode(rawCover.substring(commaIdx + 1));
            memoryCache[storyId] = bytes;
            return Image.memory(
              bytes,
              fit: fit,
              cacheWidth: cacheWidth,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => buildFallback(),
            );
          } catch (_) {
            return buildFallback();
          }
        }
      }

      return Image.asset(
        rawCover,
        fit: fit,
        cacheWidth: cacheWidth,
        errorBuilder: (_, __, ___) => buildFallback(),
      );
    }

    return buildFallback();
  }
}

