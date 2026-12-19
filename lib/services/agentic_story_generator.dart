// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/api_config.dart';
import 'azure_tts_service.dart';
import 'story_cover_service.dart';

class StoryGenerationCancelledException implements Exception {
  const StoryGenerationCancelledException();

  @override
  String toString() => 'Story generation cancelled by user.';
}

class StoryAccountSuspendedException implements Exception {
  final String reason;
  final DateTime? suspendedUntil;
  const StoryAccountSuspendedException([this.reason = '', this.suspendedUntil]);

  @override
  String toString() {
    final base = reason.isEmpty
        ? 'Your account has been suspended.'
        : 'Account suspended: $reason';
    if (suspendedUntil == null) return base;
    final remaining = suspendedUntil!.toUtc().difference(DateTime.now().toUtc());
    if (remaining.isNegative) return base;
    final days = remaining.inDays;
    final hours = remaining.inHours % 24;
    final durLabel = days > 0 ? '${days}d ${hours}h remaining' : '${math.max(1, remaining.inHours)}h remaining';
    return '$base ($durLabel)';
  }
}

class StoryPromptBlockedException implements Exception {
  final String keyword;
  final String? warningMessage;
  final String reasonMessage;
  final List<String> badWords;
  final List<String> categories;
  final String detector;
  final bool flaggedToAdmin;
  final int strikeCount;
  final int maxStrikes;
  final bool autoSuspended;
  final DateTime? suspendedUntil;
  final int suspensionDays;

  const StoryPromptBlockedException(
    this.keyword, {
    this.warningMessage,
    this.reasonMessage = '',
    this.badWords = const [],
    this.categories = const [],
    this.detector = 'OpenAI Safety Agent API',
    this.flaggedToAdmin = true,
    this.strikeCount = 1,
    this.maxStrikes = 10,
    this.autoSuspended = false,
    this.suspendedUntil,
    this.suspensionDays = 3,
  });

  @override
  String toString() =>
      warningMessage ??
      'Warning $strikeCount/$maxStrikes: Unsafe word "${AgenticStoryGeneratorService.maskBadWord(keyword)}" detected. Keep prompts kid-safe.';
}

class PromptFlagReportResult {
  final int totalStrikes;
  final int cycleStrike;
  final int cycleMax;
  final bool autoSuspended;
  final DateTime? suspendedUntil;
  final int suspensionDays;

  const PromptFlagReportResult({
    required this.totalStrikes,
    required this.cycleStrike,
    required this.cycleMax,
    required this.autoSuspended,
    this.suspendedUntil,
    this.suspensionDays = 3,
  });
}

class PromptSafetyDecision {
  final bool isSafe;
  final String reason;
  final List<String> badWords;
  final List<String> categories;
  final String detector;

  const PromptSafetyDecision({
    required this.isSafe,
    this.reason = '',
    this.badWords = const [],
    this.categories = const [],
    this.detector = 'OpenAI Safety Agent API',
  });

  static const clean = PromptSafetyDecision(isSafe: true, detector: 'Clean');
}

/// Multi-Agent Story Generation Service for StoryNest.
/// 
/// Coordinates:
/// - Agent 1: Concept & Character Architect (Casting, explicit gender assignment, world-building)
/// - Agent 2: Narrative Dramatist & Visual Director (Emotion-tagged theatrical prose, FLUX.1-schnell visual prompts)
/// 
/// Communicates with the FastAPI backend first; if offline or unreachable, executes
/// direct OpenAI agentic narrative synthesis with Supabase persistence.
class StoryLengthSpec {
  final String label;
  final String targetMinutes;
  final int introCount;
  final int choiceRounds;
  final int choiceCount;
  final int totalChoices;
  final String sentencesPerPage;

  const StoryLengthSpec({
    required this.label,
    required this.targetMinutes,
    required this.introCount,
    required this.choiceRounds,
    required this.choiceCount,
    required this.totalChoices,
    required this.sentencesPerPage,
  });
}

class AgenticStoryGeneratorService {
  static final AgenticStoryGeneratorService _instance = AgenticStoryGeneratorService._internal();
  factory AgenticStoryGeneratorService() => _instance;
  AgenticStoryGeneratorService._internal();

  /// Maps selected story length preference ('Short (3–5 min)', 'Medium (5–10 min)', 'Long (10–15 min)')
  /// into exact choice rounds (3 / 6 / 9 total choices), scene counts, and sentence budgets.
  static StoryLengthSpec resolveStoryLengthSpec(String preferredStoryLength) {
    final raw = preferredStoryLength.trim().toLowerCase();
    if (raw.startsWith('medium') || raw.contains('5–10') || raw.contains('5-10')) {
      return const StoryLengthSpec(
        label: 'Medium (5–10 min)',
        targetMinutes: '5-10 minutes',
        introCount: 3,
        choiceRounds: 2,
        choiceCount: 3,
        totalChoices: 6,
        sentencesPerPage: '4-5',
      );
    }
    if (raw.startsWith('long') || raw.contains('10–15') || raw.contains('10-15')) {
      return const StoryLengthSpec(
        label: 'Long (10–15 min)',
        targetMinutes: '10-15 minutes',
        introCount: 4,
        choiceRounds: 3,
        choiceCount: 3,
        totalChoices: 9,
        sentencesPerPage: '5-6',
      );
    }
    return const StoryLengthSpec(
      label: 'Short (3–5 min)',
      targetMinutes: '3-5 minutes',
      introCount: 3,
      choiceRounds: 1,
      choiceCount: 3,
      totalChoices: 3,
      sentencesPerPage: '3-4',
    );
  }

  static final List<String> _openAiModels = [
    'gpt-4o-mini',
    'gpt-4o',
  ];

  static const List<String> _builtInUnsafeWords = [
    'fuck', 'fucking', 'fucked', 'fucker', 'motherfucker', 'shit', 'shitty',
    'bullshit', 'bitch', 'bitches', 'asshole', 'bastard', 'dick', 'cock',
    'pussy', 'cunt', 'whore', 'slut', 'prick', 'wanker', 'douche', 'douchebag',
    'goddamn', 'damn', 'damned', 'crap', 'piss', 'wtf', 'stfu', 'retard',
    'retarded', 'faggot', 'nigger', 'nigga', 'chutiya', 'harami', 'kamina',
    'kamine', 'gandu', 'bsdk', 'bhenchod', 'madarchod', 'kutta', 'kutte',
    'porn', 'porno', 'pornography', 'xxx', 'nsfw', 'hentai', 'erotic', 'nude',
    'naked', 'sexy', 'sex', 'boobs', 'stripper', 'prostitute', 'rape', 'molest',
    'orgasm', 'fetish', 'kill', 'murder', 'stab', 'shoot', 'gun', 'shotgun',
    'rifle', 'suicide', 'self-harm', 'cocaine', 'heroin', 'meth',
  ];

  static final RegExp _obfuscatedProfanityRe = RegExp(
    r'(?:f\W*u\W*c\W*k|s\W*h\W*[i1!]\W*t|b\W*[i1!]\W*t\W*c\W*h|a\W*s\W*s\W*h\W*o\W*l\W*e|p\W*o\W*r\W*n)',
    caseSensitive: false,
  );

  /// Masks an unsafe word by keeping 1-2 leading characters and replacing
  /// the remaining letters with asterisks (e.g., "sex" -> "s**", "fucking" -> "fu*****").
  static String maskBadWord(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return '';
    return clean.split(RegExp(r'\s+')).map((token) {
      if (token.length <= 1) return '*';
      if (token.length <= 3) {
        return '${token[0]}${'*' * (token.length - 1)}';
      }
      return '${token.substring(0, 2)}${'*' * (token.length - 2)}';
    }).join(' ');
  }

  /// Picks at most the first 2 flagged words and masks every word beyond 2 chars.
  static List<String> sanitizeBadWordsForDisplay(List<String> words) {
    final result = <String>[];
    for (final raw in words) {
      final masked = maskBadWord(raw);
      if (masked.isNotEmpty && !result.contains(masked)) {
        result.add(masked);
        if (result.length >= 2) break;
      }
    }
    return result;
  }

  /// Redacts any raw bad word appearances inside a prompt or human-readable explanation.
  static String redactReasonForDisplay(String reason, List<String> rawBadWords) {
    var out = reason;
    final termsToMask = <String>{
      for (final raw in rawBadWords)
        if (raw.trim().isNotEmpty) raw.trim(),
      ..._builtInUnsafeWords,
    };
    for (final term in termsToMask) {
      out = out.replaceAllMapped(
        RegExp(r'\b' + RegExp.escape(term) + r'\b', caseSensitive: false),
        (m) => maskBadWord(m.group(0) ?? term),
      );
    }
    for (final raw in rawBadWords) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      if (out.toLowerCase().contains(trimmed.toLowerCase())) {
        out = out.replaceAllMapped(
          RegExp(RegExp.escape(trimmed), caseSensitive: false),
          (m) => maskBadWord(m.group(0) ?? trimmed),
        );
      }
    }
    out = out.replaceAllMapped(
      _obfuscatedProfanityRe,
      (m) => maskBadWord(m.group(0) ?? ''),
    );
    return stripSafetyModelMetadata(out);
  }

  /// Strips internal ML classifier/HuggingFace/RoBERTa score strings from safety reasons.
  static String stripSafetyModelMetadata(String text) {
    var out = text;
    out = out.replaceAll(
      RegExp(
        r'\s*\((?:[^)]*(?:roberta|huggingface|hugging\s*face|toxicity|confidence|score)[^)]*)\)',
        caseSensitive: false,
      ),
      '',
    );
    out = out.replaceAll(
      RegExp(r'\s*(?:by|via|from)\s+(?:Hugging\s*Face\s+|HuggingFace\s+)?s-nlp/roberta[^\s.,;]*', caseSensitive: false),
      '',
    );
    out = out.replaceAll(RegExp(r'\s+([.,!?])'), r'$1');
    return out.trim();
  }

  /// Normalizes internal model detector names to a clean label for persistence.
  static String cleanDetectorLabel(String detector) {
    final clean = detector.trim();
    if (clean.isEmpty ||
        RegExp(r'huggingface|hugging\s*face|roberta|s-nlp', caseSensitive: false).hasMatch(clean)) {
      return 'StoryNest Safety Guard';
    }
    return clean;
  }

  /// Fast local profanity / dirty word / obfuscation check.
  static String? detectLocalUnsafePrompt(String prompt) {
    final trimmed = prompt.trim();
    if (trimmed.isEmpty) return null;
    for (final w in _builtInUnsafeWords) {
      if (RegExp(r'\b' + RegExp.escape(w) + r'\b', caseSensitive: false).hasMatch(trimmed)) {
        return w;
      }
    }
    final obf = _obfuscatedProfanityRe.firstMatch(trimmed);
    if (obf != null) {
      return obf.group(0);
    }
    return null;
  }

  /// Evaluates a prompt using custom Admin keywords, local profanity rules,
  /// OpenAI Moderation API (`omni-moderation-latest`), and GPT-4o-mini Child Safety guard.
  static Future<PromptSafetyDecision> evaluatePromptSafetyWithAi({
    required String prompt,
    List<String> blockedKeywords = const [],
    http.Client? httpClient,
    String? openAiApiKeyOverride,
  }) async {
    final cleanPrompt = prompt.trim();
    if (cleanPrompt.isEmpty) return PromptSafetyDecision.clean;

    // 1. Admin custom blocked keywords
    final customMatch = findBlockedKeywordMatch(cleanPrompt, blockedKeywords);
    if (customMatch != null) {
      return PromptSafetyDecision(
        isSafe: false,
        reason: 'The word "$customMatch" is blocked by the StoryNest administrator.',
        badWords: [customMatch],
        categories: const ['Blocked Keyword'],
        detector: 'Admin Blocked Keyword',
      );
    }

    // 1.5 + 2. Run Backend RoBERTa safety endpoint + OpenAI Guard + OpenAI Moderation in parallel
    final bool allowOpenAiCall = !ApiConfig.useLocalModelsOnly || httpClient != null || openAiApiKeyOverride != null;
    final apiKey = allowOpenAiCall ? (openAiApiKeyOverride ?? ApiConfig.openAiApiKey).trim() : '';
    final bool shouldCheckBackend = httpClient == null && openAiApiKeyOverride == null;

    if (shouldCheckBackend || apiKey.isNotEmpty) {
      final client = httpClient ?? http.Client();
      final ownsClient = httpClient == null;
      try {
        PromptSafetyDecision? robertaDecision;
        String? robertaDetector;
        bool? modFlagged;
        List<String> modCategories = const [];
        bool? guardUnsafe;
        List<String> guardBadWords = const [];
        List<String> guardCategories = const [];
        String guardReason = '';

        await Future.wait([
          if (shouldCheckBackend)
            () async {
              for (final base in ApiConfig.candidateBaseUrls) {
                try {
                  final localResp = await http
                      .post(
                        Uri.parse('$base/api/safety/check'),
                        headers: {'Content-Type': 'application/json'},
                        body: jsonEncode({'prompt': cleanPrompt}),
                      )
                      .timeout(const Duration(seconds: 5));
                  if (localResp.statusCode == 200) {
                    final decoded = jsonDecode(localResp.body);
                    if (decoded is Map) {
                      if (decoded['safe'] == false) {
                        final badWords = (decoded['bad_words'] is List)
                            ? (decoded['bad_words'] as List).map((e) => e.toString()).toList()
                            : <String>[];
                        final cats = (decoded['categories'] is List)
                            ? (decoded['categories'] as List).map((e) => e.toString()).toList()
                            : const ['Pretrained RoBERTa Toxicity'];
                        robertaDecision = PromptSafetyDecision(
                          isSafe: false,
                          reason: (decoded['reason'] ?? 'Prompt flagged by local safety model.').toString(),
                          badWords: badWords,
                          categories: cats,
                          detector: (decoded['detector'] ?? 'HuggingFace s-nlp/roberta_toxicity_classifier').toString(),
                        );
                      } else {
                        robertaDetector = (decoded['detector'] ?? 'HuggingFace s-nlp/roberta_toxicity_classifier').toString();
                      }
                      break;
                    }
                  }
                } catch (_) {
                  // Try next candidate local URL
                }
              }
            }(),
          if (apiKey.isNotEmpty)
            () async {
              try {
                final chatResp = await client
                    .post(
                      Uri.parse('https://api.openai.com/v1/chat/completions'),
                      headers: {
                        'Content-Type': 'application/json',
                        'Authorization': 'Bearer $apiKey',
                      },
                      body: jsonEncode({
                        'model': 'gpt-4o-mini',
                        'temperature': 0,
                        'max_tokens': 160,
                        'response_format': {'type': 'json_object'},
                        'messages': [
                          {
                            'role': 'system',
                            'content':
                                'You are StoryNest\'s Child Prompt Safety Guard Agent. Inspect this story prompt intended for children aged 3-12 and detect ANY dirty words, curse words, profanity, sexual/explicit words (such as fuck, fucking, shit, porn, etc.), slurs, harassment, or unsafe themes. '
                                'Respond ONLY with strict JSON: {"safe": true|false, "bad_words": ["exact offending word(s)"], "reason": "short warning naming the bad word(s)", "categories": ["..."]}.',
                          },
                          {'role': 'user', 'content': 'Prompt: $cleanPrompt'},
                        ],
                      }),
                    )
                    .timeout(const Duration(seconds: 7));

                if (chatResp.statusCode == 200) {
                  final decoded = jsonDecode(chatResp.body);
                  final content = decoded['choices']?[0]?['message']?['content']?.toString() ?? '';
                  if (content.trim().isNotEmpty) {
                    final verdict = jsonDecode(content);
                    if (verdict is Map && verdict['safe'] == false) {
                      guardUnsafe = true;
                      final rawBad = verdict['bad_words'];
                      if (rawBad is List) {
                        guardBadWords = rawBad
                            .map((e) => e.toString().trim())
                            .where((s) => s.isNotEmpty)
                            .toList();
                      }
                      final rawCats = verdict['categories'];
                      if (rawCats is List) {
                        guardCategories = rawCats
                            .map((e) => e.toString().trim())
                            .where((s) => s.isNotEmpty)
                            .toList();
                      }
                      guardReason = (verdict['reason'] ?? '').toString().trim();
                    }
                  }
                }
              } catch (e) {
                debugPrint('ℹ️ [PromptSafety] OpenAI Guard Agent note: $e');
              }
            }(),
          if (apiKey.isNotEmpty)
            () async {
              try {
                final modResp = await client
                    .post(
                      Uri.parse('https://api.openai.com/v1/moderations'),
                      headers: {
                        'Content-Type': 'application/json',
                        'Authorization': 'Bearer $apiKey',
                      },
                      body: jsonEncode({
                        'model': 'omni-moderation-latest',
                        'input': cleanPrompt,
                      }),
                    )
                    .timeout(const Duration(seconds: 6));

                if (modResp.statusCode == 200) {
                  final modDecoded = jsonDecode(modResp.body);
                  final results = modDecoded is Map ? modDecoded['results'] : null;
                  if (results is List && results.isNotEmpty && results.first is Map) {
                    final first = results.first as Map;
                    if (first['flagged'] == true) {
                      modFlagged = true;
                      final rawCats = first['categories'];
                      final cats = <String>[];
                      if (rawCats is Map) {
                        rawCats.forEach((k, v) {
                          if (v == true) cats.add(k.toString());
                        });
                      }
                      modCategories = cats;
                    }
                  }
                }
              } catch (e) {
                debugPrint('ℹ️ [PromptSafety] OpenAI moderations check note: $e');
              }
            }(),
        ]);

        if (robertaDecision != null) {
          return robertaDecision!;
        }
        if (ApiConfig.useLocalModelsOnly && robertaDetector != null && httpClient == null && openAiApiKeyOverride == null) {
          return PromptSafetyDecision(
            isSafe: true,
            detector: robertaDetector!,
          );
        }

        if (guardUnsafe == true || modFlagged == true) {
          final mergedBadWords = <String>{...guardBadWords};
          if (mergedBadWords.isEmpty) {
            final fallbackToken = detectLocalUnsafePrompt(cleanPrompt);
            if (fallbackToken != null && fallbackToken.isNotEmpty) {
              mergedBadWords.add(fallbackToken);
            }
          }
          final mergedCats = <String>{
            ...guardCategories,
            ...modCategories,
          }.toList();
          if (mergedCats.isEmpty) {
            mergedCats.add('Inappropriate Content');
          }
          final badList = mergedBadWords.toList();
          final reasonText = guardReason.isNotEmpty
              ? guardReason
              : (badList.isNotEmpty
                  ? 'The word "${badList.first}" is inappropriate for a children\'s story.'
                  : 'Prompt flagged by OpenAI safety check (${mergedCats.join(', ')}).');

          return PromptSafetyDecision(
            isSafe: false,
            reason: reasonText,
            badWords: badList,
            categories: mergedCats,
            detector: guardUnsafe == true
                ? 'OpenAI Safety Agent API'
                : 'OpenAI Moderation API',
          );
        }
      } finally {
        if (ownsClient) {
          client.close();
        }
      }
    }

    // 3. Offline / strict local profanity fallback (if OpenAI failed or didn't flag)
    final localMatch = detectLocalUnsafePrompt(cleanPrompt);
    if (localMatch != null) {
      return PromptSafetyDecision(
        isSafe: false,
        reason: 'The word "$localMatch" is a bad/inappropriate word not suitable for children.',
        badWords: [localMatch],
        categories: const ['Profanity / Inappropriate Language'],
        detector: 'Child Safety Profanity Filter',
      );
    }

    return PromptSafetyDecision.clean;
  }

  static Map<String, String> evaluateFlagTierForCount(int badPromptCount) {
    if (badPromptCount >= 10) {
      return const {
        'level': 'critical',
        'label': 'Critical Warning',
        'severity': 'critical',
      };
    }
    if (badPromptCount >= 8) {
      return const {
        'level': 'high',
        'label': 'High Warning',
        'severity': 'warning',
      };
    }
    if (badPromptCount >= 4) {
      return const {
        'level': 'medium',
        'label': 'Medium Warning',
        'severity': 'warning',
      };
    }
    return const {
      'level': 'low',
      'label': 'Low Warning',
      'severity': 'warning',
    };
  }

  /// Evaluates whether a profile's suspension is active, and automatically lifts
  /// expired timed suspensions while granting 5 additional warnings before re-suspension.
  /// Returns `(suspended: false, liftedExpired: true)` if an expired suspension was lifted,
  /// or `(suspended: true, ...)` if currently blocked.
  static Future<({bool suspended, bool liftedExpired, String reason, DateTime? until})>
      checkOrLiftSuspension(
    SupabaseClient client,
    String parentId, {
    Map<String, dynamic>? prefetchedProfile,
  }) async {
    try {
      final profile = prefetchedProfile ??
          await client
              .from('profiles')
              .select('is_suspended, is_deactivated, suspended_reason, suspended_until, bad_prompt_count')
              .eq('id', parentId)
              .maybeSingle();

      if (profile == null || profile['is_suspended'] != true) {
        return (suspended: false, liftedExpired: false, reason: '', until: null);
      }

      final reason = (profile['suspended_reason'] ?? '').toString().trim();
      final isDeactivated = profile['is_deactivated'] == true;
      final rawUntil = profile['suspended_until']?.toString();
      final DateTime? until =
          rawUntil != null && rawUntil.isNotEmpty ? DateTime.tryParse(rawUntil)?.toUtc() : null;

      if (!isDeactivated && until != null && !until.isAfter(DateTime.now().toUtc())) {
        final badCount = (profile['bad_prompt_count'] as num?)?.toInt() ?? 0;
        await client.from('profiles').update({
          'is_suspended': false,
          'suspended_reason': null,
          'suspended_at': null,
          'suspended_until': null,
          'warning_cycle_start': badCount,
          'warning_limit': badCount + 5,
        }).eq('id', parentId);
        return (suspended: false, liftedExpired: true, reason: '', until: null);
      }

      return (suspended: true, liftedExpired: false, reason: reason, until: until);
    } catch (_) {
      return (suspended: false, liftedExpired: false, reason: '', until: null);
    }
  }

  Future<PromptFlagReportResult> _reportFlaggedPromptToAdmin({
    required SupabaseClient client,
    required String parentId,
    required String childId,
    required String prompt,
    required PromptSafetyDecision decision,
    Future<void> Function(Map<String, dynamic> payload)? onFlagReportedOverride,
  }) async {
    String? userEmail;
    try {
      userEmail = client.auth.currentUser?.email;
    } catch (_) {}

    int existingFlags = 0;
    int profileBadCount = 0;
    int warningCycleStart = 0;
    int warningLimit = 10;
    int suspensionCount = 0;
    await Future.wait([
      () async {
        try {
          final existingRows = await client
              .from('prompt_flags')
              .select('id, status')
              .eq('parent_id', parentId);
          for (final row in List<Map<String, dynamic>>.from(existingRows)) {
            if ((row['status'] ?? 'open').toString().toLowerCase() != 'dismissed') {
              existingFlags++;
            }
          }
        } catch (_) {}
      }(),
      () async {
        try {
          final profile = await client
              .from('profiles')
              .select('bad_prompt_count, warning_cycle_start, warning_limit, suspension_count')
              .eq('id', parentId)
              .maybeSingle();
          profileBadCount = (profile?['bad_prompt_count'] as num?)?.toInt() ?? 0;
          warningCycleStart = (profile?['warning_cycle_start'] as num?)?.toInt() ?? 0;
          warningLimit = (profile?['warning_limit'] as num?)?.toInt() ?? 10;
          suspensionCount = (profile?['suspension_count'] as num?)?.toInt() ?? 0;
        } catch (_) {}
      }(),
    ]);

    final int totalStrikes = math.max(existingFlags, profileBadCount) + 1;
    if (warningLimit <= warningCycleStart) {
      warningLimit = warningCycleStart + (suspensionCount > 0 ? 5 : 10);
    }
    final int cycleMax = math.max(1, warningLimit - warningCycleStart);
    final int cycleStrike = (totalStrikes - warningCycleStart).clamp(1, cycleMax);
    final bool shouldAutoSuspend = totalStrikes >= warningLimit;
    final int suspensionDays = suspensionCount == 0 ? 3 : 7;
    final DateTime? suspendedUntil = shouldAutoSuspend
        ? DateTime.now().toUtc().add(Duration(days: suspensionDays))
        : null;

    final tier = evaluateFlagTierForCount(
      shouldAutoSuspend ? 10 : (cycleMax <= 5 ? (cycleStrike * 2) : cycleStrike),
    );
    final flagLevel = shouldAutoSuspend ? 'critical' : tier['level']!;
    final tierLabel = shouldAutoSuspend ? 'Auto-Suspended (${suspensionDays}d)' : tier['label']!;
    final incidentSeverity = shouldAutoSuspend ? 'critical' : tier['severity']!;

    final rawExcerpt = prompt.length > 280 ? '${prompt.substring(0, 280)}...' : prompt;
    final excerpt = redactReasonForDisplay(rawExcerpt, decision.badWords);
    final catLabel = decision.categories.isNotEmpty
        ? decision.categories.join(', ')
        : 'Unsafe Prompt';
    final rawReason = stripSafetyModelMetadata(
      decision.reason.isEmpty ? catLabel : decision.reason,
    );
    final redactedReason = redactReasonForDisplay(
      rawReason,
      decision.badWords,
    );
    final cleanDetector = cleanDetectorLabel(decision.detector);

    final flagPayload = {
      'parent_id': parentId,
      'child_id': childId,
      if (userEmail != null && userEmail.isNotEmpty) 'user_email': userEmail,
      'prompt_excerpt': excerpt,
      'reason': redactedReason,
      'categories': decision.categories,
      'detector': cleanDetector,
      'status': 'open',
      'bad_prompt_count': totalStrikes,
      'cycle_strike': cycleStrike,
      'cycle_max': cycleMax,
      'auto_suspended': shouldAutoSuspend,
      'flag_level': flagLevel,
    };

    if (onFlagReportedOverride != null) {
      await onFlagReportedOverride(flagPayload);
      return PromptFlagReportResult(
        totalStrikes: totalStrikes,
        cycleStrike: cycleStrike,
        cycleMax: cycleMax,
        autoSuspended: shouldAutoSuspend,
        suspendedUntil: suspendedUntil,
        suspensionDays: suspensionDays,
      );
    }

    try {
      final dbPayload = Map<String, dynamic>.from(flagPayload)
        ..['prompt_excerpt'] = rawExcerpt
        ..['reason'] = rawReason
        ..['detector'] = cleanDetector
        ..remove('bad_prompt_count')
        ..remove('cycle_strike')
        ..remove('cycle_max')
        ..remove('auto_suspended')
        ..remove('flag_level');
      await client.from('prompt_flags').insert(dbPayload);
    } catch (e) {
      debugPrint('ℹ️ [PromptSafety] prompt_flags insert note: $e');
    }

    try {
      final nowUtc = DateTime.now().toUtc().toIso8601String();
      await client.from('profiles').update({
        'is_flagged': true,
        'bad_prompt_count': totalStrikes,
        'flag_level': flagLevel,
        'last_flagged_at': nowUtc,
        'last_flag_reason': redactedReason,
        if (shouldAutoSuspend) 'is_suspended': true,
        if (shouldAutoSuspend) 'suspended_at': nowUtc,
        if (shouldAutoSuspend) 'suspended_until': suspendedUntil!.toIso8601String(),
        if (shouldAutoSuspend)
          'suspended_reason':
              'Auto-suspended for $suspensionDays days ($cycleStrike/$cycleMax bad prompts)',
        if (shouldAutoSuspend) 'suspension_count': suspensionCount + 1,
      }).eq('id', parentId);
    } catch (e) {
      debugPrint('ℹ️ [PromptSafety] profiles flag update note: $e');
    }

    try {
      final who = (userEmail != null && userEmail.isNotEmpty)
          ? userEmail
          : 'User ${parentId.length > 8 ? parentId.substring(0, 8) : parentId}';
      final strikeTitle = shouldAutoSuspend
          ? 'Auto-Suspended (${suspensionDays}d) • $cycleStrike/$cycleMax Bad Prompts'
          : (cycleStrike == 1
              ? '1st Bad Prompt Warning ($tierLabel)'
              : cycleStrike == 2
                  ? '2nd Bad Prompt Warning ($tierLabel)'
                  : 'Bad Prompt Warning #$cycleStrike/$cycleMax ($tierLabel)');
      final suspensionSuffix = shouldAutoSuspend
          ? ' — Account auto-suspended for $suspensionDays days.'
          : '';

      await client.from('admin_incidents').insert({
        'stage': 'Prompt Safety Flag',
        'severity': incidentSeverity,
        'title': '$strikeTitle • $catLabel',
        'message': '$who entered blocked prompt: "$excerpt" ($redactedReason)$suspensionSuffix',
        'suggestion': '',
        'acknowledged': false,
      });
    } catch (e) {
      debugPrint('ℹ️ [PromptSafety] admin_incidents flag note: $e');
    }

    for (final base in ApiConfig.candidateBaseUrls) {
      try {
        final resp = await http
            .post(
              Uri.parse('$base/api/admin/prompt-flags'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(flagPayload),
            )
            .timeout(const Duration(seconds: 6));
        if (resp.statusCode >= 200 && resp.statusCode < 300) {
          break;
        }
      } catch (_) {}
    }
    return PromptFlagReportResult(
      totalStrikes: totalStrikes,
      cycleStrike: cycleStrike,
      cycleMax: cycleMax,
      autoSuspended: shouldAutoSuspend,
      suspendedUntil: suspendedUntil,
      suspensionDays: suspensionDays,
    );
  }

  /// Validates account suspension status, dynamic blocked keywords, and OpenAI safety guard.
  /// When a bad prompt is detected, reports a flag to Admin for this user and throws
  /// [StoryPromptBlockedException] with a clear child-friendly warning message.
  Future<List<String>> checkAccountAndPromptSafety({
    required String prompt,
    required String parentId,
    String childId = '',
    SupabaseClient? clientOverride,
    http.Client? httpClientOverride,
    String? openAiApiKeyOverride,
    Future<void> Function(Map<String, dynamic> payload)? onFlagReportedOverride,
  }) async {
    final client = clientOverride ?? Supabase.instance.client;

    // 1 + 2. Verify parent account is not suspended & fetch active dynamic blocked keywords in parallel
    final List<String> customBlockedWords = [];
    String? suspendedReason;
    DateTime? suspendedUntil;
    await Future.wait([
      () async {
        final susp = await checkOrLiftSuspension(client, parentId);
        if (susp.suspended) {
          suspendedReason = susp.reason;
          suspendedUntil = susp.until;
        }
      }(),
      () async {
        try {
          final rows = await client
              .from('blocked_keywords')
              .select('word')
              .eq('is_active', true);
          for (final row in List<Map<String, dynamic>>.from(rows)) {
            final w = (row['word'] ?? '').toString().trim();
            if (w.isNotEmpty) customBlockedWords.add(w);
          }
        } catch (e) {
          debugPrint('ℹ️ [AgenticStoryGenerator] Blocked keywords lookup skipped/note: $e');
        }
      }(),
    ]);
    if (suspendedReason != null) {
      throw StoryAccountSuspendedException(suspendedReason!, suspendedUntil);
    }

    // 3. Evaluate prompt via blocked keywords + local profanity guard + OpenAI Moderation/Guard API
    final decision = await evaluatePromptSafetyWithAi(
      prompt: prompt,
      blockedKeywords: customBlockedWords,
      httpClient: httpClientOverride,
      openAiApiKeyOverride: openAiApiKeyOverride,
    );

    if (!decision.isSafe) {
      final rawWords = decision.badWords.isNotEmpty
          ? decision.badWords
          : [decision.reason];
      final maskedList = sanitizeBadWordsForDisplay(rawWords);
      print('\n  ┌──────────────────────────────────────────────────────────────────────┐');
      print('  │ 🚨 [AGENT 0: PROMPT SAFETY] UNSAFE PROMPT FLAGGED                    │');
      print('  ├──────────────────────────────────────────────────────────────────────┤');
      print('  │ Detector     : ${decision.detector}');
      print('  │ Flagged Words: ${rawWords.map((w) => '"$w"').join(', ')}');
      print('  │ Masked Popup : ${maskedList.map((w) => '"$w"').join(', ')}');
      print('  │ Categories   : ${decision.categories.join(', ')}');
      print('  │ Reason       : ${decision.reason}');
      print('  └──────────────────────────────────────────────────────────────────────┘\n');

      final report = await _reportFlaggedPromptToAdmin(
        client: client,
        parentId: parentId,
        childId: childId,
        prompt: prompt,
        decision: decision,
        onFlagReportedOverride: onFlagReportedOverride,
      );
      final maskedLabel = maskedList.isNotEmpty
          ? ' (${maskedList.map((w) => '"$w"').join(', ')})'
          : '';
      final redactedReason = redactReasonForDisplay(decision.reason, rawWords);
      final conciseWarning = report.autoSuspended
          ? 'Suspended for ${report.suspensionDays} days (${report.cycleStrike}/${report.cycleMax})$maskedLabel — repeated unsafe prompts.'
          : 'Warning ${report.cycleStrike}/${report.cycleMax}$maskedLabel — ${report.cycleMax} bad prompts auto-suspends your account.';
      throw StoryPromptBlockedException(
        decision.badWords.isNotEmpty
            ? decision.badWords.first
            : (decision.reason.isEmpty ? 'inappropriate content' : decision.reason),
        warningMessage: conciseWarning,
        reasonMessage: redactedReason,
        badWords: decision.badWords,
        categories: decision.categories,
        detector: decision.detector,
        flaggedToAdmin: true,
        strikeCount: report.cycleStrike,
        maxStrikes: report.cycleMax,
        autoSuspended: report.autoSuspended,
        suspendedUntil: report.suspendedUntil,
        suspensionDays: report.suspensionDays,
      );
    }

    return customBlockedWords;
  }

  /// Checks custom blocked words against a plain text snippet cleanly (testable helper).
  static String? findBlockedKeywordMatch(String prompt, List<String> blockedWords) {
    for (final word in blockedWords) {
      final clean = word.trim();
      if (clean.isEmpty) continue;
      if (RegExp(r'\b' + RegExp.escape(clean) + r'\b', caseSensitive: false).hasMatch(prompt)) {
        return clean;
      }
    }
    return null;
  }

  /// Generates an interactive fairytale story using the multi-agent narrative pipeline.
  Future<Map<String, dynamic>> generateStory({
    required String prompt,
    required int childAge,
    required String gender,
    String preferredStoryLength = 'Short (3–5 min)',
    required String childId,
    required String parentId,
    bool Function()? isCancelled,
  }) async {
    final lengthSpec = resolveStoryLengthSpec(preferredStoryLength);
    final customBlockedWords = await checkAccountAndPromptSafety(
      prompt: prompt,
      parentId: parentId,
      childId: childId,
    );

    if (isCancelled?.call() == true) {
      throw const StoryGenerationCancelledException();
    }
    final Map<String, dynamic> requestBody = {
      'prompt': prompt,
      'child_age': childAge,
      'gender': gender,
      'preferred_story_length': lengthSpec.label,
      'child_id': childId,
      'parent_id': parentId,
    };

    // 1. Attempt FastAPI / Local Multi-Model LangGraph backend across all candidate local URLs
    String? activeBaseUrl;
    for (final candidateBase in ApiConfig.candidateBaseUrls) {
      try {
        print('🚀 [AgenticStoryGenerator] Checking local model backend health at $candidateBase/health...');
        final healthResp = await http
            .get(Uri.parse('$candidateBase/health'))
            .timeout(const Duration(seconds: 5));
        if (healthResp.statusCode == 200) {
          activeBaseUrl = candidateBase;
          break;
        }
      } catch (_) {}
    }

    try {
      if (activeBaseUrl != null) {
        final generateUrl = '$activeBaseUrl/api/story/generate';
        final int backendTimeoutSeconds = lengthSpec.choiceRounds >= 3
            ? 320
            : (lengthSpec.choiceRounds >= 2 ? 240 : 180);
        print('🟢 [AgenticStoryGenerator] Local Pretrained Models Backend ONLINE! Executing LangGraph pipeline at $generateUrl (timeout: ${backendTimeoutSeconds}s)...');
        final response = await http
            .post(
              Uri.parse(generateUrl),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(requestBody),
            )
            .timeout(Duration(seconds: backendTimeoutSeconds));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map<String, dynamic> && data['introduction_pages'] != null) {
          print('✅ [AgenticStoryGenerator] Backend generated and audited story successfully!');
          final audit = data['audit_summary'] as Map<String, dynamic>?;
          if (audit != null) {
            final words = audit['words_simplified'] as List<dynamic>? ?? [];
            if (words.isNotEmpty) {
              print('\n  ┌──────────────────────────────────────────────────────────────────────────┐');
              print('  │ 🚩 [AGENT 4] FLAGGED & SIMPLIFIED VOCABULARY WORDS (AGE $childAge)               │');
              print('  │ Total Difficult Words Flagged & Simplified: ${words.length}                           │');
              print('  ├──────────────────────────────────────────────────────────────────────────┤');
              for (int i = 0; i < words.length; i++) {
                final w = words[i];
                final reason = (w is Map && w['reason'] != null) ? '  [${w['reason']}]' : '';
                print('  │ #${i + 1} ❌ Flagged: "${w['original']}" ➡️ ✅ Simplified: "${w['replacement']}"$reason');
              }
              print('  └──────────────────────────────────────────────────────────────────────────┘\n');
            } else {
              print('\n  ┌──────────────────────────────────────────────────────────────────────────┐');
              print('  │ ✅ [AGENT 4] VOCABULARY SCAN: 100% CLEAN FOR AGE $childAge                       │');
              print('  │ No difficult words found. Story is ready for the child!                  │');
              print('  └──────────────────────────────────────────────────────────────────────────┘\n');
            }
          }
          // Lock & save initial voice cast for backend-generated stories too
          // (excluding voices already used in earlier stories of this parent account)
          final bTitle = (data['title'] ?? 'A New Adventure').toString();
          final bIntro = List<dynamic>.from(data['introduction_pages'] ?? []);
          final bChoices = List<Map<String, dynamic>>.from(data['choices'] ?? []);
          final bChoiceStages = StoryCoverService.parseChoiceStages(data['choice_stages']);
          final bAllChoices = <Map<String, dynamic>>[
            ...bChoices,
            ...bChoiceStages.expand((s) => s),
          ];
          final bChars = List<dynamic>.from(
            data['characters'] ?? data['audit_summary']?['characters_checked'] ?? [],
          );
          final bCastRefPrompt = (data['cast_reference_prompt']?.toString().trim().isNotEmpty == true)
              ? data['cast_reference_prompt'].toString().trim()
              : buildCastReferencePrompt(bChars);
          data['cast_reference_prompt'] = bCastRefPrompt;
          enforceCharacterVisualAnchors(data, bChars);
          final parentUsedVoices = await StoryCoverService.fetchParentUsedVoices(parentId);
          final lockedVoiceCast = AzureTtsService.buildAndLockVoiceCast(
            storyTitle: bTitle,
            introductionPages: bIntro,
            choices: bAllChoices,
            characters: bChars,
            excludedVoices: parentUsedVoices,
          );
          data['voice_cast'] = lockedVoiceCast;
          String? bStoryId = data['story_id']?.toString();
          if (isCancelled?.call() == true) {
            if (bStoryId != null && bStoryId.isNotEmpty) {
              try {
                await Supabase.instance.client
                    .from('stories')
                    .delete()
                    .eq('id', bStoryId);
              } catch (_) {}
            }
            throw const StoryGenerationCancelledException();
          }

          // If the backend server (e.g. AWS EC2 using anon key without user JWT) did not insert
          // the story row due to RLS, insert it directly here using the parent's authenticated client!
          if (bStoryId == null || bStoryId.isEmpty) {
            try {
              final dbContent = jsonEncode({
                'title': bTitle,
                'introduction_pages': bIntro,
                'choices': bChoices,
                if (bChoiceStages.isNotEmpty) 'choice_stages': bChoiceStages,
                'characters': bChars,
                if (bCastRefPrompt.isNotEmpty) 'cast_reference_prompt': bCastRefPrompt,
                if (data['audit_summary'] != null) 'audit_summary': data['audit_summary'],
                if (data['vocabulary_simplifications'] != null)
                  'vocabulary_simplifications': data['vocabulary_simplifications'],
              });
              final inserted = await Supabase.instance.client
                  .from('stories')
                  .insert({
                    'child_id': childId,
                    'parent_id': parentId,
                    'title': bTitle,
                    'content': dbContent,
                    'prompt': prompt,
                    'voice_cast': lockedVoiceCast,
                  })
                  .select()
                  .maybeSingle();
              if (inserted != null && inserted['id'] != null) {
                bStoryId = inserted['id'].toString();
                data['story_id'] = bStoryId;
                debugPrint('✅ [AgenticStoryGenerator] Inserted backend-generated story into Supabase: $bStoryId');
              }
            } catch (insErr) {
              debugPrint('⚠️ [AgenticStoryGenerator] Failed to insert backend story into Supabase: $insErr');
            }
          } else {
            try {
              await Supabase.instance.client
                  .from('stories')
                  .update({'voice_cast': lockedVoiceCast})
                  .eq('id', bStoryId);
            } catch (vcErr) {
              debugPrint('⚠️ [AgenticStoryGenerator] Failed to save voice_cast for backend story: $vcErr');
            }
          }

          if (bStoryId != null && bStoryId.isNotEmpty) {
            await StoryCoverService.saveCharacterVoiceRecords(
              parentId: parentId,
              storyId: bStoryId,
              storyTitle: bTitle,
              voiceCast: lockedVoiceCast,
            );
          }
          return data;
        }
      } else if (response.statusCode == 400) {
        try {
          final errDecoded = jsonDecode(response.body);
          final detail = errDecoded is Map ? errDecoded['detail'] : null;
          if (detail is Map && detail['flagged'] == true) {
            final cats = (detail['categories'] is List)
                ? (detail['categories'] as List).map((e) => e.toString()).toList()
                : const <String>[];
            final badWords = (detail['bad_words'] is List)
                ? (detail['bad_words'] as List).map((e) => e.toString()).toList()
                : const <String>[];
            final reasonStr = (detail['reason_clean'] ?? detail['reason'] ?? 'Inappropriate content').toString();
            final detStr = (detail['detector'] ?? 'OpenAI Safety Agent API').toString();
            final report = await _reportFlaggedPromptToAdmin(
              client: Supabase.instance.client,
              parentId: parentId,
              childId: childId,
              prompt: prompt,
              decision: PromptSafetyDecision(
                isSafe: false,
                reason: reasonStr,
                badWords: badWords,
                categories: cats,
                detector: detStr,
              ),
            );
            final conciseMsg = report.autoSuspended
                ? 'Suspended for ${report.suspensionDays} days (${report.cycleStrike}/${report.cycleMax}) — repeated unsafe prompts.'
                : 'Warning ${report.cycleStrike}/${report.cycleMax} — ${report.cycleMax} bad prompts auto-suspends your account.';
            throw StoryPromptBlockedException(
              (detail['reason'] ?? 'inappropriate content').toString(),
              warningMessage: conciseMsg,
              reasonMessage: reasonStr,
              badWords: badWords,
              categories: cats,
              detector: detStr,
              flaggedToAdmin: true,
              strikeCount: report.cycleStrike,
              maxStrikes: report.cycleMax,
              autoSuspended: report.autoSuspended,
              suspendedUntil: report.suspendedUntil,
              suspensionDays: report.suspensionDays,
            );
          }
        } on StoryPromptBlockedException {
          rethrow;
        } catch (_) {}
      }
        print('ℹ️ [AgenticStoryGenerator] Backend returned ${response.statusCode}.');
      } else {
        print('ℹ️ [AgenticStoryGenerator] No local model backend reached across ${ApiConfig.candidateBaseUrls.join(", ")}.');
      }
    } on StoryGenerationCancelledException {
      rethrow;
    } on StoryPromptBlockedException {
      rethrow;
    } catch (e) {
      if (isCancelled?.call() == true) {
        throw const StoryGenerationCancelledException();
      }
      print('ℹ️ [AgenticStoryGenerator] Backend offline or timed out. Running client-side agentic pipeline...');
    }

    if (isCancelled?.call() == true) {
      throw const StoryGenerationCancelledException();
    }

    if (ApiConfig.useLocalModelsOnly) {
      throw Exception(
        'Local Pretrained Models Server is not reachable on port 8090 (${ApiConfig.candidateBaseUrls.join(", ")}). '
        'OpenAI API fallback is disabled because ApiConfig.useLocalModelsOnly = true.',
      );
    }

    // 2. Direct OpenAI Multi-Agent Narrative Pipeline (Only if useLocalModelsOnly == false)
    return await _executeDirectAgenticPipeline(
      prompt: prompt,
      childAge: childAge,
      gender: gender,
      lengthSpec: lengthSpec,
      childId: childId,
      parentId: parentId,
      isCancelled: isCancelled,
      customBlockedWords: customBlockedWords,
    );
  }

  /// Executes the Multi-Agent Narrative Pipeline directly using OpenAI API.
  Future<Map<String, dynamic>> _executeDirectAgenticPipeline({
    required String prompt,
    required int childAge,
    required String gender,
    required StoryLengthSpec lengthSpec,
    required String childId,
    required String parentId,
    bool Function()? isCancelled,
    List<String> customBlockedWords = const [],
  }) async {
    print('\n🎭 [Agent 1: Concept & Character Architect] Designing ${lengthSpec.label} (${lengthSpec.totalChoices} choices / ${lengthSpec.choiceRounds} rounds)...');
    final introCount = lengthSpec.introCount;
    final choiceRounds = lengthSpec.choiceRounds;
    final choiceCount = lengthSpec.choiceCount;
    final totalChoices = lengthSpec.totalChoices;
    final introBeatsList = List.generate(introCount, (i) => '"Beat ${i + 1}"').join(', ');
    final roundBeatsList = List.generate(choiceCount, (i) => '"Beat ${i + 1}"').join(', ');

    final extraBlueprintDesc = StringBuffer();
    final extraBlueprintSchema = StringBuffer();
    if (choiceRounds >= 2) {
      extraBlueprintDesc.write(
        '\n   - Stage 2 Crossroads (3 MORE choices = 6 total with Round 1): define "stage2_choices" (3 options with $choiceCount progression beats continuing from Round 1\'s midpoint).',
      );
      extraBlueprintSchema.write(
        ',\n  "stage2_choices": [\n    {"option_text": "...", "beats": [$roundBeatsList]},\n    {"option_text": "...", "beats": [$roundBeatsList]},\n    {"option_text": "...", "beats": [$roundBeatsList]}\n  ]',
      );
    }
    if (choiceRounds >= 3) {
      extraBlueprintDesc.write(
        '\n   - Stage 3 Crossroads (3 FINAL choices = 9 total across 3 rounds): define "stage3_choices" (3 grand finale options with $choiceCount progression beats).',
      );
      extraBlueprintSchema.write(
        ',\n  "stage3_choices": [\n    {"option_text": "...", "beats": [$roundBeatsList]},\n    {"option_text": "...", "beats": [$roundBeatsList]},\n    {"option_text": "...", "beats": [$roundBeatsList]}\n  ]',
      );
    }

    // --- STAGE 1: Concept & Character Architect ---
    Map<String, dynamic> blueprint;
    try {
      final String sysAgent1 = '''You are the Concept & Character Architect Agent in an agentic fairytale storytelling pipeline.
Create a multi-stage story blueprint for a $childAge-year-old child scaled strictly to ${lengthSpec.label} ($totalChoices total choices across $choiceRounds crossroads rounds, target duration: ${lengthSpec.targetMinutes}).

CRITICAL INSTRUCTIONS:
1. Define 2 distinct fairytale characters (or 3 only if the prompt explicitly names more). Keeping 2 main characters gives the sharpest illustration consistency! For EACH character, explicitly set:
   - "name": full character name (e.g., 'Leo', 'Barnaby Bear', 'Bella Bunny')
   - "gender": MUST be either "male" or "female" (essential for voice casting & neural TTS!)
   - "species": explicit physical identity (e.g., "golden lion cub", "red fox", "human girl", "tiny blue robin")
   - "visual_appearance": fixed 8-12 word visual anchor describing fur/skin, colors, size, and outfit/accessories (e.g., "small golden lion cub with a fluffy brown mane and bright amber eyes")
   - "personality": signature emotional trait and voice style
2. Magical World Setting: vibrant sensory description matching the story idea.
3. Core Moral Lesson: kindness, courage, cooperation, or empathy.
4. Multi-Stage Plot Architecture (${lengthSpec.label} — $totalChoices total choices):
   - Exactly $introCount introduction beats building from world-building to Crossroads 1.
   - Round 1 Crossroads ('choice_a', 'choice_b', 'choice_c'): 3 distinct options, EACH with $choiceCount progression beats.${extraBlueprintDesc.toString()}

Output STRICT JSON matching this format:
{
  "title": "Fairytale Title",
  "characters": [
    {"name": "Leo", "gender": "male", "species": "golden lion cub", "visual_appearance": "small golden lion cub with a fluffy brown mane and amber eyes", "personality": "brave cub"},
    {"name": "Bella", "gender": "female", "species": "white bunny", "visual_appearance": "fluffy white rabbit wearing a tiny sky-blue vest", "personality": "clever bunny"}
  ],
  "setting": "Enchanted glowing forest",
  "moral": "Teamwork makes any journey easier.",
  "intro_beats": [$introBeatsList],
  "choice_a": {"option_text": "Follow the crystal path", "beats": [$roundBeatsList]},
  "choice_b": {"option_text": "Ask the whispering trees", "beats": [$roundBeatsList]},
  "choice_c": {"option_text": "Build a glowing raft", "beats": [$roundBeatsList]}${extraBlueprintSchema.toString()}
}''';

      final userPrompt1 = 'Child Age: $childAge, Gender: $gender, Preferred Story Length: ${lengthSpec.label} ($choiceRounds choice rounds, $totalChoices total choices). Story Idea: $prompt';
      blueprint = await _callOpenAiJson(sysAgent1, userPrompt1);
      print('✅ [Agent 1] Blueprint created: "${blueprint['title']}" with characters: ${blueprint['characters']}');
    } on StoryGenerationCancelledException {
      rethrow;
    } catch (e) {
      if (isCancelled?.call() == true) {
        throw const StoryGenerationCancelledException();
      }
      print('⚠️ [Agent 1] Fallback blueprint used due to: $e');
      blueprint = {
        'title': 'The Enchanted Story Adventure',
        'characters': [
          {'name': 'Leo', 'gender': 'male', 'personality': 'brave and friendly'},
          {'name': 'Luna', 'gender': 'female', 'personality': 'wise and cheerful'}
        ],
        'setting': 'A magical storybook realm',
        'moral': 'Courage and kindness always win.',
        'intro_beats': List.generate(introCount, (i) => 'Scene ${i + 1}'),
        'choice_a': {'option_text': 'Follow the sparkling trail'},
        'choice_b': {'option_text': 'Seek advice from the wise owl'},
        'choice_c': {'option_text': 'Work together to build a bridge'},
        if (choiceRounds >= 2)
          'stage2_choices': [
            {'option_text': 'Cross the glowing crystal bridge'},
            {'option_text': 'Unlock the whispering tree hollow'},
            {'option_text': 'Sail across the starlight pond'},
          ],
        if (choiceRounds >= 3)
          'stage3_choices': [
            {'option_text': 'Share the golden lantern light'},
            {'option_text': 'Follow the rainbow stardust home'},
            {'option_text': 'Invite every woodland friend to celebrate'},
          ],
      };
    }

    if (isCancelled?.call() == true) {
      throw const StoryGenerationCancelledException();
    }

    // --- STAGE 2: Narrative Dramatist & Visual Director ---
    print('\n✍️ [Agent 2: Narrative Dramatist & Visual Director] Writing $introCount intro + $choiceRounds stages x 3 choices x $choiceCount scenes ($totalChoices choices)...');
    final introJsonPlaceholder = List.generate(introCount, (_) => '    {"page_text": "...", "image_prompt": "..."}').join(',\n');
    final choiceJsonPlaceholder = List.generate(choiceCount, (_) => '        {"page_text": "...", "image_prompt": "..."}').join(',\n');

    String stageJsonPlaceholder(List<String> optionTexts) {
      final blocks = optionTexts.map((opt) => '''    {
      "option_text": "$opt",
      "continuation_pages": [
$choiceJsonPlaceholder
      ]
    }''').join(',\n');
      return '[\n$blocks\n  ]';
    }

    final r1Options = [
      (blueprint['choice_a']?['option_text'] ?? 'Follow the crystal path').toString(),
      (blueprint['choice_b']?['option_text'] ?? 'Ask the whispering trees').toString(),
      (blueprint['choice_c']?['option_text'] ?? 'Build a glowing raft').toString(),
    ];
    final stage2List = (blueprint['stage2_choices'] is List && (blueprint['stage2_choices'] as List).isNotEmpty)
        ? (blueprint['stage2_choices'] as List).take(3).map((e) => (e is Map ? e['option_text'] : e).toString()).toList()
        : const ['Cross the glowing crystal bridge', 'Unlock the whispering tree hollow', 'Sail across the starlight pond'];
    final stage3List = (blueprint['stage3_choices'] is List && (blueprint['stage3_choices'] as List).isNotEmpty)
        ? (blueprint['stage3_choices'] as List).take(3).map((e) => (e is Map ? e['option_text'] : e).toString()).toList()
        : const ['Share the golden lantern light', 'Follow the rainbow stardust home', 'Invite every woodland friend to celebrate'];

    final stagePlaceholders = <String>[];
    if (choiceRounds >= 2) stagePlaceholders.add(stageJsonPlaceholder(stage2List));
    if (choiceRounds >= 3) stagePlaceholders.add(stageJsonPlaceholder(stage3List));
    final choiceStagesSchema = stagePlaceholders.join(',\n  ');

    final roundInstructions = choiceRounds == 1
        ? '- Crossroads 1 ("choices"): 3 options, EACH with $choiceCount continuation scenes resolving the story cleanly.'
        : '- Crossroads 1 ("choices"): 3 first options, EACH with $choiceCount scenes whose last scene reaches a second three-way fork!\n'
            '- Follow-up Crossroads ("choice_stages" with ${choiceRounds - 1} stage(s) of 3 choices = $totalChoices total choices): each subsequent stage offers 3 new choices ($choiceCount scenes each); only the final stage ends the adventure!';

    final String sysAgent2 = '''You are the Theatrical Narrative Dramatist & Visual Director Agent.
Using the provided Concept Blueprint, draft the complete multi-stage branching story and art prompts tailored to ${lengthSpec.label} ($totalChoices total choices across $choiceRounds rounds, target duration: ${lengthSpec.targetMinutes}).

VOCABULARY STYLE (IMPORTANT):
Draft the story with rich, literary, and expressive vocabulary. Incorporate descriptive words with vivid imagery (e.g., words like 'illuminated', 'traversed', 'perilous', 'subterranean', 'luminescent', 'commenced', 'delighted', 'astonishing', 'courageous').
Do NOT oversimplify or dumb down the vocabulary yet — write evocative, authentic fairytale prose. The downstream Vocabulary Auditor Agent will inspect every word and adapt it according to the child's exact age level ($childAge years old).

STORY & DIALOGUE RULES (MANDATORY DIALOGUE-HEAVY CONVERSATIONS):
1. ABUNDANT CHARACTER DIALOGUE (CRITICAL):
   - On EVERY SINGLE PAGE, you MUST include at least 2 to 3 back-and-forth dialogue lines between the characters!
   - Characters must not be silent — they must actively talk to each other, ask questions, share wonder, cheer, make plans, and express their feelings aloud.
   - Example flow per page: (1 Narrator line setting scene) ➡️ (Character A speaks) ➡️ (Character B replies/reacts) ➡️ (Action or Character C responds).
2. DIALOGUE ATTRIBUTION & EMOTION TAGS (FOR AZURE NEURAL TTS):
   - In EVERY dialogue line, explicitly attribute the character speaking by name (e.g., 'said Leo', 'replied Bella', 'asked Barnaby').
   - Inside "page_text", ALWAYS enclose spoken dialogue in single quotes (e.g., 'Look over there!' whispered Leo in awe. 'It is glowing!' gasped Bella joyfully).
   - ALWAYS attach vivid emotional acting tags and delivery verbs to dialogue:
     * Joy / Cheerful: 'giggled Leo', 'laughed Bella joyfully', 'cheered happily', 'beamed with delight'
     * Wonder / Softness: 'whispered Leo in awe', 'murmured Bella softly', 'gasped in wonder'
     * Fear / Sadness: 'trembled Leo fearfully', 'whimpered Bella nervously', 'sobbed tearfully'
     * Excitement / Courage: 'shouted Leo boldly', 'exclaimed excitedly', 'roared bravely'
3. PAGE BUDGET (${lengthSpec.label} PACING):
   - Write ${lengthSpec.sentencesPerPage} rich sentences per page so the full playthrough matches ${lengthSpec.targetMinutes}.
4. For EACH page, provide a concise, crystal-clear "image_prompt" (25-35 words) for AI artwork:
   - Style: "classic watercolor and colored pencil storybook illustration, full rich background scenery, [EXACT character species + visual_appearance, actions, and environmental background], vibrant warm colors, detailed storybook art".
   - NEVER use a bare name alone (e.g. NEVER write just "Leo walks..."). ALWAYS include the character's full species and appearance in EVERY single scene (e.g. "Leo (a small golden lion cub with a fluffy brown mane) walks...").
   - If characters are animals, depict them strictly as animals (never write "boy", "girl", "kid", or "children's").
   - ALWAYS specify full rich background scenery (e.g. rolling green meadows, tall pines, sunlit blue sky, cozy wooden cottage, misty mountains).
   - Do NOT ask for white background inside the prompt — the full rich scene must be painted!
   - Maintain character visual continuity (exact same species, fur color, outfit, features) across all pages.
5. JSON FORMATTING RULE: Inside "page_text", ALWAYS enclose spoken dialogue in single quotes. Do NOT use unescaped double quotes inside page_text strings.

MULTI-STAGE STORY LENGTH FORMAT (${lengthSpec.label} — $totalChoices TOTAL CHOICES):
- Introduction Pages: EXACTLY $introCount rich scenes building up to Crossroads 1.
$roundInstructions

Output STRICT JSON matching this exact structure:
{
  "title": "${blueprint['title'] ?? 'A Magical Adventure'}",
  "introduction_pages": [
$introJsonPlaceholder
  ],
  "choices": ${stageJsonPlaceholder(r1Options)},
  "choice_stages": [$choiceStagesSchema]
}''';

    final userPrompt2 = 'Preferred Story Length: ${lengthSpec.label} ($choiceRounds choice rounds, $totalChoices choices)\nConcept Blueprint:\n${jsonEncode(blueprint)}';
    final int dramatistTimeoutSec = choiceRounds >= 3 ? 150 : (choiceRounds >= 2 ? 120 : 75);
    final int dramatistMaxTokens = choiceRounds >= 3 ? 8500 : (choiceRounds >= 2 ? 6000 : 3500);
    final rawStoryData = await _callOpenAiJson(
      sysAgent2,
      userPrompt2,
      timeoutSeconds: dramatistTimeoutSec,
      maxTokens: dramatistMaxTokens,
    );
    if (isCancelled?.call() == true) {
      throw const StoryGenerationCancelledException();
    }

    // --- STAGE 3: Pedagogy, Child Safety & Gender Auditor ---
    print('\n🛡️ [Agent 3: Pedagogy, Safety & Gender Auditor] Auditing for Age $childAge vocabulary, gender pronouns, and inappropriate words...');
    Map<String, dynamic> storyData;
    try {
      final auditedStory = await _runPedagogyAndSafetyCriticAgent(
        childAge: childAge,
        lengthSpec: lengthSpec,
        blueprint: blueprint,
        draftStory: rawStoryData,
      );
      storyData = auditedStory;
      print('✅ [Agent 3 Audit Passed] Verified characters: ${storyData['audit_summary']?['characters_checked']}');
    } on StoryGenerationCancelledException {
      rethrow;
    } catch (a3Err) {
      if (isCancelled?.call() == true) {
        throw const StoryGenerationCancelledException();
      }
      print('⚠️ [Agent 3 LLM Critic Warning] Applying local deterministic safety & vocabulary sanitizer: $a3Err');
      storyData = _deterministicSafetyAndGenderAudit(
        rawStoryData,
        childAge,
        extraBlockedWords: customBlockedWords,
      );
    }

    if (isCancelled?.call() == true) {
      throw const StoryGenerationCancelledException();
    }

    // --- STAGE 4: Iterative Vocabulary Refinement Loop ---
    print('\n📚 [Agent 4: Iterative Vocabulary Refinement] Starting word-by-word scan for Age $childAge...');
    try {
      storyData = await _iterativeVocabularyRefinement(storyData, childAge, maxIterations: 3);
      final wordCount = (storyData['audit_summary']?['total_words_simplified'] ?? 0);
      print('✅ [Agent 4 Complete] Total words simplified: $wordCount');
    } on StoryGenerationCancelledException {
      rethrow;
    } catch (a4Err) {
      if (isCancelled?.call() == true) {
        throw const StoryGenerationCancelledException();
      }
      print('⚠️ [Agent 4 Vocab Refinement Warning] Non-fatal: $a4Err');
    }

    if (isCancelled?.call() == true) {
      throw const StoryGenerationCancelledException();
    }

    // Final deterministic safety pass (built-in + dynamic admin blocked keywords)
    storyData = _deterministicSafetyAndGenderAudit(
      storyData,
      childAge,
      extraBlockedWords: customBlockedWords,
    );

    final title = storyData['title'] ?? blueprint['title'] ?? 'A New Adventure';
    final introPages = List<dynamic>.from(storyData['introduction_pages'] ?? []);
    final choices = List<Map<String, dynamic>>.from(storyData['choices'] ?? []);
    final choiceStages = StoryCoverService.parseChoiceStages(storyData['choice_stages']);
    if (choiceStages.isNotEmpty) {
      storyData['choice_stages'] = choiceStages;
    }
    final allChoicesForCast = <Map<String, dynamic>>[
      ...choices,
      ...choiceStages.expand((s) => s),
    ];
    final resolvedCharacters = List<dynamic>.from(
      blueprint['characters'] ?? storyData['characters'] ?? [],
    );
    if (storyData['characters'] == null && resolvedCharacters.isNotEmpty) {
      storyData['characters'] = resolvedCharacters;
    }
    enforceCharacterVisualAnchors(storyData, resolvedCharacters);
    final castReferencePrompt = buildCastReferencePrompt(resolvedCharacters);
    storyData['cast_reference_prompt'] = castReferencePrompt;

    // Lock narrator + every character voice upfront (excluding voices already used in earlier
    // stories of this parent account) so this story gets fresh voices and keeps them forever.
    final parentUsedVoices = await StoryCoverService.fetchParentUsedVoices(parentId);
    final lockedVoiceCast = AzureTtsService.buildAndLockVoiceCast(
      storyTitle: title.toString(),
      introductionPages: introPages,
      choices: allChoicesForCast,
      characters: resolvedCharacters,
      excludedVoices: parentUsedVoices,
    );

    print('🎉 [Agentic Pipeline Complete] Generated "$title" with ${introPages.length} intro pages, ${choices.length} round-1 choices, and ${choiceStages.length} follow-up stages.');

    if (isCancelled?.call() == true) {
      throw const StoryGenerationCancelledException();
    }

    // Save directly to Supabase (including locked voice_cast & generation_source when column exists)
    String? storyId;
    try {
      final dbContent = jsonEncode(storyData);
      final baseInsert = <String, dynamic>{
        'child_id': childId,
        'parent_id': parentId,
        'title': title,
        'content': dbContent,
        'prompt': prompt,
        'voice_cast': lockedVoiceCast,
      };
      Map<String, dynamic>? dbResponse;
      try {
        dbResponse = await Supabase.instance.client.from('stories').insert({
          ...baseInsert,
          'generation_source': 'openai_direct',
        }).select().maybeSingle();
      } catch (_) {
        dbResponse = await Supabase.instance.client
            .from('stories')
            .insert(baseInsert)
            .select()
            .maybeSingle();
      }

      storyId = dbResponse != null ? dbResponse['id']?.toString() : null;
      if (storyId != null && storyId.isNotEmpty) {
        await StoryCoverService.saveCharacterVoiceRecords(
          parentId: parentId,
          storyId: storyId,
          storyTitle: title.toString(),
          voiceCast: lockedVoiceCast,
        );
      }
      debugPrint('✅ [AgenticStoryGenerator] Saved directly to Supabase with locked voice_cast: $storyId');
    } catch (dbErr) {
      debugPrint('⚠️ [AgenticStoryGenerator] Supabase insert failed (non-fatal): $dbErr');
    }

    return {
      'success': true,
      'title': title,
      'introduction_pages': introPages,
      'choices': choices,
      'choice_stages': choiceStages,
      'characters': resolvedCharacters,
      'cast_reference_prompt': castReferencePrompt,
      'voice_cast': lockedVoiceCast,
      'story_id': storyId,
      'audit_summary': storyData['audit_summary'] ?? {
        'characters_checked': blueprint['characters'],
        'vocabulary_age_adapted': '$childAge-year-old verified',
        'preferred_story_length': lengthSpec.label,
        'target_duration': lengthSpec.targetMinutes,
        'choice_rounds': lengthSpec.choiceRounds,
        'total_choices': lengthSpec.totalChoices,
        'safety_sanitized': true,
      },
    };
  }

  /// Agent 3: Pedagogy, Child Safety & Gender Auditor Agent (Client-Side)
  Future<Map<String, dynamic>> _runPedagogyAndSafetyCriticAgent({
    required int childAge,
    required StoryLengthSpec lengthSpec,
    required Map<String, dynamic> blueprint,
    required Map<String, dynamic> draftStory,
  }) async {
    final characters = blueprint['characters'] ?? [];
    final introCount = lengthSpec.introCount;
    final choiceRounds = lengthSpec.choiceRounds;
    final choiceCount = lengthSpec.choiceCount;
    final totalChoices = lengthSpec.totalChoices;
    final introJsonPlaceholder = List.generate(introCount, (_) => '    {"page_text": "...", "image_prompt": "..."}').join(',\n');
    final choiceJsonPlaceholder = List.generate(choiceCount, (_) => '        {"page_text": "...", "image_prompt": "..."}').join(',\n');
    String stageJsonPlaceholder() {
      final blocks = List.generate(3, (_) => '''    {
      "option_text": "...",
      "continuation_pages": [
$choiceJsonPlaceholder
      ]
    }''').join(',\n');
      return '[\n$blocks\n  ]';
    }
    final stageSchemaList = List.generate(choiceRounds > 1 ? choiceRounds - 1 : 0, (_) => stageJsonPlaceholder()).join(',\n  ');

    final sysPrompt = '''You are the Pedagogy, Child Safety & Gender Auditor Agent in an agentic fairytale storytelling pipeline.
Audit, polish, and sanitize the story for a $childAge-year-old child while strictly preserving its ${lengthSpec.label} structure ($introCount intro scenes and $totalChoices choices across $choiceRounds crossroads rounds).

YOUR CORE AUDITING RESPONSIBILITIES:
1. GENDER & CHARACTER IDENTITY AUDIT:
   - Blueprint Character Cast: ${jsonEncode(characters)}
   - Explicitly verify that EVERY male character uses male pronouns ('he', 'him', 'his', 'boy', etc.).
   - Explicitly verify that EVERY female character uses female pronouns ('she', 'her', 'hers', 'girl', etc.).
   - Correct any ambiguous, swapped, or inconsistent pronouns so character voice casting never breaks.

2. CHILD SAFETY & INAPPROPRIATE CONTENT FILTER:
   - Scan for ANY inappropriate, scary, dark, violent, vulgar, or harmful words.
   - Remove any themes of death, blood, weapons, cruel bullying, or terror.
   - Transform any dark or spooky elements into cozy, friendly, whimsical fairytale wonder.
   - NOTE: Do NOT dumb down or simplify general storybook vocabulary here — the downstream Vocabulary Auditor Agent (Agent 4) will inspect and adapt individual words to the child's age.

4. JSON FORMATTING:
   - Preserve 'introduction_pages', 'choices', and 'choice_stages' exactly with their 'page_text' and 'image_prompt'.
   - Spoken dialogue inside 'page_text' MUST use single quotes ('...').
   - Include an "audit_summary" object:
     * "characters_checked": [{"name": "...", "gender": "male"|"female", "pronouns_verified": true}]
     * "vocabulary_age_adapted": "$childAge-year-old verified"
     * "preferred_story_length": "${lengthSpec.label}"
     * "choice_rounds": $choiceRounds
     * "total_choices": $totalChoices
     * "safety_sanitized": true

Output STRICT JSON matching this exact structure:
{
  "title": "${draftStory['title'] ?? 'A Magical Adventure'}",
  "audit_summary": {
    "characters_checked": [
      {"name": "Character 1", "gender": "male", "pronouns_verified": true},
      {"name": "Character 2", "gender": "female", "pronouns_verified": true}
    ],
    "vocabulary_age_adapted": "$childAge-year-old verified",
    "preferred_story_length": "${lengthSpec.label}",
    "choice_rounds": $choiceRounds,
    "total_choices": $totalChoices,
    "safety_sanitized": true
  },
  "introduction_pages": [
$introJsonPlaceholder
  ],
  "choices": ${stageJsonPlaceholder()},
  "choice_stages": [$stageSchemaList]
}''';

    final userPrompt = 'Characters Blueprint:\n${jsonEncode(characters)}\nPreferred Story Length: ${lengthSpec.label} ($choiceRounds rounds, $totalChoices choices)\n\nDraft Story:\n${jsonEncode(draftStory)}';
    return await _callOpenAiJson(sysPrompt, userPrompt);
  }

  /// Iterates over every choice map across `choices` and multi-stage `choice_stages`.
  static Iterable<Map<dynamic, dynamic>> _iterAllChoiceMaps(Map<String, dynamic> story) sync* {
    final choices = story['choices'] as List<dynamic>? ?? [];
    for (final choice in choices) {
      if (choice is Map) yield choice;
    }
    final stages = story['choice_stages'] as List<dynamic>? ?? [];
    for (final stage in stages) {
      if (stage is List) {
        for (final choice in stage) {
          if (choice is Map) yield choice;
        }
      }
    }
  }

  /// Local deterministic vocabulary and safety sanitizer fallback
  Map<String, dynamic> _deterministicSafetyAndGenderAudit(
    Map<String, dynamic> story,
    int childAge, {
    List<String> extraBlockedWords = const [],
  }) {
    final Map<String, String> replacements = {
      'terrified': 'a little startled',
      'terrifying': 'surprising',
      'spooky': 'mysterious',
      'scary': 'curious',
      'dark': 'twilight',
      'weapon': 'tool',
      'nightmare': 'strange dream',
      'fight': 'challenge',
      'monster': 'creature',
      'ugly': 'funny-looking',
      'stupid': 'silly',
    };
    for (final bw in extraBlockedWords) {
      final clean = bw.trim().toLowerCase();
      if (clean.isNotEmpty) {
        replacements[clean] = 'wonder';
      }
    }

    String cleanText(String text) {
      var result = text;
      replacements.forEach((badWord, goodWord) {
        result = result.replaceAll(RegExp('\\b$badWord\\b', caseSensitive: false), goodWord);
      });
      return result;
    }

    final introPages = story['introduction_pages'] as List<dynamic>? ?? [];
    for (final page in introPages) {
      if (page is Map && page.containsKey('page_text')) {
        page['page_text'] = cleanText(page['page_text'].toString());
      }
    }

    for (final choice in _iterAllChoiceMaps(story)) {
      if (choice.containsKey('option_text')) {
        choice['option_text'] = cleanText(choice['option_text'].toString());
      }
      final cpList = choice['continuation_pages'] as List<dynamic>? ?? [];
      for (final cp in cpList) {
        if (cp is Map && cp.containsKey('page_text')) {
          cp['page_text'] = cleanText(cp['page_text'].toString());
        }
      }
    }

    return story;
  }

  // --- ITERATIVE VOCABULARY REFINEMENT LOOP (AGENT 4) ---

  List<String> _extractAllPageTexts(Map<String, dynamic> story) {
    final texts = <String>[];
    for (final page in (story['introduction_pages'] as List<dynamic>? ?? [])) {
      if (page is Map && page['page_text'] != null) {
        texts.add(page['page_text'].toString());
      }
    }
    for (final choice in _iterAllChoiceMaps(story)) {
      if (choice['option_text'] != null) texts.add(choice['option_text'].toString());
      for (final cp in (choice['continuation_pages'] as List<dynamic>? ?? [])) {
        if (cp is Map && cp['page_text'] != null) {
          texts.add(cp['page_text'].toString());
        }
      }
    }
    return texts;
  }

  Map<String, dynamic> _applyReplacementsToStory(Map<String, dynamic> story, List<dynamic> replacements) {
    if (replacements.isEmpty) return story;

    String applyToText(String text) {
      for (final r in replacements) {
        final original = (r['original'] ?? '').toString();
        final simpler = (r['replacement'] ?? '').toString();
        if (original.isNotEmpty && simpler.isNotEmpty) {
          text = text.replaceAll(RegExp('\\b${RegExp.escape(original)}\\b', caseSensitive: false), simpler);
        }
      }
      return text;
    }

    for (final page in (story['introduction_pages'] as List<dynamic>? ?? [])) {
      if (page is Map && page.containsKey('page_text')) {
        page['page_text'] = applyToText(page['page_text'].toString());
      }
    }
    for (final choice in _iterAllChoiceMaps(story)) {
      if (choice.containsKey('option_text')) {
        choice['option_text'] = applyToText(choice['option_text'].toString());
      }
      for (final cp in (choice['continuation_pages'] as List<dynamic>? ?? [])) {
        if (cp is Map && cp.containsKey('page_text')) {
          cp['page_text'] = applyToText(cp['page_text'].toString());
        }
      }
    }
    return story;
  }

  Future<Map<String, dynamic>> _vocabularyScannerAgent(List<String> storyTexts, int childAge) async {
    final combinedText = storyTexts.join('\n---\n');

    final sysPrompt = '''You are a Child Vocabulary Auditor AI specializing in early childhood language development.
You will receive the full text of a children's story. The target reader is a $childAge-year-old child.

YOUR MISSION:
Carefully read every single word in the story text. Ensure that NO adult literary, formal, poetic, or difficult vocabulary reaches a $childAge-year-old child.
A $childAge-year-old only understands simple spoken conversational words (e.g., happy, sad, worried, look, walk, bright, sun, fly down, water, friend).

AUDIT CRITERIA FOR AGE $childAge:
1. SYLLABLE THRESHOLD:
   - Ages 3-5: Flag ANY word with 3 or more syllables (e.g., 'uncertainty' [4], 'resonated' [3], 'descended' [3], 'radiant' [3], 'shimmering' [3], 'gracefully' [3], 'magnificent' [4], 'illuminated' [5]).
   - Ages 6-8: Flag words with 4 or more syllables.
   - Ages 9+: Flag rare academic words.
2. ADULT LITERARY & POETIC VOCABULARY:
   - Flag descriptive literary words, archaic terms, or complex verbs that a $childAge-year-old never uses in conversation:
     * 'descended' -> 'flew down' / 'came down'
     * 'resonated' -> 'sounded' / 'rang out'
     * 'radiant' -> 'bright' / 'sunny'
     * 'uncertainty' -> 'worry'
     * 'furrowed' -> 'wrinkled'
     * 'twinge' -> 'bit' / 'feeling'
     * 'glimmered' / 'shimmering' -> 'sparkled' / 'shiny'
     * 'depths' -> 'water'
     * 'gleeful' -> 'happy'
     * 'melody' -> 'song'
     * 'murmured' -> 'whispered' / 'said softly'
     * 'hesitated' -> 'stopped' / 'paused'
     * 'precipice' -> 'high cliff'
     * 'melancholy' -> 'sad'
     * 'perched' -> 'sat'
     * 'stout' -> 'strong' / 'thick'
3. ABSTRACT CONCEPTS:
   - Flag abstract mental states or emotional nuances that a $childAge-year-old cannot picture (uncertainty, contemplation, destiny, melancholy).

CRITICAL RULES:
- MANDATORY: You must ONLY flag words that ACTUALLY APPEAR verbatim in the provided Story Text. NEVER flag a word that is not in the text.
- Do NOT flag character names, animal types, or place names (e.g. Marmalade, owl, squirrel, mouse).
- Replacements MUST be ultra-simple, natural preschool words that preserve grammar (past verb -> past verb, adjective -> adjective, adverb -> adverb).
- NEVER flag basic kindergarten words: 'sad', 'happy', 'scared', 'afraid', 'brave', 'strong', 'look', 'walk', 'run', 'said', 'sun', 'tree', 'kind', 'softly', 'big', 'small', 'friend', 'fun', 'pretty', 'shiny', 'tall', 'smart', 'clever', 'explore', 'water', 'things', 'warmth', 'forest', 'help'. These are already simple enough.
- STOPPING CRITERIA: When the story is readable and only uses common simple words, you MUST return is_clean: true with an empty flagged_words list!

OUTPUT STRICT JSON SCHEMA:
{
  "flagged_words": [
    {"original": "<difficult_word_from_text>", "replacement": "<simpler_synonym>", "reason": "<brief_reason>"}
  ],
  "is_clean": false
}

If NO words need changing, return:
{
  "flagged_words": [],
  "is_clean": true
}''';

    final userPrompt = 'Child Age: $childAge\n\nStory Text to Scan:\n$combinedText';
    return await _callOpenAiJson(sysPrompt, userPrompt);
  }

  Future<Map<String, dynamic>> _iterativeVocabularyRefinement(
    Map<String, dynamic> story,
    int childAge, {
    int maxIterations = 3,
  }) async {
    final allReplacements = <Map<String, dynamic>>[];

    for (int iteration = 1; iteration <= maxIterations; iteration++) {
      print('  📖 [Vocab Refinement] Iteration $iteration/$maxIterations: Scanning all words...');

      final pageTexts = _extractAllPageTexts(story);
      if (pageTexts.isEmpty) {
        print('  ⚠️ [Vocab Refinement] No page texts found, skipping.');
        break;
      }

      final combinedTextCurrent = pageTexts.join(' ').toLowerCase();

      Map<String, dynamic> scanResult;
      try {
        scanResult = await _vocabularyScannerAgent(pageTexts, childAge);
      } catch (e) {
        print('  ⚠️ [Vocab Refinement] Scanner failed on iteration $iteration: $e');
        break;
      }

      final rawFlagged = scanResult['flagged_words'] as List<dynamic>? ?? [];
      final flagged = <Map<String, dynamic>>[];
      for (final f in rawFlagged) {
        if (f is Map) {
          final orig = (f['original'] ?? '').toString().trim();
          final rep = (f['replacement'] ?? '').toString().trim();
          if (orig.isNotEmpty && rep.isNotEmpty && orig.toLowerCase() != rep.toLowerCase()) {
            if (RegExp('\\b${RegExp.escape(orig)}\\b', caseSensitive: false).hasMatch(combinedTextCurrent)) {
              flagged.add(Map<String, dynamic>.from(f));
            }
          }
        }
      }
      final isClean = scanResult['is_clean'] == true || flagged.isEmpty;

      if (isClean) {
        print('\n  ┌──────────────────────────────────────────────────────────┐');
        print('  │ ✅ [AGENT 4] VOCABULARY SCAN: 100% CLEAN FOR AGE $childAge        │');
        print('  │ No difficult words found. Story is ready for the child! │');
        print('  └──────────────────────────────────────────────────────────┘\n');
        break;
      }

      print('\n  ┌──────────────────────────────────────────────────────────┐');
      print('  │ 🚩 [AGENT 4] DIFFICULT WORDS DETECTED (Iteration $iteration/$maxIterations)   │');
      print('  │ Child Age: $childAge | Total Flagged: ${flagged.length}                           │');
      print('  ├──────────────────────────────────────────────────────────┤');
      int idx = 1;
      for (final f in flagged) {
        final orig = f['original'] ?? '';
        final rep = f['replacement'] ?? '';
        final reason = f['reason'] ?? '';
        print('  │ #$idx ❌ Flagged Word : \'$orig\'');
        print('  │    ✅ API Simplified: \'$rep\'');
        print('  │    💡 Reason        : $reason');
        if (idx < flagged.length) {
          print('  │  - - - - - - - - - - - - - - - - - - - - - - - - - - - - │');
        }
        idx++;
      }
      print('  └──────────────────────────────────────────────────────────┘');
      print('  🔄 [Agent 4] Applying easier words & resending to API to re-verify...\n');

      allReplacements.addAll(flagged.cast<Map<String, dynamic>>());
      story = _applyReplacementsToStory(story, flagged);

      if (iteration == maxIterations) {
        print('  ⚠️ [Vocab Refinement] Reached max iterations ($maxIterations). Proceeding with current text.');
      }
    }

    // Attach refinement log to audit_summary
    final auditSummary = (story['audit_summary'] as Map<String, dynamic>?) ?? {};
    auditSummary['words_simplified'] = allReplacements.map((r) => {
      'original': r['original'],
      'replacement': r['replacement'],
    }).toList();
    auditSummary['total_words_simplified'] = allReplacements.length;
    story['audit_summary'] = auditSummary;

    return story;
  }

  static String _characterVisualLabel(Map<dynamic, dynamic> char) {
    final visual = (char['visual_appearance'] ?? char['appearance'] ?? '').toString().trim();
    final species = (char['species'] ?? '').toString().trim();
    if (visual.isNotEmpty && species.isNotEmpty && !visual.toLowerCase().contains(species.toLowerCase())) {
      return '$species, $visual';
    }
    return visual.isNotEmpty ? visual : species;
  }

  static bool _isHumanSpecies(String speciesOrVisual) {
    final s = speciesOrVisual.toLowerCase().trim();
    if (s.isEmpty) return true;
    return const [
      'human',
      'boy',
      'girl',
      'child',
      'kid',
      'princess',
      'prince',
      'wizard',
      'fairy',
    ].any((tok) => s.contains(tok));
  }

  /// Builds a neutral-backdrop Cast Reference Sheet prompt depicting all story characters
  /// side-by-side so FLUX.1-Kontext preserves exact species & visual identity across all scenes.
  static String buildCastReferencePrompt(List<dynamic> characters) {
    final entries = <String>[];
    const positions = ['on the left', 'on the right', 'in the center'];
    bool hasNonHuman = false;

    for (int i = 0; i < characters.length && i < 3; i++) {
      final raw = characters[i];
      if (raw is! Map) continue;
      final name = (raw['name'] ?? '').toString().trim();
      if (name.isEmpty) continue;
      final species = (raw['species'] ?? '').toString().trim();
      if (species.isNotEmpty && !_isHumanSpecies(species)) {
        hasNonHuman = true;
      }
      final anchor = _characterVisualLabel(raw);
      final pos = positions[i % positions.length];
      entries.add(anchor.isNotEmpty ? '$pos: $name ($anchor)' : '$pos: $name');
    }

    if (entries.isEmpty) {
      return 'Two friendly storybook characters standing side by side on a soft warm cream background, full body visible';
    }

    final animalNote = hasNonHuman
        ? ', animal characters depicted strictly as animals (not human kids)'
        : '';
    return 'Character design sheet showing ${entries.join("; ")} standing side by side clearly separated$animalNote, full body visible';
  }

  /// Deterministically ensures every scene's `image_prompt` across intro, choices,
  /// and `choice_stages` retains the locked `species` + `visual_appearance` anchor.
  static Map<String, dynamic> enforceCharacterVisualAnchors(
    Map<String, dynamic> story,
    List<dynamic> characters,
  ) {
    final normalizedChars = <({
      String name,
      String first,
      String anchor,
      List<String> speciesTokens,
      bool isHuman,
    })>[];
    bool hasNonHuman = false;
    bool hasHuman = false;

    for (final raw in characters) {
      if (raw is! Map) continue;
      final name = (raw['name'] ?? '').toString().trim();
      final species = (raw['species'] ?? '').toString().trim();
      final anchor = _characterVisualLabel(raw);
      if (name.isEmpty || anchor.isEmpty) continue;
      final isHuman = _isHumanSpecies(species.isNotEmpty ? species : anchor);
      if (isHuman) {
        hasHuman = true;
      } else {
        hasNonHuman = true;
      }
      final firstTok = name.split(RegExp(r'\s+')).first;
      final speciesTokens = RegExp(r'[a-zA-Z]+')
          .allMatches(species.isNotEmpty ? species : anchor)
          .map((m) => m.group(0)!.toLowerCase())
          .where((t) => t.length >= 3)
          .toList();
      normalizedChars.add((
        name: name,
        first: firstTok,
        anchor: anchor,
        speciesTokens: speciesTokens,
        isHuman: isHuman,
      ));
    }

    if (normalizedChars.isEmpty) return story;
    final allAnimalCast = hasNonHuman && !hasHuman;

    String patchPrompt(String raw) {
      var prompt = raw.trim();
      if (prompt.isEmpty) {
        final primary = normalizedChars.first;
        return 'classic watercolor and colored pencil storybook illustration, ${primary.name} (${primary.anchor})';
      }

      prompt = prompt.replaceAll(RegExp(r"\bchildren'?s\s+book\b", caseSensitive: false), 'storybook');
      prompt = prompt.replaceAll(RegExp(r"\bchildren'?s\b", caseSensitive: false), 'storybook');

      if (allAnimalCast) {
        prompt = prompt.replaceAll(
          RegExp(r'\b(little\s+)?(boy|girl|child|children|kid|kids)\b', caseSensitive: false),
          'animal friend',
        );
      }

      bool injectedAny = false;
      for (final ch in normalizedChars) {
        final namePat = RegExp('\\b${RegExp.escape(ch.name)}\\b', caseSensitive: false);
        final firstPat = RegExp('\\b${RegExp.escape(ch.first)}\\b', caseSensitive: false);
        final matchedName = namePat.hasMatch(prompt) || firstPat.hasMatch(prompt);
        final lowerP = prompt.toLowerCase();
        final hasSpeciesAlready = ch.speciesTokens.any(
          (tok) => RegExp('\\b${RegExp.escape(tok)}\\b', caseSensitive: false).hasMatch(lowerP),
        );
        if (matchedName) {
          injectedAny = true;
          if (!hasSpeciesAlready) {
            final replacement = '${ch.name} (${ch.anchor})';
            if (namePat.hasMatch(prompt)) {
              prompt = prompt.replaceFirst(namePat, replacement);
            } else {
              prompt = prompt.replaceFirst(firstPat, replacement);
            }
          }
        }
      }

      if (!injectedAny) {
        final primary = normalizedChars.first;
        prompt = '${primary.name} (${primary.anchor}), $prompt';
      }
      return prompt;
    }

    for (final page in (story['introduction_pages'] as List<dynamic>? ?? [])) {
      if (page is Map && page.containsKey('image_prompt')) {
        page['image_prompt'] = patchPrompt((page['image_prompt'] ?? '').toString());
      }
    }
    for (final choice in _iterAllChoiceMaps(story)) {
      for (final cp in (choice['continuation_pages'] as List<dynamic>? ?? [])) {
        if (cp is Map && cp.containsKey('image_prompt')) {
          cp['image_prompt'] = patchPrompt((cp['image_prompt'] ?? '').toString());
        }
      }
    }

    return story;
  }

  /// Resilient helper to call OpenAI chat completions API with JSON response format.
  Future<Map<String, dynamic>> _callOpenAiJson(
    String systemPrompt,
    String userPrompt, {
    int timeoutSeconds = 90,
    int? maxTokens,
  }) async {
    final apiKey = ApiConfig.openAiApiKey;
    if (apiKey.isEmpty) {
      throw Exception('OpenAI API key is not configured in ApiConfig.openAiApiKey');
    }

    Object? lastError;
    for (final model in _openAiModels) {
      final url = Uri.parse('https://api.openai.com/v1/chat/completions');
      final payload = {
        'model': model,
        'messages': [
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': userPrompt},
        ],
        'response_format': {'type': 'json_object'},
        'temperature': 0.7,
        if (maxTokens != null) 'max_tokens': maxTokens,
      };

      for (int attempt = 1; attempt <= 2; attempt++) {
        try {
          final resp = await http.post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $apiKey',
            },
            body: jsonEncode(payload),
          ).timeout(Duration(seconds: timeoutSeconds));

          if (resp.statusCode == 200) {
            final data = jsonDecode(resp.body);
            final String rawText = data['choices']?[0]?['message']?['content']?.toString().trim() ?? '{}';

            String cleaned = rawText
                .replaceAll(RegExp(r'^```json\s*', caseSensitive: false), '')
                .replaceAll(RegExp(r'^```\s*'), '')
                .replaceAll(RegExp(r'```$'), '')
                .trim();

            return jsonDecode(cleaned) as Map<String, dynamic>;
          } else {
            lastError = Exception('OpenAI $model returned HTTP ${resp.statusCode}: ${resp.body}');
            break;
          }
        } catch (e) {
          lastError = e;
          await Future.delayed(const Duration(milliseconds: 800));
        }
      }
    }

    throw lastError ?? Exception('All OpenAI models failed to generate valid narrative JSON.');
  }
}
