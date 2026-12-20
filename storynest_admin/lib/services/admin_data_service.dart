import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../main.dart';
import '../models/admin_incident.dart';
import '../utils/api_config.dart';

class AdminSnapshot {
  final List<Map<String, dynamic>> users;
  final List<Map<String, dynamic>> children;
  final List<Map<String, dynamic>> stories;
  final List<BlockedKeywordRule> blockedKeywords;
  final List<AdminIncident> incidents;
  final List<PromptFlagRecord> promptFlags;
  final bool schemaSetupMissing;

  const AdminSnapshot({
    required this.users,
    required this.children,
    required this.stories,
    this.blockedKeywords = const [],
    this.incidents = const [],
    this.promptFlags = const [],
    this.schemaSetupMissing = false,
  });
}

/// Abstract persistence boundary for Admin dashboard data & actions.
abstract class AdminDataGateway {
  Future<AdminSnapshot> fetchDashboardSnapshot();

  Future<void> setUserSuspension({
    required String userId,
    required bool suspended,
    String? reason,
    int currentBadPromptCount = 0,
    int suspensionCount = 0,
    Duration duration = const Duration(days: 3),
  });

  Future<void> deleteUserAccount(String userId);

  Future<void> saveStoryModerationStatus({
    required String storyId,
    required String status,
    required String adminEmail,
  });

  Future<BlockedKeywordRule> addBlockedKeyword({
    required String word,
    required String severity,
    required String category,
    required String adminEmail,
  });

  Future<void> toggleBlockedKeyword({
    required String id,
    required bool isActive,
  });

  Future<void> deleteBlockedKeyword(String id);

  Future<AdminIncident> recordIncident(AdminIncident incident);

  Future<void> acknowledgeIncident(String id);

  Future<void> acknowledgeAllIncidents();

  Future<void> clearAllIncidents();
}

/// Live Supabase implementation with graceful degradation when optional setup
/// SQL (`supabase_admin_setup.sql`) has not yet been executed on the project.
class SupabaseAdminGateway implements AdminDataGateway {
  SupabaseClient get _client => Supabase.instance.client;

  bool _isMissingRelationOrColumn(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('42p01') ||
        msg.contains('42703') ||
        msg.contains('pgrst204') ||
        msg.contains('pgrst205') ||
        msg.contains('does not exist') ||
        msg.contains('could not find the table') ||
        msg.contains('schema cache');
  }

  /// Merges readable `profiles` rows with any `parent_id`/`user_id` owners seen
  /// in `children` or `stories`. Keeps an admin email ONLY when that UID owns
  /// generated stories or child profiles, and synthesizes labeled user records
  /// if `profiles` RLS hides parent rows before `supabase_admin_setup.sql` runs.
  static List<Map<String, dynamic>> mergeConnectedUsers({
    required List<Map<String, dynamic>> profiles,
    required List<Map<String, dynamic>> children,
    required List<Map<String, dynamic>> stories,
    List<PromptFlagRecord> promptFlags = const [],
    List<Map<String, dynamic>> terminatedAccounts = const [],
    List<AdminIncident> incidents = const [],
    String adminEmail = kAllowedAdminEmail,
  }) {
    final normalizedAdmin = adminEmail.toLowerCase();
    final childrenByParent = <String, List<Map<String, dynamic>>>{};
    final childToParent = <String, String>{};
    final ownerIdsWithActivity = <String>{};
    final emailByUid = <String, String>{};
    final badCountByUid = <String, int>{};

    for (final pf in promptFlags) {
      final pid = pf.parentId.trim();
      if (pid.isEmpty) continue;
      ownerIdsWithActivity.add(pid);
      if (pf.userEmail.isNotEmpty) {
        emailByUid[pid] = pf.userEmail;
      }
      if (pf.status != 'dismissed') {
        badCountByUid[pid] = (badCountByUid[pid] ?? 0) + 1;
      }
    }

    for (final child in children) {
      final cid = (child['id'] ?? '').toString();
      final pid = (child['parent_id'] ?? '').toString();
      if (pid.isNotEmpty) {
        ownerIdsWithActivity.add(pid);
        childrenByParent.putIfAbsent(pid, () => []).add(child);
        if (cid.isNotEmpty) {
          childToParent[cid] = pid;
        }
      }
    }

    for (final story in stories) {
      var pid = (story['parent_id'] ?? story['user_id'] ?? '').toString();
      if (pid.isEmpty) {
        final cid = (story['child_id'] ?? '').toString();
        if (cid.isNotEmpty) {
          pid = childToParent[cid] ?? '';
        }
      }
      if (pid.isNotEmpty) {
        ownerIdsWithActivity.add(pid);
      }
    }

    final merged = <Map<String, dynamic>>[];
    final seenIds = <String>{};
    final seenEmails = <String>{};

    for (final raw in profiles) {
      final uid = (raw['id'] ?? '').toString();
      if (uid.isEmpty || seenIds.contains(uid)) continue;
      final em = (raw['email'] ?? '').toString().trim().toLowerCase();
      final isAdminEmail = em == normalizedAdmin || em == 'admin@gmail.com';
      if (isAdminEmail && !ownerIdsWithActivity.contains(uid)) {
        continue;
      }
      seenIds.add(uid);
      if (em.isNotEmpty) seenEmails.add(em);
      merged.add(Map<String, dynamic>.from(raw));
    }

    for (final uid in ownerIdsWithActivity) {
      if (seenIds.contains(uid)) continue;
      seenIds.add(uid);
      final ownerChildren = childrenByParent[uid] ?? const [];
      final childNames = ownerChildren
          .map((c) => (c['name'] ?? '').toString().trim())
          .where((n) => n.isNotEmpty)
          .toList();
      final shortId = uid.length > 8 ? uid.substring(0, 8) : uid;
      final label = emailByUid[uid] ??
          (childNames.isNotEmpty
              ? 'Parent of ${childNames.take(2).join(', ')}'
                  '${childNames.length > 2 ? ' +${childNames.length - 2}' : ''} (UID $shortId)'
              : 'Connected User (UID $shortId)');
      if (label.contains('@')) seenEmails.add(label.trim().toLowerCase());
      merged.add({
        'id': uid,
        'email': label,
        'is_suspended': false,
        'is_deactivated': false,
        'is_terminated': false,
        'suspended_reason': null,
        if ((badCountByUid[uid] ?? 0) > 0) 'bad_prompt_count': badCountByUid[uid],
        '_synthetic': true,
      });
    }

    // Merge parent-terminated account records so Admin visibly sees them as TERMINATED
    for (final term in terminatedAccounts) {
      final uid = (term['id'] ?? '').toString().trim();
      final email = (term['email'] ?? '').toString().trim();
      final normEmail = email.toLowerCase();
      if (uid.isEmpty && normEmail.isEmpty) continue;
      if (normEmail == normalizedAdmin || normEmail == 'admin@gmail.com') continue;
      if ((uid.isNotEmpty && seenIds.contains(uid)) ||
          (normEmail.isNotEmpty && seenEmails.contains(normEmail))) {
        continue;
      }
      if (uid.isNotEmpty) seenIds.add(uid);
      if (normEmail.isNotEmpty) seenEmails.add(normEmail);
      merged.add({
        'id': uid.isNotEmpty ? uid : 'term_${normEmail.hashCode}',
        'email': email.isNotEmpty ? email : 'Terminated User',
        'is_suspended': false,
        'is_deactivated': false,
        'is_terminated': true,
        'terminated_at': term['terminated_at'] ?? term['created_at'],
        'terminated_reason': (term['reason'] ?? 'Terminated by parent').toString(),
        'suspended_reason': null,
      });
    }

    for (final inc in incidents) {
      if (inc.stage.trim() != 'Account Terminated') continue;
      final match = RegExp(r'^([^\s]+@[^\s]+)').firstMatch(inc.message.trim());
      final email = (match?.group(1) ?? '').trim();
      final normEmail = email.toLowerCase();
      if (normEmail.isEmpty ||
          normEmail == normalizedAdmin ||
          normEmail == 'admin@gmail.com' ||
          seenEmails.contains(normEmail)) {
        continue;
      }
      seenEmails.add(normEmail);
      merged.add({
        'id': 'term_${normEmail.hashCode}',
        'email': email,
        'is_suspended': false,
        'is_deactivated': false,
        'is_terminated': true,
        'terminated_at': inc.timestamp.toUtc().toIso8601String(),
        'terminated_reason': 'Terminated by parent',
        'suspended_reason': null,
      });
    }

    return merged;
  }

  @override
  Future<AdminSnapshot> fetchDashboardSnapshot() async {
    try {
      await _client.functions
          .invoke('purge-expired-accounts')
          .timeout(const Duration(seconds: 4));
    } catch (_) {}

    final profilesResponse = await _client.from('profiles').select();
    final rawProfiles = List<Map<String, dynamic>>.from(profilesResponse);

    final childrenResponse = await _client.from('children').select();
    final children = List<Map<String, dynamic>>.from(childrenResponse);

    final storiesResponse = await _client
        .from('stories')
        .select(
          'id, child_id, parent_id, title, content, prompt, created_at, cover_image, page_images, voice_cast, moderation_status, moderated_at, moderated_by, generation_source',
        )
        .order('created_at', ascending: false);
    final stories = List<Map<String, dynamic>>.from(storiesResponse);

    bool schemaMissing = false;
    if (rawProfiles.isNotEmpty && !rawProfiles.first.containsKey('is_suspended')) {
      schemaMissing = true;
    }
    if (stories.isNotEmpty && !stories.first.containsKey('moderation_status')) {
      schemaMissing = true;
    }

    List<PromptFlagRecord> promptFlags = [];
    try {
      final pfRows = await _client
          .from('prompt_flags')
          .select()
          .order('created_at', ascending: false)
          .limit(200);
      promptFlags = List<Map<String, dynamic>>.from(pfRows)
          .map(PromptFlagRecord.fromMap)
          .where((p) => p.parentId.isNotEmpty)
          .toList();
    } catch (e) {
      if (_isMissingRelationOrColumn(e)) {
        schemaMissing = true;
      } else {
        debugPrint('Prompt flags fetch note: $e');
      }
    }

    List<AdminIncident> incidents = [];
    try {
      final incRows = await _client
          .from('admin_incidents')
          .select()
          .order('created_at', ascending: false)
          .limit(40);
      incidents = List<Map<String, dynamic>>.from(incRows)
          .map(AdminIncident.fromMap)
          .toList();
    } catch (e) {
      if (_isMissingRelationOrColumn(e)) {
        schemaMissing = true;
      } else {
        debugPrint('Incidents fetch note: $e');
      }
    }

    // Fetch live prompt flags & incidents from the AWS FastAPI Backend relay as well
    for (final base in ApiConfig.candidateBaseUrls) {
      try {
        final relayResp = await http
            .get(Uri.parse('$base/api/admin/prompt-flags'))
            .timeout(const Duration(seconds: 5));
        if (relayResp.statusCode == 200) {
          final decoded = jsonDecode(relayResp.body);
          if (decoded is Map) {
            final rawFlags = decoded['prompt_flags'];
            if (rawFlags is List) {
              final existingFlagKeys = promptFlags
                  .map((p) => '${p.parentId}|${p.promptExcerpt}')
                  .toSet();
              for (final item in rawFlags) {
                if (item is Map) {
                  final pf = PromptFlagRecord.fromMap(Map<String, dynamic>.from(item));
                  if (pf.parentId.isNotEmpty &&
                      existingFlagKeys.add('${pf.parentId}|${pf.promptExcerpt}')) {
                    promptFlags.add(pf);
                  }
                }
              }
            }
            final rawIncs = decoded['incidents'];
            if (rawIncs is List) {
              final existingIncKeys = incidents
                  .map((i) => '${i.stage}|${i.message}')
                  .toSet();
              for (final item in rawIncs) {
                if (item is Map) {
                  final inc = AdminIncident.fromMap(Map<String, dynamic>.from(item));
                  if (existingIncKeys.add('${inc.stage}|${inc.message}')) {
                    incidents.add(inc);
                  }
                }
              }
            }
            schemaMissing = false;
            break;
          }
        }
      } catch (_) {}
    }

    promptFlags.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    incidents.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    List<Map<String, dynamic>> terminatedAccounts = [];
    try {
      final termRows = await _client
          .from('terminated_accounts')
          .select()
          .order('terminated_at', ascending: false);
      terminatedAccounts = List<Map<String, dynamic>>.from(termRows);
    } catch (_) {}

    final users = mergeConnectedUsers(
      profiles: rawProfiles,
      children: children,
      stories: stories,
      promptFlags: promptFlags,
      terminatedAccounts: terminatedAccounts,
      incidents: incidents,
    );

    List<BlockedKeywordRule> blockedKeywords = const [];
    try {
      final kwRows = await _client
          .from('blocked_keywords')
          .select()
          .order('created_at', ascending: false);
      blockedKeywords = List<Map<String, dynamic>>.from(kwRows)
          .map(BlockedKeywordRule.fromMap)
          .where((k) => k.word.isNotEmpty)
          .toList();
    } catch (e) {
      if (!_isMissingRelationOrColumn(e)) {
        debugPrint('Blocked keywords fetch note: $e');
      }
    }

    return AdminSnapshot(
      users: users,
      children: children,
      stories: stories,
      blockedKeywords: blockedKeywords,
      incidents: incidents,
      promptFlags: promptFlags,
      schemaSetupMissing: schemaMissing,
    );
  }

  @override
  Future<void> setUserSuspension({
    required String userId,
    required bool suspended,
    String? reason,
    int currentBadPromptCount = 0,
    int suspensionCount = 0,
    Duration duration = const Duration(days: 3),
  }) async {
    final nowUtc = DateTime.now().toUtc();
    if (!suspended) {
      int effectiveBad = currentBadPromptCount;
      try {
        final row = await _client
            .from('profiles')
            .select('bad_prompt_count')
            .eq('id', userId)
            .maybeSingle();
        final dbBad = (row?['bad_prompt_count'] as num?)?.toInt() ?? 0;
        effectiveBad = math.max(effectiveBad, dbBad);
      } catch (_) {}

      await _client.from('profiles').update({
        'is_suspended': false,
        'suspended_reason': null,
        'suspended_at': null,
        'suspended_until': null,
        'is_deactivated': false,
        'deactivated_at': null,
        'warning_cycle_start': effectiveBad,
        'warning_limit': effectiveBad + 5,
      }).eq('id', userId);
      return;
    }

    await _client.from('profiles').update({
      'is_suspended': true,
      'suspended_reason':
          reason?.trim().isNotEmpty == true ? reason!.trim() : 'Restricted by StoryNest Administrator',
      'suspended_at': nowUtc.toIso8601String(),
      'suspended_until': nowUtc.add(duration).toIso8601String(),
      'suspension_count': suspensionCount + 1,
    }).eq('id', userId);
  }

  @override
  Future<void> deleteUserAccount(String userId) async {
    final res = await _client.functions.invoke(
      'admin-delete-user',
      body: {'userId': userId},
    );
    if (res.status != 200) {
      throw Exception('Failed to remove user (HTTP ${res.status})');
    }
  }

  @override
  Future<void> saveStoryModerationStatus({
    required String storyId,
    required String status,
    required String adminEmail,
  }) async {
    await _client.from('stories').update({
      'moderation_status': status,
      'moderated_at': DateTime.now().toUtc().toIso8601String(),
      'moderated_by': adminEmail,
    }).eq('id', storyId);
  }

  @override
  Future<BlockedKeywordRule> addBlockedKeyword({
    required String word,
    required String severity,
    required String category,
    required String adminEmail,
  }) async {
    final inserted = await _client
        .from('blocked_keywords')
        .insert({
          'word': word.trim().toLowerCase(),
          'severity': severity.toUpperCase() == 'MEDIUM' ? 'MEDIUM' : 'HIGH',
          'category': category.trim().isEmpty ? 'Custom Blocked Keyword' : category.trim(),
          'is_active': true,
          'created_by': adminEmail,
        })
        .select()
        .single();
    return BlockedKeywordRule.fromMap(inserted);
  }

  @override
  Future<void> toggleBlockedKeyword({
    required String id,
    required bool isActive,
  }) async {
    await _client.from('blocked_keywords').update({'is_active': isActive}).eq('id', id);
  }

  @override
  Future<void> deleteBlockedKeyword(String id) async {
    await _client.from('blocked_keywords').delete().eq('id', id);
  }

  @override
  Future<AdminIncident> recordIncident(AdminIncident incident) async {
    try {
      final inserted = await _client
          .from('admin_incidents')
          .insert(incident.toInsertMap())
          .select()
          .single();
      return AdminIncident.fromMap(inserted);
    } catch (_) {
      return incident;
    }
  }

  @override
  Future<void> acknowledgeIncident(String id) async {
    try {
      await _client.from('admin_incidents').update({'acknowledged': true}).eq('id', id);
    } catch (_) {}
    for (final base in ApiConfig.candidateBaseUrls) {
      try {
        final resp = await http
            .post(
              Uri.parse('$base/api/admin/incidents/ack'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'id': id}),
            )
            .timeout(const Duration(seconds: 4));
        if (resp.statusCode == 200) break;
      } catch (_) {}
    }
  }

  @override
  Future<void> acknowledgeAllIncidents() async {
    try {
      await _client.from('admin_incidents').update({'acknowledged': true}).eq('acknowledged', false);
    } catch (_) {}
    for (final base in ApiConfig.candidateBaseUrls) {
      try {
        final resp = await http
            .post(
              Uri.parse('$base/api/admin/incidents/ack'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({}),
            )
            .timeout(const Duration(seconds: 4));
        if (resp.statusCode == 200) break;
      } catch (_) {}
    }
  }

  @override
  Future<void> clearAllIncidents() async {
    try {
      await _client.from('admin_incidents').delete().neq('stage', '__never_matches__');
    } catch (_) {}
    for (final base in ApiConfig.candidateBaseUrls) {
      try {
        final resp = await http
            .delete(Uri.parse('$base/api/admin/incidents'))
            .timeout(const Duration(seconds: 4));
        if (resp.statusCode == 200) break;
      } catch (_) {}
    }
  }
}
