// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:lottie/lottie.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../main.dart';
import 'admin_login_screen.dart';
import '../utils/api_config.dart';
import '../widgets/custom_toast.dart';
import '../utils/content_moderator.dart';
import '../models/admin_incident.dart';
import '../services/admin_data_service.dart';
import '../widgets/aesthetic_telemetry.dart';
import '../widgets/icons8_icon.dart';
import '../widgets/live_agentic_graph.dart';
import '../widgets/blocked_keywords_card.dart';
import '../widgets/stories_catalog_tab.dart';
import '../widgets/story_inspector_dialog.dart';
import '../widgets/user_detail_dialog.dart';

class ApiServiceHealth {
  final String id;
  final String name;
  final String provider;
  final String endpoint;
  final String role;
  bool isOnline;
  bool isTesting;
  int latencyMs;
  String statusText;
  String healthState;
  String creditSummary;
  String usageMetric;
  List<({String label, String value})> usageBreakdown;
  List<String> usageTags;
  String? issueNote;
  DateTime? lastChecked;
  String details;
  final String lottieAsset;
  final String iconAsset;
  final IconData fallbackIcon;
  final Color accentColor;

  ApiServiceHealth({
    required this.id,
    required this.name,
    required this.provider,
    required this.endpoint,
    required this.role,
    this.isOnline = false,
    this.isTesting = false,
    this.latencyMs = 0,
    this.statusText = 'Standby',
    this.healthState = 'standby',
    this.creditSummary = 'Checking quota...',
    this.usageMetric = 'Awaiting telemetry',
    this.usageBreakdown = const [],
    this.usageTags = const [],
    this.issueNote,
    this.lastChecked,
    this.details = '',
    required this.lottieAsset,
    required this.iconAsset,
    required this.fallbackIcon,
    required this.accentColor,
  });
}

class AdminDashboardScreen extends StatefulWidget {
  final bool disableAutoSweep;
  final AdminDataGateway? gatewayOverride;
  final http.Client? httpClientOverride;

  const AdminDashboardScreen({
    super.key,
    this.disableAutoSweep = false,
    this.gatewayOverride,
    this.httpClientOverride,
  });

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late final AdminDataGateway _gateway = widget.gatewayOverride ?? SupabaseAdminGateway();
  late final http.Client _httpClient = widget.httpClientOverride ?? http.Client();

  bool _isLoading = true;
  bool _isPingingApis = false;
  bool _isKeywordBusy = false;
  int _totalUsers = 0;
  int _totalChildren = 0;
  int _totalStories = 0;

  List<Map<String, dynamic>> _allUsers = [];
  List<Map<String, dynamic>> _allChildren = [];
  List<Map<String, dynamic>> _recentStories = [];

  List<Map<String, dynamic>> _filteredUsers = [];
  Map<String, StoryModerationReport> _moderationReports = {};
  List<Map<String, dynamic>> _flaggedStories = [];
  List<Map<String, dynamic>> _filteredFlaggedStories = [];
  List<BlockedKeywordRule> _blockedKeywords = [];
  List<PromptFlagRecord> _promptFlags = [];
  final List<AdminIncident> _incidentAlerts = [];
  String _flagSeverityFilter = 'ALL';
  String _flagSearchQuery = '';
  String _userFlagFilter = 'ALL';
  final TextEditingController _userSearchController = TextEditingController();
  final TextEditingController _flagSearchController = TextEditingController();

  static const int _autoCycleSeconds = 20;
  String _selectedTab = 'Overview';
  String? _selectedStoriesUserId;
  late final Map<String, ApiServiceHealth> _apiServices;
  final Set<String> _revealedApiKeys = {};
  final ValueNotifier<int> _syncCountdownNotifier = ValueNotifier<int>(_autoCycleSeconds);
  Timer? _autoSweepTimer;
  RealtimeChannel? _realtimeFlagChannel;
  bool _schemaSetupMissing = false;
  bool _hasCompletedInitialLoad = false;
  final Set<String> _knownPromptFlagIds = {};
  final Set<String> _knownIncidentIds = {};
  final Set<String> _knownDeactivatedUserIds = {};

  int get _unacknowledgedAlertCount =>
      _incidentAlerts.where((a) => !a.acknowledged).length;

  @override
  void initState() {
    super.initState();
    _initApiServices();
    if (widget.disableAutoSweep) {
      _loadViaGateway(silent: true);
      if (widget.httpClientOverride != null) {
        _pingAllApis();
      }
    } else {
      _fetchAdminData();
      _pingAllApis();
      _startAutoSweepTimer();
      _subscribeToRealtimeFlagAlerts();
    }
  }

  Future<void> _loadViaGateway({bool silent = false}) async {
    if (widget.gatewayOverride != null) {
      await _fetchAdminData(silent: silent);
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _subscribeToRealtimeFlagAlerts() {
    try {
      final client = Supabase.instance.client;
      _realtimeFlagChannel = client
          .channel('admin_prompt_safety_alerts')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'prompt_flags',
            callback: (payload) {
              if (mounted) {
                _fetchAdminData(silent: true);
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'admin_incidents',
            callback: (payload) {
              if (mounted) {
                _fetchAdminData(silent: true);
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'profiles',
            callback: (payload) {
              if (mounted) {
                _fetchAdminData(silent: true);
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'terminated_accounts',
            callback: (payload) {
              if (mounted) {
                _fetchAdminData(silent: true);
              }
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('Admin realtime subscription note: $e');
    }
  }

  @override
  void dispose() {
    _autoSweepTimer?.cancel();
    if (_realtimeFlagChannel != null) {
      try {
        Supabase.instance.client.removeChannel(_realtimeFlagChannel!);
      } catch (_) {}
      _realtimeFlagChannel = null;
    }
    if (widget.httpClientOverride == null) {
      _httpClient.close();
    }
    _syncCountdownNotifier.dispose();
    _userSearchController.dispose();
    _flagSearchController.dispose();
    super.dispose();
  }

  void _startAutoSweepTimer() {
    _autoSweepTimer?.cancel();
    _autoSweepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final next = _syncCountdownNotifier.value - 1;
      if (next <= 0) {
        _syncCountdownNotifier.value = _autoCycleSeconds;
        _fetchAdminData(silent: true);
        _pingAllApis();
      } else {
        _syncCountdownNotifier.value = next;
      }
    });
  }

  void _initApiServices() {
    _apiServices = {
      'supabase': ApiServiceHealth(
        id: 'supabase',
        name: 'Supabase Cloud DB & Auth',
        provider: 'Supabase Managed Cloud (PostgreSQL)',
        endpoint: 'https://voxngdnfdoiixwskuvye.supabase.co',
        role: 'Parent Auth, Child Profiles, Story Persistence, RLS Security',
        lottieAsset: 'assets/animations/admin_data_analytics.json',
        iconAsset: 'assets/images/icons8-fluency-database.png',
        fallbackIcon: Icons.storage_rounded,
        accentColor: const Color(0xFF3ECF8E),
      ),
      'openai': ApiServiceHealth(
        id: 'openai',
        name: 'OpenAI Multi-Agent LLM Engine',
        provider: 'OpenAI Cloud (gpt-4o-mini / gpt-4o)',
        endpoint: 'https://api.openai.com/v1/chat/completions',
        role: 'Concept Architect, Narrative Dramatist, Safety Diff Critic, Vocab Scanner',
        lottieAsset: 'assets/animations/admin_ai_orb.json',
        iconAsset: 'assets/images/icons8-fluency-ai.png',
        fallbackIcon: Icons.psychology_rounded,
        accentColor: const Color(0xFF10A37F),
      ),
      'azure': ApiServiceHealth(
        id: 'azure',
        name: 'Azure Neural Cognitive TTS',
        provider: 'Microsoft Azure (Region: southeastasia)',
        endpoint: 'https://southeastasia.tts.speech.microsoft.com',
        role: 'Expressive Multi-Character Voice Synthesis & SSML Emotion Tagging',
        lottieAsset: 'assets/animations/admin_live_pulse.json',
        iconAsset: 'assets/images/icons8-fluency-voice.png',
        fallbackIcon: Icons.record_voice_over_rounded,
        accentColor: const Color(0xFF0078D4),
      ),
      'modal': ApiServiceHealth(
        id: 'modal',
        name: 'Modal Cloud GPU FLUX.1',
        provider: 'Modal Serverless Cloud (NVIDIA Tensor GPU)',
        endpoint: ApiConfig.fluxBaseUrl,
        role: '1024×576 Fairytale Watercolor Artwork (FLUX.1-schnell)',
        lottieAsset: 'assets/animations/admin_neural_net.json',
        iconAsset: 'assets/images/icons8-fluency-art.png',
        fallbackIcon: Icons.palette_rounded,
        accentColor: const Color(0xFF8B5CF6),
      ),
      'backend': ApiServiceHealth(
        id: 'backend',
        name: 'StoryNest LangGraph Backend',
        provider: 'FastAPI Python LangGraph StateMachine (Port 8090)',
        endpoint: ApiConfig.baseUrl,
        role: '7-Node StateGraph Multi-Agent Orchestrator & HF Containers',
        lottieAsset: 'assets/animations/admin_gears_sync.json',
        iconAsset: 'assets/images/icons8-fluency-workflow.png',
        fallbackIcon: Icons.account_tree_rounded,
        accentColor: const Color(0xFFF59E0B),
      ),
    };
  }

  Future<void> _fetchAdminData({bool silent = false}) async {
    if (!silent) setState(() => _isLoading = true);
    try {
      final snapshot = await _gateway.fetchDashboardSnapshot();
      _allUsers = snapshot.users;
      _totalUsers = _allUsers.length;
      _filterUsers(_userSearchQuery);

      _allChildren = snapshot.children;
      _totalChildren = _allChildren.length;

      _recentStories = snapshot.stories;
      _totalStories = _recentStories.length;
      _blockedKeywords = snapshot.blockedKeywords;
      _promptFlags = snapshot.promptFlags;
      _schemaSetupMissing = snapshot.schemaSetupMissing;
      _refreshTrackedUsageMetrics();

      // Sync only allowed notifications (Bad Prompt + Account Terminated/Deactivated/Removed)
      final allowedIncidents = snapshot.incidents
          .where((i) => isAllowedAdminNotificationStage(i.stage))
          .map((i) {
            if (i.stage != 'Prompt Safety Flag') return i;
            final masked = ContentModerator.maskBadWordsInText(
              i.message,
              reason: i.message,
              customRules: _blockedKeywords,
            );
            if (masked == i.message) return i;
            return AdminIncident(
              id: i.id,
              stage: i.stage,
              severity: i.severity,
              title: i.title,
              message: masked,
              suggestion: i.suggestion,
              timestamp: i.timestamp,
              acknowledged: i.acknowledged,
            );
          })
          .toList();
      final existingKeys = _incidentAlerts.map((e) => '${e.stage}:${e.title}:${e.message}').toSet();
      if (allowedIncidents.isNotEmpty) {
        _incidentAlerts
          ..clear()
          ..addAll(allowedIncidents);
      } else if (_incidentAlerts.isNotEmpty) {
        _incidentAlerts.removeWhere(
          (i) =>
              !isAllowedAdminNotificationStage(i.stage) ||
              !existingKeys.contains('${i.stage}:${i.title}:${i.message}'),
        );
      }

      _rebuildModerationReports();
      _processIncomingFlagNotifications(snapshot);
    } catch (e) {
      debugPrint('Admin Fetch Error: $e');
      if (mounted) {
        CustomToast.showWarning(context, 'Failed to fetch database telemetry. Check RLS policies.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  bool _isStoryActivelyFlagged(Map<String, dynamic> story) {
    final sid = (story['id'] ?? '').toString();
    final modStatus = (story['moderation_status'] ?? 'pending').toString().toLowerCase();
    if (modStatus == 'dismissed' || modStatus == 'approved') return false;
    return _moderationReports[sid]?.isFlagged ?? false;
  }

  void _rebuildModerationReports() {
    final reports = <String, StoryModerationReport>{};
    final flagged = <Map<String, dynamic>>[];

    for (final story in _recentStories) {
      final storyId = (story['id'] ?? '').toString();
      final modStatus = (story['moderation_status'] ?? 'pending').toString().toLowerCase();
      final report = ContentModerator.inspectStory(
        story,
        customRules: _blockedKeywords,
      );
      reports[storyId] = report;
      if (report.isFlagged && modStatus != 'dismissed' && modStatus != 'approved') {
        flagged.add(story);
      }
    }

    _moderationReports = reports;
    _flaggedStories = flagged;
    _applyFlagFilters();
  }

  void _applyFlagFilters() {
    final q = _flagSearchQuery.toLowerCase().trim();
    _filteredFlaggedStories = _flaggedStories.where((story) {
      final id = (story['id'] ?? '').toString();
      final report = _moderationReports[id] ?? StoryModerationReport.clean;
      if (_flagSeverityFilter != 'ALL' && report.highestSeverity != _flagSeverityFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      final title = (story['title'] ?? '').toString().toLowerCase();
      final prompt = (story['prompt'] ?? '').toString().toLowerCase();
      final owner = _resolveParentEmail(story).toLowerCase();
      final terms = report.matchedTerms.join(' ').toLowerCase();
      final cats = report.categories.join(' ').toLowerCase();
      return title.contains(q) ||
          prompt.contains(q) ||
          owner.contains(q) ||
          terms.contains(q) ||
          cats.contains(q);
    }).toList();
  }

  List<PromptFlagRecord> _promptFlagsForUser(String userId) {
    if (userId.isEmpty) return const [];
    return _promptFlags
        .where((pf) => pf.parentId == userId && pf.status != 'dismissed')
        .toList();
  }

  AccountFlagTier _flagTierForUser(Map<String, dynamic> user) {
    final userId = (user['id'] ?? '').toString();
    final isSuspended = user['is_suspended'] == true;
    final userStories = _storiesForUser(userId);
    final storyFlags = userStories.where(_isStoryActivelyFlagged).length;
    final openPromptCount = _promptFlagsForUser(userId).length;
    final profileBadCount = (user['bad_prompt_count'] as num?)?.toInt() ?? 0;
    final badPromptCount = math.max(openPromptCount, profileBadCount);
    final warningCycleStart = (user['warning_cycle_start'] as num?)?.toInt() ?? 0;
    final warningLimit = (user['warning_limit'] as num?)?.toInt() ?? 10;
    final suspensionCount = (user['suspension_count'] as num?)?.toInt() ?? 0;
    return evaluateAccountFlagTier(
      badPromptCount: badPromptCount,
      storyFlagCount: storyFlags,
      isSuspended: isSuspended,
      warningCycleStart: warningCycleStart,
      warningLimit: warningLimit,
      suspensionCount: suspensionCount,
    );
  }

  void _processIncomingFlagNotifications(AdminSnapshot snapshot) {
    String flagKey(PromptFlagRecord f) =>
        f.id.isNotEmpty ? f.id : '${f.parentId}|${f.createdAt.toIso8601String()}|${f.promptExcerpt}';
    String incKey(AdminIncident i) =>
        i.id.isNotEmpty ? i.id : '${i.stage}|${i.title}|${i.message}';

    AdminIncident buildPromptIncident(PromptFlagRecord pf, String who, AccountFlagTier tier) {
      final cleanReason = ContentModerator.stripTechnicalSafetyMetadata(pf.reason);
      final maskedPrompt = ContentModerator.maskBadWordsInText(
        pf.promptExcerpt,
        reason: cleanReason,
        customRules: _blockedKeywords,
      );
      final maskedReason = ContentModerator.maskBadWordsInText(
        cleanReason,
        reason: cleanReason,
        customRules: _blockedKeywords,
      );
      final reasonNote = maskedReason.trim().isNotEmpty ? ' (${maskedReason.trim()})' : '';
      return AdminIncident(
        id: 'pf_${flagKey(pf).hashCode}',
        stage: 'Prompt Safety Flag',
        severity: tier.totalFlags >= kSuspendThresholdFlags
            ? IssueSeverity.critical
            : IssueSeverity.warning,
        title: 'Bad Prompt Warning #${tier.badPromptCount} • ${tier.title}',
        message: '$who entered blocked prompt: "$maskedPrompt"$reasonNote',
        suggestion: '',
        timestamp: pf.createdAt,
      );
    }

    if (!_hasCompletedInitialLoad) {
      for (final pf in snapshot.promptFlags) {
        _knownPromptFlagIds.add(flagKey(pf));
      }
      for (final inc in snapshot.incidents.where((i) => isAllowedAdminNotificationStage(i.stage))) {
        _knownIncidentIds.add(incKey(inc));
      }
      for (final u in snapshot.users) {
        final uid = (u['id'] ?? '').toString();
        if (uid.isNotEmpty && u['is_deactivated'] == true) {
          _knownDeactivatedUserIds.add(uid);
        }
      }
      if (widget.gatewayOverride == null) {
        for (final pf in snapshot.promptFlags.where((p) => p.status != 'dismissed')) {
          final maskedExcerpt = ContentModerator.maskBadWordsInText(
            pf.promptExcerpt,
            reason: pf.reason,
            customRules: _blockedKeywords,
          );
          final alreadyInInbox = _incidentAlerts.any(
            (i) =>
                i.stage == 'Prompt Safety Flag' &&
                (i.message.contains(maskedExcerpt) || i.message.contains(pf.promptExcerpt)),
          );
          if (!alreadyInInbox) {
            final matchedUser = _allUsers.cast<Map<String, dynamic>?>().firstWhere(
                  (u) => (u?['id'] ?? '').toString() == pf.parentId,
                  orElse: () => null,
                );
            final who = pf.userEmail.isNotEmpty
                ? pf.userEmail
                : ((matchedUser?['email'] ?? '').toString().isNotEmpty
                    ? matchedUser!['email'].toString()
                    : 'UID ${pf.parentId}');
            final tier = matchedUser != null
                ? _flagTierForUser(matchedUser)
                : evaluateAccountFlagTier(badPromptCount: _promptFlagsForUser(pf.parentId).length);
            _incidentAlerts.insert(0, buildPromptIncident(pf, who, tier));
          }
        }
      }
      _hasCompletedInitialLoad = true;
      return;
    }

    final newPromptFlags = snapshot.promptFlags
        .where((pf) => pf.status != 'dismissed' && !_knownPromptFlagIds.contains(flagKey(pf)))
        .toList();
    for (final pf in snapshot.promptFlags) {
      _knownPromptFlagIds.add(flagKey(pf));
    }

    final newAllowedIncidents = snapshot.incidents
        .where(
          (inc) =>
              isAllowedAdminNotificationStage(inc.stage) &&
              !inc.acknowledged &&
              !_knownIncidentIds.contains(incKey(inc)),
        )
        .toList();
    for (final inc in snapshot.incidents.where((i) => isAllowedAdminNotificationStage(i.stage))) {
      _knownIncidentIds.add(incKey(inc));
    }

    // Detect live account deactivation transitions even if admin_incidents lagged
    final newlyDeactivatedUsers = <Map<String, dynamic>>[];
    for (final u in snapshot.users) {
      final uid = (u['id'] ?? '').toString();
      if (uid.isEmpty) continue;
      if (u['is_deactivated'] == true) {
        if (_knownDeactivatedUserIds.add(uid)) {
          newlyDeactivatedUsers.add(u);
        }
      } else {
        _knownDeactivatedUserIds.remove(uid);
      }
    }
    for (final u in newlyDeactivatedUsers) {
      final email = (u['email'] ?? 'Parent Account').toString();
      final alreadyListed = _incidentAlerts.any(
        (i) => i.stage == 'Account Deactivated' && i.message.contains(email) && !i.acknowledged,
      );
      if (!alreadyListed) {
        _incidentAlerts.insert(
          0,
          AdminIncident(
            id: 'deact_${(u['id'] ?? email).hashCode}_${DateTime.now().millisecondsSinceEpoch}',
            stage: 'Account Deactivated',
            severity: IssueSeverity.warning,
            title: 'Parent Account Deactivated',
            message: '$email deactivated (paused) their parent account.',
            suggestion: '',
          ),
        );
      }
    }

    if (newPromptFlags.isNotEmpty) {
      final latest = newPromptFlags.first;
      final matchedUser = _allUsers.cast<Map<String, dynamic>?>().firstWhere(
            (u) => (u?['id'] ?? '').toString() == latest.parentId,
            orElse: () => null,
          );
      final who = latest.userEmail.isNotEmpty
          ? latest.userEmail
          : ((matchedUser?['email'] ?? '').toString().isNotEmpty
              ? matchedUser!['email'].toString()
              : 'UID ${latest.parentId}');
      final tier = matchedUser != null
          ? _flagTierForUser(matchedUser)
          : evaluateAccountFlagTier(badPromptCount: _promptFlagsForUser(latest.parentId).length);

      final maskedExcerpt = ContentModerator.maskBadWordsInText(
        latest.promptExcerpt,
        reason: latest.reason,
        customRules: _blockedKeywords,
      );
      final maskedReason = ContentModerator.maskBadWordsInText(
        latest.reason,
        reason: latest.reason,
        customRules: _blockedKeywords,
      );

      // Ensure notification bell stays synchronized even if admin_incidents lagged
      final alreadyInInbox = _incidentAlerts.any(
        (i) =>
            i.stage == 'Prompt Safety Flag' &&
            (i.message.contains(maskedExcerpt) || i.message.contains(latest.promptExcerpt)) &&
            !i.acknowledged,
      );
      if (!alreadyInInbox) {
        _incidentAlerts.insert(0, buildPromptIncident(latest, who, tier));
      }

      if (mounted) {
        final toastTitle = 'Bad Prompt Warning #${tier.badPromptCount} • ${tier.title}';
        final toastMsg = '$who (${tier.shortBadge}): "$maskedExcerpt" ($maskedReason)';
        if (tier.totalFlags > kSuspendThresholdFlags) {
          CustomToast.showError(context, toastMsg, title: toastTitle);
        } else {
          CustomToast.showWarning(context, toastMsg, title: toastTitle);
        }
      }
    } else if (newAllowedIncidents.isNotEmpty && mounted) {
      final inc = newAllowedIncidents.first;
      if (inc.severity == IssueSeverity.critical) {
        CustomToast.showError(context, inc.message, title: inc.title);
      } else {
        CustomToast.showWarning(context, inc.message, title: inc.title);
      }
    } else if (newlyDeactivatedUsers.isNotEmpty && mounted) {
      final email = (newlyDeactivatedUsers.first['email'] ?? 'Parent Account').toString();
      CustomToast.showWarning(
        context,
        '$email paused their parent account.',
        title: 'Parent Account Deactivated',
      );
    }
  }

  List<Map<String, dynamic>> _storiesForUser(String userId) {
    if (userId.isEmpty) return const [];
    final childIds = _allChildren
        .where((c) => (c['parent_id'] ?? '').toString() == userId)
        .map((c) => (c['id'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toSet();
    return _recentStories.where((s) {
      final pid = (s['parent_id'] ?? s['user_id'] ?? '').toString();
      final cid = (s['child_id'] ?? '').toString();
      return pid == userId || (cid.isNotEmpty && childIds.contains(cid));
    }).toList();
  }

  String _resolveChildName(Map<String, dynamic> story) {
    final cid = (story['child_id'] ?? '').toString();
    if (cid.isNotEmpty) {
      for (final c in _allChildren) {
        if ((c['id'] ?? '').toString() == cid) {
          return (c['name'] ?? 'Child').toString();
        }
      }
    }
    return 'Explorer';
  }

  String _resolveParentId(Map<String, dynamic> story) {
    var parentId = (story['parent_id'] ?? story['user_id'] ?? '').toString();
    if (parentId.isEmpty) {
      final childId = (story['child_id'] ?? '').toString();
      if (childId.isNotEmpty) {
        for (final c in _allChildren) {
          if ((c['id'] ?? '').toString() == childId) {
            parentId = (c['parent_id'] ?? '').toString();
            break;
          }
        }
      }
    }
    return parentId;
  }

  String _resolveParentEmail(Map<String, dynamic> story) {
    final parentId = _resolveParentId(story);
    if (parentId.isNotEmpty) {
      for (final u in _allUsers) {
        if ((u['id'] ?? '').toString() == parentId) {
          return (u['email'] ?? 'Parent Account').toString();
        }
      }
      final shortId = parentId.length > 8 ? '${parentId.substring(0, 8)}...' : parentId;
      return 'UID $shortId';
    }
    return 'Unknown Account';
  }

  Future<void> _setStoryModerationStatus(Map<String, dynamic> story, String status) async {
    final storyId = (story['id'] ?? '').toString();
    if (storyId.isEmpty) return;

    setState(() {
      story['moderation_status'] = status;
      _rebuildModerationReports();
    });

    try {
      await _gateway.saveStoryModerationStatus(
        storyId: storyId,
        status: status,
        adminEmail: kAllowedAdminEmail,
      );
      if (mounted) {
        CustomToast.showSuccess(
          context,
          status == 'dismissed'
              ? 'Flag dismissed and saved to Supabase.'
              : 'Story moderation status updated ($status).',
        );
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showWarning(
          context,
          'Updated locally; run supabase_admin_setup.sql to persist across restarts ($e)',
        );
      }
    }
  }

  Future<void> _dismissStoryFlag(Map<String, dynamic> story) async {
    await _setStoryModerationStatus(story, 'dismissed');
  }

  Future<void> _toggleUserSuspension(Map<String, dynamic> user, bool suspend) async {
    final userId = (user['id'] ?? '').toString();
    if (userId.isEmpty) return;
    final email = (user['email'] ?? 'Parent Account').toString();

    final decision = await showSuspendUserDialog(
      context,
      email: email,
      suspend: suspend,
    );
    if (!decision.confirmed || !mounted) return;

    final openPromptCount = _promptFlagsForUser(userId).length;
    final profileBadCount = (user['bad_prompt_count'] as num?)?.toInt() ?? 0;
    final currentBadCount = math.max(openPromptCount, profileBadCount);
    final currentSuspCount = (user['suspension_count'] as num?)?.toInt() ?? 0;

    try {
      await _gateway.setUserSuspension(
        userId: userId,
        suspended: suspend,
        reason: decision.reason,
        currentBadPromptCount: currentBadCount,
        suspensionCount: currentSuspCount,
      );
      if (!mounted) return;
      final nowUtc = DateTime.now().toUtc();
      setState(() {
        user['is_suspended'] = suspend;
        user['suspended_reason'] = suspend ? decision.reason : null;
        if (suspend) {
          user['suspended_until'] = nowUtc.add(const Duration(days: 3)).toIso8601String();
          user['suspension_count'] = currentSuspCount + 1;
        } else {
          user['suspended_until'] = null;
          user['is_deactivated'] = false;
          user['deactivated_at'] = null;
          user['warning_cycle_start'] = currentBadCount;
          user['warning_limit'] = currentBadCount + 5;
        }
        _filterUsers(_userSearchQuery);
      });
      CustomToast.showSuccess(
        context,
        suspend
            ? '$email has been suspended for 3 days.'
            : '$email reactivated with 5 new warnings before re-suspension.',
      );
    } catch (e) {
      if (mounted) {
        CustomToast.showWarning(
          context,
          'Could not update suspension right now: ${CustomToast.friendlyError(e)}',
        );
      }
    }
  }

  Future<void> _deleteUserAccount(Map<String, dynamic> user) async {
    final userId = (user['id'] ?? '').toString();
    if (userId.isEmpty) return;
    final email = (user['email'] ?? 'Parent Account').toString();
    if (email.toLowerCase() == kAllowedAdminEmail) return;

    final confirmed = await showDeleteUserDialog(context, email: email);
    if (!confirmed || !mounted) return;

    try {
      await _gateway.deleteUserAccount(userId);
      if (!mounted) return;
      setState(() {
        final removedChildIds = _allChildren
            .where((c) => (c['parent_id'] ?? '').toString() == userId)
            .map((c) => (c['id'] ?? '').toString())
            .toSet();
        _allUsers = _allUsers.where((u) => (u['id'] ?? '').toString() != userId).toList();
        _allChildren = _allChildren.where((c) => (c['parent_id'] ?? '').toString() != userId).toList();
        _recentStories = _recentStories.where((s) {
          final pid = (s['parent_id'] ?? s['user_id'] ?? '').toString();
          final cid = (s['child_id'] ?? '').toString();
          return pid != userId && (cid.isEmpty || !removedChildIds.contains(cid));
        }).toList();
        _totalUsers = _allUsers.length;
        _totalChildren = _allChildren.length;
        _totalStories = _recentStories.length;
        _promptFlags = _promptFlags.where((f) => f.parentId != userId).toList();
        _rebuildModerationReports();
      });
      _filterUsers(_userSearchQuery);
      _recordBackgroundIncident(
        stage: 'Account Removed',
        severity: IssueSeverity.warning,
        title: 'User Account Removed',
        message: '$email and all associated child profiles & stories were removed.',
        suggestion: '',
      );
      CustomToast.showSuccess(
        context,
        '$email and all associated profiles/stories removed.',
      );
    } catch (e) {
      if (mounted) {
        CustomToast.showError(
          context,
          'Could not remove user account: ${CustomToast.friendlyError(e)}',
        );
      }
    }
  }

  Future<void> _addBlockedKeyword(String word, String severity) async {
    final normalized = word.trim().toLowerCase();
    if (normalized.isEmpty) return;
    if (_blockedKeywords.any((k) => k.word.toLowerCase() == normalized)) {
      CustomToast.showWarning(context, '"$normalized" is already in the blocked list.');
      return;
    }

    setState(() => _isKeywordBusy = true);
    try {
      final created = await _gateway.addBlockedKeyword(
        word: normalized,
        severity: severity,
        category: 'Custom Blocked Keyword',
        adminEmail: kAllowedAdminEmail,
      );
      if (!mounted) return;
      setState(() {
        _blockedKeywords = [created, ..._blockedKeywords];
        _rebuildModerationReports();
      });
      CustomToast.showSuccess(context, 'Blocked keyword "$normalized" saved ($severity).');
    } catch (e) {
      if (mounted) {
        CustomToast.showWarning(
          context,
          'Failed saving blocked keyword to Supabase: $e',
        );
      }
    } finally {
      if (mounted) setState(() => _isKeywordBusy = false);
    }
  }

  Future<void> _toggleBlockedKeyword(BlockedKeywordRule rule, bool isActive) async {
    setState(() => _isKeywordBusy = true);
    try {
      await _gateway.toggleBlockedKeyword(id: rule.id, isActive: isActive);
      if (!mounted) return;
      setState(() {
        _blockedKeywords = _blockedKeywords
            .map((k) => k.id == rule.id ? k.copyWith(isActive: isActive) : k)
            .toList();
        _rebuildModerationReports();
      });
    } catch (e) {
      if (mounted) {
        CustomToast.showWarning(context, 'Could not update keyword rule: $e');
      }
    } finally {
      if (mounted) setState(() => _isKeywordBusy = false);
    }
  }

  Future<void> _deleteBlockedKeyword(BlockedKeywordRule rule) async {
    setState(() => _isKeywordBusy = true);
    try {
      await _gateway.deleteBlockedKeyword(rule.id);
      if (!mounted) return;
      setState(() {
        _blockedKeywords = _blockedKeywords.where((k) => k.id != rule.id).toList();
        _rebuildModerationReports();
      });
      CustomToast.showSuccess(context, 'Removed "${rule.word}" from blocked list.');
    } catch (e) {
      if (mounted) {
        CustomToast.showWarning(context, 'Could not remove keyword rule: $e');
      }
    } finally {
      if (mounted) setState(() => _isKeywordBusy = false);
    }
  }

  void _filterUsers(String query) {
    setState(() {
      _userSearchQuery = query.toLowerCase().trim();
      if (_userSearchQuery.isEmpty) {
        _filteredUsers = List.from(_allUsers);
      } else {
        _filteredUsers = _allUsers.where((u) {
          final email = (u['email'] ?? '').toString().toLowerCase();
          final id = (u['id'] ?? '').toString().toLowerCase();
          return email.contains(_userSearchQuery) || id.contains(_userSearchQuery);
        }).toList();
      }
    });
  }
  String _userSearchQuery = '';

  void _filterFlaggedStories(String query) {
    setState(() {
      _flagSearchQuery = query;
      _applyFlagFilters();
    });
  }

  String _formatCount(int n) {
    final str = n.abs().toString();
    final buf = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) buf.write(',');
      buf.write(str[i]);
    }
    return n < 0 ? '-$buf' : buf.toString();
  }

  String _shortVoiceName(String voiceId) {
    final formatted = formatNarratorVoiceLabel(voiceId);
    if (formatted.contains(' — ')) {
      return formatted.split(' — ').first.trim();
    }
    final clean = voiceId.trim();
    final parts = clean.split('-');
    if (parts.length >= 3) {
      return parts.last.replaceAll('Neural', '').trim();
    }
    return clean;
  }

  void _refreshTrackedUsageMetrics() {
    if (_apiServices.isEmpty) return;

    int coverImages = 0;
    int sceneImages = 0;
    int illustratedStories = 0;
    int totalScenes = 0;
    int totalOpenAiChars = 0;
    int totalAzureChars = 0;
    int voicedStories = 0;
    int voicedScenes = 0;
    int refinedWords = 0;
    int langGraphRuns = 0;
    int directCloudRuns = 0;
    final distinctVoices = <String>{};

    for (final s in _recentStories) {
      final parsed = AdminTelemetryCalculator.decodeStoryContent(s['content']);
      final breakdown = extractStoryBreakdown(s, parsed);
      final storyScenes = math.max(1, breakdown.totalSceneCount);
      totalScenes += storyScenes;

      int storyChars = 0;
      if (parsed != null) {
        final introPages = parsed['introduction_pages'];
        if (introPages is List && introPages.isNotEmpty) {
          for (final p in introPages) {
            final text = p is Map
                ? (p['page_text'] ?? p['text'] ?? '').toString().trim()
                : p.toString().trim();
            storyChars += text.length;
          }
        } else {
          storyChars += (parsed['introduction'] ?? '').toString().trim().length;
        }
        for (final branch in breakdown.branches) {
          for (final sceneText in branch.sceneTexts) {
            storyChars += sceneText.length;
          }
        }
        storyChars += (parsed['conclusion'] ?? '').toString().trim().length;

        final audit = parsed['audit_summary'];
        if (audit is Map) {
          final words = audit['words_simplified'];
          if (words is List) refinedWords += words.length;
          final orch = (audit['orchestration'] ?? '').toString().toLowerCase();
          final source = (s['generation_source'] ?? '').toString().toLowerCase();
          if (source.contains('langgraph') || orch.contains('langgraph')) {
            langGraphRuns++;
          } else {
            directCloudRuns++;
          }
        } else {
          final source = (s['generation_source'] ?? '').toString().toLowerCase();
          if (source.contains('langgraph')) {
            langGraphRuns++;
          } else {
            directCloudRuns++;
          }
        }
      } else {
        directCloudRuns++;
      }
      totalOpenAiChars += storyChars;

      // Artwork counts (Modal FLUX.1)
      final cover = (s['cover_image'] ?? '').toString().trim();
      final pageImgs = extractStoryPageImages(s).length;
      if (cover.isNotEmpty) coverImages++;
      sceneImages += pageImgs;
      if (cover.isNotEmpty || pageImgs > 0) illustratedStories++;

      // Voice cast & narration character counts (Azure Cognitive TTS)
      final voiceCast = extractStoryVoiceCast(s, parsed);
      final storyVoices = <String>{};
      final narrator = (voiceCast['narrator_voice'] ?? '').toString().trim();
      if (narrator.isNotEmpty) storyVoices.add(_shortVoiceName(narrator));
      final charVoices = voiceCast['characters'];
      if (charVoices is Map) {
        for (final val in charVoices.values) {
          final v = val?.toString().trim() ?? '';
          if (v.isNotEmpty) storyVoices.add(_shortVoiceName(v));
        }
      }
      if (storyVoices.isNotEmpty) {
        distinctVoices.addAll(storyVoices);
        voicedStories++;
        voicedScenes += storyScenes;
        totalAzureChars += storyChars;
      }
    }

    final totalArtwork = coverImages + sceneImages;
    final totalDbRecords = _totalUsers + _totalChildren + _totalStories;
    final voiceList = distinctVoices.toList()..sort();

    _apiServices['openai']
      ?..usageMetric =
          '$_totalStories stories • $totalScenes scenes • ${_formatCount(totalOpenAiChars)} chars'
      ..usageBreakdown = [
        (label: 'Stories Generated', value: _formatCount(_totalStories)),
        (label: 'Scenes Written', value: _formatCount(totalScenes)),
        (label: 'Characters Generated', value: _formatCount(totalOpenAiChars)),
        (label: 'Words Refined', value: _formatCount(refinedWords)),
      ]
      ..usageTags = const [];

    _apiServices['azure']
      ?..usageMetric =
          '${voiceList.length} voices • ${_formatCount(totalAzureChars)} chars used'
      ..usageBreakdown = [
        (label: 'Characters Used', value: _formatCount(totalAzureChars)),
        (label: 'Voices Used', value: _formatCount(voiceList.length)),
        (label: 'Stories Voiced', value: _formatCount(voicedStories)),
        (label: 'Narrated Scenes', value: _formatCount(voicedScenes)),
      ]
      ..usageTags = voiceList;

    _apiServices['modal']
      ?..usageMetric =
          '$totalArtwork artwork • $coverImages covers • $sceneImages scenes'
      ..usageBreakdown = [
        (label: 'Total Artwork', value: _formatCount(totalArtwork)),
        (label: 'Story Covers', value: _formatCount(coverImages)),
        (label: 'Scene Artwork', value: _formatCount(sceneImages)),
        (label: 'Illustrated Stories', value: _formatCount(illustratedStories)),
      ]
      ..usageTags = const [];

    _apiServices['supabase']
      ?..usageMetric =
          '$_totalUsers parents • $_totalChildren kids • $_totalStories stories'
      ..usageBreakdown = [
        (label: 'Total Records', value: _formatCount(totalDbRecords)),
        (label: 'Parent Accounts', value: _formatCount(_totalUsers)),
        (label: 'Child Profiles', value: _formatCount(_totalChildren)),
        (label: 'Stories Stored', value: _formatCount(_totalStories)),
      ]
      ..usageTags = const [];

    _apiServices['backend']
      ?..usageMetric =
          '$langGraphRuns LangGraph runs • $directCloudRuns direct cloud'
      ..usageBreakdown = [
        (label: 'LangGraph Runs', value: _formatCount(langGraphRuns)),
        (label: 'Direct Cloud Runs', value: _formatCount(directCloudRuns)),
        (label: 'Total Stories', value: _formatCount(_totalStories)),
        (
          label: 'Pipeline Mode',
          value: langGraphRuns > 0 ? 'LangGraph' : 'Direct API',
        ),
      ]
      ..usageTags = const [];
  }

  Future<void> _pingAllApis() async {
    if (_isPingingApis) return;
    setState(() => _isPingingApis = true);
    _refreshTrackedUsageMetrics();

    await Future.wait([
      _pingSupabase(),
      _pingOpenAi(),
      _pingAzureTts(),
      _pingModalFlux(),
      _pingBackend(),
    ]);

    if (mounted) setState(() => _isPingingApis = false);
  }

  bool _looksLikeSupabaseSleep(int statusCode, String bodyOrError) {
    final lower = bodyOrError.toLowerCase();
    return statusCode == 540 ||
        statusCode == 503 ||
        statusCode == 520 ||
        statusCode == 521 ||
        statusCode == 522 ||
        statusCode == 524 ||
        lower.contains('paused') ||
        lower.contains('inactive') ||
        lower.contains('sleeping') ||
        lower.contains('project is paused');
  }

  Future<void> _pingSupabase() async {
    final service = _apiServices['supabase']!;
    setState(() => service.isTesting = true);
    final sw = Stopwatch()..start();
    try {
      String bearer = kSupabaseAnonKey;
      try {
        final token = Supabase.instance.client.auth.currentSession?.accessToken;
        if (token != null && token.isNotEmpty) {
          bearer = token;
        }
      } catch (_) {}

      final res = await _httpClient.get(
        Uri.parse('$kSupabaseUrl/rest/v1/stories?select=id&limit=1'),
        headers: {
          'apikey': kSupabaseAnonKey,
          'Authorization': 'Bearer $bearer',
        },
      ).timeout(const Duration(seconds: 8));

      sw.stop();
      service.latencyMs = sw.elapsedMilliseconds;

      if (res.statusCode >= 200 && res.statusCode < 300) {
        service.isOnline = true;
        if (service.latencyMs >= 2500) {
          service.healthState = 'waking';
          service.statusText = 'Slow / Waking Up';
          service.creditSummary = 'Free Tier Active • High Latency (${service.latencyMs}ms)';
          service.issueNote =
              'Supabase responded slowly (${service.latencyMs}ms) — project may be waking up from idle.';
          service.details = 'PostgREST succeeded with elevated cold-wake latency.';
        } else {
          service.healthState = 'online';
          service.statusText = 'Active & Healthy';
          service.creditSummary = 'Supabase Free Tier • DB & Auth Live';
          service.issueNote = null;
          service.details = 'PostgreSQL Query HTTP ${res.statusCode} • RLS & SSL Active';
        }
      } else if (_looksLikeSupabaseSleep(res.statusCode, res.body)) {
        service.isOnline = false;
        service.healthState = 'sleeping';
        service.statusText = 'Asleep / Paused';
        service.creditSummary = 'Project Paused (Free-Tier Sleep)';
        service.issueNote =
            'Supabase project appears asleep or paused (HTTP ${res.statusCode}). Restore it in Supabase Dashboard to bring user sync back online.';
        service.details = 'HTTP ${res.statusCode}: ${res.body.substring(0, math.min(120, res.body.length))}';
      } else {
        service.isOnline = false;
        service.healthState = 'degraded';
        service.statusText = 'HTTP ${res.statusCode}';
        service.creditSummary = 'Error HTTP ${res.statusCode}';
        service.issueNote = 'Supabase returned HTTP ${res.statusCode}. Check RLS permissions or API status.';
        service.details = res.body.substring(0, math.min(120, res.body.length));
      }
    } on TimeoutException catch (e) {
      sw.stop();
      service.isOnline = false;
      service.latencyMs = sw.elapsedMilliseconds;
      service.healthState = 'sleeping';
      service.statusText = 'Timed Out (Sleeping?)';
      service.creditSummary = 'Unresponsive (>8s Timeout)';
      service.issueNote =
          'Supabase timed out after 8s — project may be paused/asleep or device has no internet.';
      service.details = e.toString();
    } catch (e) {
      sw.stop();
      service.isOnline = false;
      service.latencyMs = sw.elapsedMilliseconds;
      final asleep = _looksLikeSupabaseSleep(0, e.toString());
      service.healthState = asleep ? 'sleeping' : 'offline';
      service.statusText = asleep ? 'Asleep / Paused' : 'Unreachable';
      service.creditSummary = asleep ? 'Project Paused (Idle)' : 'Connection Failed';
      service.issueNote = asleep
          ? 'Supabase database is asleep or paused ($e). Restore it in Supabase Dashboard.'
          : 'Could not reach Supabase: $e';
      service.details = e.toString();
    } finally {
      service.lastChecked = DateTime.now();
      service.isTesting = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _pingOpenAi() async {
    final service = _apiServices['openai']!;
    setState(() => service.isTesting = true);
    final sw = Stopwatch()..start();
    try {
      final apiKey = ApiConfig.openAiApiKey;
      final res = await _httpClient.get(
        Uri.parse('https://api.openai.com/v1/models'),
        headers: {'Authorization': 'Bearer $apiKey'},
      ).timeout(const Duration(seconds: 6));

      sw.stop();
      service.latencyMs = sw.elapsedMilliseconds;

      if (res.statusCode == 200) {
        service.isOnline = true;
        service.healthState = 'online';
        service.statusText = 'Active';

        // Check Organization Costs API when permitted by key scope
        String creditInfo = 'Verified Active Key';
        try {
          final now = DateTime.now().toUtc();
          final monthStart = DateTime.utc(now.year, now.month, 1).millisecondsSinceEpoch ~/ 1000;
          final costRes = await _httpClient.get(
            Uri.parse('https://api.openai.com/v1/organization/costs?start_time=$monthStart&limit=31'),
            headers: {'Authorization': 'Bearer $apiKey'},
          ).timeout(const Duration(seconds: 4));
          if (costRes.statusCode == 200) {
            final decoded = jsonDecode(costRes.body);
            double totalUsd = 0.0;
            if (decoded is Map && decoded['data'] is List) {
              for (final bucket in (decoded['data'] as List)) {
                if (bucket is Map && bucket['results'] is List) {
                  for (final r in (bucket['results'] as List)) {
                    if (r is Map && r['amount'] is Map) {
                      final val = r['amount']['value'];
                      if (val is num) totalUsd += val.toDouble();
                    }
                  }
                }
              }
            }
            creditInfo = 'MTD Spend: \$${totalUsd.toStringAsFixed(2)} USD • Live API';
          }
        } catch (_) {}

        service.creditSummary = creditInfo;
        service.issueNote = null;
        service.details = '';
      } else if (res.statusCode == 429) {
        service.isOnline = false;
        service.healthState = 'degraded';
        service.statusText = 'Credits Exhausted';
        service.creditSummary = 'HTTP 429 • Insufficient Quota / Rate Limit';
        service.issueNote = 'OpenAI returned HTTP 429 (quota/credits exhausted). Top up credits in platform.openai.com.';
        service.details = res.body.substring(0, math.min(120, res.body.length));
      } else {
        service.isOnline = false;
        service.healthState = 'offline';
        service.statusText = 'HTTP ${res.statusCode}';
        service.creditSummary = res.statusCode == 401 ? 'API Key Rejected (401)' : 'Error HTTP ${res.statusCode}';
        service.issueNote = 'OpenAI probe failed with HTTP ${res.statusCode}.';
        service.details = res.body.substring(0, math.min(120, res.body.length));
      }
    } catch (e) {
      sw.stop();
      service.isOnline = false;
      service.latencyMs = sw.elapsedMilliseconds;
      service.healthState = 'offline';
      service.statusText = 'Offline';
      service.creditSummary = 'Probe Unreachable';
      service.issueNote = 'OpenAI health check failed: $e';
      service.details = e.toString();
    } finally {
      service.lastChecked = DateTime.now();
      service.isTesting = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _pingAzureTts() async {
    final service = _apiServices['azure']!;
    setState(() => service.isTesting = true);
    final sw = Stopwatch()..start();
    try {
      final region = ApiConfig.azureTtsRegion;
      final key = ApiConfig.azureTtsKey;
      final url = 'https://$region.api.cognitive.microsoft.com/sts/v1.0/issueToken';

      final res = await _httpClient.post(
        Uri.parse(url),
        headers: {
          'Ocp-Apim-Subscription-Key': key,
          'Content-Length': '0',
        },
      ).timeout(const Duration(seconds: 6));

      sw.stop();
      service.latencyMs = sw.elapsedMilliseconds;

      if (res.statusCode == 200) {
        service.isOnline = true;
        service.healthState = 'online';
        service.statusText = 'Online';
        service.creditSummary = 'Token Active • F0 Free (500K chars/mo) / PayG';
        service.issueNote = null;
        service.details = 'Region: $region • Auth Token Issued (${res.body.length} bytes)';
      } else if (res.statusCode == 429) {
        service.isOnline = false;
        service.healthState = 'degraded';
        service.statusText = 'Quota Exhausted';
        service.creditSummary = 'HTTP 429 • Azure TTS Quota Reached';
        service.issueNote = 'Azure Speech TTS quota exceeded (HTTP 429). Upgrade tier or check quota in Azure Portal.';
        service.details = 'HTTP 429 Quota Limit';
      } else {
        service.isOnline = false;
        service.healthState = 'offline';
        service.statusText = 'HTTP ${res.statusCode}';
        service.creditSummary = 'Auth Error (HTTP ${res.statusCode})';
        service.issueNote = 'Azure TTS token probe returned HTTP ${res.statusCode}.';
        service.details = 'HTTP ${res.statusCode}';
      }
    } catch (e) {
      sw.stop();
      service.isOnline = false;
      service.latencyMs = sw.elapsedMilliseconds;
      service.healthState = 'offline';
      service.statusText = 'Unreachable';
      service.creditSummary = 'Token Check Failed';
      service.issueNote = 'Azure TTS endpoint unreachable: $e';
      service.details = e.toString();
    } finally {
      service.lastChecked = DateTime.now();
      service.isTesting = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _pingModalFlux() async {
    final service = _apiServices['modal']!;
    setState(() => service.isTesting = true);
    final sw = Stopwatch()..start();
    try {
      final res = await _httpClient
          .get(Uri.parse('${ApiConfig.fluxBaseUrl}/health'))
          .timeout(const Duration(seconds: 10));
      sw.stop();
      service.latencyMs = sw.elapsedMilliseconds;

      if (res.statusCode == 200) {
        String gpu = 'A100';
        String model = 'FLUX.1-schnell';
        try {
          final parsed = jsonDecode(res.body);
          if (parsed is Map) {
            gpu = (parsed['gpu'] ?? gpu).toString();
            model = (parsed['model'] ?? model).toString();
          }
        } catch (_) {}

        service.isOnline = true;
        service.healthState = service.latencyMs > 3000 ? 'waking' : 'online';
        service.statusText = service.latencyMs > 3000 ? 'Cold-Started ($gpu)' : 'Online ($gpu)';
        service.creditSummary = 'Modal Starter (\$30/mo free credits) • GPU: $gpu';
        service.issueNote = service.latencyMs > 4000
            ? 'Modal GPU container cold-started in ${service.latencyMs}ms.'
            : null;
        service.details = 'Model: $model • Live /health Verified (HTTP 200)';
      } else if (res.statusCode == 402 || res.statusCode == 429) {
        service.isOnline = false;
        service.healthState = 'degraded';
        service.statusText = 'Credits Depleted';
        service.creditSummary = 'HTTP ${res.statusCode} • Modal Billing/Quota Limit';
        service.issueNote = 'Modal FLUX GPU returned HTTP ${res.statusCode} (compute credits depleted).';
        service.details = 'HTTP ${res.statusCode}';
      } else {
        service.isOnline = false;
        service.healthState = 'degraded';
        service.statusText = 'HTTP ${res.statusCode}';
        service.creditSummary = 'Endpoint Error (HTTP ${res.statusCode})';
        service.issueNote = 'Modal FLUX /health returned HTTP ${res.statusCode}.';
        service.details = res.body.substring(0, math.min(100, res.body.length));
      }
    } catch (e) {
      sw.stop();
      service.isOnline = false;
      service.latencyMs = sw.elapsedMilliseconds;
      service.healthState = 'offline';
      service.statusText = 'Offline / Timeout';
      service.creditSummary = 'GPU Scaled Down / Timeout';
      service.issueNote = 'Modal FLUX GPU did not respond within 10s ($e).';
      service.details = e.toString();
    } finally {
      service.lastChecked = DateTime.now();
      service.isTesting = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _pingBackend() async {
    final service = _apiServices['backend']!;
    setState(() => service.isTesting = true);
    final sw = Stopwatch()..start();
    try {
      final res = await _httpClient
          .get(Uri.parse(ApiConfig.healthUrl))
          .timeout(const Duration(seconds: 3));
      sw.stop();
      service.latencyMs = sw.elapsedMilliseconds;

      if (res.statusCode == 200) {
        String version = '2.0.0';
        bool hasOpenAi = true;
        bool hasSupabase = true;
        try {
          final parsed = jsonDecode(res.body);
          if (parsed is Map) {
            version = (parsed['version'] ?? version).toString();
            hasOpenAi = parsed['openai_configured'] == true;
            hasSupabase = parsed['supabase_configured'] == true;
          }
        } catch (_) {}

        service.isOnline = true;
        service.healthState = 'online';
        service.statusText = 'Active (v$version)';
        service.creditSummary = 'Self-Hosted FastAPI • Env OpenAI: ${hasOpenAi ? 'OK' : 'Missing'}';
        service.issueNote = (!hasOpenAi || !hasSupabase)
            ? 'Backend running cleanly, but check .env keys (OpenAI/Supabase).'
            : null;
        service.details = 'FastAPI v$version • 7-Node LangGraph Pipeline Healthy';
      } else {
        service.isOnline = false;
        service.healthState = 'degraded';
        service.statusText = 'HTTP ${res.statusCode}';
        service.creditSummary = 'Server Error (HTTP ${res.statusCode})';
        service.issueNote = 'FastAPI backend responded HTTP ${res.statusCode}.';
        service.details = 'Local server returned unexpected status.';
      }
    } catch (e) {
      sw.stop();
      service.isOnline = false;
      service.latencyMs = 0;
      service.healthState = 'offline';
      service.statusText = 'Local Offline (Fallback)';
      service.creditSummary = 'Self-Hosted Dormant • Direct Cloud Active';
      service.issueNote = null;
      service.details = 'Local FastAPI server not started on ${ApiConfig.baseUrl}';
    } finally {
      service.lastChecked = DateTime.now();
      service.isTesting = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
    if (mounted) {
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          pageBuilder: (context, anim, secAnim) => const AdminLoginScreen(),
          transitionsBuilder: (context, anim, secAnim, child) {
            return FadeTransition(opacity: anim, child: child);
          },
          transitionDuration: const Duration(milliseconds: 400),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width >= 960;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF5F2FF),
      drawerScrimColor: const Color(0xFF1E1038).withValues(alpha: 0.35),
      drawer: Drawer(
        width: 286,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
        ),
        child: SafeArea(child: _buildNavigationDrawerContent()),
      ),
      bottomNavigationBar: isDesktop ? null : _buildMobileBottomNav(),
      body: Stack(
        children: [
          const Positioned.fill(child: AuroraMeshBackdrop()),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                _buildTopBar(isDesktop, size.width),
                Expanded(
                  child: _isLoading
                      ? _buildLoadingState()
                      : Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: isDesktop ? 26.0 : 12.0,
                            vertical: isDesktop ? 16.0 : 10.0,
                          ),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            switchInCurve: Curves.easeOutCubic,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.015),
                                  end: Offset.zero,
                                ).animate(anim),
                                child: child,
                              ),
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: (kIsWeb && size.width > 1440) ? 1440 : double.infinity,
                                ),
                                child: KeyedSubtree(
                                  key: ValueKey(_selectedTab),
                                  child: _buildActiveTabContent(),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _activeTabSubtitle() {
    switch (_selectedTab) {
      case 'API Health':
        return 'Service status & roundtrip latency';
      case 'Agentic Pipeline':
        return '7-node LangGraph + Zipf/T5/Emotion';
      case 'Stories':
        return 'All generated stories, covers & prompts';
      case 'Users & Children':
        return 'Accounts, stories & suspension controls';
      case 'Safety & Moderation':
        return 'Flagged content & blocked keywords';
      case 'Overview':
      default:
        return 'Live telemetry, quota & safety';
    }
  }

  // Clean, Breathable Top Header Bar
  Widget _buildTopBar(bool isDesktop, double screenWidth) {
    final hasFlags = _flaggedStories.isNotEmpty;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          height: isDesktop ? 70 : 58,
          padding: EdgeInsets.symmetric(horizontal: isDesktop ? 24.0 : 12.0),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            border: const Border(bottom: BorderSide(color: Color(0xFFDDD6FE))),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: (kIsWeb && screenWidth > 1440) ? 1440 : double.infinity,
              ),
              child: Row(
            children: [
              // Clean borderless Drawer Toggle + Section Title
              Expanded(
                child: Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        IconButton(
                          tooltip: 'Open Menu',
                          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                          icon: const Icons8Icon(
                            assetPath: 'assets/images/icons8-fluency-menu.png',
                            fallback: Icons.menu_rounded,
                            size: 21,
                          ),
                        ),
                        if (hasFlags)
                          Positioned(
                            right: 6,
                            top: 7,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Colors.redAccent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: child),
                        child: Column(
                          key: ValueKey(_selectedTab),
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedTab,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.spaceGrotesk(
                                fontSize: isDesktop ? 19 : 17,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF1E1038),
                                letterSpacing: -0.2,
                                height: 1.1,
                              ),
                            ),
                            if (isDesktop)
                              Text(
                                _activeTabSubtitle(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: const Color(0xFF64748B)),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Spacious Right Controls
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isDesktop) ...[
                    ElevatedButton.icon(
                      onPressed: _isPingingApis ? null : _pingAllApis,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF7C3AED),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                      ),
                      icon: _isPingingApis
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Icons8Icon(
                              assetPath: 'assets/images/icons8-fluency-network.png',
                              fallback: Icons.network_check_rounded,
                              size: 16,
                            ),
                      label: Text(
                        _isPingingApis ? 'Pinging...' : 'Ping APIs',
                        style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 12.5),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Refresh Data',
                      onPressed: () {
                        _fetchAdminData();
                        _pingAllApis();
                      },
                      icon: const Icons8Icon(
                        assetPath: 'assets/images/icons8-fluency-refresh.png',
                        fallback: Icons.refresh_rounded,
                        size: 19,
                      ),
                    ),
                    _buildAlertBellButton(),
                    IconButton(
                      tooltip: 'Sign Out',
                      onPressed: _signOut,
                      icon: const Icons8Icon(
                        assetPath: 'assets/images/icons8-fluency-logout.png',
                        fallback: Icons.logout_rounded,
                        size: 19,
                      ),
                    ),
                  ] else ...[
                    _buildAlertBellButton(compact: true),
                    IconButton(
                      tooltip: 'Refresh',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                      icon: _isPingingApis
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(color: Color(0xFF6D28D9), strokeWidth: 2),
                            )
                          : const Icons8Icon(
                              assetPath: 'assets/images/icons8-fluency-refresh.png',
                              fallback: Icons.refresh_rounded,
                              size: 20,
                            ),
                      onPressed: () {
                        _fetchAdminData();
                        _pingAllApis();
                      },
                    ),
                  ],
                ],
              ),
            ],
          ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavigationDrawerContent() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 18, 12, 18),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1A152F),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.all(4),
                            child: Image.asset(
                              'assets/images/storynest_admin_mark.png',
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) => const Icon(Icons.shield_rounded, color: Color(0xFFC084FC), size: 22),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'StoryNest',
                                  style: GoogleFonts.spaceGrotesk(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF1E1038),
                                    height: 1.1,
                                  ),
                                ),
                                Text(
                                  'Admin App',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    color: const Color(0xFF64748B),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close Drawer',
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icons8Icon(
                              assetPath: 'assets/images/icons8-fluency-close.png',
                              fallback: Icons.close_rounded,
                              size: 18,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const Divider(color: Color(0xFFDDD6FE), height: 1),
                    const SizedBox(height: 14),

                    _buildSidebarItem('Overview', 'assets/images/icons8-dashboard-96.png', Icons.dashboard_rounded, 'Telemetry & quota'),
                    _buildSidebarItem('API Health', 'assets/images/icons8-heartbeat-96.png', Icons.bolt_rounded, 'Service status & latency'),
                    _buildSidebarItem('Agentic Pipeline', 'assets/images/icons8-workflow-96.png', Icons.account_tree_rounded, 'LangGraph DAG'),
                    _buildSidebarItem('Stories', 'assets/images/icons8-story-audit-96.png', Icons.auto_stories_rounded, 'All stories browser'),
                    _buildSidebarItem('Users & Children', 'assets/images/icons8-users-96.png', Icons.people_alt_rounded, 'Accounts & controls'),

                    const Spacer(),

                    Padding(
                      padding: const EdgeInsets.all(14.0),
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          _signOut();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFEF2F2),
                          foregroundColor: const Color(0xFFDC2626),
                          side: BorderSide(color: const Color(0xFFDC2626).withValues(alpha: 0.45)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        icon: const Icons8Icon(
                          assetPath: 'assets/images/icons8-fluency-logout.png',
                          fallback: Icons.logout_rounded,
                          size: 18,
                        ),
                        label: Text('Sign Out', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 13)),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSidebarItem(String title, String imageAsset, IconData fallbackIcon, String subtitle, {int badgeCount = 0}) {
    final isSelected = _selectedTab == title;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 3.0),
      child: InkWell(
        onTap: () {
          setState(() => _selectedTab = title);
          if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
            Navigator.of(context).pop();
          }
        },
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(
                    colors: [
                      const Color(0xFF8B5CF6).withValues(alpha: 0.9),
                      const Color(0xFF4F46E5).withValues(alpha: 0.85),
                    ],
                  )
                : null,
            color: isSelected ? null : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: isSelected
                ? Border.all(color: Colors.white.withValues(alpha: 0.22))
                : Border.all(color: Colors.transparent),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.28),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 3.5,
                height: isSelected ? 22 : 0,
                margin: EdgeInsets.only(right: isSelected ? 10 : 0),
                decoration: BoxDecoration(
                  color: const Color(0xFF22D3EE),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              AnimatedScale(
                scale: isSelected ? 1.12 : 0.96,
                duration: const Duration(milliseconds: 220),
                child: Opacity(
                  opacity: isSelected ? 1.0 : 0.78,
                  child: Image.asset(
                    imageAsset,
                    width: 22,
                    height: 22,
                    errorBuilder: (context, error, stackTrace) => Icon(
                      fallbackIcon,
                      color: isSelected ? Colors.white : const Color(0xFF64748B),
                      size: 20,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 15,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                        color: isSelected ? Colors.white : const Color(0xFF1E293B),
                        height: 1.1,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10.5,
                        color: isSelected ? Colors.white.withValues(alpha: 0.85) : const Color(0xFF64748B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (badgeCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.redAccent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: GoogleFonts.jetBrainsMono(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }



  Widget _buildMobileBottomNav() {
    final navItems = <Map<String, dynamic>>[
      {'tab': 'Overview', 'label': 'Home', 'icon': 'assets/images/icons8-dashboard-96.png', 'fallback': Icons.dashboard_rounded},
      {'tab': 'API Health', 'label': 'Health', 'icon': 'assets/images/icons8-heartbeat-96.png', 'fallback': Icons.bolt_rounded},
      {'tab': 'Agentic Pipeline', 'label': 'Pipeline', 'icon': 'assets/images/icons8-workflow-96.png', 'fallback': Icons.account_tree_rounded},
      {'tab': 'Stories', 'label': 'Stories', 'icon': 'assets/images/icons8-story-audit-96.png', 'fallback': Icons.auto_stories_rounded},
      {'tab': 'Users & Children', 'label': 'Users', 'icon': 'assets/images/icons8-users-96.png', 'fallback': Icons.people_alt_rounded},
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        border: const Border(top: BorderSide(color: Color(0xFFDDD6FE))),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E1038).withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: navItems.map((item) {
              final tab = item['tab'] as String;
              final label = item['label'] as String;
              final isSelected = _selectedTab == tab;
              final badge = tab == 'Safety & Moderation' ? _flaggedStories.length : 0;

              return Expanded(
                child: InkWell(
                  onTap: () => setState(() => _selectedTab = tab),
                  borderRadius: BorderRadius.circular(12),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF6D28D9).withValues(alpha: 0.12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Opacity(
                              opacity: isSelected ? 1.0 : 0.65,
                              child: Image.asset(
                                item['icon'] as String,
                                width: 20,
                                height: 20,
                                errorBuilder: (c, e, s) => Icon(
                                  item['fallback'] as IconData,
                                  size: 20,
                                  color: isSelected ? const Color(0xFF6D28D9) : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                            if (badge > 0)
                              Positioned(
                                right: -6,
                                top: -3,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: Colors.redAccent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '$badge',
                                    style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 9.5,
                            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                            color: isSelected ? const Color(0xFF6D28D9) : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveTabContent() {
    switch (_selectedTab) {
      case 'API Health':
        return _buildApiHealthTab();
      case 'Agentic Pipeline':
        return _buildAgenticPipelineTab();
      case 'Stories':
        return StoriesCatalogTab(
          users: _allUsers,
          children: _allChildren,
          stories: _recentStories,
          moderationReports: _moderationReports,
          selectedUserId: _selectedStoriesUserId,
          onSelectedUserChanged: (uid) => setState(() => _selectedStoriesUserId = uid),
          resolveParentId: _resolveParentId,
          resolveParentEmail: _resolveParentEmail,
          resolveChildName: _resolveChildName,
          onInspectStory: _viewStoryAuditDialog,
        );
      case 'Users & Children':
        return _buildUsersAndChildrenTab();
      case 'Safety & Moderation':
        return _buildSafetyModerationTab();
      case 'Overview':
      default:
        return _buildOverviewTab();
    }
  }

  Widget _buildOverviewTab() {
    final analytics = AdminTelemetryCalculator.summarize(
      stories: _recentStories,
      moderationReports: _moderationReports,
    );

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_hasAppHealthWarning()) ...[
            _buildAppHealthDiagnosticBanner(compact: true),
            const SizedBox(height: 16),
          ],
          _buildKpiMetricsGrid(analytics),
          const SizedBox(height: 16),
          _buildDailyUsageChartCard(analytics),
          const SizedBox(height: 16),
          _buildConnectedUsersSummarySection(),
        ],
      ),
    );
  }

  Widget _buildDailyUsageChartCard(UsageAnalyticsSummary summary) {
    final maxBucket = summary.dailyBuckets.fold<int>(
      1,
      (prev, b) => math.max(prev, b.count),
    );

    return GlassSurfaceCard(
      padding: const EdgeInsets.all(18),
      borderRadius: 20,
      accentColor: const Color(0xFF7C3AED),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDE9FE),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFD8B4FE)),
                    ),
                    child: _buildHomeIcons8Icon(
                      'https://img.icons8.com/fluency/96/bar-chart.png',
                      'assets/images/icons8-home-barchart.png',
                      Icons.bar_chart_rounded,
                      size: 22,
                      fallbackColor: const Color(0xFF7C3AED),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Daily App Usage',
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF1E1038),
                          ),
                        ),
                        Text(
                          'Daily story generation activity over the past 7 days',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: () => setState(() => _selectedTab = 'Stories'),
                icon: const Icons8Icon(
                  assetPath: 'assets/images/icons8-home-stories.png',
                  fallback: Icons.auto_stories_rounded,
                  size: 16,
                ),
                label: Text(
                  'Browse Stories ($_totalStories)',
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF6D28D9),
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _buildDailyUsageStatChip(
                  label: 'Today',
                  value: '${summary.todayStories}',
                  accent: const Color(0xFF7C3AED),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildDailyUsageStatChip(
                  label: '7-Day Stories',
                  value: '${summary.last7DaysStories}',
                  accent: const Color(0xFF0284C7),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildDailyUsageStatChip(
                  label: 'Active (7d)',
                  value: '${summary.activeUsers7d}',
                  accent: const Color(0xFF10B981),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            decoration: BoxDecoration(
              color: const Color(0xFFFAF7FF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE9D5FF)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DAILY STORY VOLUME (7 DAYS)',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF6D28D9),
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 124,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: summary.dailyBuckets.map((bucket) {
                      final ratio = bucket.count == 0
                          ? 0.08
                          : (bucket.count / maxBucket).clamp(0.16, 1.0);
                      final isToday = bucket.label == 'Today';
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                '${bucket.count}',
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: isToday
                                      ? const Color(0xFF6D28D9)
                                      : const Color(0xFF475569),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                height: 74 * ratio,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: isToday
                                        ? const [Color(0xFF7C3AED), Color(0xFF4F46E5)]
                                        : const [Color(0xFFA78BFA), Color(0xFF60A5FA)],
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                  ),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                bucket.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                                  color: isToday
                                      ? const Color(0xFF6D28D9)
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyUsageStatChip({
    required String label,
    required String value,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1E1038),
              height: 1.05,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF475569),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeIcons8Icon(
    String networkUrl,
    String fallbackAsset,
    IconData fallbackIcon, {
    double size = 20,
    Color? fallbackColor,
  }) {
    return Image.network(
      networkUrl,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (c, e, st) => Image.asset(
        fallbackAsset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (c2, e2, st2) => Icon(
          fallbackIcon,
          size: size,
          color: fallbackColor ?? const Color(0xFF7C3AED),
        ),
      ),
    );
  }

  // Responsive KPI Grid (2x2 compact grid on mobile phones, 4x1 on desktop)
  Widget _buildKpiMetricsGrid(UsageAnalyticsSummary analytics) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 600;
        final count = constraints.maxWidth > 1080
            ? 4
            : constraints.maxWidth >= 320
                ? 2
                : 1;

        final cards = [
          _buildMetricCard(
            index: 0,
            compact: isMobile,
            title: 'Connected Users',
            value: '$_totalUsers',
            trend: 'Parent accounts',
            icons8Url: 'https://img.icons8.com/fluency/96/conference-call.png',
            fallbackAsset: 'assets/images/icons8-home-users.png',
            fallbackIcon: Icons.supervisor_account_rounded,
            color: const Color(0xFF8B5CF6),
          ),
          _buildMetricCard(
            index: 1,
            compact: isMobile,
            title: 'Child Profiles',
            value: '$_totalChildren',
            trend: 'Registered kids',
            icons8Url: 'https://img.icons8.com/fluency/96/children.png',
            fallbackAsset: 'assets/images/icons8-home-children.png',
            fallbackIcon: Icons.child_care_rounded,
            color: const Color(0xFFF59E0B),
          ),
          _buildMetricCard(
            index: 2,
            compact: isMobile,
            title: 'Total Stories',
            value: '$_totalStories',
            trend: '${analytics.todayStories} created today',
            icons8Url: 'https://img.icons8.com/fluency/96/storytelling.png',
            fallbackAsset: 'assets/images/icons8-home-stories.png',
            fallbackIcon: Icons.auto_stories_rounded,
            color: const Color(0xFF10B981),
          ),
          _buildMetricCard(
            index: 3,
            compact: isMobile,
            title: '7-Day Volume',
            value: '${analytics.last7DaysStories}',
            trend: '${analytics.activeUsers7d} active users',
            icons8Url: 'https://img.icons8.com/fluency/96/combo-chart.png',
            fallbackAsset: 'assets/images/icons8-home-volume.png',
            fallbackIcon: Icons.trending_up_rounded,
            color: const Color(0xFF0284C7),
          ),
        ];

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cards.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: count,
            crossAxisSpacing: isMobile ? 10 : 14,
            mainAxisSpacing: isMobile ? 10 : 14,
            mainAxisExtent: isMobile ? 122 : 142,
          ),
          itemBuilder: (context, idx) => cards[idx],
        );
      },
    );
  }

  Widget _buildMetricCard({
    required int index,
    required bool compact,
    required String title,
    required String value,
    required String trend,
    required String icons8Url,
    required String fallbackAsset,
    required IconData fallbackIcon,
    required Color color,
  }) {
    return GlassSurfaceCard(
      padding: EdgeInsets.symmetric(horizontal: compact ? 13 : 16, vertical: compact ? 12 : 14),
      borderRadius: compact ? 16 : 20,
      accentColor: color,
      enableHover: !compact,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: compact ? 11.5 : 12.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF475569),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: EdgeInsets.all(compact ? 5 : 6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _buildHomeIcons8Icon(
                  icons8Url,
                  fallbackAsset,
                  fallbackIcon,
                  size: compact ? 19 : 22,
                  fallbackColor: color,
                ),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: int.tryParse(value) != null
                ? AnimatedCountText(
                    targetValue: int.parse(value),
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: compact ? 25 : 30,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1E1038),
                      height: 1.05,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  )
                : Text(
                    value,
                    maxLines: 1,
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: compact ? 25 : 30,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1E1038),
                      height: 1.05,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
          ),
          Text(
            trend,
            style: GoogleFonts.plusJakartaSans(
              fontSize: compact ? 10.5 : 11.5,
              color: const Color(0xFF64748B),
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildConnectedUsersSummarySection() {
    final sortedUsers = List<Map<String, dynamic>>.from(_allUsers);
    sortedUsers.sort((a, b) {
      final bCount = _storiesForUser((b['id'] ?? '').toString()).length;
      final aCount = _storiesForUser((a['id'] ?? '').toString()).length;
      return bCount.compareTo(aCount);
    });

    return GlassSurfaceCard(
      padding: const EdgeInsets.all(18),
      borderRadius: 20,
      accentColor: const Color(0xFF8B5CF6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDE9FE),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: const Color(0xFFD8B4FE)),
                    ),
                    child: _buildHomeIcons8Icon(
                      'https://img.icons8.com/fluency/96/trophy.png',
                      'assets/images/icons8-home-top-users.png',
                      Icons.people_alt_rounded,
                      size: 20,
                      fallbackColor: const Color(0xFF7C3AED),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Top Users',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF1E1038),
                      ),
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: () => setState(() => _selectedTab = 'Users & Children'),
                icon: const Icons8Icon(
                  assetPath: 'assets/images/icons8-fluency-forward.png',
                  fallback: Icons.arrow_forward_rounded,
                  size: 14,
                ),
                label: Text(
                  'All Users ($_totalUsers)',
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF7C3AED),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          sortedUsers.isEmpty
              ? _buildEmptyState('No connected parent accounts found yet.')
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: math.min(6, sortedUsers.length),
                  separatorBuilder: (context, index) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    return _buildCompactUserActivityRow(sortedUsers[index], rank: index + 1);
                  },
                ),
        ],
      ),
    );
  }

  Widget _buildCompactUserActivityRow(Map<String, dynamic> user, {int rank = 1}) {
    final userId = (user['id'] ?? '').toString();
    final email = (user['email'] ?? 'Parent Account').toString();
    final isSuspended = user['is_suspended'] == true;
    final userChildren = _allChildren.where((c) => (c['parent_id'] ?? '').toString() == userId).length;
    final userStories = _storiesForUser(userId);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: isSuspended ? const Color(0xFFFEF2F2) : const Color(0xFFFAF7FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSuspended
              ? const Color(0xFFDC2626).withValues(alpha: 0.35)
              : const Color(0xFFE9D5FF),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: rank == 1
                  ? const Color(0xFF7C3AED)
                  : const Color(0xFFEDE9FE),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '#$rank',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: rank == 1 ? Colors.white : const Color(0xFF6D28D9),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  email,
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1E1038),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '$userChildren Child Profile${userChildren == 1 ? '' : 's'}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    color: const Color(0xFF64748B),
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFEDE9FE),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              '${userStories.length} ${userStories.length == 1 ? 'Story' : 'Stories'}',
              style: GoogleFonts.jetBrainsMono(
                color: const Color(0xFF6D28D9),
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool _hasAppHealthWarning() {
    final supa = _apiServices['supabase'];
    if (supa != null && supa.lastChecked != null && (!supa.isOnline || supa.healthState == 'sleeping' || supa.healthState == 'waking')) {
      return true;
    }
    return ['openai', 'azure', 'modal'].any((id) => _apiServices[id]?.issueNote != null);
  }

  Widget _buildAppHealthDiagnosticBanner({bool compact = false}) {
    final supa = _apiServices['supabase']!;
    final isSupaSleeping = supa.healthState == 'sleeping';
    final isSupaWaking = supa.healthState == 'waking';
    final isSupaChecked = supa.lastChecked != null;

    final issueServices = _apiServices.values
        .where((s) => s.issueNote != null && s.issueNote!.isNotEmpty)
        .toList();

    final Color accent;
    final String supaBadge;
    final String supaHeadline;
    if (!isSupaChecked) {
      accent = const Color(0xFF0284C7);
      supaBadge = 'CHECKING';
      supaHeadline = 'Probing Supabase Cloud & API endpoints...';
    } else if (isSupaSleeping) {
      accent = Colors.redAccent;
      supaBadge = 'ASLEEP / PAUSED';
      supaHeadline = 'Supabase Cloud Database is Asleep or Paused';
    } else if (!supa.isOnline) {
      accent = Colors.redAccent;
      supaBadge = supa.statusText.toUpperCase();
      supaHeadline = 'Supabase Health Issue Detected';
    } else if (isSupaWaking) {
      accent = const Color(0xFFD97706);
      supaBadge = 'WAKING UP (${supa.latencyMs}ms)';
      supaHeadline = 'Supabase Responding Slowly — Possible Cold Wake';
    } else if (issueServices.isNotEmpty) {
      accent = const Color(0xFFD97706);
      supaBadge = 'SUPABASE ACTIVE (${supa.latencyMs}ms)';
      supaHeadline = '${issueServices.length} App API Health Issue${issueServices.length == 1 ? '' : 's'} Detected';
    } else {
      accent = const Color(0xFF10B981);
      supaBadge = 'SUPABASE ACTIVE (${supa.latencyMs}ms)';
      supaHeadline = 'All Cloud Systems & Database Healthy';
    }

    return GlassSurfaceCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 18,
      accentColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Image.asset(
                        'assets/images/icons8-database-96.png',
                        width: 22,
                        height: 22,
                        errorBuilder: (c, e, s) => Icon(Icons.storage_rounded, color: accent, size: 22),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            supaHeadline,
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF1E1038),
                            ),
                          ),
                          Text(
                            supa.issueNote ??
                                (issueServices.isNotEmpty
                                    ? 'Tap Health to review affected API endpoints & credits.'
                                    : 'Supabase DB (${supa.latencyMs}ms), OpenAI, Azure TTS & Modal FLUX verified live.'),
                            maxLines: compact ? 2 : 4,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: const Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: accent.withValues(alpha: 0.4)),
                ),
                child: Text(
                  supaBadge,
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          if (!compact && issueServices.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(color: Color(0xFFE2E8F0), height: 1),
            const SizedBox(height: 10),
            ...issueServices.map(
              (s) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icons8Icon(
                      assetPath: 'assets/images/icons8-fluency-warning.png',
                      fallback: Icons.warning_amber_rounded,
                      size: 15,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        '${s.name}: ${s.issueNote}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF334155),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (compact && _selectedTab != 'API Health') ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() => _selectedTab = 'API Health'),
                child: Text(
                  'Open App Health',
                  style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 12, color: accent),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  ({String label, String rawValue, bool isSecret}) _apiKeyRecordForService(String id) {
    switch (id) {
      case 'openai':
        return (
          label: 'OpenAI API Key',
          rawValue: ApiConfig.openAiApiKey,
          isSecret: true,
        );
      case 'azure':
        return (
          label: 'Azure Speech Key (${ApiConfig.azureTtsRegion})',
          rawValue: ApiConfig.azureTtsKey,
          isSecret: true,
        );
      case 'modal':
        return (
          label: 'Modal Cloud Endpoint',
          rawValue: ApiConfig.fluxBaseUrl,
          isSecret: false,
        );
      case 'supabase':
        return (
          label: 'Supabase Publishable Key',
          rawValue: kSupabaseAnonKey,
          isSecret: true,
        );
      case 'backend':
      default:
        return (
          label: 'FastAPI Server URL',
          rawValue: ApiConfig.baseUrl,
          isSecret: false,
        );
    }
  }

  String _formatCredentialValue(String raw, {required bool isSecret, required bool revealed}) {
    if (!isSecret || revealed) return raw;
    if (raw.length <= 12) {
      return '••••${raw.substring(math.max(0, raw.length - 4))}';
    }
    return '${raw.substring(0, 7)}••••••${raw.substring(raw.length - 4)}';
  }

  String _formatCheckedTime(DateTime? dt) {
    if (dt == null) return 'Not checked';
    final local = dt.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}:'
        '${local.second.toString().padLeft(2, '0')}';
  }

  Future<void> _retestSingleService(String id) async {
    if (id == 'supabase') await _pingSupabase();
    if (id == 'openai') await _pingOpenAi();
    if (id == 'azure') await _pingAzureTts();
    if (id == 'modal') await _pingModalFlux();
    if (id == 'backend') await _pingBackend();
  }

  Widget _buildServiceIconBadge(ApiServiceHealth s, {double size = 44}) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.16),
      decoration: BoxDecoration(
        color: s.accentColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: s.accentColor.withValues(alpha: 0.28)),
      ),
      child: Icons8Icon(
        assetPath: s.iconAsset,
        fallback: s.fallbackIcon,
        size: size * 0.56,
      ),
    );
  }

  Widget _buildUsageStatGrid(ApiServiceHealth s) {
    final items = s.usageBreakdown;
    if (items.isEmpty) {
      return Text(
        s.usageMetric,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF1E1038),
        ),
      );
    }

    final rows = <Widget>[];
    for (int i = 0; i < items.length; i += 2) {
      final left = items[i];
      final right = i + 1 < items.length ? items[i + 1] : null;
      rows.add(
        Row(
          children: [
            Expanded(child: _buildUsageStatTile(left.label, left.value, s.accentColor)),
            const SizedBox(width: 8),
            Expanded(
              child: right != null
                  ? _buildUsageStatTile(right.label, right.value, s.accentColor)
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
      if (i + 2 < items.length) rows.add(const SizedBox(height: 8));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }

  Widget _buildUsageStatTile(String label, String value, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE9D5FF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 17.5,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1E1038),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showApiServiceDetailDialog(ApiServiceHealth initialService) async {
    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final s = _apiServices[initialService.id] ?? initialService;
            final statusColor = s.isOnline
                ? (s.healthState == 'waking' ? const Color(0xFFD97706) : const Color(0xFF10B981))
                : (s.healthState == 'standby' ? const Color(0xFF64748B) : Colors.redAccent);
            final keyRecord = _apiKeyRecordForService(s.id);
            final isRevealed = _revealedApiKeys.contains(s.id);
            final displayCredential = _formatCredentialValue(
              keyRecord.rawValue,
              isSecret: keyRecord.isSecret,
              revealed: isRevealed,
            );
            final size = MediaQuery.of(ctx).size;
            final hasIssueBanner =
                (s.issueNote != null && s.issueNote!.isNotEmpty) ||
                (!s.isOnline && s.healthState != 'offline');
            final showLiveBilling = s.creditSummary.startsWith('MTD Spend:');

            return Dialog(
              backgroundColor: Colors.white,
              insetPadding: EdgeInsets.symmetric(
                horizontal: size.width < 600 ? 14 : 32,
                vertical: 20,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(
                  color: s.isOnline ? const Color(0xFFDDD6FE) : statusColor.withValues(alpha: 0.5),
                ),
              ),
              child: SizedBox(
                width: math.min(540.0, size.width * 0.94),
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(size.width < 600 ? 18 : 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Clean Static Service Modal Header
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildServiceIconBadge(s, size: 46),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.name,
                                  style: GoogleFonts.spaceGrotesk(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF1E1038),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: statusColor.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              color: statusColor,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              s.statusText.toUpperCase(),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.jetBrainsMono(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: statusColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '${s.latencyMs} ms • ${_formatCheckedTime(s.lastChecked)}',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            icon: const Icons8Icon(
                              assetPath: 'assets/images/icons8-fluency-close.png',
                              fallback: Icons.close_rounded,
                              size: 18,
                            ),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),

                      if (hasIssueBanner) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 1),
                                child: Icons8Icon(
                                  assetPath: 'assets/images/icons8-fluency-warning.png',
                                  fallback: Icons.warning_amber_rounded,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.creditSummary,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: statusColor,
                                      ),
                                    ),
                                    if (s.issueNote != null && s.issueNote!.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        s.issueNote!,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF334155),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),

                      // Clean Key Usage Totals Section
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAF7FF),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE9D5FF)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icons8Icon(
                                      assetPath: 'assets/images/icons8-fluency-analytics.png',
                                      fallback: Icons.analytics_outlined,
                                      size: 17,
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      'KEY USAGE TOTALS',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFF6D28D9),
                                        letterSpacing: 0.7,
                                      ),
                                    ),
                                  ],
                                ),
                                if (showLiveBilling)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      s.creditSummary,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFF047857),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            _buildUsageStatGrid(s),
                            if (s.usageTags.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                'VOICES USED (${s.usageTags.length})',
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF64748B),
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: s.usageTags.map((voiceName) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: s.accentColor.withValues(alpha: 0.28)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icons8Icon(
                                          assetPath: 'assets/images/icons8-fluency-wave.png',
                                          fallback: Icons.graphic_eq_rounded,
                                          size: 13,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          voiceName,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFF1E1038),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // API Key / Credential Record Box
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icons8Icon(
                                  assetPath: 'assets/images/icons8-fluency-key.png',
                                  fallback: Icons.key_rounded,
                                  size: 16,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    keyRecord.label,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF334155),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                Expanded(
                                  child: SelectableText(
                                    displayCredential,
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF1E1038),
                                    ),
                                  ),
                                ),
                                if (keyRecord.isSecret)
                                  IconButton(
                                    tooltip: isRevealed ? 'Hide key' : 'Reveal key',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                    icon: Icons8Icon(
                                      assetPath: isRevealed
                                          ? 'assets/images/icons8-fluency-eye-off.png'
                                          : 'assets/images/icons8-fluency-eye.png',
                                      fallback: isRevealed ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                      size: 17,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        if (isRevealed) {
                                          _revealedApiKeys.remove(s.id);
                                        } else {
                                          _revealedApiKeys.add(s.id);
                                        }
                                      });
                                      setDialogState(() {});
                                    },
                                  ),
                                IconButton(
                                  tooltip: 'Copy record',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                  icon: const Icons8Icon(
                                    assetPath: 'assets/images/icons8-fluency-copy.png',
                                    fallback: Icons.copy_rounded,
                                    size: 16,
                                  ),
                                  onPressed: () {
                                    Clipboard.setData(ClipboardData(text: keyRecord.rawValue));
                                    CustomToast.showSuccess(context, '${keyRecord.label} copied.');
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 15),

                      // Dialog Footer Actions
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: s.isTesting
                                  ? null
                                  : () async {
                                      setDialogState(() {});
                                      await _retestSingleService(s.id);
                                      if (ctx.mounted) setDialogState(() {});
                                    },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF6D28D9),
                                side: const BorderSide(color: Color(0xFFD8B4FE)),
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: s.isTesting
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF6D28D9)),
                                    )
                                  : const Icons8Icon(
                                      assetPath: 'assets/images/icons8-fluency-refresh.png',
                                      fallback: Icons.refresh_rounded,
                                      size: 15,
                                    ),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  s.isTesting ? 'Checking...' : 'Re-check Endpoint',
                                  maxLines: 1,
                                  style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => Navigator.pop(ctx),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF7C3AED),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: Text(
                                'Close',
                                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 12.5),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildApiCreditsBoard() {
    final services = ['openai', 'azure', 'modal', 'supabase', 'backend']
        .map((id) => _apiServices[id])
        .whereType<ApiServiceHealth>()
        .toList();
    final onlineCount = services.where((s) => s.isOnline).length;

    return GlassSurfaceCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 20,
      accentColor: const Color(0xFF7C3AED),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDE9FE),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFD8B4FE)),
                      ),
                      child: const Icons8Icon(
                        assetPath: 'assets/images/icons8-fluency-key.png',
                        fallback: Icons.vpn_key_rounded,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'API Credits, Quotas & Key Records',
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF1E1038),
                            ),
                          ),
                          Text(
                            'Select any API below to inspect key usage & credentials.',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: 0.3)),
                ),
                child: Text(
                  '$onlineCount/${services.length} Online',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF6D28D9),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...services.map((s) {
            final statusColor = s.isOnline
                ? (s.healthState == 'waking' ? const Color(0xFFD97706) : const Color(0xFF10B981))
                : (s.healthState == 'standby' ? const Color(0xFF64748B) : Colors.redAccent);

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: s.isOnline
                      ? const Color(0xFFDDD6FE)
                      : statusColor.withValues(alpha: 0.48),
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF1E1038).withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  onTap: () => _showApiServiceDetailDialog(s),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    child: Row(
                      children: [
                        _buildServiceIconBadge(s, size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.spaceGrotesk(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF1E1038),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                s.usageMetric,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF475569),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: statusColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      '${s.statusText} • ${s.latencyMs} ms',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: statusColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEDE9FE),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icons8Icon(
                                assetPath: 'assets/images/icons8-fluency-eye.png',
                                fallback: Icons.visibility_rounded,
                                size: 15,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Details',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF6D28D9),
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
          }),
        ],
      ),
    );
  }

  Widget _buildApiHealthTab() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFFEDE9FE),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFD8B4FE)),
                ),
                child: const Icons8Icon(
                  assetPath: 'assets/images/icons8-fluency-health.png',
                  fallback: Icons.monitor_heart_rounded,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'API Health & Credits',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF1E1038),
                      ),
                    ),
                    Text(
                      'Live service monitor, quotas & API key inspector.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        color: const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildApiCreditsBoard(),
        ],
      ),
    );
  }



  Widget _buildAgenticPipelineTab() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Agentic Pipeline',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1E1038),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Interactive story generation workflow — tap any agent node to inspect its role.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: const Color(0xFF475569),
                  ),
                ),
              ],
            ),
          ),
          LiveAgenticGraphWidget(
            stories: _recentStories,
            backendOnline: _apiServices['backend']?.isOnline ?? false,
            backendLatencyMs: _apiServices['backend']?.latencyMs ?? 0,
            onProbeBackend: _pingBackend,
          ),
        ],
      ),
    );
  }

  Widget _buildUsersAndChildrenTab() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassSurfaceCard(
            padding: const EdgeInsets.all(16),
            borderRadius: 20,
            accentColor: const Color(0xFF8B5CF6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDE9FE),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFD8B4FE)),
                      ),
                      child: Image.asset(
                        'assets/images/icons8-users-96.png',
                        width: 24,
                        height: 24,
                        errorBuilder: (c, e, s) => const Icon(
                          Icons.people_alt_rounded,
                          color: Color(0xFF7C3AED),
                          size: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Users & Story Counts',
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF1E1038),
                            ),
                          ),
                          Text(
                            'Accounts, child profiles, and story totals.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: const Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF7FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE9D5FF)),
                  ),
                  child: Row(
                    children: [
                      _buildUserSummaryTile(
                        value: '$_totalUsers',
                        label: _totalUsers == 1 ? 'Parent' : 'Parents',
                        iconAsset: 'assets/images/icons8-users-96.png',
                        fallbackIcon: Icons.person_rounded,
                        color: const Color(0xFF7C3AED),
                      ),
                      Container(width: 1, height: 28, color: const Color(0xFFE9D5FF)),
                      _buildUserSummaryTile(
                        value: '$_totalChildren',
                        label: _totalChildren == 1 ? 'Kid' : 'Kids',
                        iconAsset: 'assets/images/icons8-child-profile-96.png',
                        fallbackIcon: Icons.child_care_rounded,
                        color: const Color(0xFF0284C7),
                      ),
                      Container(width: 1, height: 28, color: const Color(0xFFE9D5FF)),
                      _buildUserSummaryTile(
                        value: '$_totalStories',
                        label: _totalStories == 1 ? 'Story' : 'Stories',
                        iconAsset: 'assets/images/icons8-book-100.png',
                        fallbackIcon: Icons.auto_stories_rounded,
                        color: const Color(0xFF059669),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          TextField(
            controller: _userSearchController,
            onChanged: _filterUsers,
            style: const TextStyle(color: Color(0xFF1E1038), fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Search email or user ID...',
              hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
              prefixIcon: Padding(
                padding: const EdgeInsets.all(12),
                child: Image.asset(
                  'assets/images/icons8-search-96.png',
                  width: 18,
                  height: 18,
                  color: const Color(0xFF7C3AED),
                  errorBuilder: (c, e, s) => const Icon(Icons.search_rounded, color: Color(0xFF7C3AED), size: 19),
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              suffixIcon: _userSearchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icons8Icon(
                        assetPath: 'assets/images/icons8-fluency-clear.png',
                        fallback: Icons.clear_rounded,
                        size: 16,
                      ),
                      onPressed: () {
                        _userSearchController.clear();
                        _filterUsers('');
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFDDD6FE))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFDDD6FE))),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF7C3AED), width: 1.4)),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final filter in ['ALL', 'WARNINGS', 'DEACTIVATED', 'TERMINATED', 'SUSPENDED'])
                ChoiceChip(
                  label: Text(
                    filter == 'ALL'
                        ? 'All Users (${_filteredUsers.length})'
                        : filter == 'WARNINGS'
                            ? 'Warnings (${_filteredUsers.where((u) => u['is_terminated'] != true && u['is_deactivated'] != true && u['is_suspended'] != true && _flagTierForUser(u).isFlagged).length})'
                            : filter == 'DEACTIVATED'
                                ? 'Deactivated (${_filteredUsers.where((u) => u['is_terminated'] != true && u['is_deactivated'] == true).length})'
                                : filter == 'TERMINATED'
                                    ? 'Terminated (${_filteredUsers.where((u) => u['is_terminated'] == true).length})'
                                    : 'Suspended (${_filteredUsers.where((u) => u['is_terminated'] != true && u['is_deactivated'] != true && u['is_suspended'] == true).length})',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _userFlagFilter == filter ? Colors.white : const Color(0xFF334155),
                    ),
                  ),
                  selected: _userFlagFilter == filter,
                  selectedColor: filter == 'ALL'
                      ? const Color(0xFF7C3AED)
                      : filter == 'WARNINGS'
                          ? const Color(0xFFD97706)
                          : filter == 'DEACTIVATED'
                              ? const Color(0xFF0284C7)
                              : filter == 'TERMINATED'
                                  ? const Color(0xFFE11D48)
                                  : Colors.redAccent,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFDDD6FE)),
                  onSelected: (_) => setState(() => _userFlagFilter = filter),
                ),
            ],
          ),
          const SizedBox(height: 12),

          Builder(
            builder: (context) {
              final displayedUsers = _filteredUsers.where((u) {
                final terminated = u['is_terminated'] == true;
                final deactivated = !terminated && u['is_deactivated'] == true;
                final onlySuspended = !terminated && !deactivated && u['is_suspended'] == true;
                if (_userFlagFilter == 'TERMINATED') return terminated;
                if (_userFlagFilter == 'DEACTIVATED') return deactivated;
                if (_userFlagFilter == 'SUSPENDED') return onlySuspended;
                if (_userFlagFilter == 'WARNINGS') {
                  return !terminated && !deactivated && !onlySuspended && _flagTierForUser(u).isFlagged;
                }
                return true;
              }).toList();
              if (_userFlagFilter == 'WARNINGS') {
                displayedUsers.sort((a, b) {
                  final tierA = _flagTierForUser(a);
                  final tierB = _flagTierForUser(b);
                  return tierB.totalFlags.compareTo(tierA.totalFlags);
                });
              }

              if (displayedUsers.isEmpty) {
                return _buildEmptyState('No parent accounts match this filter.');
              }

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: displayedUsers.length,
                separatorBuilder: (context, index) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final user = displayedUsers[index];
                  final userId = user['id']?.toString() ?? '';
                  final userChildren = _allChildren.where((c) => (c['parent_id'] ?? '').toString() == userId).toList();
                  final userStories = _storiesForUser(userId);
                  final userPromptFlags = _promptFlagsForUser(userId);
                  final profileBadCount = (user['bad_prompt_count'] as num?)?.toInt() ?? 0;
                  final badPromptCount = math.max(userPromptFlags.length, profileBadCount);
                  final storyFlagCount = userStories.where(_isStoryActivelyFlagged).length;
                  final flaggedCount = storyFlagCount + badPromptCount;
                  return _buildUserRow(user, userChildren, userStories, flaggedCount, badPromptCount: badPromptCount)
                      .animate(delay: (math.min(index, 6) * 55).ms)
                      .fadeIn(duration: 320.ms)
                      .slideY(begin: 0.04, end: 0);
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildUserSummaryTile({
    required String value,
    required String label,
    required String iconAsset,
    required IconData fallbackIcon,
    required Color color,
  }) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                iconAsset,
                width: 15,
                height: 15,
                color: color,
                errorBuilder: (c, e, s) => Icon(fallbackIcon, size: 15, color: color),
              ),
              const SizedBox(width: 5),
              Text(
                value,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF1E1038),
                ),
              ),
            ],
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserRow(
    Map<String, dynamic> user,
    List<Map<String, dynamic>> children,
    List<Map<String, dynamic>> userStories,
    int flaggedCount, {
    int badPromptCount = 0,
  }) {
    final storyCount = userStories.length;
    final email = (user['email'] ?? 'Parent Account').toString();
    final rawUid = (user['id'] ?? 'N/A').toString();
    final shortUid = rawUid.length > 10 ? '${rawUid.substring(0, 8)}...' : rawUid;
    final isTerminated = user['is_terminated'] == true;
    final scheduledDeletionRaw = user['deletion_scheduled_for'];
    final scheduledDeletionAt = scheduledDeletionRaw != null
        ? DateTime.tryParse(scheduledDeletionRaw.toString())?.toUtc()
        : null;
    final isDeactivated = !isTerminated &&
        (user['is_deactivated'] == true || scheduledDeletionAt != null);
    final isSuspended = !isTerminated && !isDeactivated && user['is_suspended'] == true;
    final suspendedReason = (user['suspended_reason'] ?? '').toString().trim();
    final terminatedReason = (user['terminated_reason'] ?? 'Terminated by parent').toString().trim();
    final suspendedUntilRaw = user['suspended_until'];
    final suspensionCount = (user['suspension_count'] as num?)?.toInt() ?? 0;
    final warningCycleStart = (user['warning_cycle_start'] as num?)?.toInt() ?? 0;
    final warningLimit = (user['warning_limit'] as num?)?.toInt() ?? 10;
    final cycleMax = math.max(1, warningLimit - warningCycleStart);
    final cycleBadCount = math.max(0, badPromptCount - warningCycleStart);
    final storyFlags = math.max(0, flaggedCount - badPromptCount);
    final flagTier = evaluateAccountFlagTier(
      badPromptCount: badPromptCount,
      storyFlagCount: storyFlags,
      isSuspended: isSuspended,
      warningCycleStart: warningCycleStart,
      warningLimit: warningLimit,
      suspensionCount: suspensionCount,
    );
    final tierColor = isTerminated
        ? const Color(0xFFE11D48)
        : (isDeactivated
            ? (scheduledDeletionAt != null
                ? const Color(0xFFD97706)
                : const Color(0xFF0284C7))
            : Color(flagTier.colorHex));
    final badgeText = isTerminated
        ? 'TERMINATED'
        : (isDeactivated
            ? (scheduledDeletionAt != null ? 'DELETING' : 'DEACTIVATED')
            : flagTier.shortBadge);
    final canShowSuspensionAction =
        !isTerminated && (isSuspended || isDeactivated || cycleBadCount >= cycleMax);
    final canShowDeleteAction = email.toLowerCase() != kAllowedAdminEmail &&
        rawUid != 'N/A' &&
        (isTerminated ||
            isSuspended ||
            scheduledDeletionAt != null ||
            cycleBadCount >= cycleMax);
    final showReactivateAction = isSuspended || isDeactivated;
    final accentColor = (isTerminated || isDeactivated || isSuspended || flaggedCount > 0)
        ? tierColor
        : const Color(0xFF7C3AED);

    return GlassSurfaceCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 18,
      accentColor: accentColor,
      enableHover: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Firm Top Identity Row (Avatar + Email + Graduated Flag Status Pill)
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isTerminated || isDeactivated || isSuspended || flagTier.isFlagged
                        ? [tierColor.withValues(alpha: 0.18), tierColor.withValues(alpha: 0.08)]
                        : [const Color(0xFFEDE9FE), const Color(0xFFDDD6FE)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isTerminated || isDeactivated || isSuspended || flagTier.isFlagged
                        ? tierColor.withValues(alpha: 0.45)
                        : const Color(0xFFC4B5FD),
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  email.isNotEmpty ? email[0].toUpperCase() : 'P',
                  style: GoogleFonts.spaceGrotesk(
                    color: isTerminated || isDeactivated || isSuspended || flagTier.isFlagged
                        ? tierColor
                        : const Color(0xFF6D28D9),
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF1E1038),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'ID: $shortUid',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10.5,
                        color: const Color(0xFF64748B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: tierColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: tierColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  badgeText,
                  style: GoogleFonts.jetBrainsMono(
                    color: tierColor,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          if (!isTerminated && !isDeactivated && !isSuspended && flagTier.isFlagged) ...[
            const SizedBox(height: 8),
            InkWell(
              onTap: () => showUserBadPromptsDialog(
                context: context,
                email: email,
                promptFlags: _promptFlagsForUser(rawUid),
                customRules: _blockedKeywords,
                profileBadCount: badPromptCount,
              ),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: tierColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tierColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, size: 15, color: tierColor),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        warningCycleStart > 0
                            ? '${flagTier.title} (5-Warning Grace): $cycleBadCount/$cycleMax bad prompt(s)'
                            : '${flagTier.title}: $badPromptCount bad-prompt warning(s)${storyFlags > 0 ? ' • $storyFlags story warning(s)' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          color: tierColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      cycleBadCount >= cycleMax
                          ? '$cycleBadCount/$cycleMax (Suspend/Remove Ready)'
                          : '$cycleBadCount/$cycleMax',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10.5,
                        color: tierColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          if (isTerminated) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F2),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: const Color(0xFFFECDD3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.person_off_rounded, size: 15, color: Color(0xFFE11D48)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '$terminatedReason • Account & family data deleted',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        color: const Color(0xFFBE123C),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (isDeactivated) ...[
            const SizedBox(height: 8),
            Builder(
              builder: (_) {
                final nowUtc = DateTime.now().toUtc();
                String bannerText = 'Deactivated by parent • Account paused safely';
                var bg = const Color(0xFFF0F9FF);
                var border = const Color(0xFFBAE6FD);
                var iconColor = const Color(0xFF0284C7);
                var textColor = const Color(0xFF0369A1);
                var iconData = Icons.pause_circle_outline_rounded;

                if (scheduledDeletionAt != null) {
                  bg = const Color(0xFFFFFBEB);
                  border = const Color(0xFFFDE68A);
                  iconColor = const Color(0xFFD97706);
                  textColor = const Color(0xFF92400E);
                  iconData = Icons.schedule_rounded;
                  final dateLabel =
                      scheduledDeletionAt.toLocal().toString().substring(0, 10);
                  if (!scheduledDeletionAt.isAfter(nowUtc)) {
                    bannerText =
                        'Deletion grace expired ($dateLabel) • Pending final wipe';
                  } else {
                    final remaining = scheduledDeletionAt.difference(nowUtc);
                    final daysLeft = remaining.inDays;
                    final hoursLeft = remaining.inHours < 1 ? 1 : remaining.inHours;
                    final span = daysLeft >= 1
                        ? '$daysLeft day${daysLeft == 1 ? '' : 's'}'
                        : '$hoursLeft hour${hoursLeft == 1 ? '' : 's'}';
                    bannerText =
                        'Scheduled for deletion in $span ($dateLabel) • Recoverable';
                  }
                }

                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    children: [
                      Icon(iconData, size: 15, color: iconColor),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          bannerText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            color: textColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],

          if (isSuspended) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.timer_outlined, size: 14, color: Color(0xFFE11D48)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${suspensionCount > 0 ? 'Suspension #$suspensionCount • ' : ''}${formatSuspendedRemaining(suspendedUntilRaw)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 10.5,
                            color: const Color(0xFFBE123C),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (suspendedReason.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      'Reason: $suspendedReason',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        color: const Color(0xFF9F1239),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 2),
                  Text(
                    'Reactivating early grants 5 new warnings before automatic re-suspension.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10.5,
                      color: const Color(0xFF64748B),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),

          // Firm 3-Metric Account Stats Bar
          Container(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFAF7FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFEDE9FE)),
            ),
            child: Row(
              children: [
                _buildUserSummaryTile(
                  value: '$storyCount',
                  label: storyCount == 1 ? 'Story' : 'Stories',
                  iconAsset: 'assets/images/icons8-book-100.png',
                  fallbackIcon: Icons.auto_stories_rounded,
                  color: const Color(0xFF7C3AED),
                ),
                Container(width: 1, height: 24, color: const Color(0xFFE9D5FF)),
                _buildUserSummaryTile(
                  value: '${children.length}',
                  label: children.length == 1 ? 'Child' : 'Children',
                  iconAsset: 'assets/images/icons8-child-profile-96.png',
                  fallbackIcon: Icons.child_care_rounded,
                  color: const Color(0xFF0284C7),
                ),
                Container(width: 1, height: 24, color: const Color(0xFFE9D5FF)),
                Expanded(
                  child: InkWell(
                    onTap: flaggedCount > 0
                        ? () => showUserBadPromptsDialog(
                              context: context,
                              email: email,
                              promptFlags: _promptFlagsForUser(rawUid),
                              customRules: _blockedKeywords,
                              profileBadCount: badPromptCount,
                            )
                        : null,
                    borderRadius: BorderRadius.circular(8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/images/icons8-security-shield-96.png',
                              width: 15,
                              height: 15,
                              color: flaggedCount > 0 ? Colors.redAccent : const Color(0xFF059669),
                              errorBuilder: (c, e, s) => Icon(
                                Icons.shield_rounded,
                                size: 15,
                                color: flaggedCount > 0 ? Colors.redAccent : const Color(0xFF059669),
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '$flaggedCount',
                              style: GoogleFonts.spaceGrotesk(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: flaggedCount > 0 ? Colors.redAccent : const Color(0xFF1E1038),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          'Warnings',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: flaggedCount > 0 ? tierColor : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (children.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'CHILD PROFILES (${children.length})',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF64748B),
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 8,
              runSpacing: 7,
              children: children.map((c) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F3FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFDDD6FE)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        'assets/images/icons8-child-profile-96.png',
                        width: 15,
                        height: 15,
                        errorBuilder: (ctx, err, st) => const Icon(
                          Icons.child_care_rounded,
                          size: 14,
                          color: Color(0xFF7C3AED),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${c['name'] ?? 'Child'} (Age ${c['age'] ?? '?'})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.spaceGrotesk(
                            color: const Color(0xFF1E1038),
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '• ${c['gender'] ?? 'N/A'}',
                        style: GoogleFonts.plusJakartaSans(
                          color: const Color(0xFF6D28D9),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],

          const SizedBox(height: 14),

          // Firm Full-Width Balanced Action Bar (Suspend appears only at 10+ flags or when already suspended)
          Row(
            children: [
              if (canShowSuspensionAction) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _toggleUserSuspension(user, !showReactivateAction),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: showReactivateAction ? const Color(0xFF059669) : Colors.redAccent,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                      side: BorderSide(
                        color: (showReactivateAction ? const Color(0xFF059669) : Colors.redAccent).withValues(alpha: 0.45),
                      ),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: Image.asset(
                      showReactivateAction
                          ? 'assets/images/icons8-lock-check-96.png'
                          : 'assets/images/icons8-lock-96.png',
                      width: 15,
                      height: 15,
                      color: showReactivateAction ? const Color(0xFF059669) : Colors.redAccent,
                      errorBuilder: (c, e, s) => Icon(
                        showReactivateAction ? Icons.lock_open_rounded : Icons.block_rounded,
                        size: 15,
                      ),
                    ),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        showReactivateAction ? 'Reactivate User' : 'Suspend User',
                        maxLines: 1,
                        style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => showUserStoriesDialog(
                    context: context,
                    user: user,
                    children: children,
                    userStories: userStories,
                    moderationReports: _moderationReports,
                    promptFlags: _promptFlagsForUser(rawUid),
                    customRules: _blockedKeywords,
                    onInspectStory: _viewStoryAuditDialog,
                    onToggleSuspension: _toggleUserSuspension,
                    onDeleteUser: _deleteUserAccount,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: Image.asset(
                    'assets/images/icons8-book-100.png',
                    width: 15,
                    height: 15,
                    color: Colors.white,
                    errorBuilder: (c, e, s) => const Icon(Icons.auto_stories_rounded, size: 15),
                  ),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'View Stories ($storyCount)',
                      maxLines: 1,
                      style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
                ),
              ),
              if (canShowDeleteAction) ...[
                const SizedBox(width: 8),
                OutlinedButton(
                  key: ValueKey('admin_delete_user_$rawUid'),
                  onPressed: () => _deleteUserAccount(user),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFE11D48),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    side: BorderSide(color: const Color(0xFFE11D48).withValues(alpha: 0.45)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Icon(Icons.delete_forever_rounded, size: 18),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSafetyModerationTab() {
    final hasFlags = _flaggedStories.isNotEmpty;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Content Moderation',
                      style: GoogleFonts.spaceGrotesk(fontSize: 21, fontWeight: FontWeight.w800, color: const Color(0xFF1E1038)),
                    ),
                    Text(
                      'Flags profanity, slurs, unsafe prompts & dynamic blocked words.',
                      style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: const Color(0xFF475569)),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: (hasFlags ? Colors.redAccent : const Color(0xFF10B981)).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (hasFlags ? Colors.redAccent : const Color(0xFF10B981)).withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  '$_totalStories Scanned • ${_flaggedStories.length} Flagged',
                  style: GoogleFonts.jetBrainsMono(
                    color: hasFlags ? Colors.redAccent : const Color(0xFF10B981),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          BlockedKeywordsCard(
            keywords: _blockedKeywords,
            isBusy: _isKeywordBusy,
            onAddKeyword: _addBlockedKeyword,
            onToggleKeyword: _toggleBlockedKeyword,
            onDeleteKeyword: _deleteBlockedKeyword,
          ),
          const SizedBox(height: 18),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final sev in ['ALL', 'HIGH', 'MEDIUM'])
                ChoiceChip(
                  label: Text(
                    sev == 'ALL'
                        ? 'All (${_flaggedStories.length})'
                        : sev,
                    style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                  selected: _flagSeverityFilter == sev,
                  selectedColor: sev == 'HIGH'
                      ? Colors.redAccent
                      : sev == 'MEDIUM'
                          ? Colors.amber
                          : const Color(0xFF8B5CF6),
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(color: _flagSeverityFilter == sev ? Colors.white : const Color(0xFF475569)),
                  onSelected: (_) {
                    setState(() {
                      _flagSeverityFilter = sev;
                      _applyFlagFilters();
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _flagSearchController,
            onChanged: _filterFlaggedStories,
            style: const TextStyle(color: Color(0xFF1E1038), fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Search term, user, or story title...',
              hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
              prefixIcon: Padding(
                padding: const EdgeInsets.all(12),
                child: Image.asset(
                  'assets/images/icons8-search-96.png',
                  width: 18,
                  height: 18,
                  color: const Color(0xFF64748B),
                  errorBuilder: (c, e, s) => const Icon(Icons.search_rounded, color: Color(0xFF64748B), size: 19),
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              suffixIcon: _flagSearchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icons8Icon(
                        assetPath: 'assets/images/icons8-fluency-clear.png',
                        fallback: Icons.clear_rounded,
                        size: 16,
                      ),
                      onPressed: () {
                        _flagSearchController.clear();
                        _filterFlaggedStories('');
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFDDD6FE))),
            ),
          ),
          const SizedBox(height: 16),

          _filteredFlaggedStories.isEmpty
              ? Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    children: [
                      SizedBox(
                        width: 72,
                        height: 72,
                        child: Lottie.asset(
                          'assets/animations/admin_shield_check.json',
                          repeat: false,
                          errorBuilder: (context, error, stackTrace) => Image.asset(
                            'assets/images/icons8-security-shield-96.png',
                            width: 48,
                            height: 48,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        hasFlags ? 'No matching flagged stories' : 'All Stories Clear',
                        style: GoogleFonts.spaceGrotesk(color: const Color(0xFF1E1038), fontSize: 17.5, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$_totalStories stories audited. Only flagged items appear here.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontSize: 12.5),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _filteredFlaggedStories.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    return _buildFlaggedStoryCard(_filteredFlaggedStories[index])
                        .animate(delay: (math.min(index, 5) * 60).ms)
                        .fadeIn(duration: 340.ms)
                        .slideY(begin: 0.04, end: 0);
                  },
                ),
        ],
      ),
    );
  }

  Widget _buildFlaggedStoryCard(Map<String, dynamic> story) {
    final storyId = (story['id'] ?? '').toString();
    final report = _moderationReports[storyId] ?? ContentModerator.inspectStory(story);
    final isHigh = report.highestSeverity == 'HIGH';
    final accent = isHigh ? Colors.redAccent : Colors.amber;
    final ownerEmail = _resolveParentEmail(story);
    final firstMatch = report.matches.isNotEmpty ? report.matches.first : null;

    return GlassSurfaceCard(
      padding: const EdgeInsets.all(18),
      borderRadius: 20,
      accentColor: accent,
      enableHover: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Stack(
                      alignment: Alignment.topRight,
                      children: [
                        const Icons8Icon(
                          assetPath: 'assets/images/icons8-fluency-warning.png',
                          fallback: Icons.warning_amber_rounded,
                          size: 22,
                        ),
                        AnimatedPulseBeacon(color: accent, size: 7),
                      ],
                    ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (story['title'] ?? 'Flagged Story').toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.spaceGrotesk(fontSize: 16.5, fontWeight: FontWeight.bold, color: const Color(0xFF1E1038)),
                          ),
                          Text(
                            'Connected User: $ownerEmail',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(fontSize: 12, color: const Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: accent),
                ),
                child: Text(
                  '${report.highestSeverity} RISK FLAGGED',
                  style: GoogleFonts.jetBrainsMono(color: accent, fontWeight: FontWeight.bold, fontSize: 10.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ...report.categories.map((cat) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3EEFF),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFDDD6FE)),
                    ),
                    child: Text(cat, style: GoogleFonts.plusJakartaSans(color: const Color(0xFF334155), fontSize: 11, fontWeight: FontWeight.bold)),
                  )),
              ...report.matchedTerms.take(6).map((term) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Term: "$term"',
                      style: GoogleFonts.jetBrainsMono(color: accent, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  )),
            ],
          ),
          if (firstMatch != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Text(
                'Found in ${firstMatch.field}: "${firstMatch.excerpt}"',
                style: GoogleFonts.plusJakartaSans(color: const Color(0xFF334155), fontSize: 12, fontStyle: FontStyle.italic),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: () => _dismissStoryFlag(story),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF475569),
                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icons8Icon(
                  assetPath: 'assets/images/icons8-fluency-success.png',
                  fallback: Icons.check_circle_outline,
                  size: 15,
                ),
                label: Text('Dismiss Flag', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 12)),
              ),
              ElevatedButton.icon(
                onPressed: () => _viewStoryAuditDialog(story),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF8B5CF6),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icons8Icon(
                  assetPath: 'assets/images/icons8-fluency-analytics.png',
                  fallback: Icons.analytics_rounded,
                  size: 15,
                ),
                label: Text('Inspect Story', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Responsive, Overflow-Proof Inspect-Only Story Dialog (voices, artwork & audit)
  void _viewStoryAuditDialog(Map<String, dynamic> story) {
    final storyId = (story['id'] ?? '').toString();
    final moderation = _moderationReports[storyId] ??
        ContentModerator.inspectStory(story, customRules: _blockedKeywords);
    showStoryInspectorDialog(
      context: context,
      story: story,
      ownerEmail: _resolveParentEmail(story),
      childName: _resolveChildName(story),
      moderation: moderation,
    );
  }

  void _recordBackgroundIncident({
    required String stage,
    required IssueSeverity severity,
    required String title,
    required String message,
    required String suggestion,
  }) {
    if (!isAllowedAdminNotificationStage(stage)) return;
    final exists = _incidentAlerts.any(
      (i) => i.stage == stage && i.title == title && i.message == message && !i.acknowledged,
    );
    if (exists) return;

    final issue = AdminIncident(
      id: 'bg_${stage.hashCode}_${DateTime.now().millisecondsSinceEpoch}',
      stage: stage,
      severity: severity,
      title: title,
      message: message,
      suggestion: suggestion,
    );
    if (mounted) {
      setState(() {
        _incidentAlerts.insert(0, issue);
        if (_incidentAlerts.length > 40) _incidentAlerts.removeLast();
      });
    } else {
      _incidentAlerts.insert(0, issue);
    }

    // Persist incident record cleanly in Supabase (no-op if offline/mocked/pending setup)
    _gateway.recordIncident(issue).then((saved) {
      if (!mounted || saved.id.isEmpty || saved.id == issue.id) return;
      final idx = _incidentAlerts.indexOf(issue);
      if (idx != -1) {
        setState(() => _incidentAlerts[idx] = saved);
      }
    }).catchError((_) {});
  }

  Widget _buildAlertBellButton({bool compact = false}) {
    final count = _unacknowledgedAlertCount;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          tooltip: count > 0 ? '$count Incident Notification(s)' : 'Notifications',
          padding: compact ? EdgeInsets.zero : null,
          constraints: compact ? const BoxConstraints(minWidth: 34, minHeight: 34) : null,
          onPressed: _showIncidentAlertsDialog,
          icon: Icons8Icon(
            assetPath: count > 0
                ? 'assets/images/icons8-fluency-bell-active.png'
                : 'assets/images/icons8-fluency-bell.png',
            fallback: count > 0 ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
            size: compact ? 20 : 21,
          ),
        ),
        if (count > 0)
          Positioned(
            right: compact ? 3 : 6,
            top: compact ? 4 : 6,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.redAccent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _showIncidentAlertsDialog() async {
    final size = MediaQuery.of(context).size;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final visibleAlerts = _incidentAlerts;
          final unreadCount = _incidentAlerts.where((a) => !a.acknowledged).length;

          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: EdgeInsets.symmetric(
              horizontal: size.width < 600 ? 14 : 32,
              vertical: 20,
            ),
            child: Container(
              width: math.min(540.0, size.width * 0.94),
              height: math.min(540.0, size.height * 0.80),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFDDD6FE), width: 1.4),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF6D28D9).withValues(alpha: 0.14),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Simple, Presentable Header
                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 16, 14, 14),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFFFAF7FF), Color(0xFFF3E8FF)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFE9D5FF)),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFDDD6FE)),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              unreadCount > 0
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_none_rounded,
                              color: const Color(0xFF7C3AED),
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Notifications',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.spaceGrotesk(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF1E1038),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  unreadCount > 0
                                      ? '$unreadCount unread alert${unreadCount == 1 ? '' : 's'}'
                                      : 'All caught up',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: unreadCount > 0
                                        ? const Color(0xFFDC2626)
                                        : const Color(0xFF059669),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Tooltip(
                            message: 'Close',
                            child: InkWell(
                              onTap: () => Navigator.pop(ctx),
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  color: Color(0xFF475569),
                                  size: 17,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (_incidentAlerts.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: unreadCount > 0
                                    ? () {
                                        setState(() {
                                          for (final a in _incidentAlerts) {
                                            a.acknowledged = true;
                                          }
                                        });
                                        setDialogState(() {});
                                        _gateway.acknowledgeAllIncidents().catchError((_) {});
                                      }
                                    : null,
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                    gradient: unreadCount > 0
                                        ? const LinearGradient(
                                            colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
                                          )
                                        : null,
                                    color: unreadCount > 0 ? null : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: unreadCount > 0
                                        ? [
                                            BoxShadow(
                                              color: const Color(0xFF7C3AED).withValues(alpha: 0.28),
                                              blurRadius: 10,
                                              offset: const Offset(0, 4),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.done_all_rounded,
                                        size: 17,
                                        color: unreadCount > 0 ? Colors.white : const Color(0xFF94A3B8),
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            'Mark All Read',
                                            maxLines: 1,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: unreadCount > 0 ? Colors.white : const Color(0xFF94A3B8),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  setState(() => _incidentAlerts.clear());
                                  setDialogState(() {});
                                  _gateway.clearAllIncidents().catchError((_) {});
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF1F2),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFFECDD3)),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.delete_sweep_rounded,
                                        size: 17,
                                        color: Color(0xFFE11D48),
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            'Clear All',
                                            maxLines: 1,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: const Color(0xFFE11D48),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Clean, Simple Notification Cards List
                    Expanded(
                      child: visibleAlerts.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 92,
                                      height: 92,
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [Color(0xFFF5F3FF), Color(0xFFEDE9FE)],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        shape: BoxShape.circle,
                                        border: Border.all(color: const Color(0xFFDDD6FE), width: 1.5),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFF7C3AED).withValues(alpha: 0.12),
                                            blurRadius: 20,
                                            offset: const Offset(0, 8),
                                          ),
                                        ],
                                      ),
                                      child: const Icon(
                                        Icons.notifications_none_rounded,
                                        color: Color(0xFF7C3AED),
                                        size: 44,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      'No notification right now',
                                      style: GoogleFonts.spaceGrotesk(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFF1E1038),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                              itemCount: visibleAlerts.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (_, idx) {
                                final item = visibleAlerts[idx];
                                final isPromptWarning = item.stage == 'Prompt Safety Flag';
                                final isDeactivatedAlert = item.stage == 'Account Deactivated';
                                final isLifecycleAlert = isAccountLifecycleNotificationStage(item.stage);
                                final IconData leadingIcon = isPromptWarning
                                    ? Icons.gpp_bad_rounded
                                    : isDeactivatedAlert
                                        ? Icons.pause_circle_outline_rounded
                                        : item.stage == 'Child Profile Removed'
                                            ? Icons.person_remove_rounded
                                            : isLifecycleAlert
                                                ? Icons.person_off_rounded
                                                : Icons.info_outline_rounded;
                                final color = item.severity == IssueSeverity.critical
                                    ? const Color(0xFFE11D48)
                                    : item.severity == IssueSeverity.warning
                                        ? const Color(0xFFD97706)
                                        : const Color(0xFF7C3AED);
                                final ts =
                                    '${item.timestamp.hour.toString().padLeft(2, '0')}:${item.timestamp.minute.toString().padLeft(2, '0')}';

                                return Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: item.acknowledged
                                        ? const Color(0xFFF8FAFC)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: item.acknowledged
                                          ? const Color(0xFFE2E8F0)
                                          : color.withValues(alpha: 0.38),
                                      width: 1.2,
                                    ),
                                    boxShadow: item.acknowledged
                                        ? null
                                        : [
                                            BoxShadow(
                                              color: color.withValues(alpha: 0.07),
                                              blurRadius: 10,
                                              offset: const Offset(0, 3),
                                            ),
                                          ],
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          color: color.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(11),
                                        ),
                                        child: Icon(
                                          leadingIcon,
                                          color: color,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    item.title,
                                                    style: GoogleFonts.spaceGrotesk(
                                                      fontWeight: FontWeight.w800,
                                                      fontSize: 13.8,
                                                      color: const Color(0xFF1E1038),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  ts,
                                                  style: GoogleFonts.plusJakartaSans(
                                                    color: const Color(0xFF94A3B8),
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              item.message,
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 12.5,
                                                color: const Color(0xFF475569),
                                                fontWeight: FontWeight.w600,
                                                height: 1.38,
                                              ),
                                            ),
                                            if (!item.acknowledged ||
                                                isPromptWarning ||
                                                isDeactivatedAlert ||
                                                item.stage == 'Account Terminated') ...[
                                              const SizedBox(height: 8),
                                              Row(
                                                mainAxisAlignment: MainAxisAlignment.end,
                                                children: [
                                                  if (!item.acknowledged)
                                                    InkWell(
                                                      onTap: () {
                                                        setState(() => item.acknowledged = true);
                                                        setDialogState(() {});
                                                        _gateway.acknowledgeIncident(item.id).catchError((_) {});
                                                      },
                                                      borderRadius: BorderRadius.circular(8),
                                                      child: Padding(
                                                        padding: const EdgeInsets.symmetric(
                                                          horizontal: 8,
                                                          vertical: 4,
                                                        ),
                                                        child: Text(
                                                          'Mark Read',
                                                          style: GoogleFonts.plusJakartaSans(
                                                            color: const Color(0xFF64748B),
                                                            fontSize: 11.5,
                                                            fontWeight: FontWeight.w700,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  if (isPromptWarning ||
                                                      isDeactivatedAlert ||
                                                      item.stage == 'Account Terminated') ...[
                                                    const SizedBox(width: 8),
                                                    InkWell(
                                                      onTap: () {
                                                        Navigator.pop(ctx);
                                                        setState(() {
                                                          _userFlagFilter = isPromptWarning
                                                              ? 'WARNINGS'
                                                              : (isDeactivatedAlert
                                                                  ? 'DEACTIVATED'
                                                                  : 'TERMINATED');
                                                          _selectedTab = 'Users & Children';
                                                        });
                                                      },
                                                      borderRadius: BorderRadius.circular(8),
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(
                                                          horizontal: 10,
                                                          vertical: 5,
                                                        ),
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFFF5F3FF),
                                                          borderRadius: BorderRadius.circular(8),
                                                          border: Border.all(
                                                            color: const Color(0xFFDDD6FE),
                                                          ),
                                                        ),
                                                        child: Text(
                                                          'View User',
                                                          style: GoogleFonts.plusJakartaSans(
                                                            fontSize: 11.5,
                                                            fontWeight: FontWeight.w800,
                                                            color: const Color(0xFF6D28D9),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),

                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // Lottie Animation Empty State (adaptive mobile sizing)
  Widget _buildEmptyState(String msg) {
    final isMobile = MediaQuery.of(context).size.width < 600;
    return Container(
      padding: EdgeInsets.all(isMobile ? 20 : 28),
      alignment: Alignment.center,
      child: Column(
        children: [
          SizedBox(
            width: isMobile ? 92 : 130,
            height: isMobile ? 92 : 130,
            child: Lottie.asset(
              isMobile
                  ? 'assets/animations/admin_ai_orb.json'
                  : 'assets/animations/admin_data_analytics.json',
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => const Icon(Icons.auto_awesome_rounded, color: Color(0xFF8B5CF6), size: 40),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            msg,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontSize: isMobile ? 12.5 : 14),
          ),
        ],
      ),
    );
  }

  // High-Fidelity Lottie Radar Loading State (overflow-proof across phones)
  Widget _buildLoadingState() {
    final isMobile = MediaQuery.of(context).size.width < 600;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: isMobile ? 105 : 140,
              height: isMobile ? 105 : 140,
              child: Lottie.asset(
                'assets/animations/admin_radar_pulse.json',
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => const CircularProgressIndicator(color: Color(0xFF8B5CF6), strokeWidth: 3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
