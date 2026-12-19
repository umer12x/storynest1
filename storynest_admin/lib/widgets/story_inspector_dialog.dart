import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/admin_incident.dart';
import '../utils/content_moderator.dart';
import 'icons8_icon.dart';
import 'stories_catalog_tab.dart';

/// Maps Azure Neural voice IDs used by StoryNest into human-friendly labels.
String formatNarratorVoiceLabel(String voiceId) {
  final clean = voiceId.trim();
  switch (clean) {
    case 'en-US-AriaNeural':
      return 'Aria — Warm Expressive ($clean)';
    case 'en-US-RogerNeural':
      return 'Roger — Deep Storyteller ($clean)';
    case 'en-US-JennyNeural':
      return 'Jenny — Clear & Friendly ($clean)';
    case 'en-US-GuyNeural':
      return 'Guy — Classic Narrator ($clean)';
    case 'en-US-DavisNeural':
      return 'Davis — Energetic Young ($clean)';
    case 'en-US-JasonNeural':
      return 'Jason — Adventurous ($clean)';
    case 'en-US-TonyNeural':
      return 'Tony — Warm Dramatic ($clean)';
    case 'en-US-SaraNeural':
      return 'Sara — Bright Youthful ($clean)';
    case 'en-US-JaneNeural':
      return 'Jane — Emotive ($clean)';
    case 'en-US-NancyNeural':
      return 'Nancy — Gentle ($clean)';
    case 'en-GB-RyanNeural':
      return 'Ryan — British Male ($clean)';
    case 'en-GB-MaisieNeural':
      return 'Maisie — British Female ($clean)';
    case 'en-AU-WilliamNeural':
      return 'William — Australian Male ($clean)';
    case 'en-AU-NatashaNeural':
      return 'Natasha — Australian Female ($clean)';
    default:
      return clean.isEmpty ? 'Not recorded' : clean;
  }
}

/// Safely extracts `stories.voice_cast` (or nested `content.voice_cast`) as a normalized map.
Map<String, dynamic> extractStoryVoiceCast(
  Map<String, dynamic> story, [
  Map<String, dynamic>? parsedContent,
]) {
  dynamic raw = story['voice_cast'];
  raw ??= parsedContent?['voice_cast'];
  if (raw == null) return const {};
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return const {};
    }
  }
  if (raw is Map) return Map<String, dynamic>.from(raw);
  return const {};
}

/// Safely parses `stories.page_images` into a normalized-prompt -> image source map.
Map<String, String> extractStoryPageImages(Map<String, dynamic> story) {
  final result = <String, String>{};
  dynamic raw = story['page_images'];
  if (raw == null) return result;
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      raw = jsonDecode(raw);
    } catch (_) {
      return result;
    }
  }
  if (raw is Map) {
    raw.forEach((k, v) {
      final key = k.toString().trim().toLowerCase();
      final val = v?.toString().trim() ?? '';
      if (key.isNotEmpty && val.isNotEmpty) {
        result[key] = val;
      }
    });
  }
  return result;
}

/// Renders an artwork image from URL or base64 data URI/raw base64 safely.
Widget buildStoryArtworkImage(
  String? rawSource, {
  double? width,
  double height = 160,
  double borderRadius = 12,
  BoxFit fit = BoxFit.cover,
  String emptyLabel = 'No saved artwork for this scene',
}) {
  final src = (rawSource ?? '').trim();

  Widget placeholder() => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFF3EEFF),
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: const Color(0xFFDDD6FE)),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icons8Icon(
              assetPath: 'assets/images/icons8-fluency-no-image.png',
              fallback: Icons.image_not_supported_outlined,
              size: 28,
            ),
            const SizedBox(height: 6),
            Text(
              emptyLabel,
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                color: const Color(0xFF64748B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );

  if (src.isEmpty) return placeholder();

  if (src.startsWith('http://') || src.startsWith('https://')) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.network(
        src,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (c, e, s) => placeholder(),
      ),
    );
  }

  try {
    final b64 = src.contains(',') ? src.split(',').last : src;
    final Uint8List bytes = base64Decode(b64);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.memory(
        bytes,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (c, e, s) => placeholder(),
      ),
    );
  } catch (_) {
    return placeholder();
  }
}

/// Inspect-only modal showing everything about a story:
/// - Selected narrator voice & per-character voice cast
/// - Cover artwork + all saved scene/branch illustrations
/// - Full intro scenes & interactive choices
/// - Safety moderation evidence, simplified words & raw JSON
Future<void> showStoryInspectorDialog({
  required BuildContext context,
  required Map<String, dynamic> story,
  required String ownerEmail,
  required String childName,
  required StoryModerationReport moderation,
}) async {
  final parsedContent = AdminTelemetryCalculator.decodeStoryContent(story['content']) ??
      (story['content'] != null ? {'raw': story['content']} : <String, dynamic>{});

  final auditSummary = parsedContent['audit_summary'] is Map
      ? Map<String, dynamic>.from(parsedContent['audit_summary'] as Map)
      : <String, dynamic>{};
  final wordsSimplified = (auditSummary['words_simplified'] as List<dynamic>?) ?? const [];
  final characters = (parsedContent['characters'] as List<dynamic>?) ??
      (auditSummary['characters_checked'] as List<dynamic>?) ??
      const [];
  final rawIntroPages = (parsedContent['introduction_pages'] as List<dynamic>?) ?? const [];
  final introPages = rawIntroPages.isNotEmpty
      ? rawIntroPages
      : ((parsedContent['introduction'] ?? '').toString().trim().isNotEmpty
          ? [
              {'page_text': parsedContent['introduction'].toString().trim()},
            ]
          : const <dynamic>[]);
  final rawPrimaryChoices = (parsedContent['choices'] as List<dynamic>?) ?? const [];
  final rawChoiceStages = (parsedContent['choice_stages'] as List<dynamic>?) ?? const [];
  final choices = <dynamic>[
    ...rawPrimaryChoices,
    for (final stage in rawChoiceStages)
      if (stage is List) ...stage,
  ];
  final breakdown = extractStoryBreakdown(story, parsedContent);

  final voiceCast = extractStoryVoiceCast(story, parsedContent);
  final narratorVoice = (voiceCast['narrator_voice'] ?? '').toString().trim();
  final rawCharVoices = voiceCast['characters'] is Map
      ? Map<String, dynamic>.from(voiceCast['characters'] as Map)
      : <String, dynamic>{};
  final rawCharGenders = voiceCast['genders'] is Map
      ? Map<String, dynamic>.from(voiceCast['genders'] as Map)
      : <String, dynamic>{};

  final pageImages = extractStoryPageImages(story);
  final coverImage = (story['cover_image'] ?? '').toString().trim();

  // Gather unique ordered image gallery entries (cover + all page_images + inline image_url)
  final galleryEntries = <({String label, String src})>[];
  final seenSources = <String>{};
  void addGallery(String label, String? src) {
    final s = (src ?? '').trim();
    if (s.isNotEmpty && seenSources.add(s)) {
      galleryEntries.add((label: label, src: s));
    }
  }

  addGallery('Story Cover', coverImage);

  String? resolveSceneImage(dynamic page, int fallbackIdx) {
    if (page is Map) {
      for (final key in ['image_url', 'image', 'image_base64']) {
        final direct = (page[key] ?? '').toString().trim();
        if (direct.isNotEmpty) return direct;
      }
      final promptKey = (page['image_prompt'] ?? page['page_text'] ?? '').toString().trim().toLowerCase();
      if (promptKey.isNotEmpty && pageImages.containsKey(promptKey)) {
        return pageImages[promptKey];
      }
    }
    if (fallbackIdx >= 0 && fallbackIdx < pageImages.length) {
      return pageImages.values.elementAt(fallbackIdx);
    }
    return null;
  }

  for (int i = 0; i < introPages.length; i++) {
    addGallery('Scene ${i + 1}', resolveSceneImage(introPages[i], i));
  }
  int pageImgIdx = 1;
  pageImages.forEach((promptKey, src) {
    addGallery('Illustration #$pageImgIdx', src);
    pageImgIdx++;
  });

  final size = MediaQuery.of(context).size;
  final dialogWidth = math.min(780.0, size.width * 0.94);
  final dialogHeight = math.min(640.0, size.height * 0.88);

  await showDialog(
    context: context,
    builder: (ctx) {
      return DefaultTabController(
        length: 2,
        child: Dialog(
          backgroundColor: Colors.white,
          insetPadding: EdgeInsets.symmetric(
            horizontal: size.width < 600 ? 12 : 32,
            vertical: 20,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFDDD6FE)),
          ),
          child: SizedBox(
            width: dialogWidth,
            height: dialogHeight,
            child: Padding(
              padding: EdgeInsets.all(size.width < 600 ? 14 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      buildStoryCoverThumbnail(story, size: 50, borderRadius: 12),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (story['title'] ?? 'Generated Story Audit').toString(),
                              style: GoogleFonts.spaceGrotesk(
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF1E1038),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'User: $ownerEmail • Child: $childName',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                color: const Color(0xFF6D28D9),
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'Prompt: "${story['prompt'] ?? 'N/A'}"',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                color: const Color(0xFF475569),
                                fontStyle: FontStyle.italic,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icons8Icon(
                          assetPath: 'assets/images/icons8-fluency-close.png',
                          fallback: Icons.close_rounded,
                          size: 18,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TabBar(
                    isScrollable: false,
                    tabAlignment: TabAlignment.fill,
                    tabs: const [
                      Tab(text: 'Story, Art & Voices'),
                      Tab(text: 'Safety & Vocab Audit'),
                    ],
                    labelColor: const Color(0xFF8B5CF6),
                    unselectedLabelColor: const Color(0xFF64748B),
                    indicatorColor: const Color(0xFF8B5CF6),
                    labelStyle: GoogleFonts.spaceGrotesk(
                      fontWeight: FontWeight.bold,
                      fontSize: size.width < 420 ? 11.5 : 12.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: TabBarView(
                      children: [
                        // ── TAB 1: STRUCTURE, VOICES, ARTWORK & SCENES ──
                        SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Story Structure Overview (Scenes, Branches & Images)
                              Container(
                                padding: const EdgeInsets.all(14),
                                margin: const EdgeInsets.only(bottom: 14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFAF7FF),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: const Color(0xFFDDD6FE)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Image.asset(
                                          'assets/images/icons8-workflow-96.png',
                                          width: 18,
                                          height: 18,
                                          errorBuilder: (c, e, s) => const Icon(
                                            Icons.account_tree_rounded,
                                            size: 17,
                                            color: Color(0xFF7C3AED),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'STORY STRUCTURE & TOTALS',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 11,
                                              color: const Color(0xFF6D28D9),
                                              letterSpacing: 0.7,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        _inspectorStatPill(
                                          '${breakdown.totalSceneCount} Total Scenes',
                                          const Color(0xFF7C3AED),
                                        ),
                                        _inspectorStatPill(
                                          '${introPages.length} Intro Scenes',
                                          const Color(0xFF5B21B6),
                                        ),
                                        _inspectorStatPill(
                                          '${breakdown.branches.length} ${breakdown.branches.length == 1 ? 'Branch Logic' : 'Branch Logics'}',
                                          const Color(0xFFD97706),
                                        ),
                                        _inspectorStatPill(
                                          '${breakdown.branchSceneCount} Branch Scenes',
                                          const Color(0xFFB45309),
                                        ),
                                        _inspectorStatPill(
                                          '${galleryEntries.length} ${galleryEntries.length == 1 ? 'Image' : 'Images'}',
                                          const Color(0xFF0284C7),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),

                              // Narrator & Character Voices Section
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF5F3FF),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: const Color(0xFFDDD6FE)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Image.asset(
                                          'assets/images/icons8-voice-tts-96.png',
                                          width: 18,
                                          height: 18,
                                          errorBuilder: (c, e, s) => const Icon(
                                            Icons.record_voice_over_rounded,
                                            size: 17,
                                            color: Color(0xFF7C3AED),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'NARRATOR & CHARACTER VOICES PICKED',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 11,
                                              color: const Color(0xFF6D28D9),
                                              letterSpacing: 0.7,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: const Color(0xFFD8B4FE)),
                                      ),
                                      child: Row(
                                        children: [
                                          Image.asset(
                                            'assets/images/icons8-mic-100.png',
                                            width: 16,
                                            height: 16,
                                            color: const Color(0xFF7C3AED),
                                            errorBuilder: (c, e, s) => const Icon(
                                              Icons.mic_rounded,
                                              size: 16,
                                              color: Color(0xFF7C3AED),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              narratorVoice.isNotEmpty
                                                  ? 'Narrator Voice: ${formatNarratorVoiceLabel(narratorVoice)}'
                                                  : 'Narrator Voice: Not recorded on this story',
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                                color: const Color(0xFF1E1038),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    if (rawCharVoices.isNotEmpty) ...[
                                      Text(
                                        'Character Voices (${rawCharVoices.length}):',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF475569),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: rawCharVoices.entries.map((e) {
                                          final g = rawCharGenders[e.key]?.toString();
                                          return Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: const Color(0xFFDDD6FE)),
                                            ),
                                            child: Text(
                                              '${e.key}${g != null && g.isNotEmpty ? ' ($g)' : ''} → ${formatNarratorVoiceLabel(e.value.toString())}',
                                              style: GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFF1E1038),
                                                fontWeight: FontWeight.w700,
                                                fontSize: 11.5,
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ] else if (characters.isNotEmpty) ...[
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: characters.map((c) {
                                          return Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: const Color(0xFFDDD6FE)),
                                            ),
                                            child: Text(
                                              c is Map ? '${c['name']} (${c['gender']})' : c.toString(),
                                              style: GoogleFonts.plusJakartaSans(
                                                color: const Color(0xFF1E1038),
                                                fontWeight: FontWeight.bold,
                                                fontSize: 11.5,
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ] else
                                      Text(
                                        'No character voice cast metadata saved.',
                                        style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontSize: 12),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),

                              // Story Artwork Gallery Section
                              Row(
                                children: [
                                  Image.asset(
                                    'assets/images/icons8-gpu-art-96.png',
                                    width: 17,
                                    height: 17,
                                    errorBuilder: (c, e, s) => const Icon(Icons.image_rounded, size: 16, color: Color(0xFF64748B)),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      'GENERATED ARTWORK IMAGES (${galleryEntries.length}):',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                        color: const Color(0xFF64748B),
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              galleryEntries.isEmpty
                                  ? Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFAF7FF),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFFDDD6FE)),
                                      ),
                                      child: Text(
                                        'No story images were stored on this story record.',
                                        style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontSize: 12),
                                      ),
                                    )
                                  : SizedBox(
                                      height: 156,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        itemCount: galleryEntries.length,
                                        separatorBuilder: (c, i) => const SizedBox(width: 10),
                                        itemBuilder: (c, idx) {
                                          final g = galleryEntries[idx];
                                          return SizedBox(
                                            width: 210,
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.stretch,
                                              children: [
                                                buildStoryArtworkImage(g.src, width: 210, height: 124, borderRadius: 12),
                                                const SizedBox(height: 5),
                                                Text(
                                                  g.label,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: GoogleFonts.jetBrainsMono(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.bold,
                                                    color: const Color(0xFF6D28D9),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                    ),

                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Image.asset(
                                    'assets/images/icons8-book-100.png',
                                    width: 17,
                                    height: 17,
                                    errorBuilder: (c, e, s) => const Icon(Icons.auto_stories_rounded, size: 16, color: Color(0xFF64748B)),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      'SCENES GENERATED (${introPages.length} Introduction Scenes):',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                        color: const Color(0xFF64748B),
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ...introPages.asMap().entries.map((entry) {
                                final page = entry.value;
                                final sceneImg = resolveSceneImage(page, entry.key);
                                final imgPrompt = page is Map ? (page['image_prompt'] ?? '').toString() : '';
                                final pageText = page is Map ? (page['page_text'] ?? '').toString() : page.toString();

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFAF7FF),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFDDD6FE)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Scene ${entry.key + 1}:',
                                        style: GoogleFonts.spaceGrotesk(
                                          color: const Color(0xFFD97706),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                      ),
                                      if (sceneImg != null && sceneImg.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        buildStoryArtworkImage(sceneImg, width: double.infinity, height: 160, borderRadius: 10),
                                      ],
                                      const SizedBox(height: 8),
                                      Text(
                                        pageText,
                                        style: GoogleFonts.plusJakartaSans(color: const Color(0xFF334155), fontSize: 12.5, height: 1.4),
                                      ),
                                      if (imgPrompt.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          'Art Prompt: $imgPrompt',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: const Color(0xFF64748B),
                                            fontSize: 10.5,
                                            fontStyle: FontStyle.italic,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }),

                              if (choices.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Image.asset(
                                      'assets/images/icons8-workflow-96.png',
                                      width: 17,
                                      height: 17,
                                      errorBuilder: (c, e, s) => const Icon(Icons.account_tree_rounded, size: 16, color: Color(0xFF64748B)),
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        'INTERACTIVE BRANCHES (${choices.length}):',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                          color: const Color(0xFF64748B),
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ...choices.asMap().entries.map((cEntry) {
                                  final c = cEntry.value;
                                  final opt = c is Map ? (c['option_text'] ?? 'Choice ${cEntry.key + 1}').toString() : c.toString();
                                  final rawCont = c is Map ? (c['continuation_pages'] as List<dynamic>? ?? const []) : const [];
                                  final List<dynamic> cont = rawCont.isNotEmpty
                                      ? rawCont
                                      : (c is Map && (c['continuation'] ?? '').toString().trim().isNotEmpty
                                          ? [c['continuation']]
                                          : const []);
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: const Color(0xFFDDD6FE)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Branch ${cEntry.key + 1}: $opt (${cont.length} ${cont.length == 1 ? 'scene' : 'scenes'})',
                                          style: GoogleFonts.spaceGrotesk(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.bold,
                                            color: const Color(0xFF6D28D9),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        ...cont.asMap().entries.map((pEntry) {
                                          final cp = pEntry.value;
                                          final branchImg = resolveSceneImage(cp, -1);
                                          final branchText = cp is Map ? (cp['page_text'] ?? '').toString() : cp.toString();
                                          return Padding(
                                            padding: const EdgeInsets.only(top: 6),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                if (branchImg != null && branchImg.isNotEmpty) ...[
                                                  buildStoryArtworkImage(branchImg, width: double.infinity, height: 140, borderRadius: 10),
                                                  const SizedBox(height: 6),
                                                ],
                                                Text(
                                                  'Scene ${pEntry.key + 1}: $branchText',
                                                  style: GoogleFonts.plusJakartaSans(color: const Color(0xFF334155), fontSize: 12),
                                                ),
                                              ],
                                            ),
                                          );
                                        }),
                                      ],
                                    ),
                                  );
                                }),
                              ],
                            ],
                          ),
                        ),

                        // ── TAB 2: SAFETY & VOCAB AUDIT ──
                        SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (moderation.matches.isNotEmpty) ...[
                                Row(
                                  children: [
                                    Image.asset(
                                      'assets/images/icons8-security-shield-96.png',
                                      width: 18,
                                      height: 18,
                                      errorBuilder: (c, e, s) => const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 18),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'FLAGGED SAFETY TERMS (${moderation.matches.length}):',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                          color: Colors.redAccent,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ...moderation.matches.take(8).map((m) => Padding(
                                      padding: const EdgeInsets.only(bottom: 5),
                                      child: Text(
                                        '• [${m.category}] "${m.term}" in ${m.field}: "${m.excerpt}"',
                                        style: GoogleFonts.jetBrainsMono(color: Colors.redAccent, fontSize: 11),
                                      ),
                                    )),
                                const SizedBox(height: 16),
                              ],
                              Row(
                                children: [
                                  Image.asset(
                                    'assets/images/icons8-lexile-vocab-96.png',
                                    width: 18,
                                    height: 18,
                                    errorBuilder: (c, e, s) => const Icon(Icons.menu_book_rounded, color: Color(0xFF7C3AED), size: 17),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'AGENT 4 VOCABULARY REFINEMENTS (${wordsSimplified.length} words simplified):',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                        color: const Color(0xFF64748B),
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              wordsSimplified.isEmpty
                                  ? Text(
                                      'Vocabulary was 100% age-appropriate on first synthesis.',
                                      style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontSize: 12),
                                    )
                                  : ListView.builder(
                                      shrinkWrap: true,
                                      physics: const NeverScrollableScrollPhysics(),
                                      itemCount: wordsSimplified.length,
                                      itemBuilder: (c, i) {
                                        final w = wordsSimplified[i];
                                        return Padding(
                                          padding: const EdgeInsets.only(bottom: 6),
                                          child: Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  '"${w['original']}"',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(color: Colors.redAccent, fontSize: 12.5, fontWeight: FontWeight.w600),
                                                ),
                                              ),
                                              const Padding(
                                                padding: EdgeInsets.symmetric(horizontal: 8),
                                                child: Icons8Icon(
                                                  assetPath: 'assets/images/icons8-fluency-forward.png',
                                                  fallback: Icons.arrow_forward_rounded,
                                                  size: 14,
                                                ),
                                              ),
                                              Expanded(
                                                child: Text(
                                                  '"${w['replacement']}"',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(color: Color(0xFF10B981), fontSize: 12.5, fontWeight: FontWeight.bold),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

Widget _inspectorStatPill(String label, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withValues(alpha: 0.25)),
    ),
    child: Text(
      label,
      style: GoogleFonts.jetBrainsMono(
        fontSize: 10.5,
        fontWeight: FontWeight.bold,
        color: color,
      ),
    ),
  );
}
