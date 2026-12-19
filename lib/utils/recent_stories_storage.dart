import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Represents a story recently picked (opened) by the child or parent,
/// either from Featured Adventures (`predefined`) or from AI Generated Stories (`generated`).
class RecentPickedStory {
  final String kind; // 'predefined' | 'generated'
  final String id;
  final Map<String, dynamic>? generatedStory;

  const RecentPickedStory({
    required this.kind,
    required this.id,
    this.generatedStory,
  });

  factory RecentPickedStory.predefined(String predefinedId) {
    return RecentPickedStory(kind: 'predefined', id: predefinedId);
  }

  factory RecentPickedStory.generated(Map<String, dynamic> story) {
    return RecentPickedStory(
      kind: 'generated',
      id: (story['id'] ?? '').toString(),
      generatedStory: Map<String, dynamic>.from(story),
    );
  }

  String get entryKey => '${kind}_$id';

  Map<String, dynamic> toJson() {
    return {
      'kind': kind,
      'id': id,
      if (generatedStory != null) 'generated_story': generatedStory,
    };
  }

  factory RecentPickedStory.fromJson(Map<String, dynamic> json) {
    final rawStory = json['generated_story'];
    return RecentPickedStory(
      kind: (json['kind'] ?? '').toString(),
      id: (json['id'] ?? '').toString(),
      generatedStory: rawStory is Map
          ? Map<String, dynamic>.from(rawStory)
          : null,
    );
  }
}

/// Persists the 4 most recently picked stories per child profile locally.
class RecentStoriesStorage {
  static const int maxRecentStories = 4;

  static Future<File?> _getFile(String childId) async {
    if (kIsWeb) return null;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final safeId = childId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      return File(
        '${dir.path}${Platform.pathSeparator}storynest_recent_picks_$safeId.json',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<List<RecentPickedStory>> load(String childId) async {
    try {
      if (childId.trim().isEmpty) return [];
      final file = await _getFile(childId);
      if (file == null || !await file.exists()) return [];
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((m) => RecentPickedStory.fromJson(Map<String, dynamic>.from(m)))
          .where((e) => e.kind == 'generated' && e.id.isNotEmpty)
          .take(maxRecentStories)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(String childId, List<RecentPickedStory> items) async {
    try {
      if (childId.trim().isEmpty) return;
      final file = await _getFile(childId);
      if (file == null) return;
      final capped = items.take(maxRecentStories).map((e) => e.toJson()).toList();
      await file.writeAsString(jsonEncode(capped), flush: true);
    } catch (e) {
      debugPrint('RecentStoriesStorage save error: $e');
    }
  }

  /// Inserts [picked] at the front, removes any duplicate entry, and caps at [maxRecentStories].
  static List<RecentPickedStory> addPick(
    List<RecentPickedStory> current,
    RecentPickedStory picked,
  ) {
    if (picked.id.trim().isEmpty) return current.take(maxRecentStories).toList();
    final updated = <RecentPickedStory>[
      picked,
      ...current.where((e) => e.entryKey != picked.entryKey),
    ];
    return updated.take(maxRecentStories).toList();
  }

  /// Removes a deleted or cancelled generated story from recent picks.
  static List<RecentPickedStory> removeGeneratedById(
    List<RecentPickedStory> current,
    String storyId,
  ) {
    return current
        .where((e) => !(e.kind == 'generated' && e.id == storyId))
        .toList();
  }
}
