import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:lottie/lottie.dart';

/// An interactive, aesthetic fairytale transition screen featuring the Lottie book animation (`Book (1).json`),
/// magical glowing star dust particles, interactive touch feedback, and book page-turn audio.
class BookTransitionScreen extends StatefulWidget {
  final String title;
  final List<dynamic> introductionPages;
  final List<Map<String, dynamic>> choices;
  final String? childName;

  static AudioPlayer? _sharedBookPlayer;
  static Timer? _stopTimer;

  static Future<void> stopBookSound() async {
    _stopTimer?.cancel();
    _stopTimer = null;
    final p = _sharedBookPlayer;
    if (p == null) return;
    try {
      await p.stop();
    } catch (_) {}
  }

  const BookTransitionScreen({
    super.key,
    required this.title,
    required this.introductionPages,
    required this.choices,
    this.childName,
  });

  @override
  State<BookTransitionScreen> createState() => _BookTransitionScreenState();
}

class _BookTransitionScreenState extends State<BookTransitionScreen>
    with SingleTickerProviderStateMixin {
  bool _isNavigating = false;
  double _userScale = 1.0;

  late AnimationController _enlargeFadeController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();

    _enlargeFadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );

    // Book enlarges / zooms towards user
    _scaleAnimation = Tween<double>(begin: 1.0, end: 2.2).animate(
      CurvedAnimation(parent: _enlargeFadeController, curve: Curves.easeInCubic),
    );

    // Book fades away smoothly
    _opacityAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _enlargeFadeController, curve: Curves.easeOutQuad),
    );

    _startAnimationSequence();
  }

  Future<void> _playBookOpeningSound() async {
    try {
      BookTransitionScreen._stopTimer?.cancel();
      final player = BookTransitionScreen._sharedBookPlayer ??= AudioPlayer();
      try {
        await player.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              isSpeakerphoneOn: false,
              stayAwake: false,
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.gain,
            ),
          ),
        );
      } catch (_) {}
      await player.stop();
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(1.0);
      await player.play(AssetSource('sounds/mixkit-single-book-paging-1101.wav'));
      BookTransitionScreen._stopTimer = Timer(const Duration(milliseconds: 1700), () {
        try {
          player.stop();
        } catch (_) {}
      });
    } catch (e) {
      debugPrint('Error playing book opening sound: $e');
    }
  }

  Future<void> _startAnimationSequence() async {
    // Start playing the book page-turning sound immediately alongside the animation
    _playBookOpeningSound();

    // Show animation for 1.3 seconds
    await Future.delayed(const Duration(milliseconds: 1300));
    if (!mounted || _isNavigating) return;

    _isNavigating = true;

    // Enlarge book & fade away
    await _enlargeFadeController.forward();
    if (!mounted) return;

    _navigateToStory();
  }

  void _navigateToStory() {
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _onInteractiveTap() async {
    if (_isNavigating) return;
    _isNavigating = true;

    setState(() {
      _userScale = 1.1;
    });

    await _enlargeFadeController.forward();
    if (mounted) {
      _navigateToStory();
    }
  }

  @override
  void dispose() {
    _enlargeFadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0D1B),
      body: GestureDetector(
        onTap: _onInteractiveTap,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          children: [
            // 1. Deep Midnight Cosmic Gradient Backdrop
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -0.1),
                    radius: 1.2,
                    colors: [
                      Color(0xFF1E1B4B),
                      Color(0xFF0B0D1B),
                    ],
                  ),
                ),
              ),
            ),

            // 2. Floating Magical Fairytale Dust & Sparkling Stars
            ...List.generate(16, (index) {
              final random = math.Random(index * 7);
              final left = random.nextDouble() * MediaQuery.of(context).size.width;
              final top = random.nextDouble() * MediaQuery.of(context).size.height;
              final size = 4.0 + random.nextDouble() * 10;
              final duration = 1200 + random.nextInt(1500);

              return Positioned(
                left: left,
                top: top,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: index % 3 == 0 ? Colors.amber.shade200 : Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (index % 3 == 0 ? Colors.amber : Colors.indigoAccent).withOpacity(0.8),
                        blurRadius: 10,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                )
                    .animate(onPlay: (controller) => controller.repeat(reverse: true))
                    .fade(duration: duration.ms, begin: 0.2, end: 1.0)
                    .scaleXY(begin: 0.6, end: 1.2, duration: duration.ms, curve: Curves.easeInOut),
              );
            }),

            // 3. Center Book with Enlarge & Fade Animation (scales cleanly on landscape rotation)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AnimatedBuilder(
                    animation: _enlargeFadeController,
                    builder: (context, child) {
                      return Transform.scale(
                        scale: _scaleAnimation.value * _userScale,
                        child: Opacity(
                          opacity: _opacityAnimation.value,
                          child: child,
                        ),
                      );
                    },
                    child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Soft Pulsing Radial Glowing Halo Behind Book
                    Container(
                      width: 290,
                      height: 290,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFF8B5CF6).withOpacity(0.45),
                            const Color(0xFFF59E0B).withOpacity(0.2),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    )
                        .animate(onPlay: (controller) => controller.repeat(reverse: true))
                        .scaleXY(begin: 0.95, end: 1.15, duration: 1600.ms, curve: Curves.easeInOut),

                    // Lottie Book Animation
                    SizedBox(
                      width: 290,
                      height: 290,
                      child: Lottie.asset(
                        'assets/animations/Book (1).json',
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) => const Icon(
                          Icons.auto_stories_rounded,
                          size: 110,
                          color: Colors.amber,
                        ),
                      ),
                    ),
                  ],
                ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
