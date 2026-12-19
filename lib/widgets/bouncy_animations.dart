import 'dart:async';
import 'package:flutter/material.dart';

/// A premium, mobile-native bouncy page transition that slides and scales
/// the incoming screen with a spring-back feel.
class BouncyPageRoute<T> extends PageRouteBuilder<T> {
  final Widget page;

  BouncyPageRoute({required this.page})
      : super(
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionDuration: const Duration(milliseconds: 600),
          reverseTransitionDuration: const Duration(milliseconds: 500),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            // Spring/Bouncy curve for entering the screen
            final bounceCurve = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutBack,
              reverseCurve: Curves.easeInBack,
            );

            // Subtle slide from right to left
            final slideTween = Tween<Offset>(
              begin: const Offset(0.25, 0.0),
              end: Offset.zero,
            ).animate(bounceCurve);

            // Scale from 0.9 to 1.0
            final scaleTween = Tween<double>(
              begin: 0.92,
              end: 1.0,
            ).animate(bounceCurve);

            // Fade transition
            final fadeTween = Tween<double>(
              begin: 0.0,
              end: 1.0,
            ).animate(animation);

            return FadeTransition(
              opacity: fadeTween,
              child: SlideTransition(
                position: slideTween,
                child: ScaleTransition(
                  scale: scaleTween,
                  child: child,
                ),
              ),
            );
          },
        );
}

/// A 3D Book Opening Page Route transition that simulates a fairytale hardcover
/// book cover opening and zooming open to reveal the story pages inside.
class BookOpeningPageRoute<T> extends PageRouteBuilder<T> {
  final Widget page;

  BookOpeningPageRoute({required this.page})
      : super(
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionDuration: const Duration(milliseconds: 750),
          reverseTransitionDuration: const Duration(milliseconds: 600),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            // Curves for opening the book cover
            final openCurve = CurvedAnimation(
              parent: animation,
              curve: Curves.easeInOutCubic,
            );

            // Scale zoom from 0.84 to 1.0
            final scaleAnimation = Tween<double>(begin: 0.84, end: 1.0).animate(openCurve);
            final opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: const Interval(0.2, 1.0, curve: Curves.easeIn)),
            );

            // 3D Perspective Y-Rotation simulating page flip
            return AnimatedBuilder(
              animation: openCurve,
              builder: (context, childWidget) {
                final rotationValue = (1.0 - openCurve.value) * (3.14159 / 2.2); // ~80 degree rotation opening
                return Transform(
                  alignment: Alignment.centerLeft,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012) // 3D Perspective depth
                    ..rotateY(-rotationValue),
                  child: ScaleTransition(
                    scale: scaleAnimation,
                    child: FadeTransition(
                      opacity: opacityAnimation,
                      child: childWidget,
                    ),
                  ),
                );
              },
              child: child,
            );
          },
        );
}

/// A tactile button widget that scales down slightly on press and springs back
/// on release. This mimics high-fidelity gaming or premium mobile apps.
class BouncyButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Duration duration;
  final double pressedScale;

  const BouncyButton({
    super.key,
    required this.child,
    this.onTap,
    this.duration = const Duration(milliseconds: 150),
    this.pressedScale = 0.94,
  });

  @override
  State<BouncyButton> createState() => _BouncyButtonState();
}

class _BouncyButtonState extends State<BouncyButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: widget.pressedScale,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    if (widget.onTap != null) {
      _controller.forward();
    }
  }

  void _onTapUp(TapUpDetails details) {
    if (widget.onTap != null) {
      _controller.reverse();
      widget.onTap!();
    }
  }

  void _onTapCancel() {
    if (widget.onTap != null) {
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      behavior: HitTestBehavior.opaque,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: widget.child,
      ),
    );
  }
}

class BouncyListEntry extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration delayIncrement;

  const BouncyListEntry({
    super.key,
    required this.child,
    required this.index,
    this.delayIncrement = const Duration(milliseconds: 35),
  });

  @override
  State<BouncyListEntry> createState() => _BouncyListEntryState();
}

class _BouncyListEntryState extends State<BouncyListEntry>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _fadeAnimation = curved;
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0.0, 0.06),
      end: Offset.zero,
    ).animate(curved);

    final delay = widget.index.clamp(0, 5) * widget.delayIncrement.inMilliseconds;
    if (delay <= 0) {
      _controller.forward();
    } else {
      _delayTimer = Timer(Duration(milliseconds: delay), () {
        if (mounted) {
          _controller.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: widget.child,
      ),
    );
  }
}
