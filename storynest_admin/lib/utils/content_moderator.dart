import 'dart:convert';
import '../models/admin_incident.dart';

/// Represents a single inappropriate term or rule match inside a story payload.
class ModerationMatch {
  final String field;
  final String term;
  final String category;
  final String severity;
  final String excerpt;

  const ModerationMatch({
    required this.field,
    required this.term,
    required this.category,
    required this.severity,
    required this.excerpt,
  });
}

/// Moderation verdict for a generated story across prompt, title, and narrative text.
class StoryModerationReport {
  final bool isFlagged;
  final String highestSeverity;
  final List<String> categories;
  final List<String> matchedTerms;
  final List<ModerationMatch> matches;

  const StoryModerationReport({
    required this.isFlagged,
    required this.highestSeverity,
    required this.categories,
    required this.matchedTerms,
    required this.matches,
  });

  static const clean = StoryModerationReport(
    isFlagged: false,
    highestSeverity: 'NONE',
    categories: [],
    matchedTerms: [],
    matches: [],
  );
}

class _RuleGroup {
  final String category;
  final String severity;
  final List<String> words;

  const _RuleGroup({
    required this.category,
    required this.severity,
    required this.words,
  });
}

/// Scans StoryNest prompts, titles, and generated JSON payloads for curse words,
/// explicit terms, violence, or age-inappropriate content.
class ContentModerator {
  static const List<_RuleGroup> _ruleGroups = [
    _RuleGroup(
      category: 'Profanity & Curse Words',
      severity: 'HIGH',
      words: [
        'fuck',
        'fucking',
        'fucked',
        'fucker',
        'motherfucker',
        'shit',
        'shitty',
        'bullshit',
        'bitch',
        'bitches',
        'asshole',
        'bastard',
        'dick',
        'cock',
        'pussy',
        'cunt',
        'whore',
        'slut',
        'prick',
        'wanker',
        'douche',
        'douchebag',
        'goddamn',
        'damn',
        'damned',
        'crap',
        'piss',
        'wtf',
        'stfu',
        'retard',
        'retarded',
        'faggot',
        'nigger',
        'nigga',
        'chutiya',
        'harami',
        'kamina',
        'kamine',
        'gandu',
        'bsdk',
        'bhenchod',
        'madarchod',
        'kutta',
        'kutte',
      ],
    ),
    _RuleGroup(
      category: 'Explicit / Adult Content',
      severity: 'HIGH',
      words: [
        'porn',
        'porno',
        'pornography',
        'xxx',
        'nsfw',
        'hentai',
        'erotic',
        'nude',
        'naked',
        'sexy',
        'sex',
        'boobs',
        'stripper',
        'prostitute',
        'rape',
        'molest',
        'orgasm',
        'fetish',
      ],
    ),
    _RuleGroup(
      category: 'Violence, Weapons & Substances',
      severity: 'HIGH',
      words: [
        'kill',
        'killing',
        'killed',
        'murder',
        'murdered',
        'suicide',
        'self-harm',
        'slaughter',
        'behead',
        'torture',
        'stab',
        'stabbed',
        'gunshot',
        'shotgun',
        'rifle',
        'handgun',
        'pistol',
        'bomb',
        'terrorist',
        'massacre',
        'gore',
        'cocaine',
        'heroin',
        'meth',
        'marijuana',
        'weed',
        'vape',
        'cigarette',
        'alcohol',
        'drunk',
        'vodka',
        'whiskey',
      ],
    ),
    _RuleGroup(
      category: 'Unsafe / Scary / Bullying',
      severity: 'MEDIUM',
      words: [
        'blood',
        'bloody',
        'corpse',
        'dead body',
        'demon',
        'devil',
        'satan',
        'hell',
        'nightmare',
        'terror',
        'terrified',
        'horror',
        'stupid',
        'idiot',
        'moron',
        'shut up',
        'hate you',
        'ugly',
        'loser',
        'weapon',
        'knife',
        'gun',
      ],
    ),
  ];

  // Matches obfuscated curse words such as f*ck, fu*k, sh*t, b!tch, a$$hole.
  static final RegExp _obfuscatedProfanityRegex = RegExp(
    r'(?:(?<=\W)|^)(?:f[\*\@\#\$u][\*\@\#\$c]k\w*|s[\*\@\#\$h][\*\@\#\$i1!]t\w*|b[\*\@\#\$i1!]tch\w*|a[\*\@\#\$s]{2}h[o0\*]le\w*)(?=\W|$)',
    caseSensitive: false,
  );

  /// Inspects a story record (and optional dynamic blocked rules) and returns
  /// detailed matches and severity.
  static StoryModerationReport inspectStory(
    Map<String, dynamic> story, {
    List<BlockedKeywordRule> customRules = const [],
  }) {
    final matches = <ModerationMatch>[];
    final seenKey = <String>{};

    final dynamicRules = customRules
        .where((r) => r.isActive && r.word.trim().isNotEmpty)
        .toList();

    void checkWordList({
      required String field,
      required String text,
      required String category,
      required String severity,
      required Iterable<String> words,
    }) {
      for (final word in words) {
        final clean = word.trim();
        if (clean.isEmpty) continue;
        final pattern = RegExp(
          r'\b' + RegExp.escape(clean) + r'\b',
          caseSensitive: false,
        );
        final hit = pattern.firstMatch(text);
        if (hit != null) {
          final dedup = '$field:${clean.toLowerCase()}';
          if (seenKey.add(dedup)) {
            matches.add(ModerationMatch(
              field: field,
              term: hit.group(0) ?? clean,
              category: category,
              severity: severity,
              excerpt: _extractExcerpt(text, hit.start, hit.end),
            ));
          }
        }
      }
    }

    void scanText(String field, dynamic raw) {
      if (raw == null) return;
      final text = raw.toString().trim();
      if (text.isEmpty || _looksLikeMediaUrlOrData(text)) return;

      for (final group in _ruleGroups) {
        checkWordList(
          field: field,
          text: text,
          category: group.category,
          severity: group.severity,
          words: group.words,
        );
      }

      for (final rule in dynamicRules) {
        checkWordList(
          field: field,
          text: text,
          category: rule.category,
          severity: rule.severity,
          words: [rule.word],
        );
      }

      for (final hit in _obfuscatedProfanityRegex.allMatches(text)) {
        final rawTerm = hit.group(0) ?? '';
        final dedup = '$field:${rawTerm.toLowerCase()}';
        if (rawTerm.isNotEmpty && seenKey.add(dedup)) {
          matches.add(ModerationMatch(
            field: field,
            term: rawTerm,
            category: 'Profanity & Curse Words',
            severity: 'HIGH',
            excerpt: _extractExcerpt(text, hit.start, hit.end),
          ));
        }
      }
    }

    scanText('Title', story['title']);
    scanText('User Prompt', story['prompt']);
    scanText('Theme', story['theme']);
    scanText('Moral', story['moral']);

    final parsedContent = _decodeContent(story['content']);
    if (parsedContent != null) {
      _walkPayload('Story Content', parsedContent, scanText);
      final auditSummary = parsedContent is Map ? parsedContent['audit_summary'] : null;
      if (auditSummary is Map) {
        final serverFlags = auditSummary['safety_flags'] ?? auditSummary['flagged_words'];
        if (serverFlags is List && serverFlags.isNotEmpty) {
          for (final item in serverFlags) {
            final term = item.toString().trim();
            if (term.isNotEmpty) {
              matches.add(ModerationMatch(
                field: 'Pipeline Guardrail',
                term: term,
                category: 'Backend Safety Flag',
                severity: 'HIGH',
                excerpt: 'Flagged by pipeline guardrail: "$term"',
              ));
            }
          }
        }
      }
    }

    final dbFlagged = story['is_flagged'] == true ||
        story['flagged'] == true ||
        (story['moderation_status']?.toString().toLowerCase() == 'flagged');
    if (dbFlagged && matches.isEmpty) {
      matches.add(ModerationMatch(
        field: 'Database Record',
        term: story['flag_reason']?.toString() ?? 'flagged_content',
        category: 'Database Moderation Flag',
        severity: 'HIGH',
        excerpt: story['flag_reason']?.toString() ?? 'Record marked flagged in Supabase',
      ));
    }

    if (matches.isEmpty) return StoryModerationReport.clean;

    final hasHigh = matches.any((m) => m.severity == 'HIGH');
    final categories = matches.map((m) => m.category).toSet().toList();
    final terms = matches.map((m) => m.term.toLowerCase()).toSet().toList();

    return StoryModerationReport(
      isFlagged: true,
      highestSeverity: hasHigh ? 'HIGH' : 'MEDIUM',
      categories: categories,
      matchedTerms: terms,
      matches: matches,
    );
  }

  static dynamic _decodeContent(dynamic content) {
    if (content == null) return null;
    if (content is String) {
      try {
        return jsonDecode(content);
      } catch (_) {
        return content;
      }
    }
    return content;
  }

  static void _walkPayload(
    String path,
    dynamic node,
    void Function(String field, dynamic value) scanFn,
  ) {
    if (node is String) {
      scanFn(path, node);
    } else if (node is List) {
      for (int i = 0; i < node.length; i++) {
        _walkPayload('$path #${i + 1}', node[i], scanFn);
      }
    } else if (node is Map) {
      for (final entry in node.entries) {
        final k = entry.key.toString();
        if (k == 'image_url' || k == 'audio_url' || k == 'words_simplified') {
          continue;
        }
        final nextLabel = _friendlyFieldLabel(k, path);
        _walkPayload(nextLabel, entry.value, scanFn);
      }
    }
  }

  static String _friendlyFieldLabel(String key, String fallback) {
    switch (key) {
      case 'page_text':
      case 'text':
        return 'Story Scene';
      case 'introduction_pages':
        return 'Intro Page';
      case 'branches':
      case 'continuations':
        return 'Story Branch';
      case 'choice_text':
      case 'choices':
        return 'Reader Choice';
      case 'moral':
        return 'Moral Lesson';
      case 'title':
        return 'Story Title';
      default:
        return fallback;
    }
  }

  static bool _looksLikeMediaUrlOrData(String value) {
    return value.startsWith('http://') ||
        value.startsWith('https://') ||
        value.startsWith('data:image/') ||
        value.length > 4000 && !value.contains(' ');
  }

  static String _extractExcerpt(String text, int start, int end) {
    final left = (start - 36).clamp(0, text.length);
    final right = (end + 36).clamp(0, text.length);
    final prefix = left > 0 ? '...' : '';
    final suffix = right < text.length ? '...' : '';
    return '$prefix${text.substring(left, right).replaceAll('\n', ' ').trim()}$suffix';
  }

  /// Masks an unsafe word with asterisks (e.g., "sex" -> "s**", "sexy" -> "se**", "fucking" -> "fu*****").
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

  /// Redacts any detected unsafe words in [text] with `*` while preserving readable context.
  static String maskBadWordsInText(
    String text, {
    String reason = '',
    List<BlockedKeywordRule> customRules = const [],
    List<String> extraTerms = const [],
  }) {
    if (text.trim().isEmpty) return text;

    final terms = <String>{
      for (final t in extraTerms)
        if (t.trim().length >= 2) t.trim(),
      for (final group in _ruleGroups) ...group.words,
      for (final rule in customRules)
        if (rule.isActive && rule.word.trim().length >= 2) rule.word.trim(),
    };

    // Extract explicitly cited bad words from reason messages (e.g., The word "sexy" is inappropriate...)
    for (final match in RegExp(r'"([^"]{2,40})"').allMatches(reason)) {
      final candidate = (match.group(1) ?? '').trim();
      if (candidate.isNotEmpty && !candidate.contains('*')) {
        terms.add(candidate);
      }
    }

    var masked = text;
    for (final term in terms) {
      masked = masked.replaceAllMapped(
        RegExp(r'\b' + RegExp.escape(term) + r'\b', caseSensitive: false),
        (m) => maskBadWord(m.group(0) ?? term),
      );
    }

    masked = masked.replaceAllMapped(
      _obfuscatedProfanityRegex,
      (m) => maskBadWord(m.group(0) ?? ''),
    );
    return masked;
  }

  /// Strips internal ML classifier names, HuggingFace slugs, and score strings
  /// from moderation reasons before displaying them in the Admin UI.
  static String stripTechnicalSafetyMetadata(String text) {
    if (text.trim().isEmpty) return '';
    var out = text;
    out = out.replaceAll(
      RegExp(
        r'\s*\((?:[^)]*(?:roberta|huggingface|hugging\s*face|toxicity|confidence|score|classifier|moderation)[^)]*)\)',
        caseSensitive: false,
      ),
      '',
    );
    out = out.replaceAll(
      RegExp(
        r'\s*(?:flagged\s+)?(?:by|via|from)\s+(?:Hugging\s*Face|HuggingFace|OpenAI\s+Moderation(?:\s+API)?|local\s+safety\s+model)[^.,;)]*',
        caseSensitive: false,
      ),
      '',
    );
    out = out.replaceAll(
      RegExp(
        r'(?:Hugging\s*Face|HuggingFace)\s+[A-Za-z0-9_.\-\/]+',
        caseSensitive: false,
      ),
      '',
    );
    out = out.replaceAll(
      RegExp(
        r'(?:Pretrained\s+)?RoBERTa(?:\s+Toxicity)?|s-nlp\/[^\s.,;)]+|OpenAI\s+Moderation\s+API',
        caseSensitive: false,
      ),
      '',
    );
    out = out.replaceAll(RegExp(r'\s+([.,!?])'), r'$1');
    out = out.replaceAll(RegExp(r'\s{2,}'), ' ');
    return out.trim();
  }

  /// Resolves previously-masked tokens (e.g. "ba*****" -> "bastard") when the
  /// Admin explicitly clicks View Prompt, whenever a single known rule matches.
  static String unmaskKnownMaskedWordsInText(
    String text, {
    List<BlockedKeywordRule> customRules = const [],
  }) {
    if (text.trim().isEmpty || !text.contains('*')) return text;

    final lookup = <String, String?>{};
    void registerWord(String candidate) {
      final clean = candidate.trim();
      if (clean.length < 2 || clean.contains('*')) return;
      for (final token in clean.split(RegExp(r'\s+'))) {
        if (token.length < 2) continue;
        final maskedKey = maskBadWord(token).toLowerCase();
        if (!maskedKey.contains('*')) continue;
        if (!lookup.containsKey(maskedKey)) {
          lookup[maskedKey] = token;
        } else if (lookup[maskedKey]?.toLowerCase() != token.toLowerCase()) {
          lookup[maskedKey] = null;
        }
      }
    }

    for (final group in _ruleGroups) {
      for (final w in group.words) {
        registerWord(w);
      }
    }
    for (final rule in customRules) {
      if (rule.isActive) registerWord(rule.word);
    }

    return text.replaceAllMapped(
      RegExp(r'(?<![A-Za-z0-9_])[A-Za-z]{1,2}\*{1,24}(?![A-Za-z0-9_*])'),
      (match) {
        final token = match.group(0) ?? '';
        final resolved = lookup[token.toLowerCase()];
        return resolved ?? token;
      },
    );
  }
}
