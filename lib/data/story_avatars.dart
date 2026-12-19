import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

/// Represents a child-friendly storybook Lottie character avatar.
class StoryAvatar {
  final String label;
  final String emoji;
  final String lottieAsset;
  final String lottieUrl;
  final List<Color> gradientColors;

  const StoryAvatar({
    required this.label,
    required this.emoji,
    required this.lottieAsset,
    required this.lottieUrl,
    required this.gradientColors,
  });
}

/// Shared catalog of animated storybook avatars sourced from LottieFiles
/// for Child Setup / Preferences, Settings Profile, and Dashboard Welcome header.
class StoryAvatars {
  static const List<StoryAvatar> all = [
    StoryAvatar(
      label: 'Kitty',
      emoji: '🐱',
      lottieAsset: 'assets/animations/avatar_kitty.json',
      lottieUrl: 'https://assets-v2.lottiefiles.com/a/593cb888-117d-11ee-a0db-db273d815073/nCDsfMWukN.json',
      gradientColors: [Color(0xFFEC4899), Color(0xFF8B5CF6)],
    ),
    StoryAvatar(
      label: 'Unicorn',
      emoji: '🦄',
      lottieAsset: 'assets/animations/avatar_unicorn.json',
      lottieUrl: 'https://assets-v2.lottiefiles.com/a/bb61f5fc-1176-11ee-b989-33562d8eaad3/AxQBF99z1j.json',
      gradientColors: [Color(0xFF7C3AED), Color(0xFF0EA5E9)],
    ),
    StoryAvatar(
      label: 'Dino',
      emoji: '🦖',
      lottieAsset: 'assets/animations/avatar_dino.json',
      lottieUrl: 'https://assets-v2.lottiefiles.com/a/370e08ec-1183-11ee-a237-afda589d0b47/eZOGIcUYIx.json',
      gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
    ),
    StoryAvatar(
      label: 'Astro',
      emoji: '🚀',
      lottieAsset: 'assets/animations/avatar_astronaut.json',
      lottieUrl: 'https://assets-v2.lottiefiles.com/a/916c58f8-51c1-4c0e-920b-714c0e171660/bkb7nvL960.json',
      gradientColors: [Color(0xFF0EA5E9), Color(0xFF4F46E5)],
    ),
    StoryAvatar(
      label: 'Owlie',
      emoji: '🦉',
      lottieAsset: 'assets/animations/avatar_owl.json',
      lottieUrl: 'https://assets-v2.lottiefiles.com/a/45ca1a6e-1175-11ee-954f-431da1a0288c/XDhO7qDtJX.json',
      gradientColors: [Color(0xFF8B5CF6), Color(0xFF4C1D95)],
    ),
    StoryAvatar(
      label: 'Bunny',
      emoji: '🐰',
      lottieAsset: 'assets/animations/avatar_bunny.json',
      lottieUrl: 'https://assets-v2.lottiefiles.com/a/f85c2ddf-16e4-4b4d-a111-8eda634e3335/oIC5JUo4ss.json',
      gradientColors: [Color(0xFFF43F5E), Color(0xFFEC4899)],
    ),
    StoryAvatar(
      label: 'Puppy',
      emoji: '🐶',
      lottieAsset: 'assets/animations/avatar_puppy.json',
      lottieUrl: 'https://assets-v2.lottiefiles.com/a/47f6f3c6-1174-11ee-97b7-ff6e4869941b/U0AzGbFb9C.json',
      gradientColors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
    ),
    StoryAvatar(
      label: 'Teddy',
      emoji: '🧸',
      lottieAsset: 'assets/animations/avatar_bear.json',
      lottieUrl: 'https://assets-v2.lottiefiles.com/a/6e7edaf6-726f-4c05-b433-ba328c387f91/y88FSYKaNi.json',
      gradientColors: [Color(0xFF6366F1), Color(0xFFEC4899)],
    ),
  ];

  static StoryAvatar byIndex(int index) {
    if (all.isEmpty) {
      throw StateError('StoryAvatars.all cannot be empty');
    }
    return all[index.clamp(0, all.length - 1)];
  }

  /// Renders a circular animated avatar badge backed by LottieFiles JSON + installed asset.
  static Widget buildCircle({
    required int index,
    required double size,
    bool animate = true,
  }) {
    final avatar = byIndex(index);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: avatar.gradientColors,
        ),
      ),
      child: ClipOval(
        child: Padding(
          padding: EdgeInsets.all(size * 0.08),
          child: RepaintBoundary(
            child: Lottie.asset(
              avatar.lottieAsset,
              key: ValueKey<int>(index),
              fit: BoxFit.contain,
              frameRate: const FrameRate(30),
              repeat: true,
              animate: animate,
              errorBuilder: (_, __, ___) => Lottie.network(
                avatar.lottieUrl,
                fit: BoxFit.contain,
                frameRate: const FrameRate(30),
                repeat: true,
                animate: animate,
                errorBuilder: (_, __, ___) => Center(
                  child: Text(
                    avatar.emoji,
                    style: TextStyle(fontSize: size * 0.48),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
