import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';
import '../services/flux_image_service.dart';
import '../services/azure_tts_service.dart';
import '../services/story_cover_service.dart';
import '../services/story_progressive_loader.dart';
import '../services/bg_music_service.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/web_responsive_wrapper.dart';
import '../utils/story_page_splitter.dart';
import '../utils/local_story_cache.dart';

class StoryViewScreen extends StatefulWidget {
  final String? storyId;
  final String title;
  final List<dynamic> introductionPages;
  final List<Map<String, dynamic>> choices;
  final List<List<Map<String, dynamic>>> choiceStages;
  final String? childName;
  /// Pre-generated images keyed by scene index — skips Modal FLUX calls if provided
  final Map<int, Uint8List>? preloadedImages;
  /// Explicit custom background asset images per page index
  final Map<int, String>? pageAssetImages;
  /// Persisted normalized-prompt -> image URL map from Supabase (`stories.page_images`)
  final Map<String, String>? savedPageImages;
  /// Persisted normalized-spoken-text -> TTS MP3 URL/data-URI map from Supabase (`stories.page_tts_audio`)
  final Map<String, String>? savedPageTtsAudio;
  /// Locked narrator + character voice assignments from Supabase (`stories.voice_cast`)
  final Map<String, dynamic>? savedVoiceCast;
  final List<dynamic>? characters;
  final Uint8List? castReferenceBytes;
  final String? castReferencePrompt;
  /// If true: Azure TTS narration button is shown (Listen mode).
  /// If false: No TTS button shown — pure reading mode.
  final bool listenMode;

  const StoryViewScreen({
    super.key,
    this.storyId,
    required this.title,
    required this.introductionPages,
    required this.choices,
    this.choiceStages = const [],
    this.characters,
    this.castReferenceBytes,
    this.castReferencePrompt,
    this.childName,
    this.preloadedImages,
    this.pageAssetImages,
    this.savedPageImages,
    this.savedPageTtsAudio,
    this.savedVoiceCast,
    this.listenMode = false,
  });

  @override
  State<StoryViewScreen> createState() => _StoryViewScreenState();
}

class _StoryViewScreenState extends State<StoryViewScreen> {
  List<String> _pages = [];
  List<String> _imagePrompts = [];
  int _currentPage = 0;
  String? selectedContinuation;
  late List<Map<String, dynamic>> _activeChoices;
  late List<List<Map<String, dynamic>>> _remainingChoiceStages;
  List<_ChoiceCheckpoint> _choiceHistory = [];
  late PageController _pageController;

  final Map<int, Uint8List> _generatedPageImages = {};
  final Map<String, String> _savedPageImageUrls = {};
  final Map<String, String> _savedPageTtsUrls = {};
  final Set<String> _inFlightImagePrompts = {};
  int _persistedVoiceCount = 0;
  StoryAssetSession? _assetSession;
  late final int _storyImageSeed;

  final AzureTtsService _azureTts = AzureTtsService();
  bool _isPlayingAudio = false;
  bool _isAudioPaused = false;
  bool _userManuallyStoppedAudio = false;
  bool _showTapIndicator = false;
  Timer? _tapIndicatorTimer;
  Duration? _audioDuration;
  int _currentHighlightedWordIndex = -1;
  int _activeReadingChoiceIndex = -1; // -2 for crossroads prompt, 0..N for choice cards, -1 for none
  List<String> _currentSpokenWords = [];
  int _pageWordCount = 0;
  final Map<int, _ChoiceRange> _choiceWordRanges = {};

  bool get _isCurrentPageBranchCrossroads =>
      _pages.isNotEmpty &&
      _currentPage == _pages.length - 1 &&
      _activeChoices.isNotEmpty;

  String _cleanOptionText(String raw) {
    var t = raw.trim();
    final match = RegExp(r'^(option|choice)?\s*\d+[\s:.-]+', caseSensitive: false).firstMatch(t);
    if (match != null) {
      t = t.substring(match.end).trim();
    }
    return t;
  }

  final ScrollController _textScrollController = ScrollController();
  final ScrollController _pageScrubberScrollController = ScrollController();
  bool _showPageScrubber = false;
  bool _isPageJumping = false;
  int? _jumpTargetPage;
  Timer? _jumpBannerTimer;
  bool _isProgrammaticJump = false;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<void>? _completeSub;

  final double _fontSize = 15.0;
  final String _selectedFontFamily = 'Baloo 2';

  void _extractAndAddPage(dynamic item) {
    if (item == null) return;
    
    if (item is Map) {
      if (item.containsKey('introduction_pages') && item['introduction_pages'] is List) {
        for (final subPage in item['introduction_pages']) {
          _extractAndAddPage(subPage);
        }
        return;
      }
      
      final text = item['page_text']?.toString() ?? item['text']?.toString() ?? item['content']?.toString();
      final imgPrompt = item['image_prompt']?.toString() ?? text ?? '';
      if (text != null && text.isNotEmpty) {
        final splitPages = StoryPageSplitter.splitIntoPages(text, maxWords: 19);
        for (final p in splitPages) {
          _pages.add(p);
          _imagePrompts.add(imgPrompt);
        }
      }
    } else if (item is List) {
      for (final subItem in item) {
        _extractAndAddPage(subItem);
      }
    } else {
      final str = item.toString().trim();
      if (str.isEmpty) return;

      // Unpack raw JSON string if passed accidentally as a single string
      if (str.startsWith('{') && (str.contains('introduction_pages') || str.contains('page_text') || str.contains('title'))) {
        try {
          final decoded = jsonDecode(str);
          _extractAndAddPage(decoded);
          return;
        } catch (_) {
          // Not valid JSON string, use as plain text
        }
      }

      final splitPages = StoryPageSplitter.splitIntoPages(str, maxWords: 19);
      for (final p in splitPages) {
        _pages.add(p);
        _imagePrompts.add(str);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    BgMusicService.stopCompletely();
    AzureTtsService.clearVoiceCache();

    _activeChoices = List<Map<String, dynamic>>.from(widget.choices);
    _remainingChoiceStages = widget.choiceStages
        .map((s) => List<Map<String, dynamic>>.from(s))
        .where((s) => s.isNotEmpty)
        .toList();
    _storyImageSeed = (widget.title.hashCode.abs() % 900000) + 1000;
    final allChoicesForCast = <Map<String, dynamic>>[
      ...widget.choices,
      ...widget.choiceStages.expand((s) => s),
    ];

    // Restore locked voice cast from Supabase so saved stories NEVER get new voices assigned.
    if (widget.savedVoiceCast != null && widget.savedVoiceCast!.isNotEmpty) {
      AzureTtsService.loadSavedVoiceCast(widget.title, widget.savedVoiceCast!);
      final chars = widget.savedVoiceCast!['characters'];
      _persistedVoiceCount = chars is Map ? chars.length : 0;
    } else if (widget.storyId != null && widget.storyId!.isNotEmpty) {
      // Legacy DB story without voice_cast yet: cast once across all pages & lock in DB forever.
      final lockedCast = AzureTtsService.buildAndLockVoiceCast(
        storyTitle: widget.title,
        introductionPages: widget.introductionPages,
        choices: allChoicesForCast,
        characters: widget.characters ?? const [],
      );
      final chars = lockedCast['characters'];
      _persistedVoiceCount = chars is Map ? chars.length : 0;
      StoryCoverService.saveVoiceCast(
        storyId: widget.storyId!,
        voiceCast: lockedCast,
        storyTitle: widget.title,
      );
    } else {
      // Predefined or unsaved stories: build & lock the full voice cast across all intro + choice pages upfront
      AzureTtsService.buildAndLockVoiceCast(
        storyTitle: widget.title,
        introductionPages: widget.introductionPages,
        choices: allChoicesForCast,
        characters: widget.characters ?? const [],
      );
    }

    // Load persisted page image URLs from Supabase so saved stories ALWAYS show their original images.
    if (widget.savedPageImages != null && widget.savedPageImages!.isNotEmpty) {
      widget.savedPageImages!.forEach((k, v) {
        final normKey = StoryCoverService.normalizePromptKey(k);
        if (normKey.isNotEmpty && v.trim().isNotEmpty) {
          _savedPageImageUrls[normKey] = v.trim();
        }
      });
    }

    // Load persisted page TTS audio URLs/data-URIs from Supabase so saved stories play stored audio directly.
    if (widget.savedPageTtsAudio != null && widget.savedPageTtsAudio!.isNotEmpty) {
      widget.savedPageTtsAudio!.forEach((k, v) {
        final normKey = StoryCoverService.normalizePromptKey(k);
        if (normKey.isNotEmpty && v.trim().isNotEmpty) {
          _savedPageTtsUrls[normKey] = v.trim();
        }
      });
    }

    _pageController = PageController();
    
    _pages = [];
    _imagePrompts = [];

    for (final page in widget.introductionPages) {
      _extractAndAddPage(page);
    }

    if (_pages.isEmpty) {
      _pages = ['Once upon a time...'];
      _imagePrompts = ['A magical glowing storybook floating in a starry twilight sky, fairytale artwork'];
    }

    // Synchronize every page with its scene's respected image prompt from the service cache
    _syncPageImagesFromPrompts();

    // Listen for background progressive scenes/TTS streaming in after early book launch
    _assetSession = StoryProgressiveCoordinator.instance.sessionFor(widget.storyId);
    _assetSession?.addListener(_onProgressiveAssetsUpdated);
    if (_assetSession != null) {
      _syncFromProgressiveSession(triggerSetState: false);
    }

    // Fetch images for initial scene and background prefetch next
    _fetchImageForPage(0);
    if (_pages.length > 1) {
      _fetchImageForPage(1);
    }
    if (_activeChoices.isNotEmpty && _pages.length <= 2) {
      _prefetchChoicePreviewImages();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _precacheKnownStoryImages();
    });

    // Force mobile landscape mode for widescreen storybook reading
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);

    // Track audio duration & position for word-by-word TTS text alignment
    _durationSub = _azureTts.audioPlayer.onDurationChanged.listen((d) {
      if (mounted) {
        setState(() {
          _audioDuration = d;
        });
      }
    });

    _positionSub = _azureTts.audioPlayer.onPositionChanged.listen((p) {
      if (mounted && _isPlayingAudio) {
        _updateWordHighlight(p);
      }
    });

    // Handle TTS audio completion automatically + Auto advance page!
    _completeSub = _azureTts.audioPlayer.onPlayerComplete.listen((_) async {
      if (!mounted) return;
      setState(() {
        _isPlayingAudio = false;
        _currentHighlightedWordIndex = -1;
        _activeReadingChoiceIndex = -1;
      });

      // AUTO-ADVANCE TO NEXT PAGE IN LISTEN MODE WHEN AUDIO FINISHES
      if (widget.listenMode && !_userManuallyStoppedAudio) {
        if (_currentPage < _pages.length - 1) {
          await Future.delayed(const Duration(milliseconds: 600)); // Natural storytelling pause
          if (mounted) {
            _nextPage();
          }
        }
      }
    });

    // AUTO-START VOICE OVER ON ENTRY IN LISTEN MODE
    if (widget.listenMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _playNarrationForCurrentPage();
      });
    }
  }

  /// Calculates word index matching natural speech rhythm & punctuation pauses across all spoken words
  void _updateWordHighlight(Duration position) {
    if (!_isPlayingAudio || _currentSpokenWords.isEmpty) return;

    final duration = _audioDuration;
    if (duration == null || duration.inMilliseconds <= 0) return;

    final double progress = (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);

    // Calculate natural speech rhythm weights across all currently spoken words
    final List<double> weights = [];
    double totalWeight = 0;
    for (final word in _currentSpokenWords) {
      double weight = word.length.toDouble().clamp(1.0, 20.0);
      if (word.endsWith('.') || word.endsWith('!') || word.endsWith('?')) {
        weight += 12.0; // Extra time for sentence ending pause
      } else if (word.endsWith(',') || word.endsWith(';') || word.endsWith(':')) {
        weight += 5.0; // Extra time for comma pause
      }
      weights.add(weight);
      totalWeight += weight;
    }

    final double targetWeight = progress * totalWeight;
    double accumulatedWeight = 0;
    int newWordIndex = 0;

    for (int i = 0; i < _currentSpokenWords.length; i++) {
      accumulatedWeight += weights[i];
      if (accumulatedWeight >= targetWeight) {
        newWordIndex = i;
        break;
      }
    }

    // Determine active highlight:
    if (newWordIndex < _pageWordCount) {
      // Actively speaking page text
      if (newWordIndex != _currentHighlightedWordIndex || _activeReadingChoiceIndex != -1) {
        setState(() {
          _currentHighlightedWordIndex = newWordIndex;
          _activeReadingChoiceIndex = -1;
        });

        // Auto-scroll text box smoothly to keep current spoken word centered
        if (_textScrollController.hasClients && _textScrollController.position.maxScrollExtent > 0) {
          final targetOffset = (_pageWordCount > 0 ? (newWordIndex / _pageWordCount) : 0.0) *
              _textScrollController.position.maxScrollExtent;
          _textScrollController.animateTo(
            targetOffset,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
          );
        }
      }
    } else {
      // Actively speaking crossroads prompt or choices
      int activeChoice = -1;
      const promptWordCount = 5; // "So, what should happen next?" has 5 words
      if (newWordIndex < _pageWordCount + promptWordCount) {
        activeChoice = -2; // "What should happen next?" prompt
      } else {
        for (final entry in _choiceWordRanges.entries) {
          if (newWordIndex >= entry.value.start && newWordIndex < entry.value.end) {
            activeChoice = entry.key;
            break;
          }
        }
      }

      if (_currentHighlightedWordIndex != -1 || _activeReadingChoiceIndex != activeChoice) {
        setState(() {
          _currentHighlightedWordIndex = -1;
          _activeReadingChoiceIndex = activeChoice;
        });
      }
    }
  }

  void _stopAndResetAudio() {
    _azureTts.stop();
    if (mounted) {
      setState(() {
        _isPlayingAudio = false;
        _isAudioPaused = false;
        _currentHighlightedWordIndex = -1;
        _activeReadingChoiceIndex = -1;
        _audioDuration = null;
      });
    }
  }

  Future<void> _togglePlayPauseAudio() async {
    if (_isPlayingAudio) {
      // Audio is currently playing -> PAUSE IT
      await _azureTts.pause();
      if (mounted) {
        setState(() {
          _isPlayingAudio = false;
          _isAudioPaused = true;
          _userManuallyStoppedAudio = true;
        });
        _triggerTapIndicator();
      }
    } else if (_isAudioPaused) {
      // Audio is paused at a specific point -> RESUME IT
      await _azureTts.resume();
      if (mounted) {
        setState(() {
          _isPlayingAudio = true;
          _isAudioPaused = false;
          _userManuallyStoppedAudio = false;
        });
        _triggerTapIndicator();
      }
    } else {
      // Audio is completely stopped -> PLAY FROM START OF CURRENT PAGE
      setState(() => _userManuallyStoppedAudio = false);
      _triggerTapIndicator();
      _playNarrationForCurrentPage();
    }
  }

  void _triggerTapIndicator() {
    _tapIndicatorTimer?.cancel();
    if (mounted) {
      setState(() => _showTapIndicator = true);
      _tapIndicatorTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => _showTapIndicator = false);
      });
    }
  }

  Future<void> _playNarrationForCurrentPage() async {
    if (!widget.listenMode || _userManuallyStoppedAudio || _pages.isEmpty || _currentPage >= _pages.length) {
      return;
    }

    _stopAndResetAudio();
    setState(() {
      _isPlayingAudio = true;
      _currentHighlightedWordIndex = 0;
      _activeReadingChoiceIndex = -1;
    });

    final isCrossroads = _isCurrentPageBranchCrossroads;
    final pageText = _pages[_currentPage];
    final pageWords = pageText.trim().split(RegExp(r'\s+'));
    _pageWordCount = pageWords.length;

    String textToSpeak = pageText;
    _choiceWordRanges.clear();

    if (isCrossroads) {
      // Crossroads: Narrator reads story page followed by natural choice phrasing (NO "Option 1")
      final buffer = StringBuffer(pageText);
      const promptPhrase = 'So, what should happen next?';
      buffer.write(' $promptPhrase ');

      final promptWords = promptPhrase.split(RegExp(r'\s+')).length; // 5 words
      int currentWordOffset = pageWords.length + promptWords;

      for (int i = 0; i < _activeChoices.length; i++) {
        final choice = _activeChoices[i];
        final rawChoice = choice['text'] ?? choice['option_text'] ?? '';
        final clean = _cleanOptionText(rawChoice.toString());
        final optionPhrase = i == 0 ? '$clean. ' : 'Or, $clean. ';
        buffer.write(optionPhrase);

        final optWords = optionPhrase.trim().split(RegExp(r'\s+')).length;
        _choiceWordRanges[i] = _ChoiceRange(currentWordOffset, currentWordOffset + optWords);
        currentWordOffset += optWords;
      }

      textToSpeak = buffer.toString().trim();
    }

    _currentSpokenWords = textToSpeak.trim().split(RegExp(r'\s+'));
    final normSpokenKey = StoryCoverService.normalizePromptKey(textToSpeak);

    bool success = false;

    // 1. Check in-memory pre-synthesized TTS audio cache first (ZERO live synthesis!)
    final cachedTtsBytes = StoryCoverService.ttsMemoryCache[normSpokenKey];
    if (cachedTtsBytes != null && cachedTtsBytes.isNotEmpty) {
      debugPrint('🔊 [StoryViewScreen] Playing pre-cached TTS audio from memory for page $_currentPage');
      success = await _azureTts.playPreStoredAudioBytes(cachedTtsBytes);
    }

    // 1b. Check persistent local mobile disk cache by spoken text key (works 100% offline!)
    if (!success) {
      final diskAudioBytes = await LocalStoryCache.loadAudioBytes(normSpokenKey);
      if (diskAudioBytes != null && diskAudioBytes.isNotEmpty) {
        StoryCoverService.ttsMemoryCache[normSpokenKey] = diskAudioBytes;
        debugPrint('🔊 [StoryViewScreen] Playing cached TTS audio from local disk for page $_currentPage');
        success = await _azureTts.playPreStoredAudioBytes(diskAudioBytes);
      }
    }

    // 2. Check persisted TTS audio in Supabase (`stories.page_tts_audio`) (ZERO live synthesis!)
    if (!success) {
      final savedTtsRef = _savedPageTtsUrls[normSpokenKey];
      if (savedTtsRef != null && savedTtsRef.isNotEmpty) {
        debugPrint('🔊 [StoryViewScreen] Playing persisted TTS audio from Supabase for page $_currentPage');
        success = await _azureTts.playPreStoredAudioRef(savedTtsRef, cacheKey: normSpokenKey);
      }
    }

    // 3. Fallback only for legacy stories that did not have `page_tts_audio` pre-saved yet:
    //    Synthesize once and immediately store into Supabase (`stories.page_tts_audio`) forever.
    if (!success) {
      if (!mounted) return;
      final synthBytes = await _azureTts.synthesizeMultiVoicePage(
        text: textToSpeak,
        storyTitle: widget.title,
        context: context,
      );
      if (synthBytes != null && synthBytes.isNotEmpty) {
        StoryCoverService.ttsMemoryCache[normSpokenKey] = synthBytes;
        success = await _azureTts.playPreStoredAudioBytes(synthBytes);
        if (widget.storyId != null && widget.storyId!.isNotEmpty) {
          StoryCoverService.saveSinglePageTtsAudio(
            storyId: widget.storyId!,
            spokenText: textToSpeak,
            audioBytes: synthBytes,
            existingPageTtsAudio: _savedPageTtsUrls,
          ).then((persistedUrl) {
            if (persistedUrl != null && persistedUrl.isNotEmpty) {
              _savedPageTtsUrls[normSpokenKey] = persistedUrl;
            }
          });
        }
      } else {
        success = await _azureTts.speakStoryPage(
          textToSpeak,
          storyTitle: widget.title,
          context: mounted ? context : null,
        );
      }
    }

    // If any brand-new speaker was discovered during playback for a saved DB story,
    // lock it into Supabase so it never changes on future plays.
    if (widget.storyId != null && widget.storyId!.isNotEmpty) {
      final currentCast = AzureTtsService.exportVoiceCast(widget.title);
      final currentChars = currentCast['characters'];
      final currentCount = currentChars is Map ? currentChars.length : 0;
      if (currentCount > _persistedVoiceCount) {
        _persistedVoiceCount = currentCount;
        StoryCoverService.saveVoiceCast(
          storyId: widget.storyId!,
          voiceCast: currentCast,
          storyTitle: widget.title,
        );
      }
    }

    if (!success && mounted) {
      _stopAndResetAudio();
    }
  }

  /// Synchronize all pages with their scene's respected image prompt from the service cache
  /// or decoded data-URI saved in Supabase.
  void _syncPageImagesFromPrompts() {
    for (int i = 0; i < _pages.length; i++) {
      if (widget.pageAssetImages?[i]?.isNotEmpty == true) continue;
      if (i < _imagePrompts.length && _imagePrompts[i].isNotEmpty) {
        final prompt = _imagePrompts[i];
        final cached = FluxImageService().getCachedImage(prompt);
        if (cached != null) {
          _generatedPageImages[i] = cached;
          continue;
        }
        final normKey = StoryCoverService.normalizePromptKey(prompt);
        final savedUrl = _savedPageImageUrls[normKey];
        if (savedUrl != null && savedUrl.startsWith('data:image/')) {
          final commaIdx = savedUrl.indexOf(',');
          if (commaIdx != -1) {
            try {
              final bytes = base64Decode(savedUrl.substring(commaIdx + 1));
              FluxImageService().cacheImage(prompt, bytes);
              _generatedPageImages[i] = bytes;
            } catch (_) {}
          }
        }
      }
    }
  }

  Future<void> _fetchImageForPage(int index) async {
    if (index < 0 || index >= _pages.length) return;

    // 1. Predefined stories with bundled scene assets must never call FLUX
    if (widget.pageAssetImages?[index]?.isNotEmpty == true) return;

    // 2. Already loaded in memory for this page
    if (_generatedPageImages.containsKey(index)) return;

    final imagePrompt = index < _imagePrompts.length && _imagePrompts[index].isNotEmpty
        ? _imagePrompts[index]
        : _pages[index];
    final normPrompt = StoryCoverService.normalizePromptKey(imagePrompt);

    // 3. Persisted image in Supabase (`stories.page_images`) — NEVER regenerate!
    final savedUrl = _savedPageImageUrls[normPrompt];
    if (savedUrl != null && savedUrl.isNotEmpty) {
      if (savedUrl.startsWith('data:image/')) {
        final commaIdx = savedUrl.indexOf(',');
        if (commaIdx != -1) {
          try {
            final bytes = base64Decode(savedUrl.substring(commaIdx + 1));
            FluxImageService().cacheImage(imagePrompt, bytes);
            if (mounted) {
              setState(() {
                for (int i = 0; i < _pages.length; i++) {
                  if (i < _imagePrompts.length &&
                      StoryCoverService.normalizePromptKey(_imagePrompts[i]) == normPrompt) {
                    _generatedPageImages[i] = bytes;
                  }
                }
              });
            }
          } catch (_) {}
        }
      } else if (savedUrl.startsWith('http://') || savedUrl.startsWith('https://')) {
        // Hydrate from local mobile disk cache first (offline-ready), else download & cache
        final cachedBytes = await FluxImageService().loadCachedOrFetch(
          savedUrl,
          promptKey: imagePrompt,
        );
        if (cachedBytes != null && cachedBytes.isNotEmpty) {
          if (mounted) {
            setState(() {
              for (int i = 0; i < _pages.length; i++) {
                if (i < _imagePrompts.length &&
                    StoryCoverService.normalizePromptKey(_imagePrompts[i]) == normPrompt) {
                  _generatedPageImages[i] = cachedBytes;
                }
              }
            });
          }
        } else if (mounted) {
          precacheImage(NetworkImage(savedUrl), context).catchError((_) {});
        }
      }
      return;
    }

    // 4. Check if image for this scene is already in FLUX memory cache
    final cached = FluxImageService().getCachedImage(imagePrompt);
    if (cached != null) {
      if (mounted) {
        setState(() {
          _generatedPageImages[index] = cached;
          for (int i = 0; i < _pages.length; i++) {
            if (i < _imagePrompts.length && _imagePrompts[i] == imagePrompt) {
              _generatedPageImages[i] = cached;
            }
          }
        });
      }
      return;
    }

    // 4b. Check local mobile disk cache by normalized scene prompt (works offline)
    final diskSceneBytes = await LocalStoryCache.loadImageBytes(normPrompt);
    if (diskSceneBytes != null && diskSceneBytes.isNotEmpty) {
      FluxImageService().cacheImage(imagePrompt, diskSceneBytes);
      if (mounted) {
        setState(() {
          for (int i = 0; i < _pages.length; i++) {
            if (i < _imagePrompts.length &&
                StoryCoverService.normalizePromptKey(_imagePrompts[i]) == normPrompt) {
              _generatedPageImages[i] = diskSceneBytes;
            }
          }
        });
      }
      return;
    }

    final session = _assetSession;
    if (session != null && !session.isImagesComplete) {
      session.prioritizeImagePrompt(imagePrompt);
      final sessionBytes = session.generatedImagesByKey[normPrompt];
      if (sessionBytes != null && sessionBytes.isNotEmpty) {
        FluxImageService().cacheImage(imagePrompt, sessionBytes);
        if (mounted) {
          setState(() {
            for (int i = 0; i < _pages.length; i++) {
              if (i < _imagePrompts.length &&
                  StoryCoverService.normalizePromptKey(_imagePrompts[i]) == normPrompt) {
                _generatedPageImages[i] = sessionBytes;
              }
            }
          });
        }
        return;
      }
    }

    // 5. Avoid duplicate in-flight FLUX generation for sub-pages sharing the same scene prompt
    if (_inFlightImagePrompts.contains(normPrompt)) return;
    _inFlightImagePrompts.add(normPrompt);

    try {
      final bytes = await FluxImageService().generateImage(
        prompt: imagePrompt,
        seed: _storyImageSeed,
      );
      if (bytes != null) {
        if (mounted) {
          setState(() {
            _generatedPageImages[index] = bytes;
            for (int i = 0; i < _pages.length; i++) {
              if (i < _imagePrompts.length && _imagePrompts[i] == imagePrompt) {
                _generatedPageImages[i] = bytes;
              }
            }
          });
        }

        // Persist newly generated image to Supabase so it remains identical on all future opens
        if (widget.storyId != null && widget.storyId!.isNotEmpty) {
          final persistedUrl = await StoryCoverService.saveSinglePageImage(
            storyId: widget.storyId!,
            prompt: imagePrompt,
            imageBytes: bytes,
            existingPageImages: _savedPageImageUrls,
            setCoverIfMissing: index == 0,
          );
          if (persistedUrl != null && persistedUrl.isNotEmpty) {
            _savedPageImageUrls[normPrompt] = persistedUrl;
          }
        }
      }
    } finally {
      _inFlightImagePrompts.remove(normPrompt);
    }
  }

  /// Resolves the representative FLUX image prompt for a branching choice card
  /// (uses the branch's first continuation scene illustration).
  String _getChoicePreviewPrompt(Map<String, dynamic> choice) {
    final cont = choice['continuation_pages'];
    if (cont is List && cont.isNotEmpty) {
      final first = cont.first;
      if (first is Map) {
        final p = (first['image_prompt'] ?? first['page_text'] ?? first['text'])
                ?.toString()
                .trim() ??
            '';
        if (p.isNotEmpty) return p;
      } else if (first != null && first.toString().trim().isNotEmpty) {
        return first.toString().trim();
      }
    }
    final direct = (choice['image_prompt'] ?? choice['option_text'] ?? choice['text'])
            ?.toString()
            .trim() ??
        '';
    return direct;
  }

  /// Ensures each branching choice's preview illustration is cached or ready
  /// without ever regenerating an image that already exists in Supabase.
  Future<void> _prefetchChoicePreviewImages() async {
    for (final choice in _activeChoices) {
      final prompt = _getChoicePreviewPrompt(choice);
      if (prompt.isEmpty) continue;
      final normPrompt = StoryCoverService.normalizePromptKey(prompt);

      final sessionBytes = _assetSession?.generatedImagesByKey[normPrompt];
      if (sessionBytes != null && sessionBytes.isNotEmpty) {
        FluxImageService().cacheImage(prompt, sessionBytes);
        continue;
      }

      if (FluxImageService().getCachedImage(prompt) != null) continue;

      final savedUrl = _savedPageImageUrls[normPrompt];
      if (savedUrl != null && savedUrl.isNotEmpty) {
        if (savedUrl.startsWith('data:image/')) {
          final commaIdx = savedUrl.indexOf(',');
          if (commaIdx != -1) {
            try {
              final bytes = base64Decode(savedUrl.substring(commaIdx + 1));
              FluxImageService().cacheImage(prompt, bytes);
              if (mounted) setState(() {});
            } catch (_) {}
          }
        } else if (savedUrl.startsWith('http://') || savedUrl.startsWith('https://')) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              precacheImage(NetworkImage(savedUrl), context).catchError((_) {});
            }
          });
        }
        continue;
      }

      _assetSession?.prioritizeImagePrompt(prompt);

      if (_inFlightImagePrompts.contains(normPrompt)) continue;
      _inFlightImagePrompts.add(normPrompt);
      if (mounted) setState(() {});

      () async {
        try {
          final bytes = await FluxImageService().generateImage(
            prompt: prompt,
            seed: _storyImageSeed,
          );
          if (bytes != null) {
            if (widget.storyId != null && widget.storyId!.isNotEmpty) {
              final persistedUrl = await StoryCoverService.saveSinglePageImage(
                storyId: widget.storyId!,
                prompt: prompt,
                imageBytes: bytes,
                existingPageImages: _savedPageImageUrls,
              );
              if (persistedUrl != null && persistedUrl.isNotEmpty) {
                _savedPageImageUrls[normPrompt] = persistedUrl;
              }
            }
          }
        } finally {
          _inFlightImagePrompts.remove(normPrompt);
          if (mounted) setState(() {});
        }
      }();
    }
  }

  Widget _buildChoiceLoadingScene(int index, {bool showSpinner = true}) {
    return Container(
      key: ValueKey<String>('choice_loading_${index}_$showSpinner'),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0B0D1B),
            Color(0xFF1E1038),
            Color(0xFF2E0836),
          ],
        ),
      ),
      child: Align(
        alignment: const Alignment(0, -0.22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
                border: Border.all(
                  color: const Color(0xFFFDE047).withValues(alpha: 0.55),
                  width: 1.4,
                ),
              ),
              child: showSpinner
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Color(0xFFFDE047),
                      ),
                    )
                  : const Icon(
                      Icons.auto_awesome_rounded,
                      size: 20,
                      color: Color(0xFFFDE047),
                    ),
            ),
            const SizedBox(height: 6),
            Text(
              showSpinner ? 'Painting scene...' : 'Scene ${index + 1}',
              style: GoogleFonts.nunito(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: const Color(0xFFFDE047).withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChoicePreviewImage(Map<String, dynamic> choice, int index) {
    final prompt = _getChoicePreviewPrompt(choice);
    final normPrompt = prompt.isNotEmpty
        ? StoryCoverService.normalizePromptKey(prompt)
        : '';

    final cachedBytes = prompt.isNotEmpty
        ? (_assetSession?.generatedImagesByKey[normPrompt] ??
            FluxImageService().getCachedImage(prompt))
        : null;
    if (cachedBytes != null && cachedBytes.isNotEmpty) {
      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: Image.memory(
          cachedBytes,
          key: ValueKey<String>('choice_mem_${index}_$normPrompt'),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
        ),
      );
    }

    final savedUrl = normPrompt.isNotEmpty ? _savedPageImageUrls[normPrompt] : null;
    if (savedUrl != null && savedUrl.isNotEmpty) {
      if (savedUrl.startsWith('http://') || savedUrl.startsWith('https://')) {
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: Image.network(
            savedUrl,
            key: ValueKey<String>('choice_net_${index}_$savedUrl'),
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
            frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
              if (wasSynchronouslyLoaded || frame != null) return child;
              return _buildChoiceLoadingScene(index, showSpinner: true);
            },
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return _buildChoiceLoadingScene(index, showSpinner: true);
            },
            errorBuilder: (_, __, ___) => _buildChoiceLoadingScene(index, showSpinner: false),
          ),
        );
      }
      if (savedUrl.startsWith('data:image/')) {
        final commaIdx = savedUrl.indexOf(',');
        if (commaIdx != -1) {
          try {
            final bytes = base64Decode(savedUrl.substring(commaIdx + 1));
            FluxImageService().cacheImage(prompt, bytes);
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: Image.memory(
                bytes,
                key: ValueKey<String>('choice_b64_${index}_$normPrompt'),
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                gaplessPlayback: true,
              ),
            );
          } catch (_) {}
        }
      }
    }

    // Never display a stock fallback background on a choice card before its image is generated
    final isWaiting = _inFlightImagePrompts.contains(normPrompt) ||
        (_assetSession != null && !_assetSession!.isImagesComplete) ||
        prompt.isNotEmpty;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: _buildChoiceLoadingScene(index, showSpinner: isWaiting),
    );
  }

  void _onProgressiveAssetsUpdated() {
    _syncFromProgressiveSession(triggerSetState: true);
  }

  void _syncFromProgressiveSession({required bool triggerSetState}) {
    final session = _assetSession;
    if (session == null) return;

    bool changed = false;
    session.accumulatedImageUrls.forEach((k, v) {
      if (_savedPageImageUrls[k] != v) {
        _savedPageImageUrls[k] = v;
        changed = true;
      }
    });
    session.accumulatedTtsUrls.forEach((k, v) {
      if (_savedPageTtsUrls[k] != v) {
        _savedPageTtsUrls[k] = v;
        changed = true;
      }
    });

    for (int i = 0; i < _pages.length; i++) {
      if (widget.pageAssetImages?[i]?.isNotEmpty == true) continue;
      if (_generatedPageImages.containsKey(i)) continue;
      if (i < _imagePrompts.length && _imagePrompts[i].isNotEmpty) {
        final prompt = _imagePrompts[i];
        final norm = StoryCoverService.normalizePromptKey(prompt);
        final bytes =
            session.generatedImagesByKey[norm] ?? FluxImageService().getCachedImage(prompt);
        if (bytes != null && bytes.isNotEmpty) {
          _generatedPageImages[i] = bytes;
          changed = true;
        }
      }
    }

    if (changed && triggerSetState && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _assetSession?.removeListener(_onProgressiveAssetsUpdated);
    // Restore portrait orientation when leaving story reading screen
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    _durationSub?.cancel();
    _positionSub?.cancel();
    _completeSub?.cancel();
    _tapIndicatorTimer?.cancel();
    _jumpBannerTimer?.cancel();
    _textScrollController.dispose();
    _pageScrubberScrollController.dispose();
    _azureTts.dispose();
    _pageController.dispose();
    super.dispose();
  }

  bool _offlineWarmupStarted = false;

  void _precacheKnownStoryImages() {
    if (!mounted) return;
    if (widget.pageAssetImages != null) {
      for (final assetPath in widget.pageAssetImages!.values) {
        if (assetPath.isNotEmpty) {
          precacheImage(AssetImage(assetPath), context).catchError((_) {});
        }
      }
    }
    if (!_offlineWarmupStarted) {
      _offlineWarmupStarted = true;
      _warmOfflineMediaCache();
    }
  }

  /// Downloads and stores persisted scene illustrations and TTS narration audio
  /// onto local mobile storage in the background so the entire story works offline next time.
  Future<void> _warmOfflineMediaCache() async {
    final imageEntries = Map<String, String>.from(_savedPageImageUrls);
    final audioEntries = Map<String, String>.from(_savedPageTtsUrls);

    for (final entry in imageEntries.entries) {
      if (!mounted) return;
      final ref = entry.value.trim();
      if (ref.startsWith('http://') || ref.startsWith('https://')) {
        await FluxImageService().loadCachedOrFetch(ref, promptKey: entry.key);
      }
    }
    if (mounted) {
      _syncPageImagesFromPrompts();
      setState(() {});
    }

    for (final entry in audioEntries.entries) {
      if (!mounted) return;
      final ref = entry.value.trim();
      if (ref.startsWith('http://') || ref.startsWith('https://')) {
        await AzureTtsService.cacheAudioUrlIfNeeded(ref, cacheKey: entry.key);
      }
    }
  }

  Future<void> _jumpToPage(int index) async {
    if (index < 0 || index >= _pages.length || index == _currentPage) return;

    _stopAndResetAudio();
    _userManuallyStoppedAudio = false;
    _jumpBannerTimer?.cancel();

    // Start loading target + adjacent scene images immediately before/during jump
    _fetchImageForPage(index);
    if (index + 1 < _pages.length) {
      _fetchImageForPage(index + 1);
    }
    if (_activeChoices.isNotEmpty &&
        index >= _pages.length - 2) {
      _prefetchChoicePreviewImages();
    }

    final targetPrompt = index < _imagePrompts.length ? _imagePrompts[index] : '';
    final targetNorm = targetPrompt.isNotEmpty
        ? StoryCoverService.normalizePromptKey(targetPrompt)
        : '';
    final targetUrl = targetNorm.isNotEmpty ? _savedPageImageUrls[targetNorm] : null;
    if (targetUrl != null &&
        (targetUrl.startsWith('http://') || targetUrl.startsWith('https://')) &&
        mounted) {
      unawaited(precacheImage(NetworkImage(targetUrl), context).catchError((_) {}));
    }

    final distance = (index - _currentPage).abs();
    setState(() {
      _isPageJumping = true;
      _jumpTargetPage = index;
      _currentPage = index;
    });

    if (_pageController.hasClients) {
      _isProgrammaticJump = true;
      try {
        if (distance == 1) {
          await _pageController.animateToPage(
            index,
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeOutCubic,
          );
        } else {
          // Instant index jump without sliding past intermediate pages (avoids wrong-page image flashes)
          _pageController.jumpToPage(index);
        }
      } finally {
        _isProgrammaticJump = false;
      }
    }

    _jumpBannerTimer = Timer(const Duration(milliseconds: 520), () {
      if (mounted) {
        setState(() {
          _isPageJumping = false;
        });
      }
    });

    if (widget.listenMode) {
      _playNarrationForCurrentPage();
    }
    _autoScrollScrubberToCurrentPage();
  }

  void _autoScrollScrubberToCurrentPage() {
    if (_pageScrubberScrollController.hasClients) {
      const chipWidth = 112.0;
      final targetOffset = (_currentPage * chipWidth) - 140.0;
      _pageScrubberScrollController.animateTo(
        targetOffset.clamp(0.0, _pageScrubberScrollController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _togglePageScrubber() {
    setState(() {
      _showPageScrubber = !_showPageScrubber;
    });
    if (_showPageScrubber) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _autoScrollScrubberToCurrentPage();
      });
    }
  }

  void _nextPage() {
    _stopAndResetAudio();
    _userManuallyStoppedAudio = false;
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  void _previousPage() {
    _stopAndResetAudio();
    _userManuallyStoppedAudio = false;
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  TextStyle _getTextStyle(double fontSize, Color color) {
    switch (_selectedFontFamily) {
      case 'Merriweather':
        return GoogleFonts.merriweather(
          fontSize: fontSize,
          height: 1.45,
          color: color,
          fontWeight: FontWeight.w600,
          shadows: const [
            Shadow(color: Colors.black87, blurRadius: 6, offset: Offset(0, 1.5)),
          ],
        );
      case 'Nunito':
        return GoogleFonts.nunito(
          fontSize: fontSize,
          height: 1.45,
          color: color,
          fontWeight: FontWeight.w800,
          shadows: const [
            Shadow(color: Colors.black87, blurRadius: 6, offset: Offset(0, 1.5)),
          ],
        );
      case 'Baloo 2':
      default:
        return GoogleFonts.baloo2(
          fontSize: fontSize + 2,
          height: 1.35,
          color: color,
          fontWeight: FontWeight.w800,
          shadows: const [
            Shadow(color: Colors.black87, blurRadius: 6, offset: Offset(0, 1.5)),
          ],
        );
    }
  }

  Widget _buildRichText(String text, String name) {
    final words = text.trim().split(RegExp(r'\s+'));
    if (words.isEmpty) {
      return Text(
        text,
        textAlign: TextAlign.center,
        style: _getTextStyle(_fontSize, const Color(0xFFFFFBEB)),
      );
    }

    const baseColor = Color(0xFFFFFBEB); // Warm glowing fairytale cream/white
    const activeColor = Color(0xFFFDE047); // Golden starlight
    const childColor = Color(0xFF38BDF8); // Cyan highlight for child name
    final mutedColor = const Color(0xFFFFFBEB).withValues(alpha: 0.35);

    final List<InlineSpan> spans = [];

    for (int i = 0; i < words.length; i++) {
      final word = words[i];
      final isChildName = name.isNotEmpty && word.toLowerCase().contains(name.toLowerCase());

      TextStyle style;

      if (_isPlayingAudio && _currentHighlightedWordIndex >= 0) {
        if (i == _currentHighlightedWordIndex) {
          // ACTIVE WORD SPOKEN BY TTS — Radiant Glowing Karaoke Highlight
          style = _getTextStyle(_fontSize + 3, activeColor).copyWith(
            fontWeight: FontWeight.w900,
            shadows: const [
              Shadow(color: Color(0xFFFDE047), blurRadius: 18, offset: Offset(0, 0)),
              Shadow(color: Color(0xFF38BDF8), blurRadius: 12, offset: Offset(0, 0)),
              Shadow(color: Colors.black, blurRadius: 4, offset: Offset(0, 1.5)),
            ],
          );
        } else if (i < _currentHighlightedWordIndex) {
          // PAST SPOKEN WORDS — Fully revealed bright white/gold
          style = _getTextStyle(
            _fontSize,
            isChildName ? childColor : baseColor,
          ).copyWith(
            fontWeight: isChildName ? FontWeight.w900 : FontWeight.w800,
          );
        } else {
          // UPCOMING WORDS — Soft translucent (Appears word-by-word with TTS voice)
          style = _getTextStyle(
            _fontSize,
            isChildName ? childColor.withValues(alpha: 0.5) : mutedColor,
          );
        }
      } else {
        // STANDARD READING MODE
        style = _getTextStyle(
          _fontSize,
          isChildName ? childColor : baseColor,
        ).copyWith(
          fontWeight: isChildName ? FontWeight.w900 : FontWeight.w800,
        );
      }

      if (i == _currentHighlightedWordIndex && _isPlayingAudio) {
        // Glowing pill indicator around the currently spoken word
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                color: const Color(0xFFFDE047).withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: const Color(0xFFFDE047).withValues(alpha: 0.75),
                  width: 1.2,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66FDE047),
                    blurRadius: 8,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Text(word, style: style),
            ),
          ),
        );
      } else {
        spans.add(TextSpan(text: word, style: style));
      }

      if (i < words.length - 1) {
        spans.add(const TextSpan(text: ' '));
      }
    }

    return RichText(
      textAlign: TextAlign.center,
      text: TextSpan(children: spans),
    );
  }

  void _handleChoiceSelection(Map<String, dynamic> choice) {
    _stopAndResetAudio();
    final continuationPages = choice['continuation_pages'] ?? choice['continuation'] ?? choice['text'] ?? '';
    final List<Map<String, dynamic>> nestedChoices = [];
    if (choice['choices'] is List) {
      for (final nc in (choice['choices'] as List)) {
        if (nc is Map) nestedChoices.add(Map<String, dynamic>.from(nc));
      }
    }

    final chosenLabel = _cleanOptionText(
      (choice['option_text'] ?? choice['text'] ?? 'Chosen Option').toString(),
    );
    setState(() {
      if (_pages.isNotEmpty && _activeChoices.isNotEmpty) {
        _choiceHistory.add(
          _ChoiceCheckpoint(
            crossroadsPageIndex: _pages.length - 1,
            choices: _activeChoices
                .map((c) => Map<String, dynamic>.from(c))
                .toList(),
            remainingChoiceStages: _remainingChoiceStages
                .map((stage) => stage.map((c) => Map<String, dynamic>.from(c)).toList())
                .toList(),
            chosenOptionText: chosenLabel,
          ),
        );
      }
      selectedContinuation = choice['option_text'] ?? choice['text'] ?? 'Chosen Option';
      _extractAndAddPage(continuationPages);
      if (nestedChoices.isNotEmpty) {
        _activeChoices = nestedChoices;
      } else if (_remainingChoiceStages.isNotEmpty) {
        _activeChoices = _remainingChoiceStages.removeAt(0);
      } else {
        _activeChoices = [];
      }
      _syncPageImagesFromPrompts();
    });
    _precacheKnownStoryImages();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nextPage();
    });
  }

  /// Rewinds the active branch back to a prior crossroads checkpoint so the reader
  /// can choose a different path without closing the story.
  void _rewindToCheckpoint(int historyIndex) {
    if (historyIndex < 0 || historyIndex >= _choiceHistory.length) return;
    _stopAndResetAudio();
    _userManuallyStoppedAudio = false;
    _jumpBannerTimer?.cancel();

    final checkpoint = _choiceHistory[historyIndex];
    final targetLength = (checkpoint.crossroadsPageIndex + 1).clamp(1, _pages.length);
    final targetPage = targetLength - 1;

    setState(() {
      _pages = _pages.sublist(0, targetLength);
      _imagePrompts = _imagePrompts.sublist(
        0,
        targetLength.clamp(0, _imagePrompts.length),
      );
      _generatedPageImages.removeWhere((pageIdx, _) => pageIdx >= targetLength);
      _activeChoices = checkpoint.choices
          .map((c) => Map<String, dynamic>.from(c))
          .toList();
      _remainingChoiceStages = checkpoint.remainingChoiceStages
          .map((stage) => stage.map((c) => Map<String, dynamic>.from(c)).toList())
          .toList();
      _choiceHistory = _choiceHistory.sublist(0, historyIndex);
      selectedContinuation =
          _choiceHistory.isNotEmpty ? _choiceHistory.last.chosenOptionText : null;
      _currentPage = targetPage;
      _showPageScrubber = false;
      _isPageJumping = false;
      _jumpTargetPage = null;
      _syncPageImagesFromPrompts();
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_pageController.hasClients) {
        _isProgrammaticJump = true;
        try {
          _pageController.jumpToPage(targetPage);
        } finally {
          _isProgrammaticJump = false;
        }
      }
      _fetchImageForPage(targetPage);
      _prefetchChoicePreviewImages();
      if (widget.listenMode && !_userManuallyStoppedAudio) {
        _playNarrationForCurrentPage();
      }
    });
  }

  Widget _buildCrossroadsChoicesView() {
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _togglePlayPauseAudio,
        child: Container(
          color: const Color(0xB8090D16), // Dark cinematic storybook backdrop
          padding: EdgeInsets.only(
            top: MediaQuery.of(context).padding.top + 46,
            bottom: 12,
            left: 20,
            right: 20,
          ),
          child: Column(
            children: [
              // 1. Clean Title (NO STARS as requested)
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 250),
                style: GoogleFonts.baloo2(
                  fontSize: _activeReadingChoiceIndex == -2 ? 24 : 22,
                  fontWeight: FontWeight.bold,
                  color: _activeReadingChoiceIndex == -2
                      ? const Color(0xFF38BDF8)
                      : const Color(0xFFFDE047),
                  shadows: [
                    Shadow(
                      color: _activeReadingChoiceIndex == -2
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.85)
                          : Colors.black54,
                      blurRadius: _activeReadingChoiceIndex == -2 ? 16 : 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Text('What should happen next?'),
              ),

              // 2. Story text narrative lead-in
              if (_pages.isNotEmpty && _currentPage < _pages.length && _pages[_currentPage].trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                  ),
                  child: Text(
                    _pages[_currentPage],
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.baloo2(
                      fontSize: 13,
                      color: Colors.white.withValues(alpha: 0.95),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 10),

              // 3. Three choices appearing on all the screen with their cover images
              Expanded(
                child: WebCenteredContainer(
                  maxWidth: 1080,
                  child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: List.generate(_activeChoices.length, (index) {
                    final choice = _activeChoices[index];
                    final rawChoiceText = (choice['text'] ?? choice['option_text'] ?? '').toString();
                    final smallTitle = _cleanOptionText(rawChoiceText);
                    final isCurrentlyRead = _activeReadingChoiceIndex == index;
                    final anyCardRead = _activeReadingChoiceIndex >= 0;

                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: BouncyButton(
                          onTap: () => _handleChoiceSelection(choice),
                          child: AnimatedScale(
                            scale: isCurrentlyRead ? 1.07 : (anyCardRead ? 0.94 : 1.0),
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutBack,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 300),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isCurrentlyRead
                                      ? const Color(0xFFFDE047)
                                      : Colors.white.withValues(alpha: 0.4),
                                  width: isCurrentlyRead ? 3.5 : 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: isCurrentlyRead
                                        ? const Color(0xFFFDE047).withValues(alpha: 0.85)
                                        : Colors.black.withValues(alpha: 0.45),
                                    blurRadius: isCurrentlyRead ? 24 : 10,
                                    spreadRadius: isCurrentlyRead ? 3 : 0,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(17),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    // 1. Cover Image
                                    _buildChoicePreviewImage(choice, index),

                                    // 2. Smooth gradient overlay for title legibility
                                    Positioned.fill(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            stops: const [0.35, 0.70, 1.0],
                                            colors: [
                                              Colors.transparent,
                                              Colors.black.withValues(alpha: 0.55),
                                              const Color(0xEE0F172A),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),

                                    // 3. Highlight Aura when actively read
                                    if (isCurrentlyRead)
                                      Positioned.fill(
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            border: Border.all(
                                              color: const Color(0xFFFDE047).withValues(alpha: 0.6),
                                              width: 2,
                                            ),
                                          ),
                                        ),
                                      ),

                                    // 4. Choice text at bottom of card (NO listen button)
                                    Positioned(
                                      left: 10,
                                      right: 10,
                                      bottom: 10,
                                      child: Text(
                                        smallTitle,
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.baloo2(
                                          fontSize: isCurrentlyRead ? 14.5 : 13.5,
                                          fontWeight: FontWeight.bold,
                                          color: isCurrentlyRead
                                              ? const Color(0xFFFDE047)
                                              : Colors.white,
                                          shadows: const [
                                            Shadow(
                                              color: Colors.black87,
                                              blurRadius: 4,
                                              offset: Offset(0, 1),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                ),
              ),

              // 4. Subtle Previous Page Arrow at Bottom
              if (_currentPage > 0) ...[
                const SizedBox(height: 8),
                BouncyButton(
                  onTap: _previousPage,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.arrow_back_rounded, size: 14, color: Colors.white70),
                        const SizedBox(width: 4),
                        Text(
                          'Previous Page',
                          style: GoogleFonts.baloo2(fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPageScrubberThumbnail(int index) {
    final customAsset = widget.pageAssetImages?[index];
    if (customAsset != null && customAsset.isNotEmpty) {
      return Image.asset(
        customAsset,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
      );
    }

    final prompt = index < _imagePrompts.length ? _imagePrompts[index] : '';
    final normPrompt =
        prompt.isNotEmpty ? StoryCoverService.normalizePromptKey(prompt) : '';

    final memBytes = _generatedPageImages[index] ??
        (prompt.isNotEmpty ? FluxImageService().getCachedImage(prompt) : null);
    if (memBytes != null && memBytes.isNotEmpty) {
      return Image.memory(
        memBytes,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
      );
    }

    final savedUrl = normPrompt.isNotEmpty ? _savedPageImageUrls[normPrompt] : null;
    if (savedUrl != null && savedUrl.isNotEmpty) {
      if (savedUrl.startsWith('http://') || savedUrl.startsWith('https://')) {
        return Image.network(
          savedUrl,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            if (wasSynchronouslyLoaded || frame != null) return child;
            return _buildThumbFallback(index);
          },
          errorBuilder: (_, __, ___) => _buildThumbFallback(index),
        );
      }
      if (savedUrl.startsWith('data:image/')) {
        final commaIdx = savedUrl.indexOf(',');
        if (commaIdx != -1) {
          try {
            final bytes = base64Decode(savedUrl.substring(commaIdx + 1));
            if (prompt.isNotEmpty) {
              FluxImageService().cacheImage(prompt, bytes);
            }
            return Image.memory(
              bytes,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              gaplessPlayback: true,
            );
          } catch (_) {}
        }
      }
    }

    return _buildThumbFallback(index);
  }

  Widget _buildThumbFallback(int index) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF140F2D),
            Color(0xFF2E0836),
          ],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Icon(
            Icons.auto_stories_rounded,
            size: 20,
            color: const Color(0xFFFDE047).withValues(alpha: 0.65),
          ),
        ),
      ),
    );
  }

  Widget _buildPageScrubberPanel() {
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => setState(() => _showPageScrubber = false),
        child: Container(
          color: Colors.black.withValues(alpha: 0.35),
          child: Stack(
            children: [
              Positioned(
                top: MediaQuery.of(context).padding.top + 52,
                left: 36,
                right: 36,
                child: Center(
                  child: GestureDetector(
                    onTap: () {}, // Prevent taps inside panel from dismissing
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 620),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xF2090D16), // Rich midnight frosted slate
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: const Color(0xFFFDE047).withValues(alpha: 0.6),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.7),
                                blurRadius: 24,
                                offset: const Offset(0, 6),
                              ),
                              BoxShadow(
                                color: const Color(0xFFFDE047).withValues(alpha: 0.25),
                                blurRadius: 16,
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // 1. Clean Header with active page indicator (no yellow slider line)
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.auto_stories_rounded,
                                        color: Color(0xFFFDE047),
                                        size: 15,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Story Pages',
                                        style: GoogleFonts.baloo2(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFDE047).withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: const Color(0xFFFDE047).withValues(alpha: 0.55),
                                      ),
                                    ),
                                    child: Text(
                                      'Page ${_currentPage + 1} of ${_pages.length}',
                                      style: GoogleFonts.baloo2(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFFFDE047),
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              // 2. Horizontal Page Cover Thumbnails with Page Numbers
                              if (_choiceHistory.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'Tap a Choice page below to go back and pick another path',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.baloo2(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFFE9D5FF),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),

                              SizedBox(
                                height: 82,
                                child: ListView.builder(
                                  controller: _pageScrubberScrollController,
                                  scrollDirection: Axis.horizontal,
                                  physics: const BouncingScrollPhysics(),
                                  itemCount: _pages.length,
                                  itemBuilder: (context, index) {
                                    final isSelected = index == _currentPage;
                                    final isCrossroads = index == _pages.length - 1 &&
                                        _activeChoices.isNotEmpty;
                                    final pastCheckpointIdx = _choiceHistory.indexWhere(
                                      (cp) => cp.crossroadsPageIndex == index,
                                    );
                                    final isChoiceNode = isCrossroads || pastCheckpointIdx >= 0;

                                    return Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 5),
                                      child: BouncyButton(
                                        onTap: () {
                                          if (pastCheckpointIdx >= 0) {
                                            _rewindToCheckpoint(pastCheckpointIdx);
                                          } else {
                                            _jumpToPage(index);
                                            setState(() => _showPageScrubber = false);
                                          }
                                        },
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 200),
                                          width: 102,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(
                                              color: isSelected
                                                  ? const Color(0xFFFDE047)
                                                  : (isChoiceNode
                                                      ? const Color(0xFFC084FC)
                                                      : Colors.white.withValues(alpha: 0.25)),
                                              width: isSelected ? 2.4 : 1.2,
                                            ),
                                            boxShadow: isSelected
                                                ? [
                                                    BoxShadow(
                                                      color: const Color(0xFFFDE047).withValues(alpha: 0.45),
                                                      blurRadius: 10,
                                                    ),
                                                  ]
                                                : null,
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(12),
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                _buildPageScrubberThumbnail(index),
                                                // Bottom gradient scrim so page number stays legible
                                                Positioned.fill(
                                                  child: DecoratedBox(
                                                    decoration: BoxDecoration(
                                                      gradient: LinearGradient(
                                                        begin: Alignment.topCenter,
                                                        end: Alignment.bottomCenter,
                                                        stops: const [0.38, 1.0],
                                                        colors: [
                                                          Colors.transparent,
                                                          Colors.black.withValues(alpha: 0.85),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                // Page number badge at bottom
                                                Positioned(
                                                  left: 4,
                                                  right: 4,
                                                  bottom: 5,
                                                  child: Center(
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(
                                                          horizontal: 7,
                                                          vertical: 1.5,
                                                        ),
                                                        decoration: BoxDecoration(
                                                          gradient: isSelected
                                                              ? const LinearGradient(
                                                                  colors: [
                                                                    Color(0xFFFDE047),
                                                                    Color(0xFFF59E0B),
                                                                  ],
                                                                )
                                                              : (isChoiceNode
                                                                  ? const LinearGradient(
                                                                      colors: [
                                                                        Color(0xFF8B5CF6),
                                                                        Color(0xFFEC4899),
                                                                      ],
                                                                    )
                                                                  : null),
                                                          color: (!isSelected && !isChoiceNode)
                                                              ? Colors.black.withValues(alpha: 0.55)
                                                              : null,
                                                          borderRadius: BorderRadius.circular(999),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize: MainAxisSize.min,
                                                          children: [
                                                            if (pastCheckpointIdx >= 0) ...[
                                                              const Icon(
                                                                Icons.replay_rounded,
                                                                size: 11,
                                                                color: Colors.white,
                                                              ),
                                                              const SizedBox(width: 3),
                                                            ],
                                                            Text(
                                                              isCrossroads
                                                                  ? 'Choices'
                                                                  : (pastCheckpointIdx >= 0
                                                                      ? 'Choice ${pastCheckpointIdx + 1}'
                                                                      : 'Page ${index + 1}'),
                                                              style: GoogleFonts.baloo2(
                                                                fontSize: 10.5,
                                                                fontWeight: FontWeight.w800,
                                                                color: isSelected
                                                                    ? const Color(0xFF0F172A)
                                                                    : Colors.white,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customAsset = widget.pageAssetImages?[_currentPage];
    final currentPrompt = _currentPage < _imagePrompts.length ? _imagePrompts[_currentPage] : '';
    final currentNormPrompt = currentPrompt.isNotEmpty
        ? StoryCoverService.normalizePromptKey(currentPrompt)
        : '';
    final savedImageUrl = currentNormPrompt.isNotEmpty
        ? _savedPageImageUrls[currentNormPrompt]
        : null;
    final generatedImageBytes = customAsset != null
        ? null
        : (_generatedPageImages[_currentPage] ??
            (currentPrompt.isNotEmpty ? FluxImageService().getCachedImage(currentPrompt) : null));

    Widget buildScenePlaceholder({bool showSpinner = false}) {
      return Container(
        key: ValueKey<String>('placeholder:$_currentPage:$showSpinner'),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0B0D1B),
              Color(0xFF1E1038),
              Color(0xFF2E0836),
            ],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                  border: Border.all(
                    color: const Color(0xFFFDE047).withValues(alpha: 0.55),
                    width: 1.5,
                  ),
                ),
                child: showSpinner
                    ? const SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Color(0xFFFDE047),
                        ),
                      )
                    : const Icon(
                        Icons.auto_stories_rounded,
                        color: Color(0xFFFDE047),
                        size: 28,
                      ),
              ),
              const SizedBox(height: 10),
              Text(
                'Page ${_currentPage + 1}',
                style: GoogleFonts.baloo2(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFFFDE047),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget buildSceneBackground() {
      if (customAsset != null && customAsset.isNotEmpty) {
        return Image.asset(
          customAsset,
          key: ValueKey<String>('asset:$_currentPage:$customAsset'),
          fit: BoxFit.cover,
          alignment: Alignment.center,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
        );
      }
      if (generatedImageBytes != null) {
        return Image.memory(
          generatedImageBytes,
          key: ValueKey<String>('mem:$_currentPage:$currentNormPrompt'),
          fit: BoxFit.contain,
          alignment: Alignment.center,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
        );
      }
      if (savedImageUrl != null &&
          (savedImageUrl.startsWith('http://') || savedImageUrl.startsWith('https://'))) {
        return Image.network(
          savedImageUrl,
          key: ValueKey<String>('net:$_currentPage:$savedImageUrl'),
          fit: BoxFit.contain,
          alignment: Alignment.center,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            if (wasSynchronouslyLoaded || frame != null) return child;
            return buildScenePlaceholder(showSpinner: true);
          },
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return buildScenePlaceholder(showSpinner: true);
          },
          errorBuilder: (_, __, ___) => buildScenePlaceholder(showSpinner: false),
        );
      }
      return buildScenePlaceholder(showSpinner: currentPrompt.isNotEmpty);
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0B0D1B),
      body: Stack(
        children: [
          // 1. LANDSCAPE STORYBOOK ILLUSTRATION BACKGROUND (NO WRONG-IMAGE FLASH)
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: buildSceneBackground(),
            ),
          ),

          // Presentable Cosmic Page-Jump Pill Banner during direct page jumps
          Positioned(
            top: MediaQuery.of(context).padding.top + 56,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: _isPageJumping ? 1.0 : 0.0,
                  child: AnimatedScale(
                    duration: const Duration(milliseconds: 220),
                    scale: _isPageJumping ? 1.0 : 0.92,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xEE0F172A),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: const Color(0xFFFDE047),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFFDE047).withValues(alpha: 0.35),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_stories_rounded,
                            color: Color(0xFFFDE047),
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Page ${(_jumpTargetPage ?? _currentPage) + 1} of ${_pages.length}',
                            style: GoogleFonts.baloo2(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 2. SOFT VIGNETTE FOR SUBTITLE VISIBILITY
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.70, 1.0],
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.35),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Tap gesture detector over the illustration for instant Play/Pause audio
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _togglePlayPauseAudio,
              child: const SizedBox.expand(),
            ),
          ),

          // Visual Feedback Indicator when child taps screen to Pause / Resume
          if (_showTapIndicator)
          Center(
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: _showTapIndicator ? 1.0 : 0.0,
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFFDE047),
                      width: 2.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                  child: Icon(
                    _isAudioPaused ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: const Color(0xFFFDE047),
                    size: 46,
                  ),
                ),
              ),
            ),
          ),

          // PageView for swipe gestures
          Positioned.fill(
            child: PageView.builder(
              controller: _pageController,
              itemCount: _pages.length,
              onPageChanged: (index) {
                if (_isProgrammaticJump) return;
                _stopAndResetAudio();
                setState(() {
                  _currentPage = index;
                });
                _fetchImageForPage(index);
                if (index + 1 < _pages.length) {
                  _fetchImageForPage(index + 1); // Pre-fetch next page in background
                }
                if (_activeChoices.isNotEmpty &&
                    index >= _pages.length - 2) {
                  _prefetchChoicePreviewImages();
                }
                if (widget.listenMode && !_userManuallyStoppedAudio) {
                  _playNarrationForCurrentPage();
                }
                if (_showPageScrubber) {
                  _autoScrollScrubberToCurrentPage();
                }
              },
              itemBuilder: (context, index) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _togglePlayPauseAudio,
                child: const SizedBox.expand(),
              ),
            ),
          ),

          // TOP NIGHTTIME STORYBOOK TITLE BADGE (Top Center, collision-safe in any orientation)
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            left: 68,
            right: 68,
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xCC0F172A), // Deep dark midnight glass
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0x66FDE047), // Soft golden starlight border
                        width: 1.2,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x33FDE047),
                          blurRadius: 12,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.baloo2(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFFFDE047), // Golden starlight
                              shadows: const [
                                Shadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 1)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Interactive Quick-Jump Page Scrubber Badge (NO STARS)
                        BouncyButton(
                          onTap: _togglePageScrubber,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: _showPageScrubber
                                  ? const Color(0xFFFDE047)
                                  : Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _showPageScrubber
                                    ? const Color(0xFFFDE047)
                                    : Colors.white.withValues(alpha: 0.3),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${_currentPage + 1}/${_pages.length}',
                                  style: GoogleFonts.baloo2(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _showPageScrubber ? const Color(0xFF0F172A) : Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  _showPageScrubber ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                                  size: 14,
                                  color: _showPageScrubber ? const Color(0xFF0F172A) : Colors.white70,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // HOME BUTTON (Top-Left overlay so user can return home)
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            left: 16,
            child: BouncyButton(
              onTap: () {
                _stopAndResetAudio();
                Navigator.pop(context);
              },
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.4),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 1.2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: Lottie.asset(
                    'assets/animations/icons8-home-50.json',
                    fit: BoxFit.contain,
                    repeat: true,
                  ),
                ),
              ),
            ),
          ),

          // FLOATING QUICK-JUMP PAGE SCRUBBER PANEL
          if (_showPageScrubber)
            _buildPageScrubberPanel(),

          // 3. BOTTOM TRANSLUCENT GLASSMORPHIC STORY TEXT BANNER WITH SIDE ARROWS (Normal Pages)
          // OR FULL-SCREEN THREE CHOICES SCENE (Crossroads Page)
          if (!_isCurrentPageBranchCrossroads)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: SafeArea(
                child: WebCenteredContainer(
                  maxWidth: 880,
                  child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_choiceHistory.indexWhere((cp) => cp.crossroadsPageIndex == _currentPage) >= 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: BouncyButton(
                          onTap: () {
                            final cpIdx = _choiceHistory.indexWhere(
                              (cp) => cp.crossroadsPageIndex == _currentPage,
                            );
                            if (cpIdx >= 0) _rewindToCheckpoint(cpIdx);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xE60F172A),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: const Color(0xFFFDE047),
                                width: 1.4,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.4),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.replay_rounded,
                                  size: 15,
                                  color: Color(0xFFFDE047),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Pick Another Choice',
                                  style: GoogleFonts.baloo2(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFFFDE047),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                    // PREVIOUS PAGE SOLID ROUNDED TRIANGLE ARROW (LEFT SIDE)
                    if (_currentPage > 0)
                      BouncyButton(
                        onTap: _previousPage,
                        child: SizedBox(
                          width: 44,
                          height: 52,
                          child: CustomPaint(
                            size: const Size(44, 52),
                            painter: _RoundedTrianglePainter(
                              color: const Color(0xDD0F172A),
                              direction: _TriangleDirection.left,
                            ),
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 44),

                    const SizedBox(width: 10),

                    // FROSTED GLASS STORY TEXT CARD (MIDDLE)
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _togglePlayPauseAudio,
                            child: Container(
                              width: double.infinity,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0x990F172A), // Deep dark translucent slate glass
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: const Color(0x66FDE047), // Soft golden moonlit border
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  const BoxShadow(
                                    color: Color(0x33FDE047),
                                    blurRadius: 16,
                                    offset: Offset(0, 4),
                                  ),
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.4),
                                    blurRadius: 20,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: MediaQuery.of(context).size.height * 0.45,
                                ),
                                child: SingleChildScrollView(
                                  controller: _textScrollController,
                                  physics: const BouncingScrollPhysics(),
                                  child: Center(
                                    child: _buildRichText(
                                      _pages[_currentPage],
                                      widget.childName ?? '',
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(width: 10),

                    // NEXT PAGE SOLID ROUNDED TRIANGLE ARROW (RIGHT SIDE)
                    if (_currentPage < _pages.length - 1)
                      BouncyButton(
                        onTap: _nextPage,
                        child: SizedBox(
                          width: 44,
                          height: 52,
                          child: CustomPaint(
                            size: const Size(44, 52),
                            painter: _RoundedTrianglePainter(
                              color: const Color(0xDD0F172A),
                              direction: _TriangleDirection.right,
                            ),
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 44),
                  ],
                ),
                  ],
                ),
                ),
              ),
            )
          else
            _buildCrossroadsChoicesView(),
        ],
      ),
    );
  }
}

enum _TriangleDirection { left, right, up, down }

/// Custom Painter to render accurate solid rounded triangles matching reference photo.
class _RoundedTrianglePainter extends CustomPainter {
  final Color color;
  final _TriangleDirection direction;

  _RoundedTrianglePainter({required this.color, required this.direction});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final w = size.width;
    final h = size.height;
    const r = 8.0; // Smooth corner radius

    final path = Path();

    switch (direction) {
      case _TriangleDirection.right:
        // Triangle pointing RIGHT: tip at (w, h/2), vertical base on left (x = 0)
        path.moveTo(0, r);
        path.quadraticBezierTo(0, 0, r, 0);
        path.lineTo(w - r * 1.6, h / 2 - r * 0.8);
        path.quadraticBezierTo(w, h / 2, w - r * 1.6, h / 2 + r * 0.8);
        path.lineTo(r, h);
        path.quadraticBezierTo(0, h, 0, h - r);
        path.close();
        break;

      case _TriangleDirection.left:
        // Triangle pointing LEFT: tip at (0, h/2), vertical base on right (x = w)
        path.moveTo(w, r);
        path.quadraticBezierTo(w, 0, w - r, 0);
        path.lineTo(r * 1.6, h / 2 - r * 0.8);
        path.quadraticBezierTo(0, h / 2, r * 1.6, h / 2 + r * 0.8);
        path.lineTo(w - r, h);
        path.quadraticBezierTo(w, h, w, h - r);
        path.close();
        break;

      case _TriangleDirection.up:
        // Triangle pointing UP: tip at (w/2, 0), horizontal base on bottom (y = h)
        path.moveTo(w / 2 - r * 0.8, r * 1.6);
        path.quadraticBezierTo(w / 2, 0, w / 2 + r * 0.8, r * 1.6);
        path.lineTo(w - r, h - r);
        path.quadraticBezierTo(w, h, w - r, h);
        path.lineTo(r, h);
        path.quadraticBezierTo(0, h, r, h - r);
        path.close();
        break;

      case _TriangleDirection.down:
        // Triangle pointing DOWN: tip at (w/2, h), horizontal base on top (y = 0)
        path.moveTo(r, 0);
        path.lineTo(w - r, 0);
        path.quadraticBezierTo(w, 0, w - r, r);
        path.lineTo(w / 2 + r * 0.8, h - r * 1.6);
        path.quadraticBezierTo(w / 2, h, w / 2 - r * 0.8, h - r * 1.6);
        path.lineTo(0, r);
        path.quadraticBezierTo(0, 0, r, 0);
        path.close();
        break;
    }

    // Soft drop shadow for fairytale depth
    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.28), 5.0, true);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _RoundedTrianglePainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.direction != direction;
  }
}

class _ChoiceRange {
  final int start;
  final int end;
  const _ChoiceRange(this.start, this.end);
}

class _ChoiceCheckpoint {
  final int crossroadsPageIndex;
  final List<Map<String, dynamic>> choices;
  final List<List<Map<String, dynamic>>> remainingChoiceStages;
  final String chosenOptionText;

  const _ChoiceCheckpoint({
    required this.crossroadsPageIndex,
    required this.choices,
    required this.remainingChoiceStages,
    required this.chosenOptionText,
  });
}

