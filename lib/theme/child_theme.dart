import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Global notifier for tracking the active child-friendly theme
final ValueNotifier<String> appThemeNotifier = ValueNotifier<String>('Magenta');

class ChildAppTheme {
  final String name;
  final Brightness brightness;
  final List<Color> bgGradientColors;
  final Color primaryColor;
  final Color accentColor;
  final Color cardBgColor;
  final Color textColor;
  final Color subtextColor;
  final List<IconData> backgroundParticles;
  final List<Color> particleColors;
  final String customEmoji;

  const ChildAppTheme({
    required this.name,
    required this.brightness,
    required this.bgGradientColors,
    required this.primaryColor,
    required this.accentColor,
    required this.cardBgColor,
    required this.textColor,
    required this.subtextColor,
    required this.backgroundParticles,
    required this.particleColors,
    required this.customEmoji,
  });

  /// Get theme details by name with dynamic normalized fuzzy matching
  factory ChildAppTheme.getTheme(String themeName) {
    // Permanent app background theme: Radiant Magenta
    return const ChildAppTheme(
      name: 'Magenta',
      brightness: Brightness.dark,
      bgGradientColors: [
        Color(0xFF2E0836), // Deep Cosmic Plum
        Color(0xFF701A75), // Rich Radiant Magenta
        Color(0xFFC026D3), // Electric Neon Magenta
      ],
      primaryColor: Color(0xFFEC4899), // Electric Velvet Magenta
      accentColor: Color(0xFFF43F5E), // Glowing Rose Pink
      cardBgColor: Color(0x33C026D3), // Frosted Magenta Glass
      textColor: Colors.white,
      subtextColor: Color(0xFFFBCFE8), // Soft Pink Glow
      customEmoji: '💖',
      backgroundParticles: [
        Icons.auto_awesome_rounded,
        Icons.star_rounded,
        Icons.favorite_rounded,
      ],
      particleColors: [
        Color(0xFFEC4899),
        Color(0xFFF43F5E),
        Color(0xFFE879F9),
        Color(0xFFFDE047),
      ],
    );
  }
}

/// A lightweight, hardware-accelerated background particle field drawn on a single
/// CustomPaint pass inside a RepaintBoundary (1 controller instead of 20+ Opacity layers).
class DynamicParticleField extends StatefulWidget {
  final String themeName;
  final int particleCount;

  const DynamicParticleField({
    super.key,
    required this.themeName,
    this.particleCount = 12,
  });

  @override
  State<DynamicParticleField> createState() => _DynamicParticleFieldState();
}

class _DynamicParticleFieldState extends State<DynamicParticleField>
    with SingleTickerProviderStateMixin {
  late ChildAppTheme _theme;
  late AnimationController _controller;
  final List<_SparkleSpec> _particles = [];
  final math.Random _rng = math.Random(101);

  @override
  void initState() {
    super.initState();
    _theme = ChildAppTheme.getTheme(widget.themeName);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
    _buildParticleSpecs();
  }

  void _buildParticleSpecs() {
    _particles.clear();
    final count = widget.particleCount.clamp(1, 16);
    for (int i = 0; i < count; i++) {
      _particles.add(
        _SparkleSpec(
          nx: _rng.nextDouble(),
          ny: _rng.nextDouble(),
          radius: 3.5 + _rng.nextDouble() * 4.5,
          phase: _rng.nextDouble() * math.pi * 2,
          color: _theme.particleColors[_rng.nextInt(_theme.particleColors.length)],
        ),
      );
    }
  }

  @override
  void didUpdateWidget(covariant DynamicParticleField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.themeName != widget.themeName) {
      _theme = ChildAppTheme.getTheme(widget.themeName);
      _buildParticleSpecs();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _ParticleFieldPainter(
            animation: _controller,
            particles: _particles,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _SparkleSpec {
  final double nx;
  final double ny;
  final double radius;
  final double phase;
  final Color color;

  const _SparkleSpec({
    required this.nx,
    required this.ny,
    required this.radius,
    required this.phase,
    required this.color,
  });
}

class _ParticleFieldPainter extends CustomPainter {
  final Animation<double> animation;
  final List<_SparkleSpec> particles;
  final Paint _paint = Paint()..style = PaintingStyle.fill;

  _ParticleFieldPainter({
    required this.animation,
    required this.particles,
  }) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = animation.value * math.pi * 2;
    for (final p in particles) {
      final wave = math.sin(t + p.phase);
      final dx = p.nx * size.width;
      final dy = p.ny * size.height + wave * 12.0;
      final alpha = (0.28 + 0.32 * (0.5 + 0.5 * wave)).clamp(0.1, 0.7);
      _paint.color = p.color.withValues(alpha: alpha);
      canvas.drawCircle(Offset(dx, dy), p.radius, _paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ParticleFieldPainter oldDelegate) {
    return oldDelegate.particles != particles;
  }
}
