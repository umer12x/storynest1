import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/admin_incident.dart';
import '../utils/content_moderator.dart';
import 'icons8_icon.dart';
import 'stories_catalog_tab.dart';
import 'story_inspector_dialog.dart';

/// Maximum warnings before Admin sees the Suspend User control (exceeding 10 unlocks suspend).
const int kSuspendThresholdFlags = 10;

/// Opens an inspect-only modal showing a parent account, their child profiles,
/// all generated stories (both clean and warning) with narrator voice summary,
/// and account suspension controls (shown once warning count exceeds [kSuspendThresholdFlags]
/// or when already suspended). Admin cannot delete stories from here.
Future<void> showUserStoriesDialog({
  required BuildContext context,
  required Map<String, dynamic> user,
  required List<Map<String, dynamic>> children,
  required List<Map<String, dynamic>> userStories,
  required Map<String, StoryModerationReport> moderationReports,
  List<PromptFlagRecord> promptFlags = const [],
  List<BlockedKeywordRule> customRules = const [],
  required void Function(Map<String, dynamic> story) onInspectStory,
  required Future<void> Function(Map<String, dynamic> user, bool suspend) onToggleSuspension,
  Future<void> Function(Map<String, dynamic> user)? onDeleteUser,
}) async {
  final email = (user['email'] ?? 'Parent Account').toString();
  final uid = (user['id'] ?? '').toString();
  final isTerminated = user['is_terminated'] == true;
  final isDeactivated = !isTerminated && user['is_deactivated'] == true;
  final isSuspended = !isTerminated && !isDeactivated && user['is_suspended'] == true;
  final suspendReason = (user['suspended_reason'] ?? '').toString().trim();
  final terminatedReason = (user['terminated_reason'] ?? 'Terminated by parent').toString().trim();
  final suspendedUntilRaw = user['suspended_until'];
  final suspensionCount = (user['suspension_count'] as num?)?.toInt() ?? 0;
  final warningCycleStart = (user['warning_cycle_start'] as num?)?.toInt() ?? 0;
  final warningLimit = (user['warning_limit'] as num?)?.toInt() ?? 10;
  final cycleMax = math.max(1, warningLimit - warningCycleStart);
  final storyFlags = userStories.where((s) {
    final sid = (s['id'] ?? '').toString();
    final modStatus = (s['moderation_status'] ?? 'pending').toString().toLowerCase();
    if (modStatus == 'dismissed' || modStatus == 'approved') return false;
    return moderationReports[sid]?.isFlagged ?? false;
  }).length;
  final openPromptFlags = promptFlags.where((f) => f.status != 'dismissed').toList();
  final profileBadCount = (user['bad_prompt_count'] as num?)?.toInt() ?? 0;
  final badPromptCount = math.max(openPromptFlags.length, profileBadCount);
  final cycleBadCount = math.max(0, badPromptCount - warningCycleStart);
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
      : (isDeactivated ? const Color(0xFF0284C7) : Color(flagTier.colorHex));
  final showSuspendControl =
      !isTerminated && (isSuspended || isDeactivated || cycleBadCount >= cycleMax);
  final showDeleteControl = onDeleteUser != null &&
      email.toLowerCase() != 'admin@gmail.com' &&
      (isTerminated || isSuspended || cycleBadCount >= cycleMax);
  final showReactivateMode = isSuspended || isDeactivated;
  final Set<String> revealedFlagIds = <String>{};
  final size = MediaQuery.of(context).size;

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Dialog(
      backgroundColor: Colors.white,
      insetPadding: EdgeInsets.symmetric(
        horizontal: size.width < 600 ? 12 : 28,
        vertical: 20,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: isSuspended ? Colors.redAccent.withValues(alpha: 0.5) : const Color(0xFFDDD6FE),
        ),
      ),
      child: SizedBox(
        width: math.min(720.0, size.width * 0.94),
        height: math.min(600.0, size.height * 0.86),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: isSuspended ? Colors.redAccent.withValues(alpha: 0.14) : const Color(0xFFEDE9FE),
                    child: Text(
                      email.isNotEmpty ? email[0].toUpperCase() : 'P',
                      style: TextStyle(
                        color: isSuspended ? Colors.redAccent : const Color(0xFF6D28D9),
                        fontWeight: FontWeight.bold,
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
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF1E1038),
                          ),
                        ),
                        Text(
                          'UID: $uid • ${children.length} Child(ren) • ${userStories.length} Story Record(s)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            color: const Color(0xFF64748B),
                          ),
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

              // Account status, graduated flag tier & suspend/reactivate bar
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isTerminated || isSuspended
                      ? const Color(0xFFFEF2F2)
                      : (isDeactivated
                          ? const Color(0xFFF0F9FF)
                          : (flagTier.isFlagged
                              ? tierColor.withValues(alpha: 0.08)
                              : const Color(0xFFF0FDF4))),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: tierColor.withValues(alpha: 0.4),
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isTerminated
                              ? 'ACCOUNT TERMINATED'
                              : (isDeactivated
                                  ? 'ACCOUNT DEACTIVATED (BY USER)'
                                  : (isSuspended
                                      ? 'ACCOUNT SUSPENDED${suspensionCount > 0 ? ' (SUSPENSION #$suspensionCount)' : ''}'
                                      : (flagTier.isFlagged
                                          ? 'ACCOUNT ${flagTier.shortBadge}'
                                          : (warningCycleStart > 0
                                              ? 'ACCOUNT ACTIVE (5-WARNING GRACE)'
                                              : 'ACCOUNT ACTIVE')))),
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: tierColor,
                          ),
                        ),
                        if (isTerminated)
                          Text(
                            '$terminatedReason • All auth & family data permanently deleted',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF334155),
                            ),
                          ),
                        if (isDeactivated)
                          Text(
                            'Parent paused their account. Reactivate or remove permanently.',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF334155),
                            ),
                          ),
                        if (!isTerminated && !isDeactivated && flagTier.isFlagged && !isSuspended)
                          Text(
                            '${flagTier.title} • ${flagTier.description}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF334155),
                            ),
                          ),
                        if (isSuspended) ...[
                          if (suspendReason.isNotEmpty)
                            Text(
                              'Reason: $suspendReason',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF334155),
                              ),
                            ),
                          Text(
                            'Duration: ${formatSuspendedRemaining(suspendedUntilRaw)}',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFBE123C),
                            ),
                          ),
                          Text(
                            'Removing suspension restores stories with 5 final warnings before re-suspension.',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showSuspendControl)
                          ElevatedButton.icon(
                            onPressed: () async {
                              Navigator.pop(ctx);
                              await onToggleSuspension(user, !showReactivateMode);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: showReactivateMode ? const Color(0xFF10B981) : Colors.redAccent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            icon: Icons8Icon(
                              assetPath: showReactivateMode
                                  ? 'assets/images/icons8-lock-check-96.png'
                                  : 'assets/images/icons8-fluency-block.png',
                              fallback: showReactivateMode ? Icons.lock_open_rounded : Icons.block_rounded,
                              size: 15,
                            ),
                            label: Text(
                              showReactivateMode ? 'Reactivate User' : 'Suspend User',
                              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          )
                        else if (!isTerminated)
                          Text(
                            '$cycleBadCount/$cycleMax bad prompts (unlocks at $cycleMax)',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: tierColor,
                            ),
                          ),
                        if (showDeleteControl) ...[
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () async {
                              Navigator.pop(ctx);
                              await onDeleteUser(user);
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFE11D48),
                              side: BorderSide(color: const Color(0xFFE11D48).withValues(alpha: 0.45)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            icon: const Icon(Icons.delete_forever_rounded, size: 16),
                            label: Text(
                              isTerminated ? 'Remove Record' : 'Delete User',
                              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),

              if (children.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: children.map((c) {
                    return Chip(
                      backgroundColor: const Color(0xFFFAF7FF),
                      side: const BorderSide(color: Color(0xFFDDD6FE)),
                      label: Text(
                        '${c['name'] ?? 'Child'} • Age ${c['age'] ?? '?'} (${c['gender'] ?? 'N/A'})',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF1E1038),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],

              if (openPromptFlags.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'PROMPT WARNINGS (${openPromptFlags.length})',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFFD97706),
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 155),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: openPromptFlags.length,
                    separatorBuilder: (c, i) => const SizedBox(height: 6),
                    itemBuilder: (c, idx) {
                      final pf = openPromptFlags[idx];
                      final keyId = pf.id.isNotEmpty ? pf.id : 'pf_$idx';
                      final isRevealed = revealedFlagIds.contains(keyId);
                      return _BadPromptFlagTile(
                        flag: pf,
                        revealed: isRevealed,
                        customRules: customRules,
                        onToggleReveal: () {
                          setModalState(() {
                            if (isRevealed) {
                              revealedFlagIds.remove(keyId);
                            } else {
                              revealedFlagIds.add(keyId);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
              ],

              const SizedBox(height: 12),
              Text(
                'GENERATED STORIES (${userStories.length})',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 8),

              Expanded(
                child: userStories.isEmpty
                    ? Center(
                        child: Text(
                          'This parent has not generated any stories yet.',
                          style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontSize: 13),
                        ),
                      )
                    : ListView.separated(
                        itemCount: userStories.length,
                        separatorBuilder: (c, i) => const SizedBox(height: 8),
                        itemBuilder: (c, idx) {
                          final story = userStories[idx];
                          final sid = (story['id'] ?? '').toString();
                          final report = moderationReports[sid] ?? StoryModerationReport.clean;
                          final dbStatus = (story['moderation_status'] ?? 'pending').toString().toLowerCase();
                          final activeFlag = report.isFlagged && dbStatus != 'dismissed' && dbStatus != 'approved';
                          final vc = extractStoryVoiceCast(story);
                          final narrator = (vc['narrator_voice'] ?? '').toString().trim();

                          return Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: activeFlag ? const Color(0xFFFEF2F2) : const Color(0xFFFAF7FF),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: activeFlag
                                    ? Colors.redAccent.withValues(alpha: 0.4)
                                    : const Color(0xFFDDD6FE),
                              ),
                            ),
                            child: Row(
                              children: [
                                buildStoryCoverThumbnail(story, size: 46, borderRadius: 10),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        (story['title'] ?? 'Untitled Story').toString(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.spaceGrotesk(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: const Color(0xFF1E1038),
                                        ),
                                      ),
                                      Text(
                                        'Prompt: "${story['prompt'] ?? ''}"',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11.5,
                                          color: const Color(0xFF475569),
                                        ),
                                      ),
                                      if (narrator.isNotEmpty)
                                        Text(
                                          'Voice: ${formatNarratorVoiceLabel(narrator)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.jetBrainsMono(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: const Color(0xFF059669),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton.icon(
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    onInspectStory(story);
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF7C3AED),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                                  ),
                                  icon: const Icons8Icon(
                                    assetPath: 'assets/images/icons8-fluency-eye.png',
                                    fallback: Icons.visibility_rounded,
                                    size: 15,
                                  ),
                                  label: Text(
                                    'Inspect',
                                    style: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.bold),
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
    ),
    ),
  );
}

/// Simple, focused popup listing every bad prompt submitted by a user, with
/// masked bad words by default and a `View Prompt` reveal toggle on each item.
Future<void> showUserBadPromptsDialog({
  required BuildContext context,
  required String email,
  required List<PromptFlagRecord> promptFlags,
  List<BlockedKeywordRule> customRules = const [],
  int profileBadCount = 0,
}) async {
  final openFlags = promptFlags.where((f) => f.status != 'dismissed').toList();
  final Set<String> revealedIds = <String>{};
  final size = MediaQuery.of(context).size;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final allRevealed = openFlags.isNotEmpty &&
            List.generate(
              openFlags.length,
              (i) => openFlags[i].id.isNotEmpty ? openFlags[i].id : 'bp_$i',
            ).every(revealedIds.contains);

        return Dialog(
          backgroundColor: Colors.white,
          insetPadding: EdgeInsets.symmetric(
            horizontal: size.width < 600 ? 14 : 32,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: Color(0xFFFDE68A), width: 1.4),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 520,
              maxHeight: math.min(540.0, size.height * 0.78),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: const Icon(
                          Icons.gpp_bad_rounded,
                          color: Color(0xFFD97706),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Bad Prompt Warnings',
                              style: GoogleFonts.spaceGrotesk(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF1E1038),
                              ),
                            ),
                            Text(
                              '$email • ${math.max(openFlags.length, profileBadCount)} warning(s)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (openFlags.isNotEmpty)
                        TextButton.icon(
                          onPressed: () {
                            setDialogState(() {
                              if (allRevealed) {
                                revealedIds.clear();
                              } else {
                                for (int i = 0; i < openFlags.length; i++) {
                                  revealedIds.add(
                                    openFlags[i].id.isNotEmpty ? openFlags[i].id : 'bp_$i',
                                  );
                                }
                              }
                            });
                          },
                          icon: Icon(
                            allRevealed ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                            size: 15,
                            color: const Color(0xFF7C3AED),
                          ),
                          label: Text(
                            allRevealed ? 'Hide All' : 'Reveal All',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF7C3AED),
                            ),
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
                  Flexible(
                    child: openFlags.isEmpty
                        ? Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFAF7FF),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFEDE9FE)),
                            ),
                            child: Text(
                              profileBadCount > 0
                                  ? '$profileBadCount bad-prompt warning(s) recorded on this account.'
                                  : 'No bad prompts recorded for this user.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF475569),
                              ),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: openFlags.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final pf = openFlags[idx];
                              final keyId = pf.id.isNotEmpty ? pf.id : 'bp_$idx';
                              final isRevealed = revealedIds.contains(keyId);
                              return _BadPromptFlagTile(
                                flag: pf,
                                revealed: isRevealed,
                                customRules: customRules,
                                onToggleReveal: () {
                                  setDialogState(() {
                                    if (isRevealed) {
                                      revealedIds.remove(keyId);
                                    } else {
                                      revealedIds.add(keyId);
                                    }
                                  });
                                },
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

class _BadPromptFlagTile extends StatelessWidget {
  final PromptFlagRecord flag;
  final bool revealed;
  final List<BlockedKeywordRule> customRules;
  final VoidCallback onToggleReveal;

  const _BadPromptFlagTile({
    required this.flag,
    required this.revealed,
    required this.customRules,
    required this.onToggleReveal,
  });

  @override
  Widget build(BuildContext context) {
    final cleanedReason = ContentModerator.stripTechnicalSafetyMetadata(flag.reason);
    final displayPrompt = revealed
        ? ContentModerator.unmaskKnownMaskedWordsInText(
            flag.promptExcerpt,
            customRules: customRules,
          )
        : ContentModerator.maskBadWordsInText(
            flag.promptExcerpt,
            reason: cleanedReason,
            customRules: customRules,
          );
    final displayReason = revealed
        ? ContentModerator.unmaskKnownMaskedWordsInText(
            cleanedReason,
            customRules: customRules,
          )
        : ContentModerator.maskBadWordsInText(
            cleanedReason,
            reason: cleanedReason,
            customRules: customRules,
          );
    final dt = flag.createdAt.toLocal();
    final ts =
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: revealed ? const Color(0xFFFFF1F2) : const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: revealed
              ? const Color(0xFFE11D48).withValues(alpha: 0.55)
              : Colors.redAccent.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Warning • $ts',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: onToggleReveal,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFDDD6FE)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        revealed ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                        size: 13,
                        color: const Color(0xFF6D28D9),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        revealed ? 'Hide Prompt' : 'View Prompt',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF6D28D9),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            '"$displayPrompt"',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E1038),
              height: 1.35,
            ),
          ),
          if (displayReason.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              displayReason,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.redAccent,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Prompts the admin for a confirmation + optional reason when suspending a parent account.
Future<({bool confirmed, String reason})> showSuspendUserDialog(
  BuildContext context, {
  required String email,
  required bool suspend,
}) async {
  final reasonController = TextEditingController(
    text: suspend ? 'Repeated violation of child-safety prompt guidelines' : '',
  );

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: suspend ? Colors.redAccent.withValues(alpha: 0.4) : const Color(0xFF10B981).withValues(alpha: 0.4),
        ),
      ),
      title: Text(
        suspend ? 'Suspend Parent Account?' : 'Reactivate Parent Account?',
        style: GoogleFonts.spaceGrotesk(
          color: const Color(0xFF1E1038),
          fontWeight: FontWeight.w800,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            suspend
                ? 'Block "$email" from generating new AI stories in StoryNest for 3 days until reactivated.'
                : 'Remove suspension early and restore story access for "$email" (with 5 additional warnings before re-suspension).',
            style: GoogleFonts.plusJakartaSans(color: const Color(0xFF475569), fontSize: 13),
          ),
          if (suspend) ...[
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLines: 2,
              style: const TextStyle(color: Color(0xFF1E1038), fontSize: 13),
              decoration: InputDecoration(
                labelText: 'Suspension Reason',
                labelStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
                filled: true,
                fillColor: const Color(0xFFFAF7FF),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('Cancel', style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B))),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: suspend ? Colors.redAccent : const Color(0xFF10B981),
            foregroundColor: Colors.white,
          ),
          child: Text(
            suspend ? 'Suspend User' : 'Reactivate User',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );

  final text = reasonController.text.trim();
  reasonController.dispose();
  return (confirmed: ok == true, reason: text);
}

Future<bool> showDeleteUserDialog(
  BuildContext context, {
  required String email,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: const Color(0xFFE11D48).withValues(alpha: 0.35)),
      ),
      title: Text(
        'Remove User Account?',
        style: GoogleFonts.spaceGrotesk(
          color: const Color(0xFF1E1038),
          fontWeight: FontWeight.w800,
        ),
      ),
      content: Text(
        'This permanently deletes "$email", all child profiles, saved preferences, generated stories, and cloud illustrations/audio.',
        style: GoogleFonts.plusJakartaSans(color: const Color(0xFF475569), fontSize: 13),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('Cancel', style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B))),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFE11D48),
            foregroundColor: Colors.white,
          ),
          child: Text(
            'Remove User',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );
  return ok == true;
}
