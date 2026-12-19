import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Persists full generated stories, scene illustrations, and TTS audio locally
/// on the mobile device so previously loaded stories open instantly and work offline.
class LocalStoryCache {
  static String? _testDirectoryPathOverride;

  /// Allows unit tests to isolate disk cache reads/writes into a temp folder.
  @visibleForTesting
  static void setTestBaseDirectoryPath(String? path) {
    _testDirectoryPathOverride = path;
  }

  static Future<Directory?> _getBaseDir() async {
    if (kIsWeb) return null;
    try {
      final override = _testDirectoryPathOverride;
      if (override != null && override.isNotEmpty) {
        final dir = Directory(override);
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        return dir;
      }
      return await getApplicationDocumentsDirectory();
    } catch (_) {
      return null;
    }
  }

  static Future<File?> _getStoriesFile(String childId) async {
    if (childId.trim().isEmpty) return null;
    final base = await _getBaseDir();
    if (base == null) return null;
    final safeId = childId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File(
      '${base.path}${Platform.pathSeparator}storynest_stories_cache_$safeId.json',
    );
  }

  static Future<Directory?> _getMediaDir() async {
    final base = await _getBaseDir();
    if (base == null) return null;
    final mediaDir = Directory(
      '${base.path}${Platform.pathSeparator}storynest_media_cache',
    );
    if (!await mediaDir.exists()) {
      await mediaDir.create(recursive: true);
    }
    return mediaDir;
  }

  /// Computes a deterministic 64-bit hex digest using paired 32-bit FNV-1a passes
  /// so bitwise arithmetic stays within JavaScript's 53-bit safe integers on Web.
  static String _hashKey(String rawKey) {
    final norm = rawKey.trim();
    int h1 = 0x811c9dc5;
    int h2 = 0x050c5d1f;
    for (final codeUnit in norm.codeUnits) {
      h1 ^= codeUnit;
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      h2 ^= (codeUnit + 0x9e);
      h2 = (h2 * 0x01000193) & 0xFFFFFFFF;
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  /// Loads cached story records for [childId] from local mobile storage.
  static Future<List<Map<String, dynamic>>> loadStories(String childId) async {
    try {
      final file = await _getStoriesFile(childId);
      if (file == null || !await file.exists()) return [];
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    } catch (e) {
      debugPrint('LocalStoryCache loadStories error: $e');
      return [];
    }
  }

  /// Saves the full story list for [childId] to local mobile storage.
  static Future<void> saveStories(
    String childId,
    List<Map<String, dynamic>> stories,
  ) async {
    try {
      final file = await _getStoriesFile(childId);
      if (file == null) return;
      await file.writeAsString(jsonEncode(stories), flush: true);
    } catch (e) {
      debugPrint('LocalStoryCache saveStories error: $e');
    }
  }

  static Future<Uint8List?> _loadMediaBytes(String prefix, String key, String ext) async {
    try {
      if (key.trim().isEmpty) return null;
      final dir = await _getMediaDir();
      if (dir == null) return null;
      final file = File(
        '${dir.path}${Platform.pathSeparator}${prefix}_${_hashKey(key)}.$ext',
      );
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _saveMediaBytes(
    String prefix,
    String key,
    String ext,
    Uint8List bytes,
  ) async {
    try {
      if (key.trim().isEmpty || bytes.isEmpty) return;
      final dir = await _getMediaDir();
      if (dir == null) return;
      final file = File(
        '${dir.path}${Platform.pathSeparator}${prefix}_${_hashKey(key)}.$ext',
      );
      await file.writeAsBytes(bytes, flush: true);
    } catch (e) {
      debugPrint('LocalStoryCache saveMedia error: $e');
    }
  }

  /// Loads cached JPEG scene/cover bytes by prompt key, story cover key, or URL.
  static Future<Uint8List?> loadImageBytes(String key) =>
      _loadMediaBytes('img', key, 'jpg');

  /// Persists JPEG scene/cover bytes locally under [key].
  static Future<void> saveImageBytes(String key, Uint8List bytes) =>
      _saveMediaBytes('img', key, 'jpg', bytes);

  /// Loads cached MP3 TTS narration bytes by text key or URL.
  static Future<Uint8List?> loadAudioBytes(String key) =>
      _loadMediaBytes('tts', key, 'mp3');

  /// Persists MP3 TTS narration bytes locally under [key].
  static Future<void> saveAudioBytes(String key, Uint8List bytes) =>
      _saveMediaBytes('tts', key, 'mp3', bytes);
}
