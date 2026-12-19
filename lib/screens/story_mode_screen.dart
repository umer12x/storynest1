import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lottie/lottie.dart';
import '../services/bg_music_service.dart';
import '../services/story_cover_service.dart';
import '../services/story_progressive_loader.dart';
import 'book_transition_screen.dart';
import 'story_view_screen.dart';
import '../widgets/web_responsive_wrapper.dart';

/// Story Mode Selection Screen
/// Cleanly displays only: Story Title, Story Cover Image, and Read / Listen options with icons
class StoryModeScreen extends StatefulWidget {
  final String? storyId;
  final String title;
  final List<dynamic> introductionPages;
  final List<Map<String, dynamic>> choices;
  final List<List<Map<String, dynamic>>> choiceStages;
  final List<dynamic>? characters;
  final Uint8List? castReferenceBytes;
  final String? castReferencePrompt;
  final String? childName;
  final Map<int, Uint8List>? preloadedImages;
  final Map<int, String>? pageAssetImages;
  /// Saved normalized-prompt -> image URL map from Supabase (`stories.page_images`)
  final Map<String, String>? savedPageImages;
  /// Saved normalized-spoken-text -> TTS MP3 URL/data-URI map from Supabase (`stories.page_tts_audio`)
  final Map<String, String>? savedPageTtsAudio;
  /// Locked narrator + character voice map from Supabase (`stories.voice_cast`)
  final Map<String, dynamic>? savedVoiceCast;
  final String? coverImage;

  const StoryModeScreen({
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
    this.coverImage,
  });

  @override
  State<StoryModeScreen> createState() => _StoryModeScreenState();
}

class _StoryModeScreenState extends State<StoryModeScreen> {
  int? _selectedMode; // 0 = Read, 1 = Listen
  StoryAssetSession? _assetSession;

  void _onAssetSessionUpdated() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    BgMusicService.stopCompletely();
    _assetSession = StoryProgressiveCoordinator.instance.sessionFor(widget.storyId);
    _assetSession?.addListener(_onAssetSessionUpdated);
  }

  @override
  void dispose() {
    _assetSession?.removeListener(_onAssetSessionUpdated);
    super.dispose();
  }

  Widget _buildCoverImage({BoxFit fit = BoxFit.cover}) {
    // 1. First preloaded generated image (Scene 1) or live session update
    final Uint8List? preloadedFirst = widget.preloadedImages?[0] ??
        _assetSession?.generatedImagesByIndex[0];
    if (preloadedFirst != null && preloadedFirst.isNotEmpty) {
      return Image.memory(
        preloadedFirst,
        fit: fit,
        gaplessPlayback: true,
      );
    }

    // 2. Predefined story's first scene asset (Scene 1)
    String? firstAsset = widget.pageAssetImages?[0];
    if ((firstAsset == null || firstAsset.isEmpty) &&
        widget.pageAssetImages != null &&
        widget.pageAssetImages!.isNotEmpty) {
      final sortedKeys = widget.pageAssetImages!.keys.toList()..sort();
      for (final k in sortedKeys) {
        final candidate = widget.pageAssetImages![k]?.trim() ?? '';
        if (candidate.isNotEmpty) {
          firstAsset = candidate;
          break;
        }
      }
    }
    if (firstAsset != null && firstAsset.isNotEmpty) {
      return Image.asset(
        firstAsset,
        fit: fit,
        errorBuilder: (_, __, ___) => _fallbackCover(fit),
      );
    }

    // 3. First scene image resolved from savedPageImages (Scene 1) or explicit coverImage
    final resolvedCover = StoryCoverService.resolveFirstSceneCoverUrl(
      {
        'content': {'introduction_pages': widget.introductionPages},
        'cover_image': widget.coverImage,
      },
      parsedPageImages: widget.savedPageImages,
    );
    final rawCover = resolvedCover?.trim() ?? '';
    if (rawCover.isNotEmpty) {
      if (rawCover.startsWith('http://') || rawCover.startsWith('https://')) {
        return Image.network(
          rawCover,
          fit: fit,
          errorBuilder: (_, __, ___) => _fallbackCover(fit),
        );
      }
      if (rawCover.startsWith('data:image/')) {
        final idx = rawCover.indexOf(',');
        if (idx != -1) {
          try {
            return Image.memory(
              base64Decode(rawCover.substring(idx + 1)),
              fit: fit,
              gaplessPlayback: true,
            );
          } catch (_) {}
        }
      }
      return Image.asset(
        rawCover,
        fit: fit,
        errorBuilder: (_, __, ___) => _fallbackCover(fit),
      );
    }

    // 4. Last-resort fallback: any preloaded generated image if Scene 1 is still pending
    if (widget.preloadedImages != null && widget.preloadedImages!.isNotEmpty) {
      final anyBytes = widget.preloadedImages!.values.first;
      if (anyBytes.isNotEmpty) {
        return Image.memory(
          anyBytes,
          fit: fit,
          gaplessPlayback: true,
        );
      }
    }

    return _fallbackCover(fit);
  }

  Widget _fallbackCover(BoxFit fit) {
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
      child: const Center(
        child: Icon(Icons.auto_stories_rounded, size: 48, color: Colors.white38),
      ),
    );
  }

  void _launchStory({required bool listenMode}) async {
    setState(() => _selectedMode = listenMode ? 1 : 0);

    await BookTransitionScreen.stopBookSound();
    await BgMusicService.stopCompletely();
    await Future.delayed(const Duration(milliseconds: 180));

    if (!mounted) return;

    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);

    final Map<int, Uint8List> mergedPreloaded = {
      if (widget.preloadedImages != null) ...widget.preloadedImages!,
      if (_assetSession != null) ..._assetSession!.generatedImagesByIndex,
    };
    final Map<String, String> mergedPageImages = {
      if (widget.savedPageImages != null) ...widget.savedPageImages!,
      if (_assetSession != null) ..._assetSession!.accumulatedImageUrls,
    };
    final Map<String, String> mergedPageTts = {
      if (widget.savedPageTtsAudio != null) ...widget.savedPageTtsAudio!,
      if (_assetSession != null) ..._assetSession!.accumulatedTtsUrls,
    };

    await Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (context, animation, secondaryAnimation) => StoryViewScreen(
          storyId: widget.storyId,
          title: widget.title,
          introductionPages: widget.introductionPages,
          choices: widget.choices,
          choiceStages: widget.choiceStages,
          characters: widget.characters,
          castReferenceBytes: widget.castReferenceBytes ?? _assetSession?.castReferenceBytes,
          castReferencePrompt: widget.castReferencePrompt,
          childName: widget.childName,
          preloadedImages: mergedPreloaded.isNotEmpty ? mergedPreloaded : widget.preloadedImages,
          pageAssetImages: widget.pageAssetImages,
          savedPageImages: mergedPageImages.isNotEmpty ? mergedPageImages : widget.savedPageImages,
          savedPageTtsAudio: mergedPageTts.isNotEmpty ? mergedPageTts : widget.savedPageTtsAudio,
          savedVoiceCast: widget.savedVoiceCast,
          listenMode: listenMode,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2E0836),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Soft ambient backdrop derived from the story's own cover
          _buildCoverImage(fit: BoxFit.cover),
          Container(color: const Color(0xFF2E0836).withValues(alpha: 0.78)),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: const SizedBox.expand(),
            ),
          ),

          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isLandscape = constraints.maxWidth > constraints.maxHeight;

                Widget buildTitle({TextAlign align = TextAlign.center}) {
                  return Text(
                    widget.title,
                    textAlign: align,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.baloo2(
                      fontSize: isLandscape ? 24 : 28,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.18,
                      shadows: const [
                        Shadow(color: Colors.black54, blurRadius: 10, offset: Offset(0, 2)),
                      ],
                    ),
                  ).animate().fade(duration: 450.ms).slideY(begin: -0.1, end: 0);
                }

                Widget buildCoverCard() {
                  return AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.35),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: _buildCoverImage(fit: BoxFit.cover),
                      ),
                    ),
                  ).animate().fade(duration: 500.ms, delay: 100.ms).scaleXY(
                        begin: 0.94,
                        end: 1.0,
                        curve: Curves.easeOutBack,
                      );
                }

                Widget buildModeButtons() {
                  return Wrap(
                    alignment: WrapAlignment.center,
                    spacing: isLandscape ? 32 : 44,
                    runSpacing: 16,
                    children: [
                      _ModeButton(
                        icon: Icons.menu_book_rounded,
                        imageAsset: 'assets/images/icons8-book-100.png',
                        label: 'Read',
                        isSelected: _selectedMode == 0,
                        color: const Color(0xFF38BDF8),
                        onTap: () => _launchStory(listenMode: false),
                        delay: 180,
                      ),
                      _ModeButton(
                        icon: Icons.mic_rounded,
                        imageAsset: 'assets/images/icons8-mic-100.png',
                        label: 'Listen',
                        isSelected: _selectedMode == 1,
                        color: const Color(0xFFEC4899),
                        onTap: () => _launchStory(listenMode: true),
                        delay: 260,
                      ),
                    ],
                  );
                }

                return Stack(
                  children: [
                    SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: constraints.maxHeight),
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              24,
                              isLandscape ? 54 : 64,
                              24,
                              24,
                            ),
                            child: WebCenteredContainer(
                              maxWidth: 960,
                              child: isLandscape
                                  ? Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        Expanded(
                                          flex: 5,
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(maxWidth: 420),
                                            child: buildCoverCard(),
                                          ),
                                        ),
                                        const SizedBox(width: 28),
                                        Expanded(
                                          flex: 5,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              buildTitle(),
                                              const SizedBox(height: 24),
                                              buildModeButtons(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    )
                                  : Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        buildTitle(),
                                        const SizedBox(height: 24),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(maxWidth: 420),
                                          child: buildCoverCard(),
                                        ),
                                        const SizedBox(height: 36),
                                        buildModeButtons(),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Minimal Back/Home button
                    Positioned(
                      top: 10,
                      left: 14,
                      child: GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.35),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                              width: 1.2,
                            ),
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
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeButton extends StatefulWidget {
  final IconData icon;
  final String? imageAsset;
  final String label;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;
  final int delay;

  const _ModeButton({
    required this.icon,
    this.imageAsset,
    required this.label,
    required this.isSelected,
    required this.color,
    required this.onTap,
    required this.delay,
  });

  @override
  State<_ModeButton> createState() => _ModeButtonState();
}

class _ModeButtonState extends State<_ModeButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            widget.imageAsset != null
                ? Image.asset(
                    widget.imageAsset!,
                    width: 60,
                    height: 60,
                    fit: BoxFit.contain,
                  )
                : Icon(
                    widget.icon,
                    color: widget.color,
                    size: 60,
                  ),
            const SizedBox(height: 8),
            Text(
              widget.label,
              style: GoogleFonts.baloo2(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    ).animate().fade(duration: 450.ms, delay: Duration(milliseconds: widget.delay));
  }
}
