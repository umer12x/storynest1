import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Persisted child & app preferences stored locally on disk (with in-memory cache)
/// so user selections survive app restarts immediately even before network sync.
class ChildPreferences {
  final String? name;
  final int? age;
  final String? gender;
  final String? interests;
  final int? avatarIndex;
  final String? preferredStoryLength;
  final String? readingLevel;
  final String? favoriteGenre;
  final String? favoriteTheme;
  final String? narratorVoice;
  final bool? musicMuted;

  const ChildPreferences({
    this.name,
    this.age,
    this.gender,
    this.interests,
    this.avatarIndex,
    this.preferredStoryLength,
    this.readingLevel,
    this.favoriteGenre,
    this.favoriteTheme,
    this.narratorVoice,
    this.musicMuted,
  });

  ChildPreferences mergeWith(ChildPreferences newer) {
    return ChildPreferences(
      name: newer.name ?? name,
      age: newer.age ?? age,
      gender: newer.gender ?? gender,
      interests: newer.interests ?? interests,
      avatarIndex: newer.avatarIndex ?? avatarIndex,
      preferredStoryLength: newer.preferredStoryLength ?? preferredStoryLength,
      readingLevel: newer.readingLevel ?? readingLevel,
      favoriteGenre: newer.favoriteGenre ?? favoriteGenre,
      favoriteTheme: newer.favoriteTheme ?? favoriteTheme,
      narratorVoice: newer.narratorVoice ?? narratorVoice,
      musicMuted: newer.musicMuted ?? musicMuted,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (name != null) 'name': name,
      if (age != null) 'age': age,
      if (gender != null) 'gender': gender,
      if (interests != null) 'interests': interests,
      if (avatarIndex != null) 'avatar_index': avatarIndex,
      if (preferredStoryLength != null)
        'preferred_story_length': preferredStoryLength,
      if (readingLevel != null) 'reading_level': readingLevel,
      if (favoriteGenre != null) 'favorite_genre': favoriteGenre,
      if (favoriteTheme != null) 'favorite_theme': favoriteTheme,
      if (narratorVoice != null) 'narrator_voice': narratorVoice,
      if (musicMuted != null) 'music_muted': musicMuted,
    };
  }

  factory ChildPreferences.fromJson(Map<String, dynamic> json) {
    final rawAvatar = json['avatar_index'];
    final rawAge = json['age'];
    return ChildPreferences(
      name: json['name']?.toString(),
      age: rawAge is int ? rawAge : int.tryParse('$rawAge'),
      gender: json['gender']?.toString(),
      interests: json['interests']?.toString(),
      avatarIndex: rawAvatar is int ? rawAvatar : int.tryParse('$rawAvatar'),
      preferredStoryLength: json['preferred_story_length']?.toString(),
      readingLevel: json['reading_level']?.toString(),
      favoriteGenre: json['favorite_genre']?.toString(),
      favoriteTheme: json['favorite_theme']?.toString(),
      narratorVoice: json['narrator_voice']?.toString(),
      musicMuted: json['music_muted'] is bool ? json['music_muted'] as bool : null,
    );
  }
}

class UserPreferencesStorage {
  static final Map<String, ChildPreferences> _childMemory = {};
  static ChildPreferences _globalMemory = const ChildPreferences();

  static Future<File?> _getFile(String name) async {
    if (kIsWeb) return null;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final safe = name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      return File('${dir.path}${Platform.pathSeparator}$safe.json');
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveForChild(
    String childId,
    ChildPreferences updates,
  ) async {
    final cleanId = childId.trim();
    if (cleanId.isNotEmpty) {
      final existing = await loadForChild(cleanId);
      final merged = existing != null ? existing.mergeWith(updates) : updates;
      _childMemory[cleanId] = merged;
      try {
        final file = await _getFile('storynest_child_prefs_$cleanId');
        if (file != null) {
          await file.writeAsString(jsonEncode(merged.toJson()), flush: true);
        }
      } catch (e) {
        debugPrint('UserPreferencesStorage save error: $e');
      }
    }

    // Mirror global settings (narrator voice, theme, music mute) for instant startup restore
    final globalUpdate = ChildPreferences(
      favoriteTheme: updates.favoriteTheme,
      narratorVoice: updates.narratorVoice,
      musicMuted: updates.musicMuted,
    );
    await _saveGlobal(globalUpdate);
  }

  static Future<ChildPreferences?> loadForChild(String childId) async {
    final cleanId = childId.trim();
    if (cleanId.isEmpty) return null;
    if (_childMemory.containsKey(cleanId)) {
      return _childMemory[cleanId];
    }
    try {
      final file = await _getFile('storynest_child_prefs_$cleanId');
      if (file == null || !await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        final parsed = ChildPreferences.fromJson(decoded);
        _childMemory[cleanId] = parsed;
        return parsed;
      }
    } catch (e) {
      debugPrint('UserPreferencesStorage read error: $e');
    }
    return null;
  }

  static Future<void> saveMusicMuted(bool muted) async {
    await _saveGlobal(ChildPreferences(musicMuted: muted));
  }

  static Future<bool> loadMusicMuted() async {
    final global = await loadGlobal();
    return global.musicMuted ?? false;
  }

  static Future<void> _saveGlobal(ChildPreferences updates) async {
    final current = await loadGlobal();
    final merged = current.mergeWith(updates);
    _globalMemory = merged;
    try {
      final file = await _getFile('storynest_global_prefs');
      if (file != null) {
        await file.writeAsString(jsonEncode(merged.toJson()), flush: true);
      }
    } catch (e) {
      debugPrint('UserPreferencesStorage global save error: $e');
    }
  }

  static Future<ChildPreferences> loadGlobal() async {
    if (_globalMemory.musicMuted != null ||
        _globalMemory.narratorVoice != null ||
        _globalMemory.favoriteTheme != null) {
      return _globalMemory;
    }
    try {
      final file = await _getFile('storynest_global_prefs');
      if (file != null && await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          _globalMemory = ChildPreferences.fromJson(decoded);
          return _globalMemory;
        }
      }
    } catch (e) {
      debugPrint('UserPreferencesStorage global read error: $e');
    }
    return _globalMemory;
  }

  @visibleForTesting
  static void clearMemoryCacheForTest() {
    _childMemory.clear();
    _globalMemory = const ChildPreferences();
  }
}
