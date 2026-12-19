import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/admin_incident.dart';
import '../utils/content_moderator.dart';
import 'aesthetic_telemetry.dart';
import 'icons8_icon.dart';
import 'story_inspector_dialog.dart';

/// Shared helper to render story cover artwork from HTTP URLs, base64 data URIs,
/// or fallback `page_images` entries without throwing on malformed payloads.
Widget buildStoryCoverThumbnail(
  Map<String, dynamic> story, {
  double size = 56,
  double borderRadius = 12,
}) {
  String? rawCover = (story['cover_image'] ?? '').toString().trim();
  if (rawCover.isEmpty) {
    final pageImgs = extractStoryPageImages(story);
    if (pageImgs.isNotEmpty) {
      rawCover = pageImgs.values.first;
    }
  }

  Widget fallbackBox() => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFFEDE9FE),
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: const Color(0xFFDDD6FE)),
        ),
        padding: const EdgeInsets.all(10),
        child: Image.asset(
          'assets/images/icons8-book-100.png',
          fit: BoxFit.contain,
          errorBuilder: (c, e, s) => const Icon(
            Icons.auto_stories_rounded,
            color: Color(0xFF7C3AED),
            size: 24,
          ),
        ),
      );

  if (rawCover.isEmpty) {
    return fallbackBox();
  }

  if (rawCover.startsWith('data:image/')) {
    try {
      final b64 = rawCover.contains(',') ? rawCover.split(',').last : rawCover;
      final Uint8List bytes = base64Decode(b64);
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (c, e, s) => fallbackBox(),
        ),
      );
    } catch (_) {
      return fallbackBox();
    }
  }

  if (rawCover.startsWith('http://') || rawCover.startsWith('https://')) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.network(
        rawCover,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (c, e, s) => fallbackBox(),
      ),
    );
  }

  return fallbackBox();
}

class StoryBranchLogicInfo {
  final int index;
  final String optionText;
  final List<String> sceneTexts;

  const StoryBranchLogicInfo({
    required this.index,
    required this.optionText,
    required this.sceneTexts,
  });
}

class StoryBreakdownSummary {
  final int introSceneCount;
  final List<StoryBranchLogicInfo> branches;

  const StoryBreakdownSummary({
    required this.introSceneCount,
    required this.branches,
  });

  int get branchSceneCount => branches.fold<int>(0, (sum, b) => sum + b.sceneTexts.length);
  int get totalSceneCount => introSceneCount + branchSceneCount;
}

/// Extracts intro scene count, branch logics, and all scene texts inside each branch.
StoryBreakdownSummary extractStoryBreakdown(
  Map<String, dynamic> story, [
  Map<String, dynamic>? parsedContent,
]) {
  final parsed = parsedContent ?? AdminTelemetryCalculator.decodeStoryContent(story['content']);
  if (parsed == null) {
    return const StoryBreakdownSummary(introSceneCount: 0, branches: []);
  }

  final introPages = parsed['introduction_pages'];
  final int introCount;
  if (introPages is List && introPages.isNotEmpty) {
    introCount = introPages.length;
  } else if ((parsed['introduction'] ?? '').toString().trim().isNotEmpty) {
    introCount = 1;
  } else {
    introCount = 0;
  }

  final rawChoices = parsed['choices'];
  final rawChoiceStages = parsed['choice_stages'];
  final branches = <StoryBranchLogicInfo>[];

  void collectBranchList(dynamic list, {int? roundNumber}) {
    if (list is! List) return;
    for (int i = 0; i < list.length; i++) {
      final item = list[i];
      if (item is! Map) {
        final txt = item.toString().trim();
        branches.add(
          StoryBranchLogicInfo(
            index: branches.length + 1,
            optionText: 'Branch ${branches.length + 1}',
            sceneTexts: txt.isEmpty ? const [] : [txt],
          ),
        );
        continue;
      }

      final rawOpt = (item['option_text'] ?? item['title'] ?? 'Branch ${branches.length + 1}')
          .toString()
          .trim();
      final prefix = roundNumber != null ? 'Round $roundNumber • ' : '';
      final optionText = '$prefix${rawOpt.isEmpty ? 'Branch ${branches.length + 1}' : rawOpt}';
      final sceneTexts = <String>[];
      final contPages = item['continuation_pages'];
      if (contPages is List && contPages.isNotEmpty) {
        for (final p in contPages) {
          final text = p is Map
              ? (p['page_text'] ?? p['text'] ?? '').toString().trim()
              : p.toString().trim();
          if (text.isNotEmpty) {
            sceneTexts.add(text);
          } else {
            sceneTexts.add('Scene ${sceneTexts.length + 1}');
          }
        }
      } else {
        final contText = (item['continuation'] ?? '').toString().trim();
        if (contText.isNotEmpty) {
          sceneTexts.add(contText);
        }
      }

      branches.add(
        StoryBranchLogicInfo(
          index: branches.length + 1,
          optionText: optionText,
          sceneTexts: sceneTexts,
        ),
      );
    }
  }

  final hasExtraStages = rawChoiceStages is List && rawChoiceStages.isNotEmpty;
  collectBranchList(rawChoices, roundNumber: hasExtraStages ? 1 : null);
  if (rawChoiceStages is List) {
    for (int sIdx = 0; sIdx < rawChoiceStages.length; sIdx++) {
      collectBranchList(rawChoiceStages[sIdx], roundNumber: sIdx + 2);
    }
  }

  return StoryBreakdownSummary(
    introSceneCount: introCount,
    branches: branches,
  );
}

class _ConnectedUserDirectoryEntry {
  final String id;
  final Map<String, dynamic> user;
  final List<Map<String, dynamic>> stories;
  final List<Map<String, dynamic>> children;
  final int flaggedCount;

  const _ConnectedUserDirectoryEntry({
    required this.id,
    required this.user,
    required this.stories,
    required this.children,
    required this.flaggedCount,
  });

  String get displayLabel => (user['email'] ?? 'Parent Account').toString();
  bool get isSuspended => user['is_suspended'] == true;
}

/// Inspect-only Stories Audit Browser:
/// 1. Shows all connected app users with child profiles & generated story counts.
/// 2. Picking any user reveals all of their generated stories with filters & search.
/// 3. Admin can inspect any story (cover artwork, scene images, narrator/character voices)
///    without any deletion capability.
class StoriesCatalogTab extends StatefulWidget {
  final List<Map<String, dynamic>> users;
  final List<Map<String, dynamic>> children;
  final List<Map<String, dynamic>> stories;
  final Map<String, StoryModerationReport> moderationReports;
  final String? selectedUserId;
  final ValueChanged<String?>? onSelectedUserChanged;
  final String Function(Map<String, dynamic> story) resolveParentId;
  final String Function(Map<String, dynamic> story) resolveParentEmail;
  final String Function(Map<String, dynamic> story) resolveChildName;
  final void Function(Map<String, dynamic> story) onInspectStory;

  const StoriesCatalogTab({
    super.key,
    required this.users,
    this.children = const [],
    required this.stories,
    required this.moderationReports,
    this.selectedUserId,
    this.onSelectedUserChanged,
    required this.resolveParentId,
    required this.resolveParentEmail,
    required this.resolveChildName,
    required this.onInspectStory,
  });

  @override
  State<StoriesCatalogTab> createState() => _StoriesCatalogTabState();
}

class _StoriesCatalogTabState extends State<StoriesCatalogTab> {
  final TextEditingController _userSearchController = TextEditingController();
  final TextEditingController _storySearchController = TextEditingController();
  String _userSearchQuery = '';
  String _storySearchQuery = '';
  String _statusFilter = 'ALL';
  String? _localSelectedUserId;
  String? _selectedChildId;

  String? get _activeUserId => widget.onSelectedUserChanged != null
      ? widget.selectedUserId
      : _localSelectedUserId;

  void _setSelectedUser(String? userId) {
    final normalized = (userId ?? '').trim();
    final next = normalized.isEmpty ? null : normalized;
    if (next != _activeUserId) {
      _storySearchController.clear();
      _storySearchQuery = '';
      _statusFilter = 'ALL';
      _selectedChildId = null;
    }
    if (widget.onSelectedUserChanged != null) {
      widget.onSelectedUserChanged!(next);
    } else {
      setState(() => _localSelectedUserId = next);
    }
  }

  @override
  void dispose() {
    _userSearchController.dispose();
    _storySearchController.dispose();
    super.dispose();
  }

  bool _isStoryActivelyFlagged(Map<String, dynamic> story) {
    final sid = (story['id'] ?? '').toString();
    final report = widget.moderationReports[sid] ?? StoryModerationReport.clean;
    final dbStatus = (story['moderation_status'] ?? 'pending').toString().toLowerCase();
    return report.isFlagged && dbStatus != 'dismissed' && dbStatus != 'approved';
  }

  List<_ConnectedUserDirectoryEntry> _buildConnectedUsersDirectory() {
    final usersById = <String, Map<String, dynamic>>{};
    for (final u in widget.users) {
      final uid = (u['id'] ?? '').toString().trim();
      if (uid.isNotEmpty) {
        usersById[uid] = u;
      }
    }

    final storiesByUser = <String, List<Map<String, dynamic>>>{};
    for (final s in widget.stories) {
      final pid = widget.resolveParentId(s).trim();
      if (pid.isEmpty) continue;
      storiesByUser.putIfAbsent(pid, () => []).add(s);
      usersById.putIfAbsent(
        pid,
        () => {
          'id': pid,
          'email': widget.resolveParentEmail(s),
          'is_suspended': false,
        },
      );
    }

    final childrenByUser = <String, List<Map<String, dynamic>>>{};
    for (final c in widget.children) {
      final pid = (c['parent_id'] ?? '').toString().trim();
      if (pid.isNotEmpty) {
        childrenByUser.putIfAbsent(pid, () => []).add(c);
      }
    }

    final entries = usersById.entries.map((entry) {
      final uid = entry.key;
      final userStories = storiesByUser[uid] ?? const <Map<String, dynamic>>[];
      final userChildren = childrenByUser[uid] ?? const <Map<String, dynamic>>[];
      final flaggedCount = userStories.where(_isStoryActivelyFlagged).length;
      return _ConnectedUserDirectoryEntry(
        id: uid,
        user: entry.value,
        stories: userStories,
        children: userChildren,
        flaggedCount: flaggedCount,
      );
    }).toList();

    entries.sort((a, b) {
      final cmp = b.stories.length.compareTo(a.stories.length);
      if (cmp != 0) return cmp;
      return a.displayLabel.toLowerCase().compareTo(b.displayLabel.toLowerCase());
    });
    return entries;
  }

  List<_ConnectedUserDirectoryEntry> _filterDirectoryUsers(
    List<_ConnectedUserDirectoryEntry> allUsers,
  ) {
    final q = _userSearchQuery.toLowerCase().trim();
    if (q.isEmpty) return allUsers;
    return allUsers.where((entry) {
      final email = entry.displayLabel.toLowerCase();
      final uid = entry.id.toLowerCase();
      final childMatch = entry.children.any(
        (c) => (c['name'] ?? '').toString().toLowerCase().contains(q),
      );
      return email.contains(q) || uid.contains(q) || childMatch;
    }).toList();
  }

  List<Map<String, dynamic>> _childFiltersForUser(_ConnectedUserDirectoryEntry pickedUser) {
    final childrenById = <String, Map<String, dynamic>>{};
    for (final c in pickedUser.children) {
      final cid = (c['id'] ?? '').toString().trim();
      if (cid.isNotEmpty) {
        childrenById[cid] = Map<String, dynamic>.from(c);
      }
    }
    for (final s in pickedUser.stories) {
      final cid = (s['child_id'] ?? '').toString().trim();
      if (cid.isNotEmpty && !childrenById.containsKey(cid)) {
        childrenById[cid] = {
          'id': cid,
          'name': widget.resolveChildName(s),
        };
      }
    }
    return childrenById.values.toList();
  }

  List<Map<String, dynamic>> _filteredUserStories(
    List<Map<String, dynamic>> userStories, {
    String? childId,
  }) {
    final q = _storySearchQuery.toLowerCase().trim();
    final pickedChild = (childId ?? '').trim();
    return userStories.where((story) {
      if (pickedChild.isNotEmpty &&
          (story['child_id'] ?? '').toString().trim() != pickedChild) {
        return false;
      }

      final sid = (story['id'] ?? '').toString();
      final report = widget.moderationReports[sid] ?? StoryModerationReport.clean;
      final dbStatus = (story['moderation_status'] ?? 'pending').toString().toLowerCase();
      final isFlagged = report.isFlagged && dbStatus != 'dismissed' && dbStatus != 'approved';

      if (_statusFilter == 'FLAGGED' && !isFlagged) return false;
      if (_statusFilter == 'CLEAN' && isFlagged) return false;

      if (q.isEmpty) return true;
      final title = (story['title'] ?? '').toString().toLowerCase();
      final prompt = (story['prompt'] ?? '').toString().toLowerCase();
      final child = widget.resolveChildName(story).toLowerCase();
      return title.contains(q) || prompt.contains(q) || child.contains(q);
    }).toList();
  }

  String _formatDate(dynamic raw) {
    final dt = raw != null ? DateTime.tryParse(raw.toString())?.toLocal() : null;
    if (dt == null) return 'Recent';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final directoryUsers = _buildConnectedUsersDirectory();
    final activeUid = (_activeUserId ?? '').trim();
    final _ConnectedUserDirectoryEntry? pickedUser = activeUid.isEmpty
        ? null
        : directoryUsers.cast<_ConnectedUserDirectoryEntry?>().firstWhere(
              (u) => u?.id == activeUid,
              orElse: () => null,
            );

    final childAccounts = pickedUser == null
        ? const <Map<String, dynamic>>[]
        : _childFiltersForUser(pickedUser);
    final validSelectedChild = (_selectedChildId != null &&
            childAccounts.any((c) => (c['id'] ?? '').toString() == _selectedChildId))
        ? _selectedChildId
        : null;
    final pickedStories = pickedUser == null
        ? const <Map<String, dynamic>>[]
        : _filteredUserStories(pickedUser.stories, childId: validSelectedChild);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(directoryUsers, pickedUser, pickedStories.length),
          const SizedBox(height: 16),
          if (pickedUser == null)
            ..._buildConnectedUsersDirectorySection(directoryUsers)
          else
            ..._buildPickedUserStoriesSection(
              directoryUsers,
              pickedUser,
              childAccounts,
              validSelectedChild,
              pickedStories,
            ),
        ],
      ),
    );
  }

  Widget _buildHeader(
    List<_ConnectedUserDirectoryEntry> directoryUsers,
    _ConnectedUserDirectoryEntry? pickedUser,
    int visiblePickedCount,
  ) {
    final totalStories = widget.stories.length;
    final pillText = pickedUser == null
        ? '${directoryUsers.length} ${directoryUsers.length == 1 ? 'User' : 'Users'} • $totalStories Stories'
        : '$visiblePickedCount of ${pickedUser.stories.length} ${pickedUser.stories.length == 1 ? 'Story' : 'Stories'}';

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 10,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFEDE9FE),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFD8B4FE)),
                ),
                child: Image.asset(
                  'assets/images/icons8-story-audit-96.png',
                  width: 24,
                  height: 24,
                  errorBuilder: (c, e, s) => const Icon(
                    Icons.auto_stories_rounded,
                    color: Color(0xFF7C3AED),
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'All Stories Audit Browser',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF1E1038),
                      ),
                    ),
                    Text(
                      pickedUser == null
                          ? 'Pick any connected user below to view and inspect their generated stories (read-only).'
                          : 'Viewing generated stories, artwork & narrator voices for ${pickedUser.displayLabel}.',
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
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF7C3AED).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: 0.3)),
          ),
          child: Text(
            pillText,
            style: GoogleFonts.jetBrainsMono(
              color: const Color(0xFF6D28D9),
              fontWeight: FontWeight.bold,
              fontSize: 11.5,
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildConnectedUsersDirectorySection(
    List<_ConnectedUserDirectoryEntry> directoryUsers,
  ) {
    final visibleUsers = _filterDirectoryUsers(directoryUsers);

    return [
      TextField(
        controller: _userSearchController,
        onChanged: (v) => setState(() => _userSearchQuery = v),
        style: const TextStyle(color: Color(0xFF1E1038), fontSize: 13),
        decoration: InputDecoration(
          hintText: 'Search connected users by email, child name, or UID...',
          hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
          prefixIcon: Padding(
            padding: const EdgeInsets.all(12),
            child: Image.asset(
              'assets/images/icons8-search-96.png',
              width: 18,
              height: 18,
              color: const Color(0xFF64748B),
              errorBuilder: (c, e, s) => const Icon(Icons.person_search_rounded, color: Color(0xFF64748B), size: 19),
            ),
          ),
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
                    setState(() => _userSearchQuery = '');
                  },
                )
              : null,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFDDD6FE)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFDDD6FE)),
          ),
        ),
      ),
      const SizedBox(height: 14),
      if (directoryUsers.isEmpty)
        GlassSurfaceCard(
          padding: const EdgeInsets.all(24),
          borderRadius: 18,
          child: Center(
            child: Text(
              'No connected users found yet.',
              style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontSize: 13),
            ),
          ),
        )
      else if (visibleUsers.isEmpty)
        GlassSurfaceCard(
          padding: const EdgeInsets.all(24),
          borderRadius: 18,
          child: Center(
            child: Text(
              'No connected users match your search.',
              style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontSize: 13),
            ),
          ),
        )
      else
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: visibleUsers.length,
          separatorBuilder: (c, i) => const SizedBox(height: 12),
          itemBuilder: (c, idx) => _buildConnectedUserCard(visibleUsers[idx]),
        ),
    ];
  }

  Widget _buildConnectedUserCard(_ConnectedUserDirectoryEntry entry) {
    final childNames = entry.children
        .map((c) => (c['name'] ?? '').toString().trim())
        .where((n) => n.isNotEmpty)
        .toList();
    final shortUid = entry.id.length > 8 ? '${entry.id.substring(0, 8)}...' : entry.id;
    final accent = entry.isSuspended || entry.flaggedCount > 0
        ? Colors.redAccent
        : const Color(0xFF7C3AED);

    return GlassSurfaceCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 18,
      accentColor: accent,
      enableHover: true,
      child: InkWell(
        onTap: () => _setSelectedUser(entry.id),
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: entry.isSuspended
                      ? Colors.redAccent.withValues(alpha: 0.14)
                      : const Color(0xFFEDE9FE),
                  child: Text(
                    entry.displayLabel.isNotEmpty
                        ? entry.displayLabel[0].toUpperCase()
                        : 'U',
                    style: GoogleFonts.spaceGrotesk(
                      color: entry.isSuspended
                          ? Colors.redAccent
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
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            entry.displayLabel,
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF1E1038),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: (entry.isSuspended ? Colors.redAccent : const Color(0xFF10B981))
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              entry.isSuspended ? 'SUSPENDED' : 'ACTIVE',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                color: entry.isSuspended
                                    ? Colors.redAccent
                                    : const Color(0xFF059669),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'UID: $shortUid'
                        '${childNames.isNotEmpty ? ' • Children: ${childNames.join(', ')}' : ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: const Color(0xFF64748B),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _metaChip(
                      '${entry.stories.length} ${entry.stories.length == 1 ? 'Story' : 'Stories'}',
                      const Color(0xFF7C3AED),
                    ),
                    _metaChip(
                      '${entry.children.length} ${entry.children.length == 1 ? 'Child' : 'Children'}',
                      const Color(0xFF0284C7),
                    ),
                    if (entry.flaggedCount > 0)
                      _metaChip(
                        '${entry.flaggedCount} Flagged',
                        Colors.redAccent,
                      ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: () => _setSelectedUser(entry.id),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: Image.asset(
                    'assets/images/icons8-book-100.png',
                    width: 15,
                    height: 15,
                    color: Colors.white,
                    errorBuilder: (c, e, s) => const Icon(Icons.auto_stories_rounded, size: 15),
                  ),
                  label: Text(
                    'View Stories (${entry.stories.length})',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildPickedUserStoriesSection(
    List<_ConnectedUserDirectoryEntry> directoryUsers,
    _ConnectedUserDirectoryEntry pickedUser,
    List<Map<String, dynamic>> childAccounts,
    String? validSelectedChild,
    List<Map<String, dynamic>> filtered,
  ) {
    final childNames = childAccounts
        .map((c) => (c['name'] ?? '').toString().trim())
        .where((n) => n.isNotEmpty)
        .toList();

    final storyCountsByChild = <String, int>{};
    for (final s in pickedUser.stories) {
      final cid = (s['child_id'] ?? '').toString().trim();
      if (cid.isNotEmpty) {
        storyCountsByChild[cid] = (storyCountsByChild[cid] ?? 0) + 1;
      }
    }

    return [
      GlassSurfaceCard(
        padding: const EdgeInsets.all(14),
        borderRadius: 16,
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
                OutlinedButton.icon(
                  onPressed: () => _setSelectedUser(null),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF6D28D9),
                    side: const BorderSide(color: Color(0xFFDDD6FE)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  icon: const Icons8Icon(
                    assetPath: 'assets/images/icons8-fluency-back.png',
                    fallback: Icons.arrow_back_rounded,
                    size: 16,
                  ),
                  label: Text(
                    'All Users',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
                Container(
                  constraints: const BoxConstraints(maxWidth: 260),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF7FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFDDD6FE)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: pickedUser.id,
                      isDense: true,
                      isExpanded: true,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1E1038),
                      ),
                      items: directoryUsers.map((entry) {
                        return DropdownMenuItem<String>(
                          value: entry.id,
                          child: Text(
                            '${entry.displayLabel} (${entry.stories.length})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (v) {
                        if (v != null && v.isNotEmpty) {
                          _setSelectedUser(v);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(color: Color(0xFFEDE9FE), height: 1),
            const SizedBox(height: 10),
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: pickedUser.isSuspended
                      ? Colors.redAccent.withValues(alpha: 0.14)
                      : const Color(0xFFEDE9FE),
                  child: Text(
                    pickedUser.displayLabel.isNotEmpty
                        ? pickedUser.displayLabel[0].toUpperCase()
                        : 'U',
                    style: GoogleFonts.spaceGrotesk(
                      color: pickedUser.isSuspended
                          ? Colors.redAccent
                          : const Color(0xFF6D28D9),
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pickedUser.displayLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF1E1038),
                        ),
                      ),
                      Text(
                        '${pickedUser.stories.length} generated • '
                        '${pickedUser.children.length} ${pickedUser.children.length == 1 ? 'child' : 'children'}'
                        '${childNames.isNotEmpty ? ' (${childNames.join(', ')})' : ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          color: const Color(0xFF64748B),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),

      if (childAccounts.isNotEmpty) ...[
        GlassSurfaceCard(
          padding: const EdgeInsets.all(14),
          borderRadius: 16,
          accentColor: const Color(0xFF0284C7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Image.asset(
                    'assets/images/icons8-child-profile-96.png',
                    width: 18,
                    height: 18,
                    errorBuilder: (c, e, s) => const Icon(Icons.child_care_rounded, color: Color(0xFF0284C7), size: 17),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      'PICK CHILD ACCOUNT (${childAccounts.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0369A1),
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  ChoiceChip(
                    label: Text(
                      'All Children (${pickedUser.stories.length})',
                      style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 11.5),
                    ),
                    selected: validSelectedChild == null,
                    selectedColor: const Color(0xFF0284C7),
                    backgroundColor: const Color(0xFFF8FAFC),
                    labelStyle: TextStyle(
                      color: validSelectedChild == null ? Colors.white : const Color(0xFF334155),
                    ),
                    onSelected: (_) => setState(() => _selectedChildId = null),
                  ),
                  ...childAccounts.map((child) {
                    final cid = (child['id'] ?? '').toString().trim();
                    final cname = (child['name'] ?? 'Child').toString().trim();
                    final count = storyCountsByChild[cid] ?? 0;
                    final isSelected = validSelectedChild == cid;
                    return ChoiceChip(
                      label: Text(
                        '$cname ($count)',
                        style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 11.5),
                      ),
                      selected: isSelected,
                      selectedColor: const Color(0xFF0284C7),
                      backgroundColor: const Color(0xFFF8FAFC),
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.white : const Color(0xFF334155),
                      ),
                      onSelected: (_) => setState(() => _selectedChildId = cid),
                    );
                  }),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],

      // Filter chips
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final f in ['ALL', 'CLEAN', 'FLAGGED'])
            ChoiceChip(
              label: Text(
                f,
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 11.5),
              ),
              selected: _statusFilter == f,
              selectedColor: f == 'FLAGGED' ? Colors.redAccent : const Color(0xFF7C3AED),
              backgroundColor: Colors.white,
              labelStyle: TextStyle(color: _statusFilter == f ? Colors.white : const Color(0xFF475569)),
              onSelected: (_) => setState(() => _statusFilter = f),
            ),
        ],
      ),
      const SizedBox(height: 12),

      TextField(
        controller: _storySearchController,
        onChanged: (v) => setState(() => _storySearchQuery = v),
        style: const TextStyle(color: Color(0xFF1E1038), fontSize: 13),
        decoration: InputDecoration(
          hintText: 'Search by story title, prompt, or child...',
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
          suffixIcon: _storySearchQuery.isNotEmpty
              ? IconButton(
                  tooltip: 'Clear search',
                  icon: const Icons8Icon(
                    assetPath: 'assets/images/icons8-fluency-clear.png',
                    fallback: Icons.clear_rounded,
                    size: 16,
                  ),
                  onPressed: () {
                    _storySearchController.clear();
                    setState(() => _storySearchQuery = '');
                  },
                )
              : null,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFDDD6FE)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFDDD6FE)),
          ),
        ),
      ),
      const SizedBox(height: 16),

      if (pickedUser.stories.isEmpty)
        GlassSurfaceCard(
          padding: const EdgeInsets.all(24),
          borderRadius: 18,
          child: Center(
            child: Text(
              'This user has not generated any stories yet.',
              style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontSize: 13),
            ),
          ),
        )
      else if (filtered.isEmpty)
        GlassSurfaceCard(
          padding: const EdgeInsets.all(24),
          borderRadius: 18,
          child: Center(
            child: Text(
              'No stories match the active filter or search.',
              style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontSize: 13),
            ),
          ),
        )
      else
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: filtered.length,
          separatorBuilder: (c, i) => const SizedBox(height: 12),
          itemBuilder: (c, idx) => _buildStoryCard(filtered[idx]),
        ),
    ];
  }

  Widget _buildStoryCard(Map<String, dynamic> story) {
    final title = (story['title'] ?? 'Untitled Fairytale').toString();
    final created = _formatDate(story['created_at']);

    return GlassSurfaceCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 18,
      accentColor: const Color(0xFF7C3AED),
      enableHover: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              buildStoryCoverThumbnail(story, size: 60, borderRadius: 12),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF1E1038),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          'assets/images/icons8-uptime-96.png',
                          width: 14,
                          height: 14,
                          color: const Color(0xFF64748B),
                          errorBuilder: (c, e, s) => const Icon(
                            Icons.schedule_rounded,
                            size: 13.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            created,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: const Color(0xFF475569),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: () => widget.onInspectStory(story),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7C3AED),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: Image.asset(
                'assets/images/icons8-visible-96.png',
                width: 15,
                height: 15,
                color: Colors.white,
                errorBuilder: (c, e, s) => const Icon(Icons.visibility_rounded, size: 15),
              ),
              label: Text('Inspect Story', style: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaChip(String label, Color color) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 220),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.jetBrainsMono(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ),
    );
  }
}
