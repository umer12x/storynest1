import 'dart:async';
import 'package:flutter/foundation.dart';
import 'azure_tts_service.dart';
import 'flux_image_service.dart';
import 'story_cover_service.dart';

typedef ProgressiveImageJob = ({int index, String prompt, String normKey});
typedef ProgressiveTtsJob = ({String normKey, String ssml});

/// Tracks progressive background scene illustration and TTS synthesis for an open or
/// recently launched story so remaining scenes stream in silently while reading/listening.
class StoryAssetSession extends ChangeNotifier {
  final String storyId;
  final List<ProgressiveImageJob> _pendingImages = [];
  final List<ProgressiveTtsJob> _pendingTts = [];
  final Map<String, String> accumulatedImageUrls;
  final Map<String, String> accumulatedTtsUrls;
  final Map<int, Uint8List> generatedImagesByIndex;
  final Map<String, Uint8List> generatedImagesByKey = {};

  int totalImages;
  int doneImages;
  int totalTts;
  int doneTts;
  bool isCancelled = false;
  bool isImagesComplete;
  bool isTtsComplete;

  final bool Function()? shouldAbort;
  final Uint8List? castReferenceBytes;
  final int? imageSeed;
  final Future<void> Function(
    Map<String, String> imageUrls,
    Map<String, String> ttsUrls,
  )? onBatchMerged;

  StoryAssetSession({
    required this.storyId,
    required List<ProgressiveImageJob> remainingImages,
    required List<ProgressiveTtsJob> remainingTts,
    required this.accumulatedImageUrls,
    required this.accumulatedTtsUrls,
    required this.generatedImagesByIndex,
    required this.totalImages,
    required this.doneImages,
    required this.totalTts,
    required this.doneTts,
    this.castReferenceBytes,
    this.imageSeed,
    this.shouldAbort,
    this.onBatchMerged,
  })  : isImagesComplete = remainingImages.isEmpty,
        isTtsComplete = remainingTts.isEmpty {
    _pendingImages.addAll(remainingImages);
    _pendingTts.addAll(remainingTts);
  }

  bool get isComplete => (isImagesComplete && isTtsComplete) || isCancelled;

  bool get _aborted => isCancelled || (shouldAbort?.call() ?? false);

  /// Moves a scene prompt (requested when the child flips ahead) to the front of
  /// the background queue so it renders next without triggering a duplicate API call.
  void prioritizeImagePrompt(String prompt) {
    final norm = StoryCoverService.normalizePromptKey(prompt);
    if (norm.isEmpty) return;
    final idx = _pendingImages.indexWhere((j) => j.normKey == norm);
    if (idx > 0) {
      final job = _pendingImages.removeAt(idx);
      _pendingImages.insert(0, job);
    }
  }

  void cancel() {
    if (isCancelled) return;
    isCancelled = true;
    _pendingImages.clear();
    _pendingTts.clear();
    notifyListeners();
  }

  Future<void> run({bool persistToSupabase = true}) async {
    await Future.wait([
      _processImageQueue(persistToSupabase: persistToSupabase),
      _processTtsQueue(persistToSupabase: persistToSupabase),
    ]);
    isImagesComplete = true;
    isTtsComplete = true;
    notifyListeners();
  }

  Future<void> _processImageQueue({required bool persistToSupabase}) async {
    if (_pendingImages.isEmpty) {
      isImagesComplete = true;
      return;
    }

    const int batchSize = 3;
    int consecutiveFailures = 0;

    while (_pendingImages.isNotEmpty && !_aborted) {
      final int takeCount =
          _pendingImages.length >= batchSize ? batchSize : _pendingImages.length;
      final List<ProgressiveImageJob> batch = [];
      for (int i = 0; i < takeCount; i++) {
        batch.add(_pendingImages.removeAt(0));
      }

      final List<({int index, String prompt, Uint8List bytes})> completed = [];
      int batchSuccesses = 0;

      await Future.wait(batch.map((job) async {
        if (_aborted) return;
        final bytes = await FluxImageService().generateImage(
          prompt: job.prompt,
          seed: imageSeed,
        );
        if (bytes != null && bytes.isNotEmpty && !_aborted) {
          generatedImagesByIndex[job.index] = bytes;
          generatedImagesByKey[job.normKey] = bytes;
          completed.add((index: job.index, prompt: job.prompt, bytes: bytes));
          batchSuccesses++;
        }
        doneImages++;
      }));

      if (_aborted) return;

      if (completed.isNotEmpty && persistToSupabase && storyId.isNotEmpty) {
        await StoryCoverService.mergeStoryAssetBatch(
          storyId: storyId,
          newImages: completed,
          newTtsAudio: const {},
          accumulatedPageImages: accumulatedImageUrls,
          accumulatedPageTtsAudio: accumulatedTtsUrls,
        );
      }

      notifyListeners();
      if (onBatchMerged != null) {
        await onBatchMerged!(accumulatedImageUrls, accumulatedTtsUrls);
      }

      if (batchSuccesses == 0) {
        consecutiveFailures += batch.length;
        if (consecutiveFailures >= 3) {
          debugPrint('⚠️ [Progressive] Stopped background image queue after 3 failures.');
          break;
        }
      } else {
        consecutiveFailures = 0;
      }
    }

    isImagesComplete = true;
    notifyListeners();
  }

  Future<void> _processTtsQueue({required bool persistToSupabase}) async {
    if (_pendingTts.isEmpty) {
      isTtsComplete = true;
      return;
    }

    final ttsEngine = AzureTtsService();
    const int batchSize = 4;
    int consecutiveFailures = 0;

    while (_pendingTts.isNotEmpty && !_aborted) {
      final int takeCount =
          _pendingTts.length >= batchSize ? batchSize : _pendingTts.length;
      final List<ProgressiveTtsJob> batch = [];
      for (int i = 0; i < takeCount; i++) {
        batch.add(_pendingTts.removeAt(0));
      }

      final Map<String, Uint8List> completedAudio = {};
      int batchSuccesses = 0;

      await Future.wait(batch.map((job) async {
        if (_aborted) return;
        final audioBytes = await ttsEngine.synthesizeSsml(job.ssml);
        if (audioBytes != null && audioBytes.isNotEmpty && !_aborted) {
          StoryCoverService.ttsMemoryCache[job.normKey] = audioBytes;
          completedAudio[job.normKey] = audioBytes;
          batchSuccesses++;
        }
        doneTts++;
      }));

      if (_aborted) return;

      if (completedAudio.isNotEmpty && persistToSupabase && storyId.isNotEmpty) {
        await StoryCoverService.mergeStoryAssetBatch(
          storyId: storyId,
          newImages: const [],
          newTtsAudio: completedAudio,
          accumulatedPageImages: accumulatedImageUrls,
          accumulatedPageTtsAudio: accumulatedTtsUrls,
        );
      }

      notifyListeners();
      if (onBatchMerged != null) {
        await onBatchMerged!(accumulatedImageUrls, accumulatedTtsUrls);
      }

      if (batchSuccesses == 0) {
        consecutiveFailures += batch.length;
        if (consecutiveFailures >= 4) {
          debugPrint('⚠️ [Progressive] Stopped background TTS queue after 4 failures.');
          break;
        }
      } else {
        consecutiveFailures = 0;
      }
    }

    isTtsComplete = true;
    notifyListeners();
  }
}

/// Singleton registry so DashboardScreen can hand off active background scene/TTS
/// generation to BookTransitionScreen / StoryModeScreen / StoryViewScreen cleanly.
class StoryProgressiveCoordinator {
  StoryProgressiveCoordinator._();
  static final StoryProgressiveCoordinator instance = StoryProgressiveCoordinator._();

  final Map<String, StoryAssetSession> _sessions = {};

  StoryAssetSession? sessionFor(String? storyId) {
    if (storyId == null || storyId.trim().isEmpty) return null;
    final s = _sessions[storyId.trim()];
    if (s == null || s.isCancelled) return null;
    return s;
  }

  void cancelStory(String? storyId) {
    if (storyId == null || storyId.trim().isEmpty) return;
    _sessions.remove(storyId.trim())?.cancel();
  }

  StoryAssetSession startBackgroundMerge({
    required String storyId,
    required List<ProgressiveImageJob> remainingImages,
    required List<ProgressiveTtsJob> remainingTts,
    required Map<String, String> accumulatedImageUrls,
    required Map<String, String> accumulatedTtsUrls,
    required Map<int, Uint8List> generatedImagesByIndex,
    required int totalImages,
    required int doneImages,
    required int totalTts,
    required int doneTts,
    Uint8List? castReferenceBytes,
    int? imageSeed,
    bool persistToSupabase = true,
    bool Function()? shouldAbort,
    Future<void> Function(Map<String, String>, Map<String, String>)? onBatchMerged,
  }) {
    _sessions.remove(storyId)?.cancel();
    final session = StoryAssetSession(
      storyId: storyId,
      remainingImages: remainingImages,
      remainingTts: remainingTts,
      accumulatedImageUrls: accumulatedImageUrls,
      accumulatedTtsUrls: accumulatedTtsUrls,
      generatedImagesByIndex: generatedImagesByIndex,
      totalImages: totalImages,
      doneImages: doneImages,
      totalTts: totalTts,
      doneTts: doneTts,
      castReferenceBytes: castReferenceBytes,
      imageSeed: imageSeed,
      shouldAbort: shouldAbort,
      onBatchMerged: onBatchMerged,
    );
    _sessions[storyId] = session;
    unawaited(session.run(persistToSupabase: persistToSupabase));
    return session;
  }
}
