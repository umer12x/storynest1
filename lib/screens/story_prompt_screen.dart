import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lottie/lottie.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'story_mode_screen.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/custom_toast.dart';
import '../widgets/prompt_safety_warning_dialog.dart';
import '../services/agentic_story_generator.dart';
import '../services/story_cover_service.dart';
import '../services/story_recommendations_service.dart';
import '../utils/active_child_storage.dart';

class StoryPromptScreen extends StatefulWidget {
  final Map<String, dynamic> childData;
  final List<String>? initialIdeas;

  const StoryPromptScreen({
    super.key,
    required this.childData,
    this.initialIdeas,
  });

  @override
  State<StoryPromptScreen> createState() => _StoryPromptScreenState();
}

class _StoryPromptScreenState extends State<StoryPromptScreen> {
  final TextEditingController _promptController = TextEditingController();
  bool _isGenerating = false;
  bool _isLoadingIdeas = true;
  List<String> _promptIdeas = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialIdeas != null) {
      _promptIdeas = List<String>.from(widget.initialIdeas!);
      _isLoadingIdeas = false;
    } else {
      _loadRecommendedIdeas();
    }
  }

  Future<void> _loadRecommendedIdeas({bool forceRefresh = false}) async {
    if (mounted) {
      setState(() => _isLoadingIdeas = true);
    }
    String favoriteGenre = (widget.childData['favorite_genre'] ?? 'Adventure, Fantasy').toString();
    String preferredLength = (widget.childData['preferred_story_length'] ?? 'Short (3–5 min)').toString();
    String favoriteTheme = (widget.childData['favorite_theme'] ?? 'Sunny Yellow').toString();
    String readingLevel = (widget.childData['reading_level'] ?? 'Beginner').toString();
    String rawInterests = (widget.childData['interests'] ?? '').toString();
    final childId = (widget.childData['id'] ?? '').toString();

    if (childId.isNotEmpty) {
      try {
        final prefs = await Supabase.instance.client
            .from('preferences')
            .select('favorite_genre, favorite_theme, interests, reading_level, preferred_story_length')
            .eq('child_id', childId)
            .maybeSingle();
        if (prefs != null) {
          favoriteGenre = (prefs['favorite_genre'] ?? favoriteGenre).toString();
          favoriteTheme = (prefs['favorite_theme'] ?? favoriteTheme).toString();
          readingLevel = (prefs['reading_level'] ?? readingLevel).toString();
          preferredLength = (prefs['preferred_story_length'] ?? preferredLength).toString();
          rawInterests = (prefs['interests'] ?? rawInterests).toString();
          widget.childData['preferred_story_length'] = preferredLength;
        }
      } catch (_) {}
    }

    final stripped = ActiveChildStorage.stripAvatarPrefix(rawInterests);
    final interests = (stripped.isNotEmpty ? stripped : rawInterests)
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final rawAge = widget.childData['age'];
    final age = rawAge is int ? rawAge : (int.tryParse('$rawAge') ?? 6);
    final ideas = await StoryRecommendationsService.getRecommendationsForChild(
      childId: childId,
      interests: interests,
      favoriteGenre: favoriteGenre,
      favoriteTheme: favoriteTheme,
      readingLevel: readingLevel,
      age: age,
      gender: (widget.childData['gender'] ?? 'Child').toString(),
      count: 4,
      forceRefresh: forceRefresh,
    );
    if (!mounted) return;
    setState(() {
      _promptIdeas = ideas;
      _isLoadingIdeas = false;
    });
  }


  Future<void> _generateStory() async {
    if (_promptController.text.trim().isEmpty) {
      CustomToast.showWarning(
        context,
        'Please enter a story idea!',
        title: 'Missing Story Idea',
      );
      return;
    }

    setState(() {
      _isGenerating = true;
    });

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception("User not logged in");

      final data = await AgenticStoryGeneratorService().generateStory(
        prompt: _promptController.text.trim(),
        childAge: widget.childData['age'] ?? 5,
        gender: widget.childData['gender'] ?? 'boy',
        preferredStoryLength: (widget.childData['preferred_story_length'] ?? 'Short (3–5 min)').toString(),
        childId: widget.childData['id'].toString(),
        parentId: user.id,
      );

      if (mounted) {
        setState(() { _isGenerating = false; });
        Navigator.push(
          context,
          BouncyPageRoute(
            page: StoryModeScreen(
              storyId: data['story_id']?.toString(),
              title: data['title'] ?? 'A New Adventure',
              introductionPages: List<dynamic>.from(data['introduction_pages'] ?? []),
              choices: List<Map<String, dynamic>>.from(data['choices'] ?? []),
              choiceStages: StoryCoverService.parseChoiceStages(data['choice_stages']),
              characters: List<dynamic>.from(data['characters'] ?? data['audit_summary']?['characters_checked'] ?? []),
              castReferencePrompt: data['cast_reference_prompt']?.toString(),
              savedVoiceCast: StoryCoverService.parseVoiceCast(data['voice_cast']),
              childName: widget.childData['name'],
            ),
          ),
        );
      }
    } on StoryPromptBlockedException catch (blocked) {
      if (mounted) {
        setState(() { _isGenerating = false; });
        if (blocked.autoSuspended) {
          CustomToast.showError(
            context,
            'Suspended for ${blocked.suspensionDays} days (${blocked.strikeCount}/${blocked.maxStrikes} bad prompts).',
            title: 'Account Auto-Suspended',
          );
        } else {
          CustomToast.showWarning(
            context,
            'Bad prompt ${blocked.strikeCount}/${blocked.maxStrikes} — keep prompts kid-safe.',
            title: 'Kid-Safe Check',
          );
        }
        await showPromptSafetyWarningDialog(
          context: context,
          blocked: blocked,
          onTryAnotherIdea: () => _promptController.clear(),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() { _isGenerating = false; });
        CustomToast.showError(context, 'Error generating story: $e');
      }
    }
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: const Color(0xFF78350F),
      appBar: AppBar(
        backgroundColor: const Color(0xFF78350F),
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16.0, top: 8.0, bottom: 8.0),
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 1.5),
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 14),
            ),
          ),
        ),
        title: Text(
          'New Adventure',
          style: GoogleFonts.baloo2(fontWeight: FontWeight.bold, fontSize: 24, color: Colors.white),
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          // 1. Soft Sunny Yellow Gradient Background
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF78350F), // Deep Golden Amber
                  Color(0xFFD97706), // Warm Sunny Gold
                  Color(0xFFFBBF24), // Vibrant Sunny Yellow
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),

          // Animated stars/sparkles in background
          Positioned(
            top: size.height * 0.04,
            left: size.width * 0.15,
            child: const Icon(Icons.star_rounded, color: Color(0xFFFBBF24), size: 16)
                .animate(onPlay: (c) => c.repeat(reverse: true))
                .fade(duration: 1.5.seconds, begin: 0.2, end: 0.8),
          ),
          Positioned(
            top: size.height * 0.08,
            right: size.width * 0.1,
            child: const Icon(Icons.star_rounded, color: Color(0xFFA78BFA), size: 18)
                .animate(onPlay: (c) => c.repeat(reverse: true))
                .fade(duration: 2.seconds, begin: 0.3, end: 0.9),
          ),

          // 2. Overlay container and interactive elements
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: Container(
                        margin: const EdgeInsets.only(top: 16),
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(40),
                            topRight: Radius.circular(40),
                          ),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 1.5),
                        ),
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Header Magic Wand Icon
                              const Center(
                                child: Text('🪄', style: TextStyle(fontSize: 56)),
                              ).animate(onPlay: (c) => c.repeat(reverse: true))
                               .moveY(begin: -5, end: 5, duration: 2.seconds)
                               .rotate(begin: -0.05, end: 0.05, duration: 3.seconds),
                              
                              const SizedBox(height: 12),

                              // Text Field Card Container
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.3), width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF7C3AED).withValues(alpha: 0.1),
                                      blurRadius: 15,
                                      offset: const Offset(0, 5),
                                    ),
                                  ],
                                ),
                                child: TextField(
                                  controller: _promptController,
                                  maxLines: 4,
                                  maxLength: 150,
                                  style: GoogleFonts.nunito(
                                    fontSize: 16, 
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Enter a fun story idea here...',
                                    hintStyle: GoogleFonts.nunito(color: Colors.white.withValues(alpha: 0.35)),
                                    border: InputBorder.none,
                                    contentPadding: const EdgeInsets.all(20),
                                    counterStyle: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.white60),
                                  ),
                                ),
                              ).animate().fade(delay: 400.ms).scale(curve: Curves.easeOutBack),

                              const SizedBox(height: 28),

                              // Suggestion Chips
                              Text(
                                'Need an idea?',
                                style: GoogleFonts.baloo2(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ).animate().fade(delay: 600.ms),
                              
                              const SizedBox(height: 12),

                              if (_isLoadingIdeas && _promptIdeas.isEmpty)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                                      ),
                                      const SizedBox(width: 12),
                                      Flexible(
                                        child: Text(
                                          'Generating fresh ideas from your interests...',
                                          style: GoogleFonts.nunito(
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else if (_promptIdeas.isEmpty)
                                BouncyButton(
                                  onTap: () => _loadRecommendedIdeas(forceRefresh: true),
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(24),
                                    ),
                                    child: Text(
                                      'Could not load AI story ideas. Tap to retry.',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.nunito(
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                )
                              else
                              Column(
                                children: List.generate(_promptIdeas.length, (index) {
                                  final idea = _promptIdeas[index];

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 18.0),
                                    child: BouncyButton(
                                      onTap: () {
                                        setState(() {
                                          _promptController.text = idea;
                                        });
                                      },
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(24),
                                        child: BackdropFilter(
                                          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                                          child: Stack(
                                            children: [
                                              Container(
                                                width: double.infinity,
                                                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
                                                decoration: BoxDecoration(
                                                  gradient: const LinearGradient(
                                                    begin: Alignment.topLeft,
                                                    end: Alignment.bottomRight,
                                                    colors: [
                                                      Color(0xFFFAF5FF),
                                                      Color(0xFFF3E8FF),
                                                    ],
                                                  ),
                                                  borderRadius: BorderRadius.circular(24),
                                                  border: Border.all(
                                                    color: const Color(0xFFD8B4FE),
                                                    width: 1.8,
                                                  ),
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: const Color(0xFFA855F7).withValues(alpha: 0.2),
                                                      blurRadius: 16,
                                                      offset: const Offset(0, 6),
                                                    ),
                                                  ],
                                                ),
                                                child: Text(
                                                  idea,
                                                  style: GoogleFonts.baloo2(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w800,
                                                    color: const Color(0xFF3B0764),
                                                    height: 1.25,
                                                  ),
                                                ),
                                              ),
                                              // Top Right Corner Flower8 Icon
                                              Positioned(
                                                top: 8,
                                                right: 10,
                                                child: Image.asset(
                                                  'assets/images/icons8-flower-50.png',
                                                  width: 22,
                                                  height: 22,
                                                  errorBuilder: (context, error, stackTrace) => const Icon(
                                                    Icons.local_florist_rounded,
                                                    size: 22,
                                                    color: Color(0xFFFF9800),
                                                  ),
                                                ),
                                              ),
                                              // Bottom Left Corner Flower8 Icon
                                              Positioned(
                                                bottom: 8,
                                                left: 10,
                                                child: Image.asset(
                                                  'assets/images/icons8-flower-50.png',
                                                  width: 22,
                                                  height: 22,
                                                  errorBuilder: (context, error, stackTrace) => const Icon(
                                                    Icons.local_florist_rounded,
                                                    size: 22,
                                                    color: Color(0xFFFF9800),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ),

                              const SizedBox(height: 36),

                              // Bouncy Create Story Button
                              BouncyButton(
                                onTap: _isGenerating ? null : _generateStory,
                                child: Container(
                                  height: 58,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF8B5CF6),
                                    borderRadius: BorderRadius.circular(24),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF8B5CF6).withValues(alpha: 0.45),
                                        blurRadius: 16,
                                        offset: const Offset(0, 6),
                                      )
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    _isGenerating ? 'Writing Magic...' : 'Create Story',
                                    style: GoogleFonts.baloo2(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
                                  ),
                                ),
                              ).animate().fade(delay: 800.ms),
                                  
                              const SizedBox(height: 24),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (_isGenerating)
            Positioned.fill(
              child: AbsorbPointer(
                absorbing: true,
                child: Container(
                  color: Colors.black.withValues(alpha: 0.35),
                  alignment: Alignment.center,
                  child: SizedBox(
                    width: 240,
                    height: 240,
                    child: Lottie.asset(
                      'assets/animations/cat_mark_loading.json',
                      fit: BoxFit.contain,
                      repeat: true,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
