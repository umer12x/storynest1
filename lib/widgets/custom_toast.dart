import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';

enum ToastType { success, error, info, warning }

class CustomToast {
  static void show(
    BuildContext context, {
    required String message,
    ToastType type = ToastType.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    final overlayState = Overlay.of(context);
    late OverlayEntry overlayEntry;

    overlayEntry = OverlayEntry(
      builder: (context) => _ToastOverlayWidget(
        message: message,
        type: type,
        duration: duration,
        onDismiss: () {
          overlayEntry.remove();
        },
      ),
    );

    overlayState.insert(overlayEntry);
  }

  /// Premium Helper for Success Popups
  static void showSuccess(BuildContext context, String message) {
    show(context, message: message, type: ToastType.success);
  }

  /// Premium Helper for Error/Failure Popups
  static void showError(BuildContext context, String message) {
    show(context, message: message, type: ToastType.error);
  }

  /// Premium Helper for Info Popups
  static void showInfo(BuildContext context, String message) {
    show(context, message: message, type: ToastType.info);
  }

  /// Premium Helper for Warning Popups
  static void showWarning(BuildContext context, String message) {
    show(context, message: message, type: ToastType.warning);
  }
}

class _ToastOverlayWidget extends StatefulWidget {
  final String message;
  final ToastType type;
  final Duration duration;
  final VoidCallback onDismiss;

  const _ToastOverlayWidget({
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
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, () {
      if (mounted) {
        setState(() {
          _isVisible = false;
        });
        // Delay removal until exit animation completes
        Future.delayed(const Duration(milliseconds: 400), widget.onDismiss);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Color baseColor;
    IconData icon;
    switch (widget.type) {
      case ToastType.success:
        baseColor = const Color(0xFF10B981); // Neon Green
        icon = Icons.check_circle_rounded;
        break;
      case ToastType.error:
        baseColor = const Color(0xFFEF4444); // Radiant Red
        icon = Icons.error_rounded;
        break;
      case ToastType.warning:
        baseColor = const Color(0xFFF59E0B); // Glowing Amber
        icon = Icons.warning_rounded;
        break;
      case ToastType.info:
        baseColor = const Color(0xFF3B82F6); // Twilight Blue
        icon = Icons.info_rounded;
        break;
    }

    return Positioned(
      top: MediaQuery.of(context).padding.top + 16,
      left: 16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        child: AnimatedOpacity(
          opacity: _isVisible ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          child: AnimatedSlide(
            offset: _isVisible ? Offset.zero : const Offset(0, -0.4),
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutBack,
            child: Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 480),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E1B4B).withOpacity(0.95), // Deep twilight indigo backdrop
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: baseColor.withOpacity(0.4),
                    width: 2.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: baseColor.withOpacity(0.25),
                      blurRadius: 20,
                      spreadRadius: 2,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Dynamic Glowing Icon Container
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: baseColor.withOpacity(0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        icon,
                        color: baseColor,
                        size: 24,
                      ),
                    ).animate(onPlay: (controller) => controller.repeat(reverse: true))
                        .scale(begin: const Offset(0.92, 0.92), end: const Offset(1.08, 1.08), duration: 1.seconds, curve: Curves.easeInOut),
                    const SizedBox(width: 14),
                    // Message Typography
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.type == ToastType.success
                                ? 'Success! 🎉'
                                : widget.type == ToastType.error
                                    ? 'Oops! ⚠️'
                                    : widget.type == ToastType.warning
                                        ? 'Warning 🔔'
                                        : 'Notice ✨',
                            style: GoogleFonts.baloo2(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.message,
                            style: GoogleFonts.nunito(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.white.withOpacity(0.9),
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Dismiss trigger
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _isVisible = false;
                        });
                        Future.delayed(const Duration(milliseconds: 400), widget.onDismiss);
                      },
                      child: Icon(
                        Icons.close_rounded,
                        color: Colors.white.withOpacity(0.4),
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ).animate().slideY(
            begin: -0.3,
            end: 0.0,
            duration: 400.ms,
            curve: Curves.easeOutBack,
          ).fade(duration: 250.ms),
    );
  }
}
