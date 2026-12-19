import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:lottie/lottie.dart';

/// Displays an animated Lottie icon fetched live from Icons8 (`api-icons.icons8.com`),
/// with seamless local asset and Material icon fallbacks for offline or test environments.
class Icons8AnimatedIcon extends StatefulWidget {
  final String iconId;
  final String fallbackAsset;
  final IconData fallbackIcon;
  final Color fallbackColor;
  final double size;

  const Icons8AnimatedIcon({
    super.key,
    required this.iconId,
    required this.fallbackAsset,
    required this.fallbackIcon,
    required this.fallbackColor,
    this.size = 26,
  });

  @override
  State<Icons8AnimatedIcon> createState() => _Icons8AnimatedIconState();
}

class _Icons8AnimatedIconState extends State<Icons8AnimatedIcon> {
  static final Map<String, Uint8List> _memoryCache = {};
  static final Map<String, Future<Uint8List?>> _inFlight = {};

  Uint8List? _liveBytes;

  @override
  void initState() {
    super.initState();
    _loadFromIcons8();
  }

  @override
  void didUpdateWidget(covariant Icons8AnimatedIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.iconId != widget.iconId) {
      _liveBytes = null;
      _loadFromIcons8();
    }
  }

  void _loadFromIcons8() {
    final cached = _memoryCache[widget.iconId];
    if (cached != null) {
      _liveBytes = cached;
      return;
    }

    final future = _inFlight[widget.iconId] ??= _fetchLottieBytes(widget.iconId);
    future.then((bytes) {
      if (bytes != null && mounted && _liveBytes == null) {
        setState(() => _liveBytes = bytes);
      }
    });
  }

  static Future<Uint8List?> _fetchLottieBytes(String iconId) async {
    try {
      final uri = Uri.parse(
        'https://api-icons.icons8.com/siteApi/icons/icon?id=$iconId',
      );
      final response = await http.get(uri);
      if (response.statusCode != 200) return null;

      final decoded = jsonDecode(response.body);
      final rawLottie = decoded is Map
          ? (decoded['icon'] is Map ? decoded['icon']['jsonAnimateIcon'] : null)
          : null;
      if (rawLottie is String && rawLottie.trim().startsWith('{')) {
        final bytes = Uint8List.fromList(utf8.encode(rawLottie));
        _memoryCache[iconId] = bytes;
        return bytes;
      }
    } catch (_) {
      // Offline / headless test fallback is handled seamlessly below.
    } finally {
      _inFlight.remove(iconId);
    }
    return null;
  }

  Widget _buildFallbackAsset() {
    return Lottie.asset(
      widget.fallbackAsset,
      width: widget.size,
      height: widget.size,
      fit: BoxFit.contain,
      frameRate: const FrameRate(30),
      repeat: true,
      errorBuilder: (_, __, ___) => Icon(
        widget.fallbackIcon,
        color: widget.fallbackColor,
        size: widget.size - 2,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _liveBytes ?? _memoryCache[widget.iconId];
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: bytes != null
            ? Lottie.memory(
                bytes,
                width: widget.size,
                height: widget.size,
                fit: BoxFit.contain,
                frameRate: const FrameRate(30),
                repeat: true,
                errorBuilder: (_, __, ___) => _buildFallbackAsset(),
              )
            : _buildFallbackAsset(),
      ),
    );
  }
}
