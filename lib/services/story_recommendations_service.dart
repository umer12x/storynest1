import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../utils/api_config.dart';

/// Generates personalized story prompt recommendations directly from the OpenAI API
/// in real time using the child's picked interests & preferences, refreshing
/// automatically 3 times per day (three 8-hour windows) or immediately when preferences change.
///
/// Strictly real-time API-only: never uses predefined or hardcoded story prompt lists.
class StoryRecommendationsService {
  static final Map<String, _CachedRecommendations> _memoryCache = {};
  static final Map<String, Future<List<String>>> _inFlight = {};

  /// Maps local wall-clock time to 3 daily refresh windows:
  /// - slot0: 00:00 - 07:59 (Morning Edition)
  /// - slot1: 08:00 - 15:59 (Afternoon Edition)
  /// - slot2: 16:00 - 23:59 (Evening Edition)
  static String buildDailySlotKey(DateTime now) {
    final slot = (now.hour ~/ 8).clamp(0, 2);
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-${day}_slot$slot';
  }

  static String currentEditionLabel([DateTime? now]) {
    final slot = ((now ?? DateTime.now()).hour ~/ 8).clamp(0, 2);
    if (slot == 0) return 'Morning Picks';
    if (slot == 1) return 'Afternoon Picks';
    return 'Evening Picks';
  }

  /// Stable signature of all picked child interests & reading preferences.
  static String buildPreferenceSignature({
    required List<String> interests,
    required String favoriteGenre,
    required String favoriteTheme,
    required String readingLevel,
    required int age,
    required String gender,
  }) {
    final cleanInterests = interests
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList()
      ..sort();
    return [
      cleanInterests.join(','),
      favoriteGenre.trim().toLowerCase(),
      favoriteTheme.trim().toLowerCase(),
      readingLevel.trim().toLowerCase(),
      age.toString(),
      gender.trim().toLowerCase(),
    ].join('|');
  }

  static Future<File?> _getCacheFile(String childId) async {
    if (kIsWeb || Platform.environment['FLUTTER_TEST'] == 'true') return null;
    try {
      final dir = await getApplicationDocumentsDirectory()
          .timeout(const Duration(seconds: 1));
      final safeId = childId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      return File(
        '${dir.path}${Platform.pathSeparator}storynest_daily_recs_$safeId.json',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<_CachedRecommendations?> _loadFromDisk(String childId) async {
    try {
      final file = await _getCacheFile(childId);
      if (file == null || !await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        return _CachedRecommendations.fromJson(decoded);
      }
    } catch (e) {
      debugPrint('StoryRecommendationsService disk read note: $e');
    }
    return null;
  }

  static Future<void> _saveToDisk(
    String childId,
    _CachedRecommendations entry,
  ) async {
    try {
      final file = await _getCacheFile(childId);
      if (file == null) return;
      await file.writeAsString(jsonEncode(entry.toJson()), flush: true);
    } catch (e) {
      debugPrint('StoryRecommendationsService disk save note: $e');
    }
  }

  @visibleForTesting
  static void clearMemoryCacheForTest() {
    _memoryCache.clear();
    _inFlight.clear();
  }

  /// Returns up to [count] API-generated story ideas tailored to the child's picked
  /// [interests] and preferences ([favoriteGenre], [favoriteTheme], [readingLevel], [age], [gender]).
  ///
  /// Cached per child for the current 8-hour daily slot (`buildDailySlotKey`, 3×/day)
  /// and preference signature. Returns `[]` if the API is unavailable (no predefined fallback).
  static Future<List<String>> getRecommendationsForChild({
    required String childId,
    required List<String> interests,
    String favoriteGenre = 'Adventure, Fantasy',
    String favoriteTheme = 'Dreamy Twilight',
    String readingLevel = 'Beginner',
    int age = 7,
    String gender = 'Child',
    int count = 4,
    bool forceRefresh = false,
    DateTime? nowOverride,
    http.Client? httpClientOverride,
    String? openAiApiKeyOverride,
    bool skipDiskCacheForTest = false,
  }) async {
    final cleanChildId = childId.trim().isEmpty ? 'default' : childId.trim();
    final now = nowOverride ?? DateTime.now();
    final slotKey = buildDailySlotKey(now);
    final prefSig = buildPreferenceSignature(
      interests: interests,
      favoriteGenre: favoriteGenre,
      favoriteTheme: favoriteTheme,
      readingLevel: readingLevel,
      age: age,
      gender: gender,
    );

    if (!forceRefresh) {
      final mem = _memoryCache[cleanChildId];
      if (mem != null &&
          mem.slotKey == slotKey &&
          mem.prefSignature == prefSig &&
          mem.ideas.isNotEmpty) {
        return mem.ideas.take(count).toList();
      }

      if (!skipDiskCacheForTest) {
        final disk = await _loadFromDisk(cleanChildId);
        if (disk != null &&
            disk.slotKey == slotKey &&
            disk.prefSignature == prefSig &&
            disk.ideas.isNotEmpty) {
          _memoryCache[cleanChildId] = disk;
          return disk.ideas.take(count).toList();
        }
      }
    }

    final flightKey = '$cleanChildId::$slotKey::$prefSig::$forceRefresh';
    final existingFlight = _inFlight[flightKey];
    if (existingFlight != null) {
      return existingFlight;
    }

    final future = () async {
      try {
        final generated = await _fetchFromApi(
          interests: interests,
          favoriteGenre: favoriteGenre,
          favoriteTheme: favoriteTheme,
          readingLevel: readingLevel,
          age: age,
          gender: gender,
          count: count,
          slotKey: slotKey,
          httpClientOverride: httpClientOverride,
          openAiApiKeyOverride: openAiApiKeyOverride,
        );

        if (generated.isNotEmpty) {
          final entry = _CachedRecommendations(
            slotKey: slotKey,
            prefSignature: prefSig,
            ideas: generated,
            generatedAtIso: now.toIso8601String(),
          );
          _memoryCache[cleanChildId] = entry;
          if (!skipDiskCacheForTest) {
            await _saveToDisk(cleanChildId, entry);
          }
        }
        return generated;
      } finally {
        _inFlight.remove(flightKey);
      }
    }();

    _inFlight[flightKey] = future;
    return future;
  }

  static Future<List<String>> _fetchFromApi({
    required List<String> interests,
    required String favoriteGenre,
    required String favoriteTheme,
    required String readingLevel,
    required int age,
    required String gender,
    required int count,
    required String slotKey,
    http.Client? httpClientOverride,
    String? openAiApiKeyOverride,
  }) async {
    final cleanInterests = interests
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    // 1. Call OpenAI API directly first for fast, real-time personalized story ideas
    final apiKey = (openAiApiKeyOverride ?? ApiConfig.openAiApiKey).trim();
    if (apiKey.isNotEmpty) {
      final client = httpClientOverride ?? http.Client();
      final ownsClient = httpClientOverride == null;
      try {
        final interestsLabel = cleanInterests.isNotEmpty
            ? cleanInterests.join(', ')
            : favoriteGenre;
        final sysPrompt = '''You generate short, magical, kid-safe fairytale prompt ideas for children aged 3-12.
Strictly follow the child's picked interests and preferences — do NOT use generic or off-topic ideas.
Return STRICT JSON ONLY:
{"ideas": ["Idea 1", "Idea 2", "Idea 3", "Idea 4"]}
Rules:
- Return exactly $count distinct, original one-sentence story ideas (10-18 words each).
- Every idea MUST clearly feature the child's picked interests or favorite genre/theme.
- Warm, imaginative, completely safe for age $age ($readingLevel reading level).
- No numbering, no quotes inside ideas, no markdown.''';

        final userPrompt =
            'Child Age: $age | Gender: $gender | Reading Level: $readingLevel\n'
            'Picked Interests: $interestsLabel\n'
            'Favorite Genre: $favoriteGenre | Theme: $favoriteTheme\n'
            'Daily Edition (3x daily refresh): $slotKey';

        final resp = await client
            .post(
              Uri.parse('https://api.openai.com/v1/chat/completions'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $apiKey',
              },
              body: jsonEncode({
                'model': 'gpt-4o-mini',
                'temperature': 0.9,
                'max_tokens': 320,
                'response_format': {'type': 'json_object'},
                'messages': [
                  {'role': 'system', 'content': sysPrompt},
                  {'role': 'user', 'content': userPrompt},
                ],
              }),
            )
            .timeout(const Duration(seconds: 15));

        if (resp.statusCode == 200) {
          final decoded = jsonDecode(resp.body);
          final content =
              decoded['choices']?[0]?['message']?['content']?.toString() ?? '';
          if (content.trim().isNotEmpty) {
            final parsed = _extractIdeasFromJson(content, count);
            if (parsed.isNotEmpty) return parsed;
          }
        }
      } catch (e) {
        debugPrint('⚠️ [StoryRecommendationsService] OpenAI API generation failed: $e');
      } finally {
        if (ownsClient) {
          client.close();
        }
      }
    }

    // 2. Optional backend proxy fallback only when no direct OpenAI key is bundled
    if (apiKey.isEmpty && httpClientOverride == null && openAiApiKeyOverride == null) {
      for (final base in ApiConfig.candidateBaseUrls) {
        try {
          final resp = await http
              .post(
                Uri.parse('$base/api/recommendations/generate'),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({
                  'interests': cleanInterests,
                  'favorite_genre': favoriteGenre,
                  'favorite_theme': favoriteTheme,
                  'reading_level': readingLevel,
                  'child_age': age,
                  'gender': gender,
                  'count': count,
                  'slot_key': slotKey,
                }),
              )
              .timeout(const Duration(seconds: 6));

          if (resp.statusCode == 200) {
            final parsed = _extractIdeasFromJson(resp.body, count);
            if (parsed.isNotEmpty) return parsed;
          } else if (resp.statusCode == 404) {
            break;
          }
        } catch (_) {}
      }
    }

    return const [];
  }

  static List<String> _extractIdeasFromJson(String rawBody, int count) {
    try {
      final cleaned = rawBody
          .replaceAll(RegExp(r'^```json\s*', caseSensitive: false), '')
          .replaceAll(RegExp(r'^```\s*'), '')
          .replaceAll(RegExp(r'```$'), '')
          .trim();
      final decoded = jsonDecode(cleaned);
      final rawList = decoded is Map ? decoded['ideas'] : decoded;
      if (rawList is! List) return const [];
      final seen = <String>{};
      final out = <String>[];
      for (final item in rawList) {
        final clean = item
            .toString()
            .replaceFirst(RegExp(r'^\d+[\).\s-]+'), '')
            .trim();
        if (clean.isNotEmpty && seen.add(clean.toLowerCase())) {
          out.add(clean);
          if (out.length >= count) break;
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }
}

class _CachedRecommendations {
  final String slotKey;
  final String prefSignature;
  final List<String> ideas;
  final String generatedAtIso;

  const _CachedRecommendations({
    required this.slotKey,
    required this.prefSignature,
    required this.ideas,
    required this.generatedAtIso,
  });

  Map<String, dynamic> toJson() => {
        'slot_key': slotKey,
        'pref_signature': prefSignature,
        'ideas': ideas,
        'generated_at': generatedAtIso,
      };

  factory _CachedRecommendations.fromJson(Map<String, dynamic> json) {
    final rawIdeas = json['ideas'];
    return _CachedRecommendations(
      slotKey: (json['slot_key'] ?? '').toString(),
      prefSignature: (json['pref_signature'] ?? '').toString(),
      ideas: rawIdeas is List
          ? rawIdeas.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
          : const [],
      generatedAtIso: (json['generated_at'] ?? '').toString(),
    );
  }
}
