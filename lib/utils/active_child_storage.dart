import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Persists the active selected child profile per parent account locally and
/// provides shared multi-child Supabase query/mutation helpers.
class ActiveChildStorage {
  static final Map<String, String> _memoryCache = {};
  static final Map<String, Map<String, dynamic>> _childDataCache = {};

  static int parseAvatarIndex(String? rawInterests) {
    final trimmed = (rawInterests ?? '').trim();
    if (!trimmed.startsWith('avatar:')) return 0;
    final firstToken = trimmed.split(',').first.trim();
    return int.tryParse(firstToken.substring(7)) ?? 0;
  }

  static String stripAvatarPrefix(String? rawInterests) {
    final raw = (rawInterests ?? '').trim();
    if (!raw.startsWith('avatar:')) return raw;
    final parts = raw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '';
    return parts.skip(1).join(', ');
  }

  static String formatInterestsWithAvatar(int avatarIndex, Iterable<String> interests) {
    final cleanInterests = interests
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && !e.toLowerCase().startsWith('avatar:'))
        .toList();
    return cleanInterests.isEmpty
        ? 'avatar:$avatarIndex'
        : 'avatar:$avatarIndex, ${cleanInterests.join(', ')}';
  }

  static Future<File?> _getFile(String parentId) async {
    if (kIsWeb) return null;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final safeId = parentId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      return File(
        '${dir.path}${Platform.pathSeparator}storynest_active_child_$safeId.json',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> _readDiskPayload(String parentId) async {
    try {
      final file = await _getFile(parentId);
      if (file == null || !await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (e) {
      debugPrint('ActiveChildStorage read error: $e');
      return null;
    }
  }

  static Future<String?> loadActiveChildId(String parentId) async {
    if (parentId.trim().isEmpty) return null;
    final cached = _memoryCache[parentId];
    if (cached != null && cached.isNotEmpty) return cached;
    final decoded = await _readDiskPayload(parentId);
    if (decoded != null) {
      final id = (decoded['child_id'] ?? '').toString().trim();
      if (id.isNotEmpty) {
        _memoryCache[parentId] = id;
        final rawChild = decoded['child_data'];
        if (rawChild is Map) {
          _childDataCache[parentId] = Map<String, dynamic>.from(rawChild);
        }
        return id;
      }
    }
    return null;
  }

  /// Loads the locally cached child profile map for fast splash startup.
  static Future<Map<String, dynamic>?> loadCachedActiveChild(String parentId) async {
    if (parentId.trim().isEmpty) return null;
    final inMemory = _childDataCache[parentId];
    if (inMemory != null && inMemory.isNotEmpty) {
      return Map<String, dynamic>.from(inMemory);
    }
    final decoded = await _readDiskPayload(parentId);
    if (decoded != null) {
      final rawChild = decoded['child_data'];
      if (rawChild is Map) {
        final mapped = Map<String, dynamic>.from(rawChild);
        _childDataCache[parentId] = mapped;
        final id = (mapped['id'] ?? '').toString().trim();
        if (id.isNotEmpty) _memoryCache[parentId] = id;
        return mapped;
      }
    }
    return null;
  }

  static Future<void> saveActiveChildId(String parentId, String childId) async {
    if (parentId.trim().isEmpty || childId.trim().isEmpty) return;
    _memoryCache[parentId] = childId;
    final existingChild = _childDataCache[parentId];
    if (existingChild != null && (existingChild['id'] ?? '').toString() != childId) {
      _childDataCache.remove(parentId);
    }
    try {
      final file = await _getFile(parentId);
      if (file == null) return;
      final payload = <String, dynamic>{'child_id': childId};
      final cachedChild = _childDataCache[parentId];
      if (cachedChild != null && (cachedChild['id'] ?? '').toString() == childId) {
        payload['child_data'] = cachedChild;
      }
      await file.writeAsString(jsonEncode(payload), flush: true);
    } catch (e) {
      debugPrint('ActiveChildStorage save error: $e');
    }
  }

  static Future<void> saveActiveChild(
    String parentId,
    Map<String, dynamic> childData,
  ) async {
    final childId = (childData['id'] ?? '').toString().trim();
    if (parentId.trim().isEmpty || childId.isEmpty) return;
    final copy = Map<String, dynamic>.from(childData);
    _memoryCache[parentId] = childId;
    _childDataCache[parentId] = copy;
    try {
      final file = await _getFile(parentId);
      if (file == null) return;
      await file.writeAsString(
        jsonEncode({'child_id': childId, 'child_data': copy}),
        flush: true,
      );
    } catch (e) {
      debugPrint('ActiveChildStorage saveChild error: $e');
    }
  }

  static Future<void> clearActiveChild(String parentId) async {
    _memoryCache.remove(parentId);
    _childDataCache.remove(parentId);
    try {
      final file = await _getFile(parentId);
      if (file != null && await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> fetchChildrenForParent(
    String parentId,
  ) async {
    if (parentId.trim().isEmpty) return [];
    final rows = await Supabase.instance.client
        .from('children')
        .select()
        .eq('parent_id', parentId)
        .order('created_at', ascending: true);
    return List<Map<String, dynamic>>.from(rows);
  }

  static Future<Map<String, int>> fetchAvatarIndicesForChildren(
    List<String> childIds,
  ) async {
    if (childIds.isEmpty) return {};
    try {
      final rows = await Supabase.instance.client
          .from('preferences')
          .select('child_id, interests')
          .inFilter('child_id', childIds);
      final map = <String, int>{};
      for (final row in rows) {
        final cid = (row['child_id'] ?? '').toString();
        if (cid.isNotEmpty) {
          map[cid] = parseAvatarIndex(row['interests']?.toString());
        }
      }
      return map;
    } catch (e) {
      debugPrint('Error fetching child avatars: $e');
      return {};
    }
  }

  /// Resolves which child profile to open on startup/login: uses the last
  /// selected active child for [parentId], falling back to the first child row.
  /// Enforces a network [timeout] and falls back to locally cached child data
  /// so startup never stalls on slow connections.
  static Future<Map<String, dynamic>?> resolveInitialChild(
    String parentId, {
    Duration timeout = const Duration(milliseconds: 1400),
  }) async {
    final cachedChild = await loadCachedActiveChild(parentId);
    try {
      final children = await fetchChildrenForParent(parentId).timeout(timeout);
      if (children.isEmpty) {
        await clearActiveChild(parentId);
        return null;
      }
      final savedId = await loadActiveChildId(parentId);
      Map<String, dynamic> selected = children.first;
      if (savedId != null && savedId.isNotEmpty) {
        for (final child in children) {
          if ((child['id'] ?? '').toString() == savedId) {
            selected = child;
            break;
          }
        }
      }
      await saveActiveChild(parentId, selected);
      return selected;
    } on TimeoutException {
      if (cachedChild != null) return cachedChild;
      rethrow;
    } catch (e) {
      if (cachedChild != null) return cachedChild;
      rethrow;
    }
  }

  /// Creates a child profile row and its initial preferences row in Supabase.
  static Future<Map<String, dynamic>> createChildProfile({
    required String parentId,
    required String parentEmail,
    required String name,
    required int age,
    required String gender,
    required int avatarIndex,
    required List<String> interests,
    required String readingLevel,
    required String storyLength,
    String theme = 'Sunny Yellow',
  }) async {
    final client = Supabase.instance.client;
    try {
      await client.from('profiles').upsert({
        'id': parentId,
        'email': parentEmail,
      }, onConflict: 'id');
    } catch (e) {
      debugPrint('Profile upsert note: $e');
    }

    final newChild = await client
        .from('children')
        .insert({
          'parent_id': parentId,
          'name': name,
          'age': age,
          'gender': gender,
        })
        .select()
        .single();

    final cleanInterests = interests
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    await client.from('preferences').insert({
      'child_id': newChild['id'],
      'favorite_genre': cleanInterests.isEmpty
          ? 'Adventure, Fantasy'
          : cleanInterests.take(3).join(', '),
      'favorite_theme': theme,
      'interests': formatInterestsWithAvatar(avatarIndex, cleanInterests),
      'reading_level': readingLevel,
      'preferred_story_length': storyLength,
    });

    final mapped = Map<String, dynamic>.from(newChild);
    await saveActiveChild(parentId, mapped);
    return mapped;
  }

  /// Deletes a child profile row from Supabase (cascades preferences & stories).
  static Future<void> deleteChildProfile(String childId) async {
    if (childId.trim().isEmpty) return;
    await Supabase.instance.client.from('children').delete().eq('id', childId);
  }
}
