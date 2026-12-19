import 'package:flutter/material.dart';

/// Shared helper to render bundled Icons8 Fluency PNG icons consistently
/// across the StoryNest Admin app, with an automatic vector fallback.
class Icons8Icon extends StatelessWidget {
  final String assetPath;
  final IconData fallback;
  final double size;
  final Color? color;

  const Icons8Icon({
    super.key,
    required this.assetPath,
    required this.fallback,
    this.size = 18,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      assetPath,
      width: size,
      height: size,
      color: color,
      fit: BoxFit.contain,
      errorBuilder: (c, e, s) => Icon(
        fallback,
        size: size,
        color: color,
      ),
    );
  }
}
