import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dashboard_screen.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/custom_toast.dart';
import '../theme/child_theme.dart';

class PreferencesScreen extends StatefulWidget {
  final String childId;

  const PreferencesScreen({super.key, required this.childId});

  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  String _childName = 'your child';
  bool _isLoading = false;

  // Selected State variables matching mock image
  int _selectedAvatarIndex = 0; // 0: Boy, 1: Girl, 2: Dino, 3: Robot, 4: Bunny, 5: Lion
  String _selectedReadingLevel = 'Beginner'; // Beginner, Intermediate, Advanced
  String _selectedStoryLength = 'Short'; // Short, Medium, Long

  // Multiple selection sets for Genre, Themes, and Interests
  final Set<String> _selectedGenres = {'Adventure'};
  final Set<String> _selectedThemes = {'Friendship'};
  final Set<String> _selectedInterests = {'Dinosaurs'};

  // Static options lists matching the mockup design
  final List<Map<String, dynamic>> _avatars = [
    {'label': 'Boy', 'emoji': '👦', 'asset': 'assets/images/boy_avatar.png'},
    {'label': 'Girl', 'emoji': '👧', 'asset': 'assets/images/girl_avatar.png'},
    {'label': 'Dino', 'emoji': '🦖', 'asset': 'assets/images/dinasaur_avatar.png'},
    {'label': 'Robot', 'emoji': '🤖', 'asset': 'assets/images/robot_avatar.png'},
  ];

  final List<Map<String, dynamic>> _genresList = [
    {'title': 'Adventure', 'icon': Icons.terrain_rounded},
    {'title': 'Fantasy', 'icon': Icons.fort_rounded},
    {'title': 'Mystery', 'icon': Icons.search_rounded},
    {'title': 'Sci-Fi', 'icon': Icons.rocket_launch_rounded},
    {'title': 'Animals', 'icon': Icons.pets_rounded},
    {'title': 'Comedy', 'icon': Icons.sentiment_satisfied_alt_rounded},
  ];

  final List<Map<String, dynamic>> _themesList = [
    {'title': 'Friendship', 'icon': Icons.people_rounded},
    {'title': 'Courage', 'icon': Icons.shield_rounded},
    {'title': 'Kindness', 'icon': Icons.favorite_rounded},
    {'title': 'Magic', 'icon': Icons.auto_awesome_rounded},
    {'title': 'Nature', 'icon': Icons.eco_rounded},
    {'title': 'Family', 'icon': Icons.home_rounded},
    {'title': 'Dreams', 'icon': Icons.star_rounded},
    {'title': 'Learning', 'icon': Icons.school_rounded},
  ];

  final List<Map<String, dynamic>> _interestsList = [
    {'title': 'Dinosaurs', 'icon': Icons.pest_control_rodent_rounded}, // Using animal-like icon
    {'title': 'Space', 'icon': Icons.public_rounded},
    {'title': 'Princesses', 'icon': Icons.face_3_rounded},
    {'title': 'Superheroes', 'icon': Icons.sports_martial_arts_rounded},
    {'title': 'Robots', 'icon': Icons.smart_toy_rounded},
    {'title': 'Music', 'icon': Icons.music_note_rounded},
    {'title': 'Art', 'icon': Icons.palette_rounded},
    {'title': 'Sports', 'icon': Icons.sports_soccer_rounded},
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
          _childName = res['name'];
        });
      }
    } catch (e) {
      debugPrint('Error loading child name: $e');
    }
  }

  void _updateThemeFromSelections() {
    String matchedTheme = 'Space Adventure';

    // 1. Check selected avatar first for direct matching
    if (_selectedAvatarIndex == 2) {
      matchedTheme = 'Dinosaur World';
    } else if (_selectedAvatarIndex == 3) {
      matchedTheme = 'Space Adventure';
    } else {
      // 2. Check selected interests, genres, and themes
      final joinedInterests = _selectedInterests.join(' ').toLowerCase();
      final joinedGenres = _selectedGenres.join(' ').toLowerCase();
      final joinedThemes = _selectedThemes.join(' ').toLowerCase();

      if (joinedInterests.contains('dino') || joinedInterests.contains('safari') || joinedInterests.contains('jungle')) {
        matchedTheme = 'Dinosaur World';
      } else if (joinedInterests.contains('space') || joinedInterests.contains('robot') || joinedGenres.contains('sci-fi')) {
        matchedTheme = 'Space Adventure';
      } else if (joinedInterests.contains('ocean') || joinedInterests.contains('sea') || joinedInterests.contains('water') || joinedInterests.contains('music') || joinedInterests.contains('sport')) {
        matchedTheme = 'Ocean Explorer';
      } else if (joinedInterests.contains('princess') || joinedInterests.contains('art') || joinedGenres.contains('fantasy') || joinedThemes.contains('magic') || joinedInterests.contains('magic')) {
        matchedTheme = 'Magical Forest';
      }
    }

    // Update the global notifier instantly to transition the visual theme background!
    appThemeNotifier.value = matchedTheme;
  }

  Future<void> _savePreferences() async {
    setState(() => _isLoading = true);

    try {
      // Map display reading level to standard DB reading level
      String dbLevel = 'Story Explorer';
      if (_selectedReadingLevel == 'Beginner') {
        dbLevel = 'Little Reader';
      } else if (_selectedReadingLevel == 'Advanced') {
        dbLevel = 'Master Reader';
      }

      // Map display story length to standard DB preferred story length
      String dbLength = 'Short (3–5 min)';
      if (_selectedStoryLength == 'Medium') {
        dbLength = 'Medium (5–10 min)';
      } else if (_selectedStoryLength == 'Long') {
        dbLength = 'Long (10–15 min)';
      }

      _updateThemeFromSelections();
      final genresString = _selectedGenres.join(', ');
      final interestsString = 'avatar:$_selectedAvatarIndex, ' + _selectedInterests.join(', ');

      // Upsert preferences in Supabase database
      final existingPref = await Supabase.instance.client
          .from('preferences')
          .select()
          .eq('child_id', widget.childId)
          .maybeSingle();

      if (existingPref == null) {
        await Supabase.instance.client.from('preferences').insert({
          'child_id': widget.childId,
          'favorite_genre': genresString,
          'favorite_theme': appThemeNotifier.value,
          'interests': interestsString,
          'reading_level': dbLevel,
          'preferred_story_length': dbLength,
        });
      } else {
        await Supabase.instance.client
            .from('preferences')
            .update({
              'favorite_genre': genresString,
              'favorite_theme': appThemeNotifier.value,
              'interests': interestsString,
              'reading_level': dbLevel,
              'preferred_story_length': dbLength,
            })
            .eq('child_id', widget.childId);
      }

      // Fetch the updated child profile data
      final childData = await Supabase.instance.client
          .from('children')
          .select()
          .eq('id', widget.childId)
          .single();

      if (mounted) {
        CustomToast.showSuccess(context, 'Preferences saved successfully! 🎉');

        // Redirect directly to the Dashboard screen
        Navigator.pushReplacement(
          context,
          BouncyPageRoute(page: DashboardScreen(childData: childData)),
        );
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showError(context, 'Could not save preferences: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return ValueListenableBuilder<String>(
      valueListenable: appThemeNotifier,
      builder: (context, currentThemeName, _) {
        final childTheme = ChildAppTheme.getTheme(currentThemeName);

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: childTheme.bgGradientColors,
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: Stack(
              children: [
                // 1. Premium Animated particle background
                DynamicParticleField(themeName: currentThemeName),

                // 2. Header and Input Cards
                SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Top Custom Header Row
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Circular Back Button
                            GestureDetector(
                              onTap: () => Navigator.pop(context),
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.08),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                                ),
                                child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 16),
                              ),
                            ),
                            
                            // Cute Cartoon Open Book in Top Right
                            Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: childTheme.primaryColor.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: childTheme.primaryColor.withOpacity(0.3), width: 1),
                                  ),
                                  child: Icon(Icons.menu_book_rounded, color: childTheme.subtextColor, size: 24),
                                ),
                                Positioned(
                                  top: 0,
                                  right: 0,
                                  child: const Icon(Icons.star_rounded, color: Color(0xFFFBBF24), size: 12)
                                      .animate(onPlay: (c) => c.repeat(reverse: true))
                                      .scale(begin: const Offset(0.7, 0.7), end: const Offset(1.3, 1.3)),
                                )
                              ],
                            ),
                          ],
                        ),
                      ),

                      // Title & Dynamic Subtitle Group
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24.0),
                        child: Column(
                          children: [
                            Text(
                              'Preferences',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.baloo2(
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "Tell us what $_childName loves! ${childTheme.customEmoji}",
                              textAlign: TextAlign.center,
                              style: GoogleFonts.nunito(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.white.withOpacity(0.7),
                              ),
                            ),
                          ],
                        ),
                      ).animate().fade(duration: 400.ms).slideY(begin: -0.1, end: 0),

                      const SizedBox(height: 20),

                      // Cards Scroll Container
                      Expanded(
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 4),
                          child: Column(
                            children: [
                              
                              // Card 1: Choose Avatar Card
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.06),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.2),
                                      blurRadius: 15,
                                      offset: const Offset(0, 8),
                                    )
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: childTheme.primaryColor.withOpacity(0.2),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(color: childTheme.primaryColor.withOpacity(0.3), width: 1),
                                          ),
                                          child: Icon(Icons.person_rounded, color: childTheme.subtextColor, size: 20),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Choose Avatar',
                                                style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                                              ),
                                              Text(
                                                'Pick an avatar your child likes',
                                                style: GoogleFonts.nunito(fontSize: 12, color: Colors.white.withOpacity(0.5), fontWeight: FontWeight.bold),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    
                                    // Horizontal scrollable list of avatars
                                    SizedBox(
                                      height: 76,
                                      child: ListView.builder(
                                        scrollDirection: Axis.horizontal,
                                        physics: const BouncingScrollPhysics(),
                                        itemCount: _avatars.length,
                                        itemBuilder: (context, index) {
                                          final avatar = _avatars[index];
                                          final isSelected = _selectedAvatarIndex == index;
                                          
                                          return GestureDetector(
                                            onTap: () {
                                              setState(() => _selectedAvatarIndex = index);
                                              _updateThemeFromSelections();
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.only(right: 14.0, top: 4, bottom: 4),
                                              child: Stack(
                                                children: [
                                                  // Avatar Circle container
                                                  AnimatedContainer(
                                                    duration: const Duration(milliseconds: 200),
                                                    width: 60,
                                                    height: 60,
                                                    decoration: BoxDecoration(
                                                      color: isSelected ? childTheme.primaryColor.withOpacity(0.25) : Colors.white.withOpacity(0.05),
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: isSelected ? childTheme.primaryColor : Colors.white.withOpacity(0.1),
                                                        width: isSelected ? 2.5 : 1,
                                                      ),
                                                    ),
                                                    alignment: Alignment.center,
                                                    child: avatar['asset'] != null
                                                        ? ClipOval(
                                                            child: Image.asset(
                                                              avatar['asset']!,
                                                              width: 54,
                                                              height: 54,
                                                              fit: BoxFit.cover,
                                                              errorBuilder: (context, error, stackTrace) => Text(
                                                                avatar['emoji']!,
                                                                style: const TextStyle(fontSize: 32),
                                                              ),
                                                            ),
                                                          )
                                                        : Text(
                                                            avatar['emoji']!,
                                                            style: const TextStyle(fontSize: 32),
                                                          ),
                                                  ),
                                                  
                                                  // Violet Checkmark Badge Overlay in the top right
                                                  if (isSelected)
                                                    Positioned(
                                                      top: 0,
                                                      right: 0,
                                                      child: Container(
                                                        padding: const EdgeInsets.all(3),
                                                        decoration: BoxDecoration(
                                                          color: childTheme.primaryColor,
                                                          shape: BoxShape.circle,
                                                        ),
                                                        child: const Icon(Icons.check, color: Colors.white, size: 10),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ).animate().fade(duration: 400.ms, delay: 100.ms).slideY(begin: 0.05, end: 0),

                              const SizedBox(height: 20),

                              // Card 2: Reading Level Card
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.06),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.2),
                                      blurRadius: 15,
                                      offset: const Offset(0, 8),
                                    )
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: childTheme.primaryColor.withOpacity(0.2),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(color: childTheme.primaryColor.withOpacity(0.3), width: 1),
                                          ),
                                          child: Icon(Icons.menu_book_rounded, color: childTheme.subtextColor, size: 20),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Reading Level',
                                                style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                                              ),
                                              Text(
                                                'Choose the right level for your child',
                                                style: GoogleFonts.nunito(fontSize: 12, color: Colors.white.withOpacity(0.5), fontWeight: FontWeight.bold),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    
                                    // Horizontal row segments
                                    Row(
                                      children: ['Beginner', 'Intermediate', 'Advanced'].map((level) {
                                        final isSelected = _selectedReadingLevel == level;
                                        return Expanded(
                                          child: GestureDetector(
                                            onTap: () {
                                              setState(() => _selectedReadingLevel = level);
                                              _updateThemeFromSelections();
                                            },
                                            child: AnimatedContainer(
                                              duration: const Duration(milliseconds: 200),
                                              margin: const EdgeInsets.symmetric(horizontal: 3),
                                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
                                              decoration: BoxDecoration(
                                                color: isSelected ? childTheme.primaryColor.withOpacity(0.25) : Colors.white.withOpacity(0.05),
                                                borderRadius: BorderRadius.circular(14),
                                                border: Border.all(
                                                  color: isSelected ? childTheme.primaryColor : Colors.white.withOpacity(0.1),
                                                  width: 1.5,
                                                ),
                                              ),
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Padding(
                                                  padding: const EdgeInsets.symmetric(horizontal: 4.0),
                                                  child: Row(
                                                    mainAxisAlignment: MainAxisAlignment.center,
                                                    children: [
                                                      Icon(
                                                        Icons.signal_cellular_alt_rounded,
                                                        color: isSelected ? childTheme.subtextColor : Colors.white24,
                                                        size: 13,
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        level,
                                                        style: GoogleFonts.nunito(
                                                          fontSize: 12,
                                                          fontWeight: FontWeight.bold,
                                                          color: isSelected ? Colors.white : Colors.white60,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                ),
                              ).animate().fade(duration: 400.ms, delay: 200.ms).slideY(begin: 0.05, end: 0),

                              const SizedBox(height: 20),

                              // Card 3: Story Length (Left) & Genre (Right) Grid/Row (Responsive Layout)
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final useRow = size.width > 600;
                                  final children = [
                                    // 3a. Preferred Story Length Card
                                    Expanded(
                                      flex: useRow ? 2 : 0,
                                      child: Container(
                                        padding: const EdgeInsets.all(20),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.06),
                                          borderRadius: BorderRadius.circular(24),
                                          border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withOpacity(0.2),
                                              blurRadius: 15,
                                              offset: const Offset(0, 8),
                                            )
                                          ],
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets.all(8),
                                                  decoration: BoxDecoration(
                                                    color: childTheme.primaryColor.withOpacity(0.2),
                                                    borderRadius: BorderRadius.circular(12),
                                                    border: Border.all(color: childTheme.primaryColor.withOpacity(0.3), width: 1),
                                                  ),
                                                  child: Icon(Icons.access_time_filled_rounded, color: childTheme.subtextColor, size: 20),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        'Story Length',
                                                        style: GoogleFonts.baloo2(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white, height: 1.1),
                                                      ),
                                                      Text(
                                                        'How long for stories?',
                                                        style: GoogleFonts.nunito(fontSize: 11, color: Colors.white.withOpacity(0.5), fontWeight: FontWeight.bold),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 16),
                                            
                                            // Vertical or horizontal segments for story length
                                            Row(
                                              children: [
                                                _buildLengthButton(childTheme, 'Short', '3-5 min'),
                                                _buildLengthButton(childTheme, 'Medium', '5-10 min'),
                                                _buildLengthButton(childTheme, 'Long', '10-15 min'),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    
                                    if (!useRow) const SizedBox(height: 20),
                                    if (useRow) const SizedBox(width: 20),

                                    // 3b. Favourite Genre Card
                                    Expanded(
                                      flex: useRow ? 3 : 0,
                                      child: Container(
                                        padding: const EdgeInsets.all(20),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.06),
                                          borderRadius: BorderRadius.circular(24),
                                          border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withOpacity(0.2),
                                              blurRadius: 15,
                                              offset: const Offset(0, 8),
                                            )
                                          ],
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets.all(8),
                                                  decoration: BoxDecoration(
                                                    color: childTheme.primaryColor.withOpacity(0.2),
                                                    borderRadius: BorderRadius.circular(12),
                                                    border: Border.all(color: childTheme.primaryColor.withOpacity(0.3), width: 1),
                                                  ),
                                                  child: Icon(Icons.star_rounded, color: childTheme.subtextColor, size: 20),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        'Favorite Genre',
                                                        style: GoogleFonts.baloo2(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white, height: 1.1),
                                                      ),
                                                      Text(
                                                        'Pick what genres they enjoy',
                                                        style: GoogleFonts.nunito(fontSize: 11, color: Colors.white.withOpacity(0.5), fontWeight: FontWeight.bold),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 16),
                                            
                                            // Choice Wrap for Genres (Adventure, Fantasy, Mystery, etc.)
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 8,
                                              children: _genresList.map((g) {
                                                final isSelected = _selectedGenres.contains(g['title']);
                                                return GestureDetector(
                                                  onTap: () {
                                                    setState(() {
                                                      if (isSelected) {
                                                        if (_selectedGenres.length > 1) {
                                                          _selectedGenres.remove(g['title']);
                                                        }
                                                      } else {
                                                        _selectedGenres.add(g['title']);
                                                      }
                                                    });
                                                    _updateThemeFromSelections();
                                                  },
                                                  child: AnimatedContainer(
                                                    duration: const Duration(milliseconds: 200),
                                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                                    decoration: BoxDecoration(
                                                      color: isSelected ? childTheme.primaryColor.withOpacity(0.25) : Colors.white.withOpacity(0.05),
                                                      borderRadius: BorderRadius.circular(14),
                                                      border: Border.all(
                                                        color: isSelected ? childTheme.primaryColor : Colors.white.withOpacity(0.1),
                                                        width: 1.5,
                                                      ),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          g['icon'], 
                                                          color: isSelected ? childTheme.subtextColor : Colors.white38,
                                                          size: 14,
                                                        ),
                                                        const SizedBox(width: 6),
                                                        Text(
                                                          g['title'],
                                                          style: GoogleFonts.nunito(
                                                            fontSize: 12,
                                                            fontWeight: FontWeight.bold,
                                                            color: isSelected ? Colors.white : Colors.white60,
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
                                      ),
                                    ),
                                  ];

                                  if (useRow) {
                                    return Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: children,
                                    );
                                  } else {
                                    return Column(
                                      children: children,
                                    );
                                  }
                                },
                              ).animate().fade(duration: 400.ms, delay: 300.ms).slideY(begin: 0.05, end: 0),

                              const SizedBox(height: 20),

                              // Card 4: Favourite Themes Card
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.06),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.2),
                                      blurRadius: 15,
                                      offset: const Offset(0, 8),
                                    )
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: childTheme.primaryColor.withOpacity(0.2),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(color: childTheme.primaryColor.withOpacity(0.3), width: 1),
                                          ),
                                          child: Icon(Icons.favorite_rounded, color: childTheme.subtextColor, size: 20),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Favorite Themes',
                                                style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                                              ),
                                              Text(
                                                'Choose themes that make stories more meaningful',
                                                style: GoogleFonts.nunito(fontSize: 12, color: Colors.white.withOpacity(0.5), fontWeight: FontWeight.bold),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    
                                    // Wrap list of Themes
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: _themesList.map((t) {
                                        final isSelected = _selectedThemes.contains(t['title']);
                                        return GestureDetector(
                                          onTap: () {
                                            setState(() {
                                              if (isSelected) {
                                                if (_selectedThemes.length > 1) {
                                                  _selectedThemes.remove(t['title']);
                                                }
                                              } else {
                                                _selectedThemes.add(t['title']);
                                              }
                                            });
                                            _updateThemeFromSelections();
                                          },
                                          child: AnimatedContainer(
                                            duration: const Duration(milliseconds: 200),
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: isSelected ? childTheme.primaryColor.withOpacity(0.25) : Colors.white.withOpacity(0.05),
                                              borderRadius: BorderRadius.circular(14),
                                              border: Border.all(
                                                color: isSelected ? childTheme.primaryColor : Colors.white.withOpacity(0.1),
                                                width: 1.5,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  t['icon'], 
                                                  color: isSelected ? childTheme.subtextColor : Colors.white38,
                                                  size: 14,
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  t['title'],
                                                  style: GoogleFonts.nunito(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.bold,
                                                    color: isSelected ? Colors.white : Colors.white60,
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
                              ).animate().fade(duration: 400.ms, delay: 400.ms).slideY(begin: 0.05, end: 0),

                              const SizedBox(height: 20),

                              // Card 5: Interests Card
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.06),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.2),
                                      blurRadius: 15,
                                      offset: const Offset(0, 8),
                                    )
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: childTheme.primaryColor.withOpacity(0.2),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(color: childTheme.primaryColor.withOpacity(0.3), width: 1),
                                          ),
                                          child: Icon(Icons.auto_awesome_rounded, color: childTheme.subtextColor, size: 20),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Interests',
                                                style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                                              ),
                                              Text(
                                                "What are your child's special interests?",
                                                style: GoogleFonts.nunito(fontSize: 12, color: Colors.white.withOpacity(0.5), fontWeight: FontWeight.bold),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    
                                    // Wrap list of Interests
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: _interestsList.map((i) {
                                        final isSelected = _selectedInterests.contains(i['title']);
                                        return GestureDetector(
                                          onTap: () {
                                            setState(() {
                                              if (isSelected) {
                                                if (_selectedInterests.length > 1) {
                                                  _selectedInterests.remove(i['title']);
                                                }
                                              } else {
                                                _selectedInterests.add(i['title']);
                                              }
                                            });
                                            _updateThemeFromSelections();
                                          },
                                          child: AnimatedContainer(
                                            duration: const Duration(milliseconds: 200),
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: isSelected ? childTheme.primaryColor.withOpacity(0.25) : Colors.white.withOpacity(0.05),
                                              borderRadius: BorderRadius.circular(14),
                                              border: Border.all(
                                                color: isSelected ? childTheme.primaryColor : Colors.white.withOpacity(0.1),
                                                width: 1.5,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  i['icon'], 
                                                  color: isSelected ? childTheme.subtextColor : Colors.white38,
                                                  size: 14,
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  i['title'],
                                                  style: GoogleFonts.nunito(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.bold,
                                                    color: isSelected ? Colors.white : Colors.white60,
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
                              ).animate().fade(duration: 400.ms, delay: 500.ms).slideY(begin: 0.05, end: 0),

                              const SizedBox(height: 32),

                              // Card 6: Bouncy Save Preferences Button
                              BouncyButton(
                                onTap: _isLoading ? null : _savePreferences,
                                child: Container(
                                  height: 56,
                                  decoration: BoxDecoration(
                                    color: childTheme.primaryColor,
                                    borderRadius: BorderRadius.circular(20),
                                    boxShadow: [
                                      BoxShadow(
                                        color: childTheme.primaryColor.withOpacity(0.3),
                                        blurRadius: 12,
                                        offset: const Offset(0, 6),
                                      )
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: _isLoading
                                      ? const SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                                        )
                                      : Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            const Icon(Icons.check_rounded, color: Colors.white, size: 22),
                                            const SizedBox(width: 8),
                                            Text(
                                              'Save Preferences',
                                              style: GoogleFonts.baloo2(
                                                fontSize: 18, 
                                                fontWeight: FontWeight.bold, 
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ).animate().fade(duration: 400.ms, delay: 600.ms),
                              
                              const SizedBox(height: 12),
                              
                              // Padlock text
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.lock_outline_rounded, size: 12, color: Colors.white.withOpacity(0.4)),
                                  const SizedBox(width: 4),
                                  Text(
                                    "We'll use this to personalize stories your child will love.",
                                    style: GoogleFonts.nunito(
                                      fontSize: 11,
                                      color: Colors.white.withOpacity(0.4),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ).animate().fade(duration: 400.ms, delay: 700.ms),
                              
                              const SizedBox(height: 28),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Story Length Button helper matching the mockup
  Widget _buildLengthButton(ChildAppTheme childTheme, String label, String timeDesc) {
    final isSelected = _selectedStoryLength == label;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => _selectedStoryLength = label);
          _updateThemeFromSelections();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          decoration: BoxDecoration(
            color: isSelected ? childTheme.primaryColor.withOpacity(0.25) : Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? childTheme.primaryColor : Colors.white.withOpacity(0.1),
              width: 1.5,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4.0),
              child: Column(
                children: [
                  Icon(
                    Icons.access_time_rounded,
                    color: isSelected ? childTheme.subtextColor : Colors.white38,
                    size: 15,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    style: GoogleFonts.baloo2(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? Colors.white : Colors.white60,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    timeDesc,
                    style: GoogleFonts.nunito(
                      fontSize: 10,
                      color: isSelected ? childTheme.textColor.withOpacity(0.8) : Colors.white38,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
