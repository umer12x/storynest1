import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

enum ToastType { success, error, info, warning }

class CustomToast {
  static VoidCallback? _dismissCurrent;

  static void show(
    BuildContext context, {
    required String message,
    String? title,
    ToastType type = ToastType.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    final overlayState =
        Overlay.maybeOf(context, rootOverlay: true) ?? Overlay.maybeOf(context);
    if (overlayState == null) return;

    // Dismiss any previously active toast cleanly so popups never stack on top of each other.
    _dismissCurrent?.call();

    late OverlayEntry overlayEntry;
    bool removed = false;

    void safeRemove() {
      if (removed) return;
      removed = true;
      if (_dismissCurrent == safeRemove) {
        _dismissCurrent = null;
      }
      try {
        if (overlayEntry.mounted) {
          overlayEntry.remove();
        }
      } catch (_) {}
    }

    _dismissCurrent = safeRemove;

    overlayEntry = OverlayEntry(
      builder: (context) => _ToastOverlayWidget(
        message: message,
        title: _resolveTitle(type, message, title),
        type: type,
        duration: duration,
        onDismiss: safeRemove,
      ),
    );

    overlayState.insert(overlayEntry);
  }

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
        lower.contains('failed host lookup') ||
        lower.contains('connection closed')) {
      return 'Unable to connect right now. Please check your internet and try again.';
    }
    if (lower.contains('timeout') || lower.contains('timed out')) {
      return 'That took a little too long. Please try again.';
    }
    if (lower.contains('invalid login credentials') || lower.contains('invalid_credentials')) {
      return 'That email or password did not match. Please double-check and try again.';
    }
    if (raw.length > 130 || raw.contains('StackTrace') || raw.contains('{code:')) {
      return fallback;
    }
    return raw;
  }

  static String _resolveTitle(ToastType type, String message, String? title) {
    final explicit = title?.trim() ?? '';
    if (explicit.isNotEmpty) return explicit;

    final lower = message.toLowerCase();
    switch (type) {
      case ToastType.success:
        if (lower.contains('reactivated') || lower.contains('active again')) {
          return 'Account Restored!';
        }
        if (lower.contains('login') || lower.contains('signed in') || lower.contains('welcome back')) {
          return 'Welcome Back!';
        }
        if (lower.contains('verified')) return 'Email Verified!';
        if (lower.contains('account created') ||
            lower.contains('welcome to storynest') ||
            lower.contains('verification code') ||
            lower.contains('verification link')) {
          return 'Welcome to StoryNest!';
        }
        if (lower.contains('chapter') ||
            lower.contains('my stories') ||
            lower.contains('story adventure') ||
            lower.contains('unrolls') ||
            lower.contains('unfolds')) {
          return 'Story Magic Ready!';
        }
        if (lower.contains('password')) return 'Password Updated!';
        if (lower.contains('saved') ||
            lower.contains('updated') ||
            lower.contains('added') ||
            lower.contains('switched') ||
            lower.contains('tailored')) {
          return 'All Saved!';
        }
        if (lower.contains('copied')) return 'Copied!';
        if (lower.contains('terminated')) return 'Account Deleted';
        if (lower.contains('deleted') || lower.contains('removed')) return 'Updated Cleanly!';
        if (lower.contains('sent') || lower.contains('resent') || lower.contains('on the way')) {
          return 'On Its Way!';
        }
        return 'All Set!';
      case ToastType.error:
        if (lower.contains('invalid') ||
            lower.contains('credentials') ||
            lower.contains('did not match')) {
          return 'Something Went Wrong';
        }
        if (lower.contains('verify') || lower.contains('verification')) {
          return 'Verification Needed';
        }
        if (lower.contains('connect') || lower.contains('internet')) {
          return 'Connection Issue';
        }
        return 'Something Went Wrong';
      case ToastType.warning:
        return 'Quick Reminder';
      case ToastType.info:
        if (lower.contains('paused') || lower.contains('deactivated')) {
          return 'Account Paused';
        }
        if (lower.contains('story creation')) {
          return 'Story Paused';
        }
        return 'StoryNest Note';
    }
  }

  /// Premium Helper for Success Popups
  static void showSuccess(BuildContext context, String message, {String? title}) {
    show(context, message: message, title: title, type: ToastType.success);
  }

  /// Premium Helper for Error/Failure Popups
  static void showError(BuildContext context, String message, {String? title}) {
    show(context, message: message, title: title, type: ToastType.error);
  }

  /// Premium Helper for Info Popups
  static void showInfo(BuildContext context, String message, {String? title}) {
    show(context, message: message, title: title, type: ToastType.info);
  }

  /// Premium Helper for Warning Popups
  static void showWarning(BuildContext context, String message, {String? title}) {
    show(context, message: message, title: title, type: ToastType.warning);
  }
}

class _ToastPalette {
  final Color accent;
  final Color accentDark;
  final Color tintBg;
  final Color borderColor;
  final String tag;
  final IconData icon;
  final String iconAsset;

  const _ToastPalette({
    required this.accent,
    required this.accentDark,
    required this.tintBg,
    required this.borderColor,
    required this.tag,
    required this.icon,
    required this.iconAsset,
  });
}

class _ToastOverlayWidget extends StatefulWidget {
  final String title;
  final String message;
  final ToastType type;
  final Duration duration;
  final VoidCallback onDismiss;

  const _ToastOverlayWidget({
    required this.title,
    required this.message,
    required this.type,
    required this.duration,
    required this.onDismiss,
  });

  @override
  State<_ToastOverlayWidget> createState() => _ToastOverlayWidgetState();
}

class _ToastOverlayWidgetState extends State<_ToastOverlayWidget> {
  bool _isVisible = true;
  bool _isClosing = false;
  Timer? _autoTimer;
  Timer? _exitTimer;

  @override
  void initState() {
    super.initState();
    _autoTimer = Timer(widget.duration, _beginDismiss);
  }

  void _beginDismiss() {
    if (_isClosing) return;
    _isClosing = true;
    _autoTimer?.cancel();
    if (mounted) {
      setState(() => _isVisible = false);
      _exitTimer = Timer(const Duration(milliseconds: 360), widget.onDismiss);
    } else {
      widget.onDismiss();
    }
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _exitTimer?.cancel();
    super.dispose();
  }

  _ToastPalette _paletteFor(ToastType type) {
    switch (type) {
      case ToastType.success:
        return const _ToastPalette(
          accent: Color(0xFF34D399),
          accentDark: Color(0xFF059669),
          tintBg: Color(0xFFFDE047),
          borderColor: Color(0xFFFDE047),
          tag: 'SUCCESS',
          icon: Icons.auto_awesome_rounded,
          iconAsset: 'assets/images/icons8-settings-preferences.png',
        );
      case ToastType.error:
        return const _ToastPalette(
          accent: Color(0xFFFB7185),
          accentDark: Color(0xFFE11D48),
          tintBg: Color(0xFFFDA4AF),
          borderColor: Color(0xFFFB7185),
          tag: 'ERROR',
          icon: Icons.error_outline_rounded,
          iconAsset: 'assets/images/icons8-remove-child-96.png',
        );
      case ToastType.warning:
        return const _ToastPalette(
          accent: Color(0xFFFBBF24),
          accentDark: Color(0xFFD97706),
          tintBg: Color(0xFFFDE047),
          borderColor: Color(0xFFFBBF24),
          tag: 'NOTICE',
          icon: Icons.wb_incandescent_rounded,
          iconAsset: 'assets/images/icons8-privacy-96.png',
        );
      case ToastType.info:
        return const _ToastPalette(
          accent: Color(0xFFC084FC),
          accentDark: Color(0xFF9333EA),
          tintBg: Color(0xFFE9D5FF),
          borderColor: Color(0xFFD8B4FE),
          tag: 'STORYNEST',
          icon: Icons.auto_stories_rounded,
          iconAsset: 'assets/images/icons8-book-100.png',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = _paletteFor(widget.type);

    return Positioned(
      top: MediaQuery.of(context).padding.top + 14,
      left: 16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          onTap: _beginDismiss,
          onVerticalDragEnd: (details) {
            if ((details.primaryVelocity ?? 0) < -150) {
              _beginDismiss();
            }
          },
          child: AnimatedOpacity(
            opacity: _isVisible ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            child: AnimatedSlide(
              offset: _isVisible ? Offset.zero : const Offset(0, -0.35),
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutBack,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF1A0322).withValues(alpha: 0.7),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                        BoxShadow(
                          color: palette.borderColor.withValues(alpha: 0.28),
                          blurRadius: 20,
                          spreadRadius: 1,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFF280631),
                              Color(0xFF470D54),
                              Color(0xFF6B1675),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: palette.borderColor.withValues(alpha: 0.8),
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 13, 12, 12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 46,
                                    height: 46,
                                    padding: const EdgeInsets.all(9),
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          palette.accent.withValues(alpha: 0.3),
                                          palette.accentDark.withValues(alpha: 0.55),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: palette.borderColor.withValues(alpha: 0.55),
                                        width: 1.2,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: palette.accent.withValues(alpha: 0.35),
                                          blurRadius: 12,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Image.asset(
                                      palette.iconAsset,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => Icon(
                                        palette.icon,
                                        color: Colors.white,
                                        size: 24,
                                      ),
                                    ),
                                  )
                                      .animate()
                                      .scale(
                                        begin: const Offset(0.65, 0.65),
                                        end: const Offset(1.0, 1.0),
                                        duration: 380.ms,
                                        curve: Curves.easeOutBack,
                                      ),
                                  const SizedBox(width: 13),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                widget.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: GoogleFonts.baloo2(
                                                  fontSize: 17.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: const Color(0xFFFDE047),
                                                  height: 1.15,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: palette.accent.withValues(alpha: 0.22),
                                                borderRadius: BorderRadius.circular(999),
                                                border: Border.all(
                                                  color: palette.borderColor.withValues(alpha: 0.55),
                                                  width: 1,
                                                ),
                                              ),
                                              child: Text(
                                                palette.tag,
                                                style: GoogleFonts.nunito(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w900,
                                                  color: Colors.white,
                                                  letterSpacing: 0.6,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          widget.message,
                                          maxLines: 4,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.nunito(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white.withValues(alpha: 0.94),
                                            height: 1.32,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  InkWell(
                                    onTap: _beginDismiss,
                                    borderRadius: BorderRadius.circular(999),
                                    child: Container(
                                      width: 28,
                                      height: 28,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.close_rounded,
                                        color: Colors.white70,
                                        size: 16,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TweenAnimationBuilder<double>(
                              tween: Tween<double>(begin: 1.0, end: 0.0),
                              duration: widget.duration,
                              builder: (context, value, _) {
                                return LinearProgressIndicator(
                                  value: value,
                                  minHeight: 3.5,
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.10),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    palette.borderColor,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ).animate().slideY(
            begin: -0.25,
            end: 0.0,
            duration: 360.ms,
            curve: Curves.easeOutBack,
          ).fade(duration: 220.ms),
    );
  }
}
