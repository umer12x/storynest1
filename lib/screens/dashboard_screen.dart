import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:http/http.dart' as http;
import 'story_view_screen.dart';
import 'login_screen.dart';
import '../widgets/bouncy_animations.dart';
import 'package:lottie/lottie.dart';
import '../widgets/custom_toast.dart';
import '../theme/child_theme.dart';
import '../utils/api_config.dart';


class DashboardScreen extends StatefulWidget {
  final Map<String, dynamic> childData;

  const DashboardScreen({super.key, required this.childData});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Map<String, dynamic> _childData;
  List<Map<String, dynamic>> _pastStories = [];
  bool _isLoadingStories = false;
  int _currentIndex = 0;

  // Search & Library Filter state
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int _libraryFilterIndex = 0; // 0 = All, 1 = Favorites

  // Favorite tracking
  final List<String> _favoriteStoryIds = [];

  // Create prompt state
  final TextEditingController _promptController = TextEditingController();
  bool _isGenerating = false;
  List<String> _promptIdeas = [];

  void _generateFreshRecommendations() {
    final List<String> allPool = [
      "A brave knight finding a lost dragon",
      "A spaceship that runs on ice cream",
      "A magical forest where trees sing",
      "A detective puppy solving a mystery",
      "A little unicorn who lost her rainbow horn",
      "A tiny squirrel who wants to fly to the moon",
      "A friendly whale showing a child a secret underwater castle",
      "A mischievous wizard who turned the grass pink",
      "A time-traveling pocket watch that lands in dinosaur times",
      "A cloud that wanted to be shaped like a giant cupcake",
      "A baby robot looking for its battery charger in a toy factory",
      "A group of pirate kittens searching for the Golden Fish",
      "A magic paintbrush that makes drawings come to life",
      "A sleepy bear who forgot how to hibernate",
      "A superhero hamster saving the neighborhood garden",
      "A talking star that fell into a little girl's pocket",
      "A school for young fairy wizards hidden in a flower garden",
      "A magical train that travels through the clouds",
      "A penguin who wanted to live in a warm tropical jungle",
      "A secret door at the back of a library leading to a toy kingdom",
      "A brave little sailboat exploring the Sea of Candy",
      "A friendly ghost who loves to bake chocolate cookies",
      "A magical treehouse that can fly anywhere you wish",
      "A shiny beetle playing in a bug symphony orchestra",
      "A playful dolphin discovering a sunken treasure chest of toys",
      "A sleepy giant who needs a giant lullaby to fall asleep",
      "A baby dragon who is afraid of breathing fire",
      "A little girl teaching a smart monkey how to play chess",
      "A magical bicycle that can pedal through the sky",
      "A fox and a rabbit becoming best friends on a snowy mountain",
      "A baby owl learning how to fly under the starry night sky",
      "A floating island made entirely of colorful balloons",
      "A magical garden where candy grows on bushes",
      "A child and a talking red panda going on a jungle safari",
      "A wizard's cat who accidentally swallowed a flying spell",
      "A secret cave full of glowing crystals and talking bats",
      "A little boy who made friends with the man in the moon",
      "A puppy who wears a cape and protects the forest",
      "A butterfly with sparkling glitter wings playing hide-and-seek",
      "A giant friendly turtle carrying a town on its back"
    ];

    // Build personalized recommendations based on favourite genre and interests
    final List<String> genres = _profileGenre.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final List<String> interests = _profileInterests.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

    List<String> personalized = [];
    if (genres.isNotEmpty && interests.isNotEmpty) {
      for (var genre in genres) {
        for (var interest in interests) {
          personalized.add("A fun $genre story about $interest and a magical friend");
          personalized.add("A thrilling adventure involving $interest in a $genre world");
        }
      }
    }

    final List<String> combinedPool = [...personalized, ...allPool];
    combinedPool.shuffle();

    if (mounted) {
      setState(() {
        _promptIdeas = combinedPool.take(4).toList();
      });
    } else {
      _promptIdeas = combinedPool.take(4).toList();
    }
  }

  // Native Settings Form State
  late TextEditingController _settingsNameController;
  late int _settingsAge;
  late String _settingsGender;
  late String _settingsTheme;
  late String _settingsLevel;
  bool _isSavingSettings = false;

  // Child Profile & Preference Tab State (Matching mock image)
  int _profileAge = 8;
  String _profileGender = 'Boy';
  String _profileGenre = 'Adventure, Fantasy';
  String _profileTheme = 'Magical Forest';
  String _profileInterests = 'Dragons, Space, Stories about heroes';
  String _profileLevel = 'Beginner';
  String _profileStoryLength = 'Short (3–5 min)';
  int _profileAvatarIndex = 0;

  final List<int> _agesList = List.generate(10, (index) => index + 3);
  final List<String> _gendersList = ['Boy', 'Girl', 'Other'];
  final List<String> _themesList = [
    'Space Adventure',
    'Magical Forest',
    'Ocean Explorer',
    'Dinosaur World',
    'Magic'
  ];
  final List<String> _levelsList = [
    'Little Reader',
    'Story Explorer',
    'Master Reader'
  ];

  @override
  void initState() {
    super.initState();
    _generateFreshRecommendations();
    _childData = widget.childData;
    _settingsNameController = TextEditingController(text: _childData['name'] ?? '');
    
    // Default form placeholders
    _settingsAge = _agesList.first;
    _settingsGender = _gendersList.first;
    _settingsTheme = _themesList.first;
    _settingsLevel = _levelsList.first;

    _initializeProfileAndPreferences();
    _fetchPastStories();
  }

  Future<void> _initializeProfileAndPreferences() async {
    try {
      final childProfile = await Supabase.instance.client
          .from('children')
          .select()
          .eq('id', _childData['id'])
          .single();

      final prefResponse = await Supabase.instance.client
          .from('preferences')
          .select()
          .eq('child_id', _childData['id'])
          .maybeSingle();

      if (mounted) {
        setState(() {
          _childData = childProfile;
          _settingsNameController.text = _childData['name'] ?? '';
          
          int dbAge = _childData['age'] ?? 8;
          _profileAge = dbAge;
          _settingsAge = _agesList.contains(dbAge) ? dbAge : _agesList.first;
          
          String dbGender = _childData['gender'] ?? 'Boy';
          _profileGender = dbGender;
          _settingsGender = _gendersList.contains(dbGender) ? dbGender : _gendersList.first;

          if (prefResponse != null) {
            _profileGenre = prefResponse['favorite_genre'] ?? 'Adventure, Fantasy';
            _profileTheme = prefResponse['favorite_theme'] ?? 'Magical Forest';
            appThemeNotifier.value = _profileTheme;
            _settingsTheme = _themesList.contains(_profileTheme) ? _profileTheme : _themesList.first;
            String dbInterests = prefResponse['interests'] ?? 'Dragons, Space, Stories about heroes';
            if (dbInterests.startsWith('avatar:')) {
              final parts = dbInterests.split(', ');
              final avatarPart = parts[0];
              final avatarIndexStr = avatarPart.substring(7);
              _profileAvatarIndex = int.tryParse(avatarIndexStr) ?? 0;
              _profileInterests = parts.skip(1).join(', ');
            } else {
              _profileAvatarIndex = 0;
              _profileInterests = dbInterests;
            }
            
            final level = prefResponse['reading_level'] ?? 'Story Explorer';
            _settingsLevel = _levelsList.contains(level) ? level : _levelsList.first;
            if (level == 'Little Reader') {
              _profileLevel = 'Beginner';
            } else if (level == 'Master Reader') {
              _profileLevel = 'Advanced';
            } else {
              _profileLevel = 'Story Explorer';
            }
            
            _profileStoryLength = prefResponse['preferred_story_length'] ?? 'Short (3–5 min)';
          }
        });
        _generateFreshRecommendations();
      }
    } catch (e) {
      debugPrint('Error loading child profile or preferences: $e');
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _promptController.dispose();
    _settingsNameController.dispose();
    super.dispose();
  }

  Future<void> _fetchPastStories() async {
    setState(() => _isLoadingStories = true);
    try {
      final response = await Supabase.instance.client
          .from('stories')
          .select()
          .eq('child_id', _childData['id'])
          .order('created_at', ascending: false);
      
      setState(() {
        _pastStories = List<Map<String, dynamic>>.from(response);
      });
    } catch (e) {
      debugPrint('Error fetching stories: $e');
    } finally {
      setState(() => _isLoadingStories = false);
    }
  }

  Future<void> _refreshData() async {
    try {
      await _initializeProfileAndPreferences();
      _fetchPastStories();
    } catch (e) {
      debugPrint('Error refreshing data: $e');
    }
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  Future<void> _deleteStory(String storyId) async {
    try {
      await Supabase.instance.client
          .from('stories')
          .delete()
          .eq('id', storyId);
      
      CustomToast.showSuccess(context, 'Story deleted successfully. 🗑️');
      _fetchPastStories();
    } catch (e) {
      debugPrint('Error deleting story: $e');
    }
  }

  // --- Story Generator Trigger ---
  Future<void> _generateStory() async {
    if (_promptController.text.trim().isEmpty) {
      CustomToast.showWarning(context, 'Please enter a story idea! 🪄');
      return;
    }

    setState(() {
      _isGenerating = true;
    });

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception("User not logged in");

      final requestBody = {
        "prompt": _promptController.text.trim(),
        "child_age": _childData['age'] ?? 5,
        "gender": _childData['gender'] ?? 'Boy',
        "favorite_theme": _childData['favorite_theme'] ?? 'Magic',
        "reading_level": _childData['reading_level'] ?? 'Story Explorer',
        "child_id": _childData['id'].toString(),
        "parent_id": user.id,
      };

      final response = await http.post(
        Uri.parse(ApiConfig.storyGenerateUrl),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(requestBody),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        
        if (mounted) {
          setState(() { 
            _isGenerating = false; 
            _promptController.clear();
            _currentIndex = 0; // Return to Home
          });
          
          _fetchPastStories(); // Reload lists

          // Jump directly to story view!
          Navigator.push(
            context,
            BouncyPageRoute(
              page: StoryViewScreen(
                title: data['title'] ?? 'A New Adventure',
                introductionPages: List<String>.from(data['introduction_pages'] ?? []),
                choices: List<Map<String, dynamic>>.from(data['choices'] ?? []),
                childName: _childData['name'],
              ),
            ),
          );
        }
      } else {
        throw Exception("Failed to generate story: ${response.statusCode}");
      }
    } catch (e) {
      if (mounted) {
        setState(() { _isGenerating = false; });
        CustomToast.showError(context, 'Error generating story: $e');
      }
    }
  }

  // --- Save Child Profile & Settings (Triggered by Save Header Button) ---
  Future<void> _saveProfileSettings() async {
    final name = _settingsNameController.text.trim();
    if (name.isEmpty) {
      CustomToast.showWarning(context, 'Child\'s name cannot be empty! ✏️');
      return;
    }

    setState(() => _isSavingSettings = true);

    try {
      // 1. Update basic child profile table
      await Supabase.instance.client
          .from('children')
          .update({
            'name': name,
            'age': _profileAge,
            'gender': _profileGender,
          })
          .eq('id', _childData['id']);

      // 2. Map reading level back to DB standard names
      String dbLevel = 'Story Explorer';
      if (_profileLevel == 'Beginner') {
        dbLevel = 'Little Reader';
      } else if (_profileLevel == 'Advanced') {
        dbLevel = 'Master Reader';
      } else if (_profileLevel == 'Story Explorer') {
        dbLevel = 'Story Explorer';
      }

      // 3. Upsert into preferences table
      final existingPref = await Supabase.instance.client
          .from('preferences')
          .select()
          .eq('child_id', _childData['id'])
          .maybeSingle();

      final interestsWithAvatar = 'avatar:$_profileAvatarIndex, $_profileInterests';

      if (existingPref == null) {
        await Supabase.instance.client.from('preferences').insert({
          'child_id': _childData['id'],
          'favorite_genre': _profileGenre,
          'favorite_theme': _profileTheme,
          'interests': interestsWithAvatar,
          'reading_level': dbLevel,
          'preferred_story_length': _profileStoryLength,
        });
      } else {
        await Supabase.instance.client
            .from('preferences')
            .update({
              'favorite_genre': _profileGenre,
              'favorite_theme': _profileTheme,
              'interests': interestsWithAvatar,
              'reading_level': dbLevel,
              'preferred_story_length': _profileStoryLength,
            })
            .eq('child_id', _childData['id']);
      }

      // 4. Reload child info and trigger update
      final data = await Supabase.instance.client
          .from('children')
          .select()
          .eq('id', _childData['id'])
          .single();

      setState(() {
        _childData = data;
        _isSavingSettings = false;
      });
      appThemeNotifier.value = _profileTheme;

      CustomToast.showSuccess(context, 'Child Profile & Preferences Saved! 🎉');
    } catch (e) {
      setState(() => _isSavingSettings = false);
      CustomToast.showError(context, 'Failed to save settings: $e');
    }
  }

  // --- Helper to open StoryView from past story JSON payload ---
  void _openStory(Map<String, dynamic> story) {
    List<String> introPages = [];
    List<Map<String, dynamic>> choicesList = [];
    
    final contentStr = story['content'];
    if (contentStr != null) {
      try {
        final dynamic decoded = contentStr is String ? jsonDecode(contentStr) : contentStr;
        if (decoded is Map<String, dynamic>) {
          if (decoded['introduction_pages'] != null) {
            introPages = List<String>.from(decoded['introduction_pages']);
          } else if (decoded['content'] != null) {
            introPages = [decoded['content']];
          }
          if (decoded['choices'] != null) {
            choicesList = List<Map<String, dynamic>>.from(decoded['choices']);
          }
        } else if (decoded is String) {
          introPages = [decoded];
        }
      } catch (e) {
        debugPrint('Error parsing story content: $e');
        introPages = [contentStr.toString()];
      }
    }
    
    if (introPages.isEmpty) {
      introPages = ['Once upon a time...'];
    }

    Navigator.push(
      context,
      BouncyPageRoute(
        page: StoryViewScreen(
          title: story['title'] ?? 'A Fun Story',
          introductionPages: introPages,
          choices: choicesList,
          childName: _childData['name'],
        ),
      ),
    );
  }

  // --- Dynamic Tab View Switcher ---
  Widget _buildBody() {
    switch (_currentIndex) {
      case 1:
        return _buildCreateTab();
      case 2:
        return _buildLibraryTab();
      case 3:
        return _buildSettingsTab();
      case 0:
      default:
        return _buildHomeTab();
    }
  }

  // ==========================================
  // TAB 0: HOME VIEW (Premium Dashboard)
  // ==========================================
  Widget _buildHomeTab() {
    return RefreshIndicator(
      onRefresh: _refreshData,
      color: const Color(0xFF7C3AED),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: const EdgeInsets.only(left: 20, right: 20, top: 12, bottom: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Promotional Magical Banner
            Container(
              height: 200,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF7C3AED), // Vibrant purple
                    Color(0xFFEC4899), // Cozy pink
                  ],
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: 24,
                    left: 24,
                    right: 170, // Leaves space for the book illustration
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RichText(
                          text: TextSpan(
                            children: [
                              TextSpan(
                                text: 'Every story\ncreates a new\n',
                                style: GoogleFonts.baloo2(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  height: 1.2,
                                ),
                              ),
                              TextSpan(
                                text: 'adventure. ⭐️',
                                style: GoogleFonts.baloo2(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFFFBBF24), // Gold glow
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Create, read and cherish wonderful stories with your little ones.',
                          style: GoogleFonts.nunito(
                            fontSize: 13,
                            color: Colors.white.withOpacity(0.8),
                            fontWeight: FontWeight.bold,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: -10,
                    bottom: -10,
                    top: -10,
                    child: Lottie.asset(
                      'assets/animations/reading_book.json',
                      width: 190,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return const Center(
                          child: Text('📖', style: TextStyle(fontSize: 80)),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ).animate().fade(duration: 400.ms).slideY(begin: 0.1),

            const SizedBox(height: 28),

            // 2. Quick Actions Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Quick Actions',
                  style: GoogleFonts.baloo2(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _currentIndex = 2),
                  child: Row(
                    children: [
                      Text(
                        'View all',
                        style: GoogleFonts.nunito(
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFFA78BFA),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: Color(0xFFA78BFA)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Four Action cards horizontally scrollable
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                children: [
                  _buildQuickActionCard(
                    title: 'Create New Story',
                    desc: 'Generate a new\nstory with AI',
                    themeColor: const Color(0xFF8B5CF6),
                    bgThemeColor: Colors.transparent,
                    circleBgColor: Colors.transparent,
                    icon: Icons.auto_awesome,
                    onTap: () => setState(() => _currentIndex = 1),
                  ),
                  const SizedBox(width: 14),
                  _buildQuickActionCard(
                    title: 'Saved Stories',
                    desc: 'View and continue\nyour saved stories',
                    themeColor: const Color(0xFFF97316),
                    bgThemeColor: Colors.transparent,
                    circleBgColor: Colors.transparent,
                    icon: Icons.folder_special_rounded,
                    onTap: () => setState(() => _currentIndex = 2),
                  ),
                  const SizedBox(width: 14),
                  _buildQuickActionCard(
                    title: 'My Favorites',
                    desc: 'Stories you marked\nas favorite',
                    themeColor: const Color(0xFFEC4899),
                    bgThemeColor: Colors.transparent,
                    circleBgColor: Colors.transparent,
                    icon: Icons.bookmark_added_rounded,
                    onTap: () => setState(() => _currentIndex = 2),
                  ),
                  const SizedBox(width: 14),
                  _buildQuickActionCard(
                    title: 'Recent Reads',
                    desc: 'Stories you read\nrecently',
                    themeColor: const Color(0xFF10B981),
                    bgThemeColor: Colors.transparent,
                    circleBgColor: Colors.transparent,
                    icon: Icons.access_time_rounded,
                    onTap: () => setState(() => _currentIndex = 2),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            // 3. Recent Stories Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Recent Stories',
                  style: GoogleFonts.baloo2(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _currentIndex = 2),
                  child: Row(
                    children: [
                      Text(
                        'View all',
                        style: GoogleFonts.nunito(
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFFA78BFA),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: Color(0xFFA78BFA)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            _isLoadingStories
                ? const Center(child: Padding(
                    padding: EdgeInsets.all(24.0),
                    child: CircularProgressIndicator(color: Color(0xFF7C3AED)),
                  ))
                : _pastStories.isEmpty
                    ? Container(
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                        ),
                        child: Column(
                          children: [
                            const Text('🪐', style: TextStyle(fontSize: 40)),
                            const SizedBox(height: 12),
                            Text(
                              'No stories created yet.',
                              style: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.white70),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _pastStories.length > 3 ? 3 : _pastStories.length,
                        itemBuilder: (context, index) {
                          final story = _pastStories[index];
                          return BouncyListEntry(
                            index: index,
                            child: _buildStoryCard(story),
                          );
                        },
                      ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionCard({
    required String title,
    required String desc,
    required Color themeColor,
    required Color bgThemeColor,
    required Color circleBgColor,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return BouncyButton(
      onTap: onTap,
      child: Container(
        width: 142,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: themeColor.withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: themeColor, size: 22),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: GoogleFonts.baloo2(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              desc,
              style: GoogleFonts.nunito(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Colors.white.withOpacity(0.65),
                height: 1.2,
              ),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: themeColor,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.arrow_forward, color: Colors.white, size: 16),
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildStoryCard(Map<String, dynamic> story) {
    final storyId = story['id'].toString();
    final isFav = _favoriteStoryIds.contains(storyId);
    final themeName = story['favorite_theme'] ?? 'Adventure';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: const Color(0xFF7C3AED).withOpacity(0.2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Center(
            child: Icon(Icons.menu_book_outlined, color: Color(0xFFA78BFA), size: 26),
          ),
        ),
        title: Text(
          story['title'] ?? 'A Fun Story',
          style: GoogleFonts.baloo2(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              story['prompt'] ?? 'N/A',
              style: GoogleFonts.nunito(
                fontSize: 13,
                color: Colors.white.withOpacity(0.7),
                fontWeight: FontWeight.bold,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.calendar_today, size: 12, color: Colors.white.withOpacity(0.5)),
                    const SizedBox(width: 4),
                    Text(
                      story['created_at'] != null 
                          ? DateTime.parse(story['created_at']).toLocal().toString().substring(0, 10)
                          : 'N/A',
                      style: GoogleFonts.nunito(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white.withOpacity(0.5)),
                    ),
                  ],
                ),
                Text('•', style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 10)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: isFav ? const Color(0xFFEC4899).withOpacity(0.2) : const Color(0xFF7C3AED).withOpacity(0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: isFav ? const Color(0xFFEC4899) : const Color(0xFF8B5CF6)),
                  ),
                  child: Text(
                    isFav ? 'Favorite' : themeName,
                    style: GoogleFonts.baloo2(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isFav ? const Color(0xFFF472B6) : const Color(0xFFA78BFA),
                    ),
                  ),
                )
              ],
            )
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 38,
              child: ElevatedButton(
                onPressed: () => _openStory(story),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  elevation: 0,
                ),
                child: Text('Read', style: GoogleFonts.nunito(fontWeight: FontWeight.bold, fontSize: 14)),
              ),
            ),
            PopupMenuButton<String>(
              color: const Color(0xFF1E1B4B),
              icon: Icon(Icons.more_vert, color: Colors.white.withOpacity(0.6)),
              onSelected: (val) {
                if (val == 'fav') {
                  setState(() {
                    if (isFav) {
                      _favoriteStoryIds.remove(storyId);
                    } else {
                      _favoriteStoryIds.add(storyId);
                    }
                  });
                } else if (val == 'delete') {
                  _deleteStory(storyId);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'fav',
                  child: Text(isFav ? 'Unfavorite 💔' : 'Favorite ❤️', style: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.white)),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete Story 🗑️', style: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.redAccent)),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }

  // ==========================================
  // TAB 1: CREATE VIEW ( AI Prompting)
  // ==========================================
  Widget _buildCreateTab() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: Text('🪄', style: TextStyle(fontSize: 60)))
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .moveY(begin: -5, end: 5, duration: 2.seconds),
          const SizedBox(height: 12),
          Text(
            'What should we write about today?',
            textAlign: TextAlign.center,
            style: GoogleFonts.baloo2(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'I will make sure it is perfect for a ${_childData['age'] ?? 8} year old ${_childData['gender'] ?? 'Boy'} who loves ${_childData['favorite_theme'] ?? 'Magic'}!',
            textAlign: TextAlign.center,
            style: GoogleFonts.nunito(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.white.withOpacity(0.7),
            ),
          ),
          const SizedBox(height: 28),
          Container(
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.04),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFF8B5CF6).withOpacity(0.4), width: 2),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C3AED).withOpacity(0.15),
                  blurRadius: 20,
                  spreadRadius: 1,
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
                hintStyle: GoogleFonts.nunito(color: Colors.white.withOpacity(0.35)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.all(20),
                counterStyle: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.white60),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Need an idea?',
            style: GoogleFonts.baloo2(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          Column(
            children: _promptIdeas.map((idea) {
              String icon = '✨';
              if (idea.toLowerCase().contains('balloon')) {
                icon = '🎈';
              } else if (idea.toLowerCase().contains('superhero')) {
                icon = '🦸';
              } else if (idea.toLowerCase().contains('ghost') || idea.toLowerCase().contains('bake')) {
                icon = '👻';
              } else if (idea.toLowerCase().contains('sci-fi') || idea.toLowerCase().contains('space')) {
                icon = '🚀';
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: BouncyButton(
                  onTap: () {
                    setState(() {
                      _promptController.text = idea;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withOpacity(0.08),
                          Colors.white.withOpacity(0.02),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.12),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF7C3AED).withOpacity(0.02),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFF7C3AED).withOpacity(0.15),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF8B5CF6).withOpacity(0.3)),
                          ),
                          alignment: Alignment.center,
                          child: Text(icon, style: const TextStyle(fontSize: 20)),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            idea,
                            style: GoogleFonts.nunito(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.white.withOpacity(0.9),
                              height: 1.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 16,
                          color: const Color(0xFFA78BFA).withOpacity(0.8),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 36),
          BouncyButton(
            onTap: _isGenerating ? null : _generateStory,
            child: Container(
              height: 60,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFEC4899).withOpacity(0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  )
                ],
              ),
              alignment: Alignment.center,
              child: _isGenerating
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Writing Magic...',
                          style: GoogleFonts.baloo2(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.auto_awesome, size: 22, color: Colors.white),
                        const SizedBox(width: 8),
                        Text(
                          'Create Story!',
                          style: GoogleFonts.baloo2(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 2: LIBRARY & FAVORITES SEGMENT VIEW
  // ==========================================
  Widget _buildLibraryTab() {
    final allFiltered = _pastStories.where((s) {
      final title = (s['title'] ?? '').toString().toLowerCase();
      final prompt = (s['prompt'] ?? '').toString().toLowerCase();
      return title.contains(_searchQuery) || prompt.contains(_searchQuery);
    }).toList();

    final filteredStories = _libraryFilterIndex == 0
        ? allFiltered
        : allFiltered.where((s) => _favoriteStoryIds.contains(s['id'].toString())).toList();

    return Column(
      children: [
        // Tab Segment selector for All vs Favorites
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _libraryFilterIndex = 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: _libraryFilterIndex == 0 ? const Color(0xFF7C3AED) : Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _libraryFilterIndex == 0 
                            ? const Color(0xFF8B5CF6) 
                            : Colors.white.withOpacity(0.12),
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        'All Stories 📚',
                        style: GoogleFonts.baloo2(
                          fontWeight: FontWeight.bold,
                          color: _libraryFilterIndex == 0 ? Colors.white : Colors.white.withOpacity(0.6),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _libraryFilterIndex = 1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: _libraryFilterIndex == 1 ? const Color(0xFF7C3AED) : Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _libraryFilterIndex == 1 
                            ? const Color(0xFF8B5CF6) 
                            : Colors.white.withOpacity(0.12),
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        'Favorites ❤️',
                        style: GoogleFonts.baloo2(
                          fontWeight: FontWeight.bold,
                          color: _libraryFilterIndex == 1 ? Colors.white : Colors.white.withOpacity(0.6),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (val) {
                setState(() {
                  _searchQuery = val.trim().toLowerCase();
                });
              },
              style: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Search stories...',
                hintStyle: GoogleFonts.nunito(color: Colors.white.withOpacity(0.35)),
                prefixIcon: Icon(Icons.search, color: Colors.white.withOpacity(0.5)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
              ),
            ),
          ),
        ),
        Expanded(
          child: _isLoadingStories
              ? const Center(child: CircularProgressIndicator(color: Color(0xFF7C3AED)))
              : filteredStories.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('📚', style: TextStyle(fontSize: 48)),
                          const SizedBox(height: 12),
                          Text(
                            _searchQuery.isEmpty ? 'No stories saved yet.' : 'No matching stories.',
                            style: GoogleFonts.nunito(color: Colors.white.withOpacity(0.5), fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 20),
                      itemCount: filteredStories.length,
                      itemBuilder: (context, index) {
                        return BouncyListEntry(
                          index: index,
                          child: _buildStoryCard(filteredStories[index]),
                        );
                      },
                    ),
        )
      ],
    );
  }

  // ==========================================
  // TAB 3: CHILD PROFILE & PREFERENCES VIEW (High Fidelity Mock Redesign)
  // ==========================================
  Widget _buildProfileTab() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      padding: const EdgeInsets.only(left: 20, right: 20, top: 12, bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Fairytale Castle Gradient Banner Card
          Container(
            height: 180,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              image: const DecorationImage(
                image: AssetImage('assets/images/profile_banner_castle.png'),
                fit: BoxFit.cover,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C3AED).withOpacity(0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                )
              ],
            ),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF1E1B4B).withOpacity(0.85),
                    const Color(0xFF0F172A).withOpacity(0.4),
                  ],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
              ),
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  // Circular Cartoon Avatar with Photo Picker Overlay
                  Stack(
                    children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white.withOpacity(0.2), width: 4),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            )
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(48),
                          child: Image.asset(
                            _profileAvatarIndex == 1
                                ? 'assets/images/girl_avatar.png'
                                : _profileAvatarIndex == 2
                                    ? 'assets/images/dinasaur_avatar.png'
                                    : _profileAvatarIndex == 3
                                        ? 'assets/images/robot_avatar.png'
                                        : 'assets/images/boy_avatar.png',
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return const Center(child: Icon(Icons.face_rounded, size: 40));
                            },
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            color: Color(0xFF7C3AED),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))
                            ],
                          ),
                          child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 16),
                        ),
                      )
                    ],
                  ),
                  const SizedBox(width: 20),
                  
                  // Profile Tags & Name
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Child Name',
                          style: GoogleFonts.nunito(
                            fontSize: 13,
                            color: Colors.white.withOpacity(0.7),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _childData['name'] ?? 'Aarav',
                          style: GoogleFonts.baloo2(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF7C3AED).withOpacity(0.2),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF8B5CF6), width: 1.5),
                          ),
                          child: Text(
                            '$_profileAge Years',
                            style: GoogleFonts.baloo2(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFFA78BFA),
                            ),
                          ),
                        )
                      ],
                    ),
                  )
                ],
              ),
            ),
          ).animate().fade(duration: 300.ms).scale(begin: const Offset(0.95, 0.95)),

          const SizedBox(height: 28),

          // 2. Basic Information Section Title
          _buildSectionHeader(icon: Icons.person_rounded, label: 'Basic Information'),
          const SizedBox(height: 12),

          // Basic Info Cozy Dark Glass Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
              boxShadow: [
                BoxShadow(color: const Color(0xFF7C3AED).withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))
              ],
            ),
            child: Column(
              children: [
                // Child Name input row
                Row(
                  children: [
                    _buildPreferenceIconBg(Icons.face_rounded, const Color(0xFF7C3AED).withOpacity(0.2), const Color(0xFFA78BFA)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Child's Name",
                            style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                            ),
                            child: TextField(
                              controller: _settingsNameController,
                              style: GoogleFonts.nunito(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                              decoration: InputDecoration(
                                hintText: 'Enter name...',
                                hintStyle: GoogleFonts.nunito(fontSize: 14, color: Colors.white.withOpacity(0.35)),
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14.0),
                  child: Divider(height: 1, color: Colors.white.withOpacity(0.1)),
                ),

                // Age Counter Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        _buildPreferenceIconBg(Icons.cake_rounded, const Color(0xFF7C3AED).withOpacity(0.2), const Color(0xFFA78BFA)),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Age',
                              style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            Text(
                              '$_profileAge Years',
                              style: GoogleFonts.nunito(fontSize: 13, color: Colors.white.withOpacity(0.7), fontWeight: FontWeight.bold),
                            ),
                          ],
                        )
                      ],
                    ),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            if (_profileAge > 3) {
                              setState(() => _profileAge--);
                            }
                          },
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                            ),
                            child: const Icon(Icons.remove, color: Colors.white, size: 18),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          child: Text(
                            '$_profileAge',
                            style: GoogleFonts.baloo2(fontSize: 20, fontWeight: FontWeight.w800, color: const Color(0xFFA78BFA)),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            if (_profileAge < 12) {
                              setState(() => _profileAge++);
                            }
                          },
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                            ),
                            child: const Icon(Icons.add, color: Colors.white, size: 18),
                          ),
                        ),
                      ],
                    )
                  ],
                ),
                
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14.0),
                  child: Divider(height: 1, color: Colors.white.withOpacity(0.1)),
                ),

                // Gender Toggle Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        _buildPreferenceIconBg(Icons.wc_rounded, const Color(0xFF7C3AED).withOpacity(0.2), const Color(0xFFA78BFA)),
                        const SizedBox(width: 14),
                        Text(
                          'Gender',
                          style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        // Boy Pill Option
                        GestureDetector(
                          onTap: () => setState(() => _profileGender = 'Boy'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: _profileGender == 'Boy' ? const Color(0xFF7C3AED) : Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: _profileGender == 'Boy' ? const Color(0xFF8B5CF6) : Colors.white.withOpacity(0.12),
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.face_rounded, 
                                  size: 16, 
                                  color: _profileGender == 'Boy' ? Colors.white : const Color(0xFFA78BFA),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Boy',
                                  style: GoogleFonts.nunito(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: _profileGender == 'Boy' ? Colors.white : Colors.white.withOpacity(0.7),
                                  ),
                                )
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Girl Pill Option
                        GestureDetector(
                          onTap: () => setState(() => _profileGender = 'Girl'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: _profileGender == 'Girl' ? const Color(0xFF7C3AED) : Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: _profileGender == 'Girl' ? const Color(0xFF8B5CF6) : Colors.white.withOpacity(0.12),
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.face_3_rounded, 
                                  size: 16, 
                                  color: _profileGender == 'Girl' ? Colors.white : const Color(0xFFA78BFA),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Girl',
                                  style: GoogleFonts.nunito(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: _profileGender == 'Girl' ? Colors.white : Colors.white.withOpacity(0.7),
                                  ),
                                )
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),

          // 3. Preferences Section Title
          _buildSectionHeader(icon: Icons.favorite_rounded, label: 'Preferences'),
          const SizedBox(height: 12),

          // Preferences Cozy Dark Glass Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
              boxShadow: [
                BoxShadow(color: const Color(0xFF7C3AED).withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))
              ],
            ),
            child: Column(
              children: [
                // Favorite Genre Row
                _buildClickablePreferenceRow(
                  icon: Icons.book_rounded,
                  iconBg: const Color(0xFFECFDF5),
                  iconColor: const Color(0xFF10B981),
                  title: 'Favorite Genre',
                  subtitle: _profileGenre,
                  onTap: _showGenrePicker,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14.0),
                  child: Divider(height: 1, color: Colors.white.withOpacity(0.1)),
                ),
                // Favorite Themes Row
                _buildClickablePreferenceRow(
                  icon: Icons.star_rounded,
                  iconBg: const Color(0xFFFFF7ED),
                  iconColor: const Color(0xFFF59E0B),
                  title: 'Favorite Themes',
                  subtitle: _profileTheme,
                  onTap: _showThemesPicker,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14.0),
                  child: Divider(height: 1, color: Colors.white.withOpacity(0.1)),
                ),
                // Interests Row
                _buildClickablePreferenceRow(
                  icon: Icons.favorite_rounded,
                  iconBg: const Color(0xFFFDF2F8),
                  iconColor: const Color(0xFFEC4899),
                  title: 'Interests',
                  subtitle: _profileInterests,
                  onTap: _showInterestsPicker,
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),

          // 4. Reading Preferences Section Title
          _buildSectionHeader(icon: Icons.menu_book_rounded, label: 'Reading Preferences'),
          const SizedBox(height: 12),

          // Reading Preferences Cozy Dark Glass Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
              boxShadow: [
                BoxShadow(color: const Color(0xFF7C3AED).withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))
              ],
            ),
            child: Column(
              children: [
                // Reading Level Row
                _buildClickablePreferenceRow(
                  icon: Icons.font_download_rounded,
                  iconBg: const Color(0xFFEFF6FF),
                  iconColor: const Color(0xFF3B82F6),
                  title: 'Reading Level',
                  subtitle: _profileLevel,
                  onTap: _showLevelPicker,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14.0),
                  child: Divider(height: 1, color: Colors.white.withOpacity(0.1)),
                ),
                // Preferred Story Length Row
                _buildClickablePreferenceRow(
                  icon: Icons.access_time_rounded,
                  iconBg: const Color(0xFFFFF7ED),
                  iconColor: const Color(0xFFEA580C),
                  title: 'Preferred Story Length',
                  subtitle: _profileStoryLength,
                  onTap: _showLengthPicker,
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),

          // 5. Bottom Edit Action Card (Lavender tint)
          if (false) Container(
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFF7C3AED).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.edit_note_rounded, color: Color(0xFFA78BFA), size: 26),
              ),
              title: Text(
                'Edit Child Profile',
                style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              subtitle: Text(
                'Update your child\'s information and preferences.',
                style: GoogleFonts.nunito(fontSize: 12, color: Colors.white.withOpacity(0.7), fontWeight: FontWeight.bold),
              ),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFFA78BFA)),
              onTap: () {
                // Instantly flips to native Settings screen for editing child text fields
                setState(() => _currentIndex = 4);
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  // --- Profile Sheet Picker Modals (Overflow Proof with SafeAreas & Scrollable Lists) ---
  void _showGenrePicker() {
    final genres = ['Adventure', 'Fantasy', 'Fairy Tale', 'Sci-Fi', 'Mystery'];
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1B4B),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.only(topLeft: Radius.circular(32), topRight: Radius.circular(32))),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(left: 24, right: 24, top: 24, bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Pick Favorite Genre 📖', style: GoogleFonts.baloo2(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: genres.map((g) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(g, style: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.white.withOpacity(0.9))),
                        trailing: _profileGenre.contains(g) ? const Icon(Icons.check, color: Color(0xFFA78BFA)) : null,
                        onTap: () {
                          setState(() => _profileGenre = g);
                          Navigator.pop(context);
                        },
                      )).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showThemesPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1B4B),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.only(topLeft: Radius.circular(32), topRight: Radius.circular(32))),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(left: 24, right: 24, top: 24, bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Pick Favorite Theme 🦄', style: GoogleFonts.baloo2(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: _themesList.map((t) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(t, style: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.white.withOpacity(0.9))),
                        trailing: _profileTheme == t ? const Icon(Icons.check, color: Color(0xFFA78BFA)) : null,
                        onTap: () {
                          setState(() => _profileTheme = t);
                          Navigator.pop(context);
                        },
                      )).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showInterestsPicker() {
    final interests = ['Dragons', 'Space', 'Stories about heroes', 'Princesses', 'Animals'];
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1B4B),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.only(topLeft: Radius.circular(32), topRight: Radius.circular(32))),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(left: 24, right: 24, top: 24, bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Pick Interests ❤️', style: GoogleFonts.baloo2(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: interests.map((i) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(i, style: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.white.withOpacity(0.9))),
                        trailing: _profileInterests.contains(i) ? const Icon(Icons.check, color: Color(0xFFA78BFA)) : null,
                        onTap: () {
                          setState(() => _profileInterests = i);
                          Navigator.pop(context);
                        },
                      )).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showLevelPicker() {
    final levels = ['Beginner', 'Story Explorer', 'Advanced'];
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1B4B),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.only(topLeft: Radius.circular(32), topRight: Radius.circular(32))),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(left: 24, right: 24, top: 24, bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Pick Reading Level 🐣', style: GoogleFonts.baloo2(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: levels.map((l) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l, style: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.white.withOpacity(0.9))),
                        trailing: _profileLevel == l ? const Icon(Icons.check, color: Color(0xFFA78BFA)) : null,
                        onTap: () {
                          setState(() => _profileLevel = l);
                          Navigator.pop(context);
                        },
                      )).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showLengthPicker() {
    final lengths = ['Short (3–5 min)', 'Medium (5–10 min)', 'Long (10+ min)'];
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1B4B),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.only(topLeft: Radius.circular(32), topRight: Radius.circular(32))),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(left: 24, right: 24, top: 24, bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Pick Preferred Length ⏱️', style: GoogleFonts.baloo2(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: lengths.map((len) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(len, style: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.white.withOpacity(0.9))),
                        trailing: _profileStoryLength == len ? const Icon(Icons.check, color: Color(0xFFA78BFA)) : null,
                        onTap: () {
                          setState(() => _profileStoryLength = len);
                          Navigator.pop(context);
                        },
                      )).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // --- Widget helper for section headers (Basic Info, Preferences) ---
  Widget _buildSectionHeader({required IconData icon, required String label}) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFFA78BFA), size: 20),
        const SizedBox(width: 8),
        Text(
          label,
          style: GoogleFonts.baloo2(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        )
      ],
    );
  }

  // --- Widget helper for simple list item options inside white cards ---
  Widget _buildClickablePreferenceRow({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return BouncyButton(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10.0, horizontal: 12.0),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.02),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.05), width: 1),
        ),
        child: Row(
          children: [
            _buildPreferenceIconBg(icon, iconBg, iconColor),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.nunito(fontSize: 13, color: Colors.white.withOpacity(0.7), fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.white.withOpacity(0.7)),
          ],
        ),
      ),
    );
  }

  Widget _buildPreferenceIconBg(IconData icon, Color bg, Color itemColor) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: itemColor.withOpacity(0.15),
        shape: BoxShape.circle,
        border: Border.all(color: itemColor.withOpacity(0.4), width: 2),
        boxShadow: [
          BoxShadow(
            color: itemColor.withOpacity(0.3),
            blurRadius: 12,
            spreadRadius: 1,
          )
        ],
      ),
      child: Center(
        child: Icon(icon, color: itemColor, size: 22),
      ),
    );
  }

  void _showAvatarPickerBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF1E1B4B),
            borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 50,
                  height: 6,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Select Cartoon Avatar',
                textAlign: TextAlign.center,
                style: GoogleFonts.baloo2(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              Text(
                'Pick an avatar that matches your child best! 💜',
                textAlign: TextAlign.center,
                style: GoogleFonts.nunito(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.white.withOpacity(0.7),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(4, (index) {
                  final avatars = [
                    {'label': 'Boy', 'emoji': '👦', 'asset': 'assets/images/boy_avatar.png'},
                    {'label': 'Girl', 'emoji': '👧', 'asset': 'assets/images/girl_avatar.png'},
                    {'label': 'Dino', 'emoji': '🦖', 'asset': 'assets/images/dinasaur_avatar.png'},
                    {'label': 'Robot', 'emoji': '🤖', 'asset': 'assets/images/robot_avatar.png'},
                  ];
                  final avatar = avatars[index];
                  final isSelected = _profileAvatarIndex == index;
                  
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _profileAvatarIndex = index;
                      });
                      Navigator.pop(context);
                    },
                    child: Stack(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 70,
                          height: 70,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected ? const Color(0xFF7C3AED) : Colors.white.withOpacity(0.1),
                              width: isSelected ? 3 : 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: ClipOval(
                            child: Image.asset(
                              avatar['asset']!,
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => Text(
                                avatar['emoji']!,
                                style: const TextStyle(fontSize: 32),
                              ),
                            ),
                          ),
                        ),
                        if (isSelected)
                          Positioned(
                            top: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: Color(0xFF7C3AED),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.check, color: Colors.white, size: 10),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  // ==========================================
  // TAB 4: SETTINGS VIEW
  // ==========================================
  Widget _buildSettingsTab() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      padding: const EdgeInsets.only(left: 20, right: 20, top: 12, bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Fairytale Castle Gradient Banner Card
          Container(
            height: 180,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              image: const DecorationImage(
                image: AssetImage('assets/images/profile_banner_castle.png'),
                fit: BoxFit.cover,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C3AED).withOpacity(0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                )
              ],
            ),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF1E1B4B).withOpacity(0.85),
                    const Color(0xFF0F172A).withOpacity(0.4),
                  ],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
              ),
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  // Circular Cartoon Avatar with Photo Picker Overlay
                  GestureDetector(
                    onTap: _showAvatarPickerBottomSheet,
                    child: Stack(
                      children: [
                        Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white.withOpacity(0.2), width: 4),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.08),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              )
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(48),
                            child: Image.asset(
                              _profileAvatarIndex == 1
                                  ? 'assets/images/girl_avatar.png'
                                  : _profileAvatarIndex == 2
                                      ? 'assets/images/dinasaur_avatar.png'
                                      : _profileAvatarIndex == 3
                                          ? 'assets/images/robot_avatar.png'
                                          : 'assets/images/boy_avatar.png',
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) {
                                return const Center(child: Icon(Icons.face_rounded, size: 40));
                              },
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: const BoxDecoration(
                              color: Color(0xFF7C3AED),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))
                              ],
                            ),
                            child: const Icon(Icons.mode_edit_rounded, color: Colors.white, size: 16),
                          ),
                        )
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  
                  // Profile Tags & Name
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Child Profile Settings',
                          style: GoogleFonts.nunito(
                            fontSize: 13,
                            color: Colors.white.withOpacity(0.7),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _settingsNameController.text.isNotEmpty ? _settingsNameController.text : (_childData['name'] ?? 'Buddy'),
                          style: GoogleFonts.baloo2(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF7C3AED).withOpacity(0.2),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF8B5CF6), width: 1.5),
                          ),
                          child: Text(
                            '$_profileAge Years Old',
                            style: GoogleFonts.baloo2(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFFA78BFA),
                            ),
                          ),
                        )
                      ],
                    ),
                  )
                ],
              ),
            ),
          ).animate().fade(duration: 300.ms).scale(begin: const Offset(0.95, 0.95)),

          const SizedBox(height: 28),

          // 2. Basic Information Section Title
          _buildSectionHeader(icon: Icons.person_rounded, label: 'Basic Information'),
          const SizedBox(height: 12),

          // Basic Info Cozy Dark Glass Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(0.08),
                  Colors.white.withOpacity(0.02),
                ],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
              boxShadow: [
                BoxShadow(color: const Color(0xFF7C3AED).withOpacity(0.03), blurRadius: 16, offset: const Offset(0, 8))
              ],
            ),
            child: Column(
              children: [
                // Child Name input row
                Row(
                  children: [
                    _buildPreferenceIconBg(Icons.face_rounded, const Color(0xFF7C3AED).withOpacity(0.2), const Color(0xFFA78BFA)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Child's Name",
                            style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                            ),
                            child: TextField(
                              controller: _settingsNameController,
                              style: GoogleFonts.nunito(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                              onChanged: (text) {
                                setState(() {});
                              },
                              decoration: InputDecoration(
                                hintText: 'Enter name...',
                                hintStyle: GoogleFonts.nunito(fontSize: 14, color: Colors.white.withOpacity(0.35)),
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14.0),
                  child: Divider(height: 1, color: Colors.white.withOpacity(0.1)),
                ),

                // Age Counter Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        _buildPreferenceIconBg(Icons.cake_rounded, const Color(0xFF7C3AED).withOpacity(0.2), const Color(0xFFA78BFA)),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Age',
                              style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            Text(
                              '$_profileAge Years',
                              style: GoogleFonts.nunito(fontSize: 13, color: Colors.white.withOpacity(0.7), fontWeight: FontWeight.bold),
                            ),
                          ],
                        )
                      ],
                    ),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            if (_profileAge > 3) {
                              setState(() => _profileAge--);
                            }
                          },
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                            ),
                            child: const Icon(Icons.remove, color: Colors.white, size: 18),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          child: Text(
                            '$_profileAge',
                            style: GoogleFonts.baloo2(fontSize: 20, fontWeight: FontWeight.w800, color: const Color(0xFFA78BFA)),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            if (_profileAge < 12) {
                              setState(() => _profileAge++);
                            }
                          },
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                            ),
                            child: const Icon(Icons.add, color: Colors.white, size: 18),
                          ),
                        ),
                      ],
                    )
                  ],
                ),
                
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14.0),
                  child: Divider(height: 1, color: Colors.white.withOpacity(0.1)),
                ),

                // Gender Toggle Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        _buildPreferenceIconBg(Icons.wc_rounded, const Color(0xFF7C3AED).withOpacity(0.2), const Color(0xFFA78BFA)),
                        const SizedBox(width: 14),
                        Text(
                          'Gender',
                          style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        // Boy Pill Option
                        GestureDetector(
                          onTap: () => setState(() => _profileGender = 'Boy'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: _profileGender == 'Boy' ? const Color(0xFF7C3AED) : Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: _profileGender == 'Boy' ? const Color(0xFF8B5CF6) : Colors.white.withOpacity(0.12),
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.face_rounded, 
                                  size: 16, 
                                  color: _profileGender == 'Boy' ? Colors.white : const Color(0xFFA78BFA),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Boy',
                                  style: GoogleFonts.nunito(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: _profileGender == 'Boy' ? Colors.white : Colors.white.withOpacity(0.7),
                                  ),
                                )
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Girl Pill Option
                        GestureDetector(
                          onTap: () => setState(() => _profileGender = 'Girl'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: _profileGender == 'Girl' ? const Color(0xFF7C3AED) : Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: _profileGender == 'Girl' ? const Color(0xFF8B5CF6) : Colors.white.withOpacity(0.12),
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.face_3_rounded, 
                                  size: 16, 
                                  color: _profileGender == 'Girl' ? Colors.white : const Color(0xFFA78BFA),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Girl',
                                  style: GoogleFonts.nunito(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: _profileGender == 'Girl' ? Colors.white : Colors.white.withOpacity(0.7),
                                  ),
                                )
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),

          // 3. Preferences Section Title
          _buildSectionHeader(icon: Icons.favorite_rounded, label: 'Preferences'),
          const SizedBox(height: 12),

          // Preferences Cozy Dark Glass Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(0.08),
                  Colors.white.withOpacity(0.02),
                ],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
              boxShadow: [
                BoxShadow(color: const Color(0xFF7C3AED).withOpacity(0.03), blurRadius: 16, offset: const Offset(0, 8))
              ],
            ),
            child: Column(
              children: [
                // Favorite Genre Row
                _buildClickablePreferenceRow(
                  icon: Icons.book_rounded,
                  iconBg: const Color(0xFFECFDF5),
                  iconColor: const Color(0xFF10B981),
                  title: 'Favorite Genre',
                  subtitle: _profileGenre,
                  onTap: _showGenrePicker,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14.0),
                  child: Divider(height: 1, color: Colors.white.withOpacity(0.1)),
                ),
                // Favorite Themes Row
                _buildClickablePreferenceRow(
                  icon: Icons.star_rounded,
                  iconBg: const Color(0xFFFFF7ED),
                  iconColor: const Color(0xFFF59E0B),
                  title: 'Favorite Themes',
                  subtitle: _profileTheme,
                  onTap: _showThemesPicker,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14.0),
                  child: Divider(height: 1, color: Colors.white.withOpacity(0.1)),
                ),
                // Interests Row
                _buildClickablePreferenceRow(
                  icon: Icons.favorite_rounded,
                  iconBg: const Color(0xFFFDF2F8),
                  iconColor: const Color(0xFFEC4899),
                  title: 'Interests',
                  subtitle: _profileInterests,
                  onTap: _showInterestsPicker,
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),

          // 4. Reading Preferences Section Title
          _buildSectionHeader(icon: Icons.menu_book_rounded, label: 'Reading Preferences'),
          const SizedBox(height: 12),

          // Reading Preferences Cozy Dark Glass Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(0.08),
                  Colors.white.withOpacity(0.02),
                ],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
              boxShadow: [
                BoxShadow(color: const Color(0xFF7C3AED).withOpacity(0.03), blurRadius: 16, offset: const Offset(0, 8))
              ],
            ),
            child: Column(
              children: [
                // Reading Level Row
                _buildClickablePreferenceRow(
                  icon: Icons.font_download_rounded,
                  iconBg: const Color(0xFFEFF6FF),
                  iconColor: const Color(0xFF3B82F6),
                  title: 'Reading Level',
                  subtitle: _profileLevel,
                  onTap: _showLevelPicker,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14.0),
                  child: Divider(height: 1, color: Colors.white.withOpacity(0.1)),
                ),
                // Preferred Story Length Row
                _buildClickablePreferenceRow(
                  icon: Icons.access_time_rounded,
                  iconBg: const Color(0xFFFFF7ED),
                  iconColor: const Color(0xFFEA580C),
                  title: 'Preferred Story Length',
                  subtitle: _profileStoryLength,
                  onTap: _showLengthPicker,
                ),
              ],
            ),
          ),

          const SizedBox(height: 36),

          // Save Changes button wrapped in BouncyButton
          Center(
            child: SizedBox(
              width: 260,
              child: BouncyButton(
                onTap: _isSavingSettings ? null : _saveProfileSettings,
                child: Container(
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF7C3AED), Color(0xFFEC4899)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFEC4899).withOpacity(0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 6),
                      )
                    ],
                  ),
                  alignment: Alignment.center,
                  child: _isSavingSettings
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              'Save Changes',
                              style: GoogleFonts.baloo2(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
          
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 24),

          // Logout Button
          Center(
            child: SizedBox(
              width: 260,
              child: BouncyButton(
                onTap: _signOut,
                child: Container(
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.redAccent.withOpacity(0.15),
                        Colors.redAccent.withOpacity(0.03),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.redAccent.withOpacity(0.5), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.redAccent.withOpacity(0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      )
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.logout_rounded, color: Colors.redAccent),
                      const SizedBox(width: 8),
                      Text(
                        'Logout Account',
                        style: GoogleFonts.baloo2(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.redAccent),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  // --- Dynamic Header Builder ---
  Widget _buildTopBar() {
    final isSettings = _currentIndex == 3;
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 28),
                  onPressed: () {
                    Scaffold.of(context).openDrawer();
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSettings ? 'Child\'s Settings ⚙️' : 'Hello, Parent! 👋',
                        style: GoogleFonts.baloo2(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.1,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        isSettings ? 'Configure and save preferences' : "Let's create magical stories today ✨",
                        style: GoogleFonts.nunito(
                          fontSize: 13,
                          color: Colors.white.withOpacity(0.7),
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            children: [
              // Notification bell with red dot badge
              Stack(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.06),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF7C3AED).withOpacity(0.1),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        )
                      ],
                    ),
                    child: const Icon(Icons.notifications_none_rounded, color: Colors.white, size: 26),
                  ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Color(0xFFEC4899), // Cozy pink/red badge
                        shape: BoxShape.circle,
                      ),
                      child: const Text(
                        '3',
                        style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                      ),
                    ),
                  )
                ],
              ),
              const SizedBox(width: 12),
              // Profile avatar icon
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.06),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF7C3AED).withOpacity(0.1),
                      blurRadius: 6,
                    )
                  ],
                ),
                child: ClipOval(
                  child: Image.asset(
                    _profileAvatarIndex == 1
                        ? 'assets/images/girl_avatar.png'
                        : _profileAvatarIndex == 2
                            ? 'assets/images/dinasaur_avatar.png'
                            : _profileAvatarIndex == 3
                                ? 'assets/images/robot_avatar.png'
                                : 'assets/images/boy_avatar.png',
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => const Icon(Icons.person_rounded, color: Colors.white, size: 26),
                  ),
                ),
              ),
            ],
          )
        ],
      ),
    );
  }

  // --- Bottom Navigation Tab Item Builder ---
  BottomNavigationBarItem _buildNavItem({
    required IconData icon,
    required String label,
    required int index,
  }) {
    final isSelected = _currentIndex == index;
    final childTheme = ChildAppTheme.getTheme(appThemeNotifier.value);
    return BottomNavigationBarItem(
      icon: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? childTheme.primaryColor.withOpacity(0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: isSelected 
              ? Border.all(color: childTheme.primaryColor, width: 1.5)
              : Border.all(color: Colors.transparent, width: 1.5),
        ),
        child: Icon(
          icon,
          color: isSelected ? childTheme.accentColor : Colors.white.withOpacity(0.35),
          size: 24,
        ),
      ),
      label: label,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appThemeNotifier,
      builder: (context, currentThemeName, _) {
        final childTheme = ChildAppTheme.getTheme(currentThemeName);

        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: childTheme.bgGradientColors,
            ),
          ),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            drawer: Drawer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [childTheme.bgGradientColors[0], childTheme.bgGradientColors[1]],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DrawerHeader(
                      decoration: BoxDecoration(color: childTheme.primaryColor.withOpacity(0.15)),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircleAvatar(
                            radius: 32,
                            backgroundColor: childTheme.primaryColor.withOpacity(0.2),
                            child: Text(childTheme.customEmoji, style: const TextStyle(fontSize: 28)),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _childData['name'] ?? 'Buddy',
                            style: GoogleFonts.baloo2(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          Text(
                            'Reading Profile',
                            style: GoogleFonts.nunito(fontSize: 13, color: Colors.white70),
                          )
                        ],
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.home_rounded, color: Colors.white70),
                      title: Text('Home Dashboard', style: GoogleFonts.baloo2(color: Colors.white, fontSize: 16)),
                      onTap: () {
                        Navigator.pop(context);
                        setState(() => _currentIndex = 0);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.auto_awesome, color: Colors.white70),
                      title: Text('Create AI Story', style: GoogleFonts.baloo2(color: Colors.white, fontSize: 16)),
                      onTap: () {
                        Navigator.pop(context);
                        setState(() => _currentIndex = 1);
                      },
                    ),
                    const Spacer(),
                    const Divider(color: Colors.white24),
                    ListTile(
                      leading: const Icon(Icons.logout, color: Colors.redAccent),
                      title: Text('Sign Out', style: GoogleFonts.baloo2(color: Colors.redAccent, fontSize: 16, fontWeight: FontWeight.bold)),
                      onTap: _signOut,
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
            body: Stack(
              children: [
                DynamicParticleField(themeName: currentThemeName),
                SafeArea(
                  child: Column(
                    children: [
                      _buildTopBar(),
                      Expanded(child: _buildBody()),
                    ],
                  ),
                ),
              ],
            ),
            bottomNavigationBar: Container(
              decoration: BoxDecoration(
                color: childTheme.bgGradientColors.first.withOpacity(0.95),
                border: Border(
                  top: BorderSide(
                    color: Colors.white.withOpacity(0.12),
                    width: 1.5,
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: childTheme.primaryColor.withOpacity(0.1),
                    blurRadius: 20,
                    offset: const Offset(0, -4),
                  )
                ],
              ),
              child: BottomNavigationBar(
                currentIndex: _currentIndex,
                onTap: (index) {
                  setState(() {
                    _currentIndex = index;
                  });
                },
                backgroundColor: Colors.transparent,
                type: BottomNavigationBarType.fixed,
                selectedItemColor: childTheme.accentColor,
                unselectedItemColor: Colors.white.withOpacity(0.35),
                showSelectedLabels: true,
                showUnselectedLabels: true,
                selectedLabelStyle: GoogleFonts.nunito(
                  fontSize: 12, 
                  fontWeight: FontWeight.w800, 
                  color: childTheme.accentColor,
                ),
                unselectedLabelStyle: GoogleFonts.nunito(
                  fontSize: 12, 
                  fontWeight: FontWeight.bold, 
                  color: Colors.white.withOpacity(0.35),
                ),
                items: [
                  _buildNavItem(icon: Icons.home_rounded, label: 'Home', index: 0),
                  _buildNavItem(icon: Icons.edit_rounded, label: 'Create', index: 1),
                  _buildNavItem(icon: Icons.menu_book_rounded, label: 'Library', index: 2),
                  _buildNavItem(icon: Icons.settings_rounded, label: 'Settings', index: 3),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
