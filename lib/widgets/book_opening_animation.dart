import 'dart:async';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// A premium, highly customizable 3D Book Opening Animation widget.
/// 
/// Recreates a physical 3D fairytale hardcover book opening around its left spine
/// with perspective depth, paper edge thickness, dynamic spine shadows, and 2-page spread.
class BookOpeningAnimation extends StatefulWidget {
  final String title;
  final String? coverImage;
  final Widget? leftPageContent;
  final Widget? rightPageContent;
  final double bookWidth;
  final double bookHeight;
  final Duration animationDuration;
  final VoidCallback onAnimationComplete;

  const BookOpeningAnimation({
    super.key,
    required this.title,
    this.coverImage,
    this.leftPageContent,
    this.rightPageContent,
    this.bookWidth = 260.0,
    this.bookHeight = 360.0,
    this.animationDuration = const Duration(milliseconds: 1400),
    required this.onAnimationComplete,
  });

  @override
  State<BookOpeningAnimation> createState() => _BookOpeningAnimationState();
}

class _BookOpeningAnimationState extends State<BookOpeningAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  late Animation<double> _scaleAnimation;
  late Animation<double> _coverRotationAnimation;
  late Animation<double> _spreadAnimation;
  late Animation<double> _zoomAnimation;
  final AudioPlayer _audioPlayer = AudioPlayer();
  Timer? _soundStopTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
    );

    // PHASE 1 (0.0 -> 0.3): Scale up closed book
    _scaleAnimation = Tween<double>(begin: 0.82, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.30, curve: Curves.easeOutCubic),
      ),
    );

    // PHASE 2 (0.20 -> 0.75): 3D Front Cover Rotation around spine edge (0° to 180°)
    _coverRotationAnimation = Tween<double>(begin: 0.0, end: math.pi).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.20, 0.75, curve: Curves.easeInOutCubic),
      ),
    );

    // PHASE 3 (0.35 -> 0.85): Inside Two-Page Spread Unfolding & Spine Crease Shadow
    _spreadAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.35, 0.85, curve: Curves.easeOutQuad),
      ),
    );

    // PHASE 4 (0.75 -> 1.0): Zoom opened book to fill screen
    _zoomAnimation = Tween<double>(begin: 1.0, end: 1.35).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.75, 1.0, curve: Curves.easeInOutCubic),
      ),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onAnimationComplete();
      }
    });

    _controller.forward();
    _playBookSound();
  }

  Future<void> _playBookSound() async {
    try {
      _soundStopTimer?.cancel();
      try {
        await _audioPlayer.setAudioContext(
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
      await _audioPlayer.setReleaseMode(ReleaseMode.stop);
      await _audioPlayer.setVolume(1.0);
      await Future.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
      await _audioPlayer.play(AssetSource('sounds/mixkit-single-book-paging-1101.wav'));
      _soundStopTimer = Timer(const Duration(milliseconds: 1700), () {
        try {
          _audioPlayer.stop();
        } catch (_) {}
      });
    } catch (e) {
      debugPrint('Error playing book opening animation sound: $e');
    }
  }

  @override
  void dispose() {
    _soundStopTimer?.cancel();
    _audioPlayer.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bookW = widget.bookWidth;
    final bookH = widget.bookHeight;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final coverAngle = _coverRotationAnimation.value;
        final isCoverFlipped = coverAngle > (math.pi / 2);
        final spreadProgress = _spreadAnimation.value;
        final zoomScale = _zoomAnimation.value;
        final baseScale = _scaleAnimation.value * zoomScale;

        return Stack(
          alignment: Alignment.center,
          children: [
            // 1. Solid Dark Backdrop Overlay (Hides background completely)
            Positioned.fill(
              child: Container(
                color: const Color(0xFF0B0D1B),
              ),
            ),

            // 2. 3D Book Animation Container
            Transform.scale(
              scale: baseScale,
              child: SizedBox(
                width: bookW * (1.0 + (0.95 * spreadProgress)), // Expands to 2-page spread width
                height: bookH,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    // LAYER A: Back Cover (Hardcover Base with Depth Shadow)
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1B4B),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.55),
                              blurRadius: 24,
                              spreadRadius: 4,
                              offset: const Offset(0, 14),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // LAYER B: Paper Stack Edge (Simulated 3D Pages Thickness on Right/Bottom)
                    Positioned(
                      right: 2,
                      top: 4,
                      bottom: 4,
                      width: 12,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAF8F5),
                          borderRadius: const BorderRadius.only(
                            topRight: Radius.circular(4),
                            bottomRight: Radius.circular(4),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.15),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                        child: CustomPaint(
                          painter: _PaperEdgeLinesPainter(),
                        ),
                      ),
                    ),

                    // LAYER C: Inside Two-Page Open Book Spread
                    Positioned.fill(
                      child: Opacity(
                        opacity: spreadProgress < 0.1 ? (spreadProgress / 0.1) : 1.0,
                        child: Row(
                          children: [
                            // LEFT PAGE
                            Expanded(
                              child: Container(
                                margin: const EdgeInsets.only(left: 4, top: 4, bottom: 4, right: 1),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFDFBF7), // Warm fairytale parchment page
                                  borderRadius: BorderRadius.only(
                                    topLeft: Radius.circular(8),
                                    bottomLeft: Radius.circular(8),
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(8),
                                    bottomLeft: Radius.circular(8),
                                  ),
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: widget.leftPageContent ?? _buildDefaultLeftPage(),
                                      ),
                                      // Spine Inner Gradient Shadow
                                      Positioned(
                                        right: 0,
                                        top: 0,
                                        bottom: 0,
                                        width: 24,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.centerRight,
                                              end: Alignment.centerLeft,
                                              colors: [
                                                Colors.black.withOpacity(0.35),
                                                Colors.transparent,
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            // RIGHT PAGE
                            Expanded(
                              child: Container(
                                margin: const EdgeInsets.only(right: 4, top: 4, bottom: 4, left: 1),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFDFBF7),
                                  borderRadius: BorderRadius.only(
                                    topRight: Radius.circular(8),
                                    bottomRight: Radius.circular(8),
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: const BorderRadius.only(
                                    topRight: Radius.circular(8),
                                    bottomRight: Radius.circular(8),
                                  ),
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: widget.rightPageContent ?? _buildDefaultRightPage(),
                                      ),
                                      // Spine Inner Gradient Shadow
                                      Positioned(
                                        left: 0,
                                        top: 0,
                                        bottom: 0,
                                        width: 24,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.centerLeft,
                                              end: Alignment.centerRight,
                                              colors: [
                                                Colors.black.withOpacity(0.35),
                                                Colors.transparent,
                                              ],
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
                    ),

                    // LAYER D: 3D Front Cover (Rotates around spine edge `Alignment.centerLeft`)
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: bookW,
                      child: Transform(
                        alignment: Alignment.centerLeft,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0016) // Perspective 3D depth
                          ..rotateY(-coverAngle),
                        child: isCoverFlipped
                            // Back of Front Cover (Inside Cover Paper Lining)
                            ? Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()..rotateY(math.pi),
                                child: _buildInsideFrontCoverLining(bookW, bookH),
                              )
                            // Front Cover Exterior (Hardcover Art & Title)
                            : _buildFrontCoverExterior(bookW, bookH),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // --- Front Cover Exterior (Hardcover Title & Artwork) ---
  Widget _buildFrontCoverExterior(double width, double height) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF1E1B4B),
            Color(0xFF312E81),
            Color(0xFF4338CA),
          ],
        ),
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(14),
          bottomRight: Radius.circular(14),
          topLeft: Radius.circular(4),
          bottomLeft: Radius.circular(4),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.45),
            blurRadius: 16,
            offset: const Offset(-6, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Spine Gold Foil Line / Shadow Highlight
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 16,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withOpacity(0.4),
                    Colors.amber.shade300.withOpacity(0.4),
                    Colors.black.withOpacity(0.3),
                  ],
                ),
              ),
            ),
          ),

          // Cover Image or Default Illustration
          Positioned.fill(
            left: 16,
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(14),
                bottomRight: Radius.circular(14),
              ),
              child: widget.coverImage != null && widget.coverImage!.isNotEmpty
                  ? Image.asset(
                      widget.coverImage!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _buildTitleCoverContent(),
                    )
                  : _buildTitleCoverContent(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTitleCoverContent() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF312E81),
            const Color(0xFF1E1B4B).withOpacity(0.9),
          ],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.auto_awesome, color: Colors.amber, size: 36),
          const SizedBox(height: 16),
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: GoogleFonts.baloo2(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          Container(
            height: 2,
            width: 60,
            color: Colors.amber.shade300,
          ),
        ],
      ),
    );
  }

  // --- Back of Front Cover (Cream Paper Lining) ---
  Widget _buildInsideFrontCoverLining(double width, double height) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF8F5EE),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(14),
          bottomLeft: Radius.circular(14),
          topRight: Radius.circular(4),
          bottomRight: Radius.circular(4),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 10,
          ),
        ],
      ),
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }

  Widget _buildDefaultLeftPage() {
    final imgPath = widget.coverImage;
    final placeholder = Container(
      color: const Color(0xFF1E1B4B),
      child: const Center(
        child: Icon(Icons.auto_stories_rounded, size: 64, color: Colors.white38),
      ),
    );
    if (imgPath == null || imgPath.isEmpty) return ClipRRect(child: placeholder);
    return ClipRRect(
      child: Image.asset(
        imgPath,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => placeholder,
      ),
    );
  }

  Widget _buildDefaultRightPage() {
    final imgPath = widget.coverImage;
    final placeholder = Container(
      color: const Color(0xFF312E81),
      child: const Center(
        child: Icon(Icons.menu_book_rounded, size: 64, color: Colors.white38),
      ),
    );
    if (imgPath == null || imgPath.isEmpty) return ClipRRect(child: placeholder);
    return ClipRRect(
      child: Image.asset(
        imgPath,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => placeholder,
      ),
    );
  }
}

/// Custom painter for rendering horizontal paper stack lines along the book edge
class _PaperEdgeLinesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..strokeWidth = 0.8;

    for (double y = 4; y < size.height - 4; y += 3) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A custom PageRouteBuilder that presents a smooth 3D book-opening transition
/// before revealing the story view screen.
class BookOpeningOverlayRoute<T> extends PageRouteBuilder<T> {
  final String title;
  final String? coverImage;
  final Widget page;

  BookOpeningOverlayRoute({
    required this.title,
    this.coverImage,
    required this.page,
  }) : super(
          opaque: false,
          barrierDismissible: false,
          transitionDuration: const Duration(milliseconds: 1400),
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final isCompleted = animation.status == AnimationStatus.completed;

            return Stack(
              children: [
                // Story View Target Page
                child,

                // 3D Physical Book Opening Overlay
                if (!isCompleted)
                  Positioned.fill(
                    child: BookOpeningAnimation(
                      title: title,
                      coverImage: coverImage,
                      animationDuration: const Duration(milliseconds: 1350),
                      onAnimationComplete: () {},
                    ),
                  ),
              ],
            );
          },
        );
}
