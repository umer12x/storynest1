import 'package:flutter/material.dart';
import 'icons8_icon.dart';

class CustomToast {
  static String friendlyError(
    Object error, {
    String fallback = 'Please try again in a moment.',
  }) {
    var raw = error.toString().trim();
    raw = raw.replaceFirst(RegExp(r'^(Exception|AuthException|PostgrestException):\s*'), '').trim();
    final lower = raw.toLowerCase();
    if (raw.isEmpty ||
        lower.contains('socketexception') ||
        lower.contains('clientexception') ||
        lower.contains('failed host lookup')) {
      return 'Unable to connect to Supabase right now. Check your connection and try again.';
    }
    if (raw.length > 130) return fallback;
    return raw;
  }

  static String _resolveTitle(String fallbackTitle, String message, String? explicit) {
    if (explicit != null && explicit.trim().isNotEmpty) return explicit.trim();
    final lower = message.toLowerCase();
    if (lower.contains('welcome back') || lower.contains('signed in')) return 'Command Center Ready';
    if (lower.contains('removed') || lower.contains('deleted')) return 'Removed Cleanly';
    if (lower.contains('suspended')) return 'Account Restricted';
    if (lower.contains('reactivated')) return 'Account Restored';
    if (lower.contains('copied')) return 'Copied to Clipboard';
    if (lower.contains('blocked keyword') || lower.contains('moderation')) return 'Safety Rule Saved';
    return fallbackTitle;
  }

  static void showSuccess(BuildContext context, String message, {String? title}) {
    _showToast(
      context,
      message,
      const Color(0xFF10B981),
      'assets/images/icons8-fluency-success.png',
      Icons.check_circle_rounded,
      title: _resolveTitle('Updated Successfully', message, title),
    );
  }

  static void showWarning(BuildContext context, String message, {String? title}) {
    _showToast(
      context,
      message,
      const Color(0xFFF59E0B),
      'assets/images/icons8-fluency-warning.png',
      Icons.warning_amber_rounded,
      title: _resolveTitle('Admin Notice', message, title),
    );
  }

  static void showError(BuildContext context, String message, {String? title}) {
    _showToast(
      context,
      message,
      const Color(0xFFEF4444),
      'assets/images/icons8-fluency-error.png',
      Icons.error_outline_rounded,
      title: _resolveTitle('Action Failed', message, title),
    );
  }

  static void _showToast(
    BuildContext context,
    String message,
    Color color,
    String iconAsset,
    IconData fallback, {
    String? title,
  }) {
    final scaffold = ScaffoldMessenger.maybeOf(context);
    if (scaffold == null) return;
    scaffold.clearSnackBars();
    scaffold.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        content: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withValues(alpha: 0.55), width: 1.4),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.16),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: Icons8Icon(
                  assetPath: iconAsset,
                  fallback: fallback,
                  size: 20,
                  color: null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (title != null && title.trim().isNotEmpty) ...[
                      Text(
                        title.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: color,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      message,
                      style: const TextStyle(
                        color: Color(0xFF0F172A),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        duration: const Duration(milliseconds: 3500),
      ),
    );
  }
}
