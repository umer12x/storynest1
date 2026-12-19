import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';
import 'dashboard_screen.dart';
import '../data/interest_recommendations.dart';
import '../data/story_avatars.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/custom_toast.dart';
import '../theme/child_theme.dart';
import '../utils/active_child_storage.dart';
import '../utils/user_preferences_storage.dart';
import '../services/story_recommendations_service.dart';

class PreferencesScreen extends StatefulWidget {
  final String childId;

  const PreferencesScreen({super.key, required this.childId});

  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  String _childName = 'your child';
  bool _isLoading = false;
  String _loadingLabel = 'Saving preferences...';

  int _selectedAvatarIndex = 0;
  String _selectedStoryLength = 'Short';
  final Set<String> _selectedInterests = {'Dinosaurs', 'Space & Rockets', 'Cute Animals'};

  final List<Map<String, String>> _storyLengths = const [
    {'key': 'Short', 'sub': '3–5 min'},
    {'key': 'Medium', 'sub': '5–10 min'},
    {'key': 'Long', 'sub': '10–15 min'},
  ];

  @override
  void initState() {
    super.initState();
    _loadChildName();
  }

  Future<void> _loadChildName() async {
    try {
      final res = await Supabase.instance.client
          .from('children')
          .select('name')
          .eq('id', widget.childId)
          .single();
      if (mounted && res['name'] != null) {
        setState(() {
          _childName = res['name'].toString();
        });
      }
    } catch (e) {
      debugPrint('Error loading child name: $e');
    }
  }

  void _toggleInterest(String title) {
    setState(() {
      if (_selectedInterests.contains(title)) {
        if (_selectedInterests.length > 1) {
          _selectedInterests.remove(title);
        } else {
          CustomToast.showWarning(context, 'Pick at least 1 interest for story recommendations!');
        }
      } else {
        _selectedInterests.add(title);
      }
    });
  }

  Future<void> _savePreferences() async {
    if (_selectedInterests.isEmpty) {
      CustomToast.showWarning(context, 'Please select at least one interest!');
      return;
    }

    setState(() {
      _isLoading = true;
      _loadingLabel = 'Saving preferences...';
    });

    try {
      String dbLength = 'Short (3–5 min)';
      if (_selectedStoryLength == 'Medium') {
        dbLength = 'Medium (5–10 min)';
      } else if (_selectedStoryLength == 'Long') {
        dbLength = 'Long (10–15 min)';
      }

      appThemeNotifier.value = 'Sunny Yellow';
      final interestsString =
          'avatar:$_selectedAvatarIndex, ${_selectedInterests.join(', ')}';

      final existingPref = await Supabase.instance.client
          .from('preferences')
          .select()
          .eq('child_id', widget.childId)
          .maybeSingle();

      final payload = {
        'favorite_genre': _selectedInterests.take(3).join(', '),
        'favorite_theme': appThemeNotifier.value,
        'interests': interestsString,
        'reading_level': 'Story Explorer',
        'preferred_story_length': dbLength,
      };

      await UserPreferencesStorage.saveForChild(
        widget.childId,
        ChildPreferences(
          interests: _selectedInterests.join(', '),
          avatarIndex: _selectedAvatarIndex,
          favoriteGenre: _selectedInterests.take(3).join(', '),
          favoriteTheme: appThemeNotifier.value,
          readingLevel: 'Story Explorer',
          preferredStoryLength: dbLength,
        ),
      );

      if (existingPref == null) {
        await Supabase.instance.client.from('preferences').insert({
          'child_id': widget.childId,
          ...payload,
        });
      } else {
        await Supabase.instance.client
            .from('preferences')
            .update(payload)
            .eq('child_id', widget.childId);
      }

      final childData = await Supabase.instance.client
          .from('children')
          .select()
          .eq('id', widget.childId)
          .single();

      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        await ActiveChildStorage.saveActiveChild(
          user.id,
          Map<String, dynamic>.from(childData),
        );
      }

      // Generate initial real-time story recommendation ideas directly from OpenAI API
      // based on the newly chosen preferences so they are ready immediately upon entering the app.
      if (mounted) {
        setState(() => _loadingLabel = 'Generating AI story ideas...');
      }
      final rawAge = childData['age'];
      final int parsedAge =
          rawAge is int ? rawAge : (int.tryParse('$rawAge') ?? 7);
      final String childGender = (childData['gender'] ?? 'Child').toString();
      List<String> initialIdeas = const [];
      try {
        initialIdeas = await StoryRecommendationsService.getRecommendationsForChild(
          childId: widget.childId,
          interests: _selectedInterests.toList(),
          favoriteGenre: _selectedInterests.take(3).join(', '),
          favoriteTheme: appThemeNotifier.value,
          readingLevel: 'Story Explorer',
          age: parsedAge,
          gender: childGender,
          count: 4,
          forceRefresh: true,
        ).timeout(const Duration(seconds: 12), onTimeout: () => const []);
      } catch (_) {}

      if (mounted) {
        CustomToast.showSuccess(
          context,
          initialIdeas.isNotEmpty
              ? 'Interests saved! Fresh AI story ideas for $_childName are ready.'
              : 'Interests saved! Tailoring magical stories just for $_childName.',
        );
        Navigator.pushReplacement(
          context,
          BouncyPageRoute(
            page: DashboardScreen(
              childData: childData,
              initialPromptIdeas: initialIdeas.isNotEmpty ? initialIdeas : null,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showError(
          context,
          'Could not save preferences: ${CustomToast.friendlyError(e)}',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: const Color(0xFF4A0E4E).withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.26),
        width: 1.3,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.3),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
        BoxShadow(
          color: const Color(0xFFEC4899).withValues(alpha: 0.18),
          blurRadius: 14,
          spreadRadius: 1,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF2E0836), // Deep Magenta Night
              Color(0xFF4A0E4E), // Twilight Magenta
              Color(0xFF701A75), // Rich Magenta Purple
              Color(0xFFC026D3), // Vibrant Magenta Fuchsia
            ],
            stops: [0.0, 0.35, 0.7, 1.0],
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Full-Screen Starry Background Animation
            Positioned.fill(
              child: RepaintBoundary(
                child: IgnorePointer(
                  child: Lottie.asset(
                    'assets/animations/Starry Background.json',
                    fit: BoxFit.cover,
                    frameRate: const FrameRate(30),
                    errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),

            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Golden Starlight Title
                        ShaderMask(
                          shaderCallback: (bounds) {
                            return const LinearGradient(
                              colors: [
                                Colors.white,
                                Color(0xFFFDE047),
                                Colors.white,
                              ],
                            ).createShader(bounds);
                          },
                          child: Text(
                            "$_childName's Interests",
                            textAlign: TextAlign.center,
                            style: GoogleFonts.baloo2(
                              fontSize: size.width < 600 ? 30 : 34,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ).animate().fade(duration: 450.ms).slideY(begin: -0.08, end: 0),

                        const SizedBox(height: 4),

                        Text(
                          'Pick what $_childName loves so we recommend personalized stories!',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.nunito(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                          ),
                        ),

                        const SizedBox(height: 18),
                              // Container 1: Avatar Mascot Picker
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: _cardDecoration(),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Choose Avatar',
                                      style: GoogleFonts.baloo2(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    GridView.builder(
                                      shrinkWrap: true,
                                      physics: const NeverScrollableScrollPhysics(),
                                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 4,
                                        childAspectRatio: 0.78,
                                        crossAxisSpacing: 8,
                                        mainAxisSpacing: 10,
                                      ),
                                      itemCount: StoryAvatars.all.length,
                                      itemBuilder: (context, index) {
                                        final avatar = StoryAvatars.all[index];
                                        final isSelected = _selectedAvatarIndex == index;
                                        return GestureDetector(
                                          onTap: () => setState(() => _selectedAvatarIndex = index),
                                          child: AnimatedContainer(
                                            duration: const Duration(milliseconds: 200),
                                            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                                            decoration: BoxDecoration(
                                              color: isSelected
                                                  ? const Color(0xFF8B5CF6).withValues(alpha: 0.35)
                                                  : const Color(0xFF2E0836).withValues(alpha: 0.45),
                                              borderRadius: BorderRadius.circular(16),
                                              border: Border.all(
                                                color: isSelected
                                                    ? const Color(0xFFFDE047)
                                                    : Colors.white.withValues(alpha: 0.16),
                                                width: isSelected ? 2 : 1,
                                              ),
                                            ),
                                            child: Column(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                StoryAvatars.buildCircle(
                                                  index: index,
                                                  size: 46,
                                                  animate: isSelected,
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  avatar.label,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: GoogleFonts.nunito(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.bold,
                                                    color: isSelected
                                                        ? const Color(0xFFFDE047)
                                                        : Colors.white70,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ).animate().fade(duration: 400.ms, delay: 80.ms).slideY(begin: 0.04, end: 0),

                              const SizedBox(height: 16),

                              // Container 2: Comprehensive Kid Interests Picker
                              Container(
                                padding: const EdgeInsets.all(18),
                                decoration: _cardDecoration(),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Interests',
                                          style: GoogleFonts.baloo2(
                                            fontSize: 19,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFDE047).withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(
                                              color: const Color(0xFFFDE047).withValues(alpha: 0.55),
                                            ),
                                          ),
                                          child: Text(
                                            '${_selectedInterests.length} selected',
                                            style: GoogleFonts.nunito(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: const Color(0xFFFDE047),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Wrap(
                                      spacing: 9,
                                      runSpacing: 10,
                                      children: InterestRecommendations.allInterests.map((item) {
                                        final isSelected = _selectedInterests.contains(item.title);
                                        return GestureDetector(
                                          onTap: () => _toggleInterest(item.title),
                                          child: AnimatedContainer(
                                            duration: const Duration(milliseconds: 180),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 13,
                                              vertical: 9,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isSelected
                                                  ? const Color(0xFF8B5CF6).withValues(alpha: 0.85)
                                                  : const Color(0xFF2E0836).withValues(alpha: 0.55),
                                              borderRadius: BorderRadius.circular(16),
                                              border: Border.all(
                                                color: isSelected
                                                    ? const Color(0xFFFDE047)
                                                    : Colors.white.withValues(alpha: 0.2),
                                                width: isSelected ? 1.8 : 1.1,
                                              ),
                                              boxShadow: isSelected
                                                  ? [
                                                      BoxShadow(
                                                        color: const Color(0xFF8B5CF6)
                                                            .withValues(alpha: 0.45),
                                                        blurRadius: 10,
                                                        offset: const Offset(0, 3),
                                                      ),
                                                    ]
                                                  : [],
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Image.asset(
                                                  item.iconAsset,
                                                  width: 22,
                                                  height: 22,
                                                  fit: BoxFit.contain,
                                                  errorBuilder: (ctx, err, st) => Text(
                                                    item.emoji,
                                                    style: const TextStyle(fontSize: 16),
                                                  ),
                                                ),
                                                const SizedBox(width: 7),
                                                Text(
                                                  item.title,
                                                  style: GoogleFonts.nunito(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: isSelected
                                                        ? Colors.white
                                                        : Colors.white70,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                ),
                              ).animate().fade(duration: 400.ms, delay: 150.ms).slideY(begin: 0.04, end: 0),

                              const SizedBox(height: 16),

                              // Container 3: Story Length Selector
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: _cardDecoration(),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Story Length',
                                      style: GoogleFonts.baloo2(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: _storyLengths.map((len) {
                                        final key = len['key']!;
                                        final isSelected = _selectedStoryLength == key;
                                        return Expanded(
                                          child: GestureDetector(
                                            onTap: () => setState(() => _selectedStoryLength = key),
                                            child: AnimatedContainer(
                                              duration: const Duration(milliseconds: 180),
                                              margin: EdgeInsets.only(
                                                right: key != 'Long' ? 10 : 0,
                                              ),
                                              padding: const EdgeInsets.symmetric(vertical: 10),
                                              decoration: BoxDecoration(
                                                color: isSelected
                                                    ? const Color(0xFF8B5CF6).withValues(alpha: 0.85)
                                                    : const Color(0xFF2E0836).withValues(alpha: 0.5),
                                                borderRadius: BorderRadius.circular(14),
                                                border: Border.all(
                                                  color: isSelected
                                                      ? const Color(0xFFFDE047)
                                                      : Colors.white.withValues(alpha: 0.18),
                                                  width: isSelected ? 1.8 : 1.1,
                                                ),
                                              ),
                                              child: Column(
                                                children: [
                                                  Text(
                                                    key,
                                                    style: GoogleFonts.baloo2(
                                                      fontSize: 15,
                                                      fontWeight: FontWeight.bold,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                  Text(
                                                    len['sub']!,
                                                    style: GoogleFonts.nunito(
                                                      fontSize: 11.5,
                                                      color: isSelected
                                                          ? const Color(0xFFFDE047)
                                                          : Colors.white60,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                ),
                              ).animate().fade(duration: 400.ms, delay: 220.ms).slideY(begin: 0.04, end: 0),

                              const SizedBox(height: 22),

                              // Save & Continue Button
                              BouncyButton(
                                onTap: _isLoading ? null : _savePreferences,
                                child: Container(
                                  height: 54,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF8B5CF6),
                                    borderRadius: BorderRadius.circular(18),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF8B5CF6).withValues(alpha: 0.45),
                                        blurRadius: 14,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: _isLoading
                                      ? Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                color: Colors.white,
                                                strokeWidth: 2.6,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Flexible(
                                              child: Text(
                                                _loadingLabel,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: GoogleFonts.baloo2(
                                                  fontSize: 16.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ],
                                        )
                                      : Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            const Icon(
                                              Icons.auto_awesome_rounded,
                                              color: Color(0xFFFDE047),
                                              size: 22,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              'Start Exploring Stories',
                                              style: GoogleFonts.baloo2(
                                                fontSize: 19,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ).animate().fade(duration: 400.ms, delay: 280.ms),

                              const SizedBox(height: 24),
                            ],
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
