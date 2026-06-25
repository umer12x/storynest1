import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Global notifier for tracking the active child-friendly theme
final ValueNotifier<String> appThemeNotifier = ValueNotifier<String>('Space Adventure');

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
    final normalized = themeName.toLowerCase().trim();

    if (normalized.contains('forest') || normalized.contains('magic')) {
      return const ChildAppTheme(
        name: 'Magical Forest',
        brightness: Brightness.dark,
        bgGradientColors: [
          Color(0xFF042F1A), // Deep mystical moss green
          Color(0xFF064E3B), // Enchanted forest green
          Color(0xFF0F766E), // Glowing fairy teal
        ],
        primaryColor: Color(0xFF10B981), // Emerald green
        accentColor: Color(0xFFF59E0B), // Fairy dust gold
        cardBgColor: Color(0x1F052E16), // Dark green frosted glass
        textColor: Colors.white,
        subtextColor: Color(0xFFA7F3D0), // Soft mint green
        customEmoji: '🌳',
        backgroundParticles: [
          Icons.spa_rounded, // Leaf
          Icons.auto_awesome_rounded, // Sparkles
          Icons.nature_people_rounded, // Fairy tree
          Icons.local_florist_rounded, // Flower
        ],
        particleColors: [
          Color(0xFF34D399),
          Color(0xFFFBBF24),
          Color(0xFF6EE7B7),
          Color(0xFFA78BFA),
        ],
      );
    } else if (normalized.contains('ocean') || normalized.contains('sea') || normalized.contains('water')) {
      return const ChildAppTheme(
        name: 'Ocean Explorer',
        brightness: Brightness.dark,
        bgGradientColors: [
          Color(0xFF0C4A6E), // Abyssal deep blue
          Color(0xFF075985), // Deep aquatic blue
          Color(0xFF0284C7), // Sunlit reef cyan
        ],
        primaryColor: Color(0xFF0EA5E9), // Seafoam blue
        accentColor: Color(0xFFF43F5E), // Starfish coral pink
        cardBgColor: Color(0x1F0C4A6E), // Ocean glass
        textColor: Colors.white,
        subtextColor: Color(0xFFBAE6FD), // Soft seafoam sky
        customEmoji: '🌊',
        backgroundParticles: [
          Icons.bubble_chart_rounded, // Bubble
          Icons.waves_rounded, // Waves
          Icons.water_drop_rounded, // Water drop
          Icons.sailing_rounded, // Little boat
        ],
        particleColors: [
          Color(0xFF38BDF8),
          Color(0xFFF43F5E),
          Color(0xFF7DD3FC),
          Color(0xFF34D399),
        ],
      );
    } else if (normalized.contains('dino') || normalized.contains('jungle') || normalized.contains('safari')) {
      return const ChildAppTheme(
        name: 'Dinosaur World',
        brightness: Brightness.dark,
        bgGradientColors: [
          Color(0xFF1C1917), // Ancient volcano rock
          Color(0xFF44403C), // Earthy stone grey
          Color(0xFF78350F), // Warm jungle ochre
        ],
        primaryColor: Color(0xFFF97316), // Volcanic orange
        accentColor: Color(0xFF84CC16), // Dinosaur lime green
        cardBgColor: Color(0x1F292524), // Earthy stone glass
        textColor: Colors.white,
        subtextColor: Color(0xFFFED7AA), // Warm clay amber
        customEmoji: '🦖',
        backgroundParticles: [
          Icons.pest_control_rodent_rounded, // Footprints
          Icons.grass_rounded, // Jungle fern
          Icons.terrain_rounded, // Volcanoes/mountains
          Icons.fireplace_rounded, // Spark fire
        ],
        particleColors: [
          Color(0xFFFB923C),
          Color(0xFFA3E635),
          Color(0xFFFBBF24),
          Color(0xFFF87171),
        ],
      );
    } else {
      // Default & Fallback: Space Adventure
      return const ChildAppTheme(
        name: 'Space Adventure',
        brightness: Brightness.dark,
        bgGradientColors: [
          Color(0xFF0F172A), // Deep night sky
          Color(0xFF1E1B4B), // Twilight purple
          Color(0xFF312E81), // Deep space indigo
        ],
        primaryColor: Color(0xFF8B5CF6), // Cosmic Violet
        accentColor: Color(0xFFEC4899), // Nebula cozy pink
        cardBgColor: Color(0x1F0F172A), // Frosted glass
        textColor: Colors.white,
        subtextColor: Color(0xFFC084FC), // Soft purple sky
        customEmoji: '🪐',
        backgroundParticles: [
          Icons.rocket_launch_rounded, // Rocket
          Icons.star_rounded, // Star
          Icons.public_rounded, // Planet
          Icons.brightness_3_rounded, // Moon
        ],
        particleColors: [
          Color(0xFFFBBF24),
          Color(0xFF38BDF8),
          Color(0xFFF472B6),
          Color(0xFFA78BFA),
        ],
      );
    }
  }
}

/// A premium, hardware-accelerated background particle field that floats dynamic
/// ornaments matching the active theme (e.g. stars for space, leaves for forest, etc.)
class DynamicParticleField extends StatefulWidget {
  final String themeName;
  final int particleCount;

  const DynamicParticleField({
    super.key,
    required this.themeName,
    this.particleCount = 20,
  });

  @override
  State<DynamicParticleField> createState() => _DynamicParticleFieldState();
}

class _DynamicParticleFieldState extends State<DynamicParticleField> {
  late ChildAppTheme _theme;
  final List<Map<String, dynamic>> _particles = [];
  final math.Random _rng = math.Random(101); // Seeded for consistency

  @override
  void initState() {
    super.initState();
    _theme = ChildAppTheme.getTheme(widget.themeName);
  }

  @override
  void didUpdateWidget(covariant DynamicParticleField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.themeName != widget.themeName) {
      setState(() {
        _theme = ChildAppTheme.getTheme(widget.themeName);
        _particles.clear(); // Clear so it re-generates new themed particles
      });
    }
  }

  void _generateParticles(Size size) {
    if (_particles.isNotEmpty) return;

    for (int i = 0; i < widget.particleCount; i++) {
      final icon = _theme.backgroundParticles[_rng.nextInt(_theme.backgroundParticles.length)];
      final color = _theme.particleColors[_rng.nextInt(_theme.particleColors.length)];
      final scale = _rng.nextDouble() * 0.6 + 0.4;
      final x = _rng.nextDouble() * size.width;
      final y = _rng.nextDouble() * size.height;
      final delay = _rng.nextInt(2000);
      final duration = 3000 + _rng.nextInt(3000);

      _particles.add({
        'icon': icon,
        'color': color,
        'scale': scale,
        'x': x,
        'y': y,
        'delay': delay,
        'duration': duration,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (size.width > 0 && size.height > 0) {
          _generateParticles(size);
        }

        return Stack(
          children: _particles.map((p) {
            return Positioned(
              left: p['x'],
              top: p['y'],
              child: Opacity(
                opacity: 0.8,
                child: Icon(
                  p['icon'] as IconData,
                  color: p['color'] as Color,
                  size: 24.0 * (p['scale'] as double),
                )
                    .animate(onPlay: (controller) => controller.repeat(reverse: true))
                    .moveY(
                      begin: -15,
                      end: 15,
                      duration: (p['duration'] as int).ms,
                      curve: Curves.easeInOut,
                      delay: (p['delay'] as int).ms,
                    )
                    .rotate(
                      begin: -0.15,
                      end: 0.15,
                      duration: ((p['duration'] as int) + 500).ms,
                      curve: Curves.easeInOut,
                    )
                    .fade(
                      begin: 0.15,
                      end: 0.65,
                      duration: (p['duration'] as int).ms,
                    ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
