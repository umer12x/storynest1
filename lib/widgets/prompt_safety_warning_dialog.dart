import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';
import '../services/agentic_story_generator.dart';

/// Displays a child-friendly, visually engaging warning popup with an anger
/// Lottie animation whenever a prompt is blocked, showing at most the first
/// 2 masked bad words (first 2 letters visible, rest masked with `*`).
Future<void> showPromptSafetyWarningDialog({
  required BuildContext context,
  required StoryPromptBlockedException blocked,
  VoidCallback? onTryAnotherIdea,
}) async {
  final maskedWords = AgenticStoryGeneratorService.sanitizeBadWordsForDisplay(
    blocked.badWords.isNotEmpty ? blocked.badWords : [blocked.keyword],
  );
  final cleanExplanation = AgenticStoryGeneratorService.redactReasonForDisplay(
    blocked.reasonMessage.isNotEmpty
        ? blocked.reasonMessage
        : 'Please keep story ideas safe and friendly for kids.',
    blocked.badWords.isNotEmpty ? blocked.badWords : [blocked.keyword],
  );

  final int strikes = blocked.strikeCount < 1 ? 1 : blocked.strikeCount;
  final int maxStrikes = blocked.maxStrikes < 1 ? 10 : blocked.maxStrikes;
  final double progress = (strikes / maxStrikes).clamp(0.0, 1.0);
  final bool reachedLimit = blocked.autoSuspended || strikes >= maxStrikes;
  final Color meterColor = reachedLimit
      ? const Color(0xFFE11D48)
      : (strikes >= (maxStrikes * 0.7).ceil()
          ? const Color(0xFFEA580C)
          : const Color(0xFFD97706));
  final int remaining = (maxStrikes - strikes).clamp(0, maxStrikes);
  final String policyNote = reachedLimit
      ? 'Auto-suspended for ${blocked.suspensionDays} days ($strikes/$maxStrikes bad prompts). Lifts automatically after ${blocked.suspensionDays}d or if reviewed by Admin.'
      : (maxStrikes <= 5
          ? 'Reactivated grace window: $remaining left before automatic re-suspension ($strikes/$maxStrikes).'
          : (remaining <= 3
              ? '$remaining left before 10/10 — reaching 10/10 will auto-suspend your account for 3 days.'
              : 'Reaching $maxStrikes/$maxStrikes bad prompts automatically suspends your account for 3 days.'));

  await showDialog(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 380),
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: meterColor.withValues(alpha: 0.45),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: meterColor.withValues(alpha: 0.18),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 84,
                  height: 84,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFFE4E6), Color(0xFFFEF3C7)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFFCA5A5),
                      width: 1.5,
                    ),
                  ),
                  child: Lottie.asset(
                    'assets/animations/angry_pout.json',
                    fit: BoxFit.contain,
                    errorBuilder: (c, e, st) => const Icon(
                      Icons.sentiment_very_dissatisfied_rounded,
                      color: Color(0xFFDC2626),
                      size: 46,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Keep Prompts Kid-Safe',
                textAlign: TextAlign.center,
                style: GoogleFonts.baloo2(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF1E1038),
                  height: 1.15,
                ),
              ),
              if (maskedWords.isNotEmpty) ...[
                const SizedBox(height: 8),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFECDD3)),
                    ),
                    child: Text(
                      'Blocked: ${maskedWords.map((w) => '"$w"').join(', ')}',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFFDC2626),
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                cleanExplanation,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: const Color(0xFF475569),
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: reachedLimit ? const Color(0xFFFFF1F2) : const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: meterColor.withValues(alpha: 0.38),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.shield_rounded, color: meterColor, size: 17),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'Bad Prompt Warnings',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF1E1038),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: meterColor,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            '$strikes/$maxStrikes',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 7,
                        backgroundColor: Colors.white,
                        valueColor: AlwaysStoppedAnimation<Color>(meterColor),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      policyNote,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        color: reachedLimit ? const Color(0xFF9F1239) : const Color(0xFF92400E),
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 46,
                child: ElevatedButton(
                  onPressed: () {
                    onTryAnotherIdea?.call();
                    Navigator.pop(ctx);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: meterColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    'Try a Kid-Friendly Idea',
                    style: GoogleFonts.baloo2(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
