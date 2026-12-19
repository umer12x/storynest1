import 'dart:convert';
import 'dart:math' as math;
import '../utils/content_moderator.dart';

enum IssueSeverity { critical, warning, info }

/// Stages permitted inside the StoryNest Admin notification inbox.
/// Admin receives ONLY bad-prompt warnings and account termination/deactivation/removal alerts.
const Set<String> kAdminNotificationStages = {
  'Prompt Safety Flag',
  'Account Terminated',
  'Account Deactivated',
  'Account Removed',
  'Child Profile Removed',
};

bool isAllowedAdminNotificationStage(String stage) =>
    kAdminNotificationStages.contains(stage.trim());

bool isAccountLifecycleNotificationStage(String stage) {
  final s = stage.trim();
  return s == 'Account Terminated' ||
      s == 'Account Deactivated' ||
      s == 'Account Removed' ||
      s == 'Child Profile Removed';
}

/// Persistent safety/account incident surfaced in the Admin notification inbox.
class AdminIncident {
  final String id;
  final String stage;
  final IssueSeverity severity;
  final String title;
  final String message;
  final String suggestion;
  final DateTime timestamp;
  bool acknowledged;

  AdminIncident({
    required this.id,
    required this.stage,
    required this.severity,
    required this.title,
    required this.message,
    required this.suggestion,
    DateTime? timestamp,
    this.acknowledged = false,
  }) : timestamp = timestamp ?? DateTime.now();

  factory AdminIncident.fromMap(Map<String, dynamic> map) {
    final sevStr = (map['severity'] ?? 'warning').toString().toLowerCase();
    final severity = sevStr == 'critical'
        ? IssueSeverity.critical
        : sevStr == 'info'
            ? IssueSeverity.info
            : IssueSeverity.warning;
    final rawDate = map['created_at']?.toString();
    final parsedDate = rawDate != null ? DateTime.tryParse(rawDate)?.toLocal() : null;
    final stage = (map['stage'] ?? 'System').toString();
    final rawMessage = (map['message'] ?? '').toString();
    final message = stage == 'Prompt Safety Flag'
        ? ContentModerator.maskBadWordsInText(rawMessage, reason: rawMessage)
        : rawMessage;

    return AdminIncident(
      id: (map['id'] ?? '').toString(),
      stage: stage,
      severity: severity,
      title: (map['title'] ?? 'Admin Alert').toString(),
      message: message,
      suggestion: (map['suggestion'] ?? '').toString(),
      timestamp: parsedDate ?? DateTime.now(),
      acknowledged: map['acknowledged'] == true,
    );
  }

  Map<String, dynamic> toInsertMap() {
    return {
      'stage': stage,
      'severity': severity.name,
      'title': title,
      'message': message,
      'suggestion': suggestion,
      'acknowledged': acknowledged,
    };
  }
}

/// Custom safety keyword managed dynamically by Admin and enforced in StoryNest.
class BlockedKeywordRule {
  final String id;
  final String word;
  final String category;
  final String severity;
  final bool isActive;
  final String? createdBy;
  final DateTime createdAt;

  const BlockedKeywordRule({
    required this.id,
    required this.word,
    this.category = 'Custom Blocked Keyword',
    this.severity = 'HIGH',
    this.isActive = true,
    this.createdBy,
    required this.createdAt,
  });

  BlockedKeywordRule copyWith({
    String? id,
    String? word,
    String? category,
    String? severity,
    bool? isActive,
  }) {
    return BlockedKeywordRule(
      id: id ?? this.id,
      word: word ?? this.word,
      category: category ?? this.category,
      severity: severity ?? this.severity,
      isActive: isActive ?? this.isActive,
      createdBy: createdBy,
      createdAt: createdAt,
    );
  }

  factory BlockedKeywordRule.fromMap(Map<String, dynamic> map) {
    final rawDate = map['created_at']?.toString();
    final sev = (map['severity'] ?? 'HIGH').toString().toUpperCase();
    return BlockedKeywordRule(
      id: (map['id'] ?? '').toString(),
      word: (map['word'] ?? '').toString().trim(),
      category: (map['category'] ?? 'Custom Blocked Keyword').toString(),
      severity: sev == 'MEDIUM' ? 'MEDIUM' : 'HIGH',
      isActive: map['is_active'] != false,
      createdBy: map['created_by']?.toString(),
      createdAt: (rawDate != null ? DateTime.tryParse(rawDate)?.toLocal() : null) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toInsertMap() {
    return {
      'word': word.trim().toLowerCase(),
      'category': category,
      'severity': severity,
      'is_active': isActive,
      if (createdBy != null && createdBy!.isNotEmpty) 'created_by': createdBy,
    };
  }
}

/// Graduated account flag tier determined by cumulative bad prompts & flags.
class AccountFlagTier {
  final String level;
  final String shortBadge;
  final String title;
  final String description;
  final int badPromptCount;
  final int storyFlagCount;
  final int totalFlags;
  final int colorHex;

  const AccountFlagTier({
    required this.level,
    required this.shortBadge,
    required this.title,
    required this.description,
    required this.badPromptCount,
    required this.storyFlagCount,
    required this.totalFlags,
    required this.colorHex,
  });

  bool get isFlagged => totalFlags > 0;
}

/// Formats remaining time and local lift date for a timed suspension (`suspended_until`).
String formatSuspendedRemaining(dynamic rawUntil) {
  final str = rawUntil?.toString().trim() ?? '';
  if (str.isEmpty) return 'Timed suspension active (reviewable anytime)';
  final parsed = DateTime.tryParse(str)?.toLocal();
  if (parsed == null) return 'Timed suspension active';
  final now = DateTime.now();
  final diff = parsed.difference(now);
  final dateStr =
      '${parsed.year}-${parsed.month.toString().padLeft(2, '0')}-${parsed.day.toString().padLeft(2, '0')} '
      '${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';
  if (diff.isNegative || diff.inMinutes <= 0) {
    return 'Duration expired ($dateStr) — auto-lifts on next sign-in';
  }
  final days = diff.inDays;
  final hours = diff.inHours % 24;
  final mins = diff.inMinutes % 60;
  final left = days > 0 ? '${days}d ${hours}h left' : '${math.max(1, hours)}h ${mins}m left';
  return '$left • Lifts $dateStr';
}

/// Computes an account's warning status and escalation tier from cumulative
/// bad prompts (`badPromptCount`) and the active warning cycle (`warningCycleStart`..`warningLimit`).
/// First cycle limit is 10; after suspension is lifted/expired, users get 5 more warnings per cycle.
AccountFlagTier evaluateAccountFlagTier({
  required int badPromptCount,
  int storyFlagCount = 0,
  bool isSuspended = false,
  int warningCycleStart = 0,
  int warningLimit = 10,
  int suspensionCount = 0,
}) {
  final bool inGraceCycle = warningCycleStart > 0 || suspensionCount > 0;
  final int cycleMax = math.max(1, warningLimit - warningCycleStart);
  final int effectiveBad = math.max(0, badPromptCount - warningCycleStart);
  final int total = effectiveBad + storyFlagCount;

  if (isSuspended) {
    final cycleTag = suspensionCount > 0 ? ' • Cycle #$suspensionCount' : '';
    return AccountFlagTier(
      level: 'suspended',
      shortBadge: 'SUSPENDED',
      title: 'Suspended',
      description: '$badPromptCount cumulative warning(s)$cycleTag • account blocked',
      badPromptCount: badPromptCount,
      storyFlagCount: storyFlagCount,
      totalFlags: total,
      colorHex: 0xFFEF4444,
    );
  }
  if (total <= 0) {
    return AccountFlagTier(
      level: 'none',
      shortBadge: 'ACTIVE',
      title: inGraceCycle ? 'Grace Window' : 'Clean',
      description: inGraceCycle
          ? '0/$cycleMax grace warnings used ($badPromptCount prior)'
          : 'No warnings recorded',
      badPromptCount: 0,
      storyFlagCount: 0,
      totalFlags: 0,
      colorHex: 0xFF10B981,
    );
  }

  final limitSuffix = inGraceCycle ? '$total/$cycleMax' : '$total';
  if (total >= cycleMax) {
    return AccountFlagTier(
      level: 'critical',
      shortBadge: 'WARNING • CRITICAL ($limitSuffix)',
      title: 'Critical Warning',
      description: '$total/$cycleMax warning(s) • Limit reached — Suspend/Remove Ready',
      badPromptCount: badPromptCount,
      storyFlagCount: storyFlagCount,
      totalFlags: total,
      colorHex: 0xFFDC2626,
    );
  }
  final int highThresh = inGraceCycle ? math.max(2, (cycleMax * 0.7).ceil()) : 8;
  if (total >= highThresh) {
    return AccountFlagTier(
      level: 'high',
      shortBadge: 'WARNING • HIGH ($limitSuffix)',
      title: 'High Warning',
      description: '$total/$cycleMax warning(s) • Near $cycleMax-warning limit',
      badPromptCount: badPromptCount,
      storyFlagCount: storyFlagCount,
      totalFlags: total,
      colorHex: 0xFFEA580C,
    );
  }
  final int medThresh = inGraceCycle ? 2 : 4;
  if (total >= medThresh) {
    return AccountFlagTier(
      level: 'medium',
      shortBadge: 'WARNING • MEDIUM ($limitSuffix)',
      title: 'Medium Warning',
      description: '$total/$cycleMax warning(s) • Repeated prompt warnings',
      badPromptCount: badPromptCount,
      storyFlagCount: storyFlagCount,
      totalFlags: total,
      colorHex: 0xFFD97706,
    );
  }
  return AccountFlagTier(
    level: 'low',
    shortBadge: 'WARNING ($limitSuffix)',
    title: 'Low Warning',
    description: '$total/$cycleMax warning(s) • Initial warning notice',
    badPromptCount: badPromptCount,
    storyFlagCount: storyFlagCount,
    totalFlags: total,
    colorHex: 0xFFD97706,
  );
}

/// Real-time safety flag emitted by StoryNest when a user enters an unsafe prompt.
class PromptFlagRecord {
  final String id;
  final String parentId;
  final String childId;
  final String userEmail;
  final String promptExcerpt;
  final String reason;
  final List<String> categories;
  final String detector;
  final String status;
  final DateTime createdAt;

  const PromptFlagRecord({
    required this.id,
    required this.parentId,
    this.childId = '',
    this.userEmail = '',
    required this.promptExcerpt,
    required this.reason,
    this.categories = const [],
    this.detector = 'OpenAI Moderation API',
    this.status = 'open',
    required this.createdAt,
  });

  factory PromptFlagRecord.fromMap(Map<String, dynamic> map) {
    final rawDate = map['created_at']?.toString();
    final rawCats = map['categories'];
    final cats = rawCats is List
        ? rawCats.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
        : const <String>[];
    return PromptFlagRecord(
      id: (map['id'] ?? '').toString(),
      parentId: (map['parent_id'] ?? '').toString(),
      childId: (map['child_id'] ?? '').toString(),
      userEmail: (map['user_email'] ?? '').toString(),
      promptExcerpt: (map['prompt_excerpt'] ?? '').toString(),
      reason: (map['reason'] ?? '').toString(),
      categories: cats,
      detector: (map['detector'] ?? 'OpenAI Moderation API').toString(),
      status: (map['status'] ?? 'open').toString().toLowerCase(),
      createdAt: (rawDate != null ? DateTime.tryParse(rawDate)?.toLocal() : null) ?? DateTime.now(),
    );
  }
}

class DailyGenerationBucket {
  final String label;
  final int count;

  const DailyGenerationBucket({required this.label, required this.count});
}

class UsageAnalyticsSummary {
  final int todayStories;
  final int last7DaysStories;
  final int totalStories;
  final int activeUsers7d;
  final int totalWordsSimplified;
  final double cleanRatePercent;
  final double avgScenesPerStory;
  final int langGraphCount;
  final int openAiFallbackCount;
  final int missingCoverCount;
  final List<DailyGenerationBucket> dailyBuckets;

  const UsageAnalyticsSummary({
    required this.todayStories,
    required this.last7DaysStories,
    required this.totalStories,
    required this.activeUsers7d,
    required this.totalWordsSimplified,
    required this.cleanRatePercent,
    required this.avgScenesPerStory,
    required this.langGraphCount,
    required this.openAiFallbackCount,
    required this.missingCoverCount,
    required this.dailyBuckets,
  });
}

/// Computes live usage, quota, and safety metrics from Supabase story rows.
class AdminTelemetryCalculator {
  static const List<String> _weekdayLabels = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static UsageAnalyticsSummary summarize({
    required List<Map<String, dynamic>> stories,
    required Map<String, StoryModerationReport> moderationReports,
    DateTime? nowOverride,
  }) {
    final now = (nowOverride ?? DateTime.now()).toLocal();
    final todayStart = DateTime(now.year, now.month, now.day);
    final sevenDaysStart = todayStart.subtract(const Duration(days: 6));

    final dayCounts = List<int>.filled(7, 0);
    final activeUserIds7d = <String>{};

    int todayCount = 0;
    int weekCount = 0;
    int totalWordsSimplified = 0;
    int totalSceneCount = 0;
    int flaggedCount = 0;
    int langGraphCount = 0;
    int openAiCount = 0;
    int missingCoverCount = 0;

    for (final story in stories) {
      final sid = (story['id'] ?? '').toString();
      final modStatus = (story['moderation_status'] ?? '').toString().toLowerCase();
      final isFlagged = (moderationReports[sid]?.isFlagged ?? false) && modStatus != 'dismissed';
      if (isFlagged) flaggedCount++;

      final cover = (story['cover_image'] ?? '').toString().trim();
      final pageImgs = story['page_images'];
      final hasPageImg = pageImgs is Map && pageImgs.isNotEmpty;
      if (cover.isEmpty && !hasPageImg) missingCoverCount++;

      final createdRaw = story['created_at']?.toString();
      final created = createdRaw != null ? DateTime.tryParse(createdRaw)?.toLocal() : null;
      if (created != null) {
        final dayOnly = DateTime(created.year, created.month, created.day);
        if (!dayOnly.isBefore(todayStart)) {
          todayCount++;
        }
        if (!dayOnly.isBefore(sevenDaysStart)) {
          weekCount++;
          final diffDays = dayOnly.difference(sevenDaysStart).inDays;
          if (diffDays >= 0 && diffDays < 7) {
            dayCounts[diffDays]++;
          }
          final uid = (story['parent_id'] ?? story['user_id'] ?? story['child_id'] ?? '').toString();
          if (uid.isNotEmpty) activeUserIds7d.add(uid);
        }
      }

      final parsed = decodeStoryContent(story['content']);
      if (parsed != null) {
        final intro = parsed['introduction_pages'];
        if (intro is List) {
          totalSceneCount += intro.length;
        }
        final audit = parsed['audit_summary'];
        if (audit is Map) {
          final words = audit['words_simplified'];
          if (words is List) {
            totalWordsSimplified += words.length;
          }
          final orch = (audit['orchestration'] ?? '').toString().toLowerCase();
          final source = (story['generation_source'] ?? '').toString().toLowerCase();
          if (source.contains('langgraph') || orch.contains('langgraph')) {
            langGraphCount++;
          } else {
            openAiCount++;
          }
        } else {
          final source = (story['generation_source'] ?? '').toString().toLowerCase();
          if (source.contains('langgraph')) {
            langGraphCount++;
          } else {
            openAiCount++;
          }
        }
      }
    }

    final total = stories.length;
    final cleanRate = total == 0 ? 100.0 : ((total - flaggedCount) / total) * 100.0;
    final avgScenes = total == 0 ? 0.0 : totalSceneCount / total;

    final buckets = List<DailyGenerationBucket>.generate(7, (idx) {
      final date = sevenDaysStart.add(Duration(days: idx));
      final label = idx == 6 ? 'Today' : _weekdayLabels[(date.weekday - 1) % 7];
      return DailyGenerationBucket(label: label, count: dayCounts[idx]);
    });

    return UsageAnalyticsSummary(
      todayStories: todayCount,
      last7DaysStories: weekCount,
      totalStories: total,
      activeUsers7d: activeUserIds7d.length,
      totalWordsSimplified: totalWordsSimplified,
      cleanRatePercent: cleanRate.clamp(0.0, 100.0),
      avgScenesPerStory: avgScenes,
      langGraphCount: langGraphCount,
      openAiFallbackCount: openAiCount,
      missingCoverCount: missingCoverCount,
      dailyBuckets: buckets,
    );
  }

  static Map<String, dynamic>? decodeStoryContent(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }
}
