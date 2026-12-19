import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Coordinates Dashboard ambient background music so that entering Read or Listen
/// story mode completely shuts off any active background music without race conditions.
class BgMusicService {
  static AudioPlayer? _dashboardPlayer;
  static VoidCallback? _onStopped;
  static bool _suppressed = false;

  static bool get isSuppressed => _suppressed;

  static void register(AudioPlayer player, {VoidCallback? onStopped}) {
    _dashboardPlayer = player;
    _onStopped = onStopped;
  }

  static void unregister(AudioPlayer player) {
    if (identical(_dashboardPlayer, player)) {
      _dashboardPlayer = null;
      _onStopped = null;
    }
  }

  static void allowResume() {
    _suppressed = false;
  }

  static Future<void> stopCompletely() async {
    _suppressed = true;
    try {
      _onStopped?.call();
    } catch (_) {}

    final player = _dashboardPlayer;
    if (player == null) return;

    try {
      await player.setVolume(0.0).timeout(const Duration(milliseconds: 300));
    } catch (_) {}
    try {
      await player.pause().timeout(const Duration(milliseconds: 300));
    } catch (_) {}
    try {
      await player.stop().timeout(const Duration(milliseconds: 500));
    } catch (_) {}
  }
}
