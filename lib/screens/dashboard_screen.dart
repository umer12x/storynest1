import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:http/http.dart' as http;
import 'story_view_screen.dart';
import 'story_mode_screen.dart';
import 'book_transition_screen.dart';
import 'login_screen.dart';
import 'child_setup_screen.dart';
import 'account_status_screen.dart';
import '../services/account_status_storage.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/book_opening_animation.dart';
import '../widgets/icons8_animated_icon.dart';
import 'package:lottie/lottie.dart';
import '../widgets/custom_toast.dart';
import '../widgets/prompt_safety_warning_dialog.dart';
import '../widgets/web_responsive_wrapper.dart';
import '../theme/child_theme.dart';
import '../utils/api_config.dart';
import '../utils/recent_stories_storage.dart';
import '../utils/local_story_cache.dart';
import '../utils/remember_me_storage.dart';
import '../utils/active_child_storage.dart';
import '../utils/user_preferences_storage.dart';
import '../services/flux_image_service.dart';
import '../services/story_cover_service.dart';
import '../services/azure_tts_service.dart';
import '../services/bg_music_service.dart';
import 'package:audioplayers/audioplayers.dart';
import '../data/predefined_stories.dart';
import '../data/interest_recommendations.dart';
import '../data/story_avatars.dart';
import '../services/agentic_story_generator.dart';
import '../services/story_recommendations_service.dart';
import '../services/story_progressive_loader.dart';

class DashboardScreen extends StatefulWidget {
  final Map<String, dynamic> childData;
  final Future<Map<String, dynamic>> Function(String prompt)? onGenerateStoryOverride;
  final Future<void> Function(String storyId)? onDeleteStoryOverride;
  final List<Map<String, dynamic>>? initialPastStories;
  final List<Map<String, dynamic>>? initialParentChildren;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic> input)? onAddChildOverride;
  final Future<void> Function(String childId)? onDeleteChildOverride;
  final Future<void> Function()? onDeactivateAccountOverride;
  final Future<void> Function()? onTerminateAccountOverride;
  final List<String>? initialPromptIdeas;

  const DashboardScreen({
    super.key,
    required this.childData,
    this.onGenerateStoryOverride,
    this.onDeleteStoryOverride,
    this.initialPastStories,
    this.initialParentChildren,
    this.onAddChildOverride,
    this.onDeleteChildOverride,
    this.onDeactivateAccountOverride,
    this.onTerminateAccountOverride,
    this.initialPromptIdeas,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  late Map<String, dynamic> _childData;
  List<Map<String, dynamic>> _parentChildren = [];
  final Map<String, int> _childAvatarIndices = {};
  List<Map<String, dynamic>> _pastStories = [];
  bool _isLoadingStories = false;
  int _currentIndex = 0;

  // Background Harmony Audio Player (Looping)
  final AudioPlayer _bgAudioPlayer = AudioPlayer();
  bool _isBgAudioPlaying = false;
  bool _isInStoryReader = false;
  bool _isMusicMutedByUser = false;

  // Search & Library Filter state
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _isSearchFocused = false;
  String _searchQuery = '';
  String _selectedHomeCategory = 'All';
  bool _hasPickedHomeCategory = false;
  final TextEditingController _librarySearchController = TextEditingController();
  String _librarySearchQuery = '';
  int _libraryFilterIndex = 0; // 0 = All, 1 = Favorites
  List<RecentPickedStory> _recentPickedEntries = [];
  bool _hasRecordedLivePick = false;

  // Favorite tracking
  final List<String> _favoriteStoryIds = [];

  // Create prompt state
  final TextEditingController _promptController = TextEditingController();
  bool _isGenerating = false;
  String? _generatingLabel;  // e.g. 'Painting images... (2/4) 🎨'
  List<String> _promptIdeas = [];
  bool _isLoadingPromptIdeas = false;
  int _recsRequestToken = 0;
  String _lastRecsSlotKey = StoryRecommendationsService.buildDailySlotKey(DateTime.now());
  Timer? _recsSlotCheckTimer;
  int _generationNonce = 0;
  final Set<int> _cancelledGenerationTokens = {};
  String? _activeGeneratingStoryId;

  bool _isSessionCancelled(int token) =>
      _cancelledGenerationTokens.contains(token) || _generationNonce != token;

  List<String> _getSelectedInterestList() {
    return _profileInterests
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && !e.toLowerCase().startsWith('avatar:'))
        .toList();
  }

  Future<void> _generateFreshRecommendations({bool forceRefresh = false}) async {
    final int reqToken = ++_recsRequestToken;
    final interests = _getSelectedInterestList();
    if (mounted) {
      setState(() {
        if (_promptIdeas.isEmpty || forceRefresh) {
          _isLoadingPromptIdeas = true;
        }
      });
    }

    final recommended = await StoryRecommendationsService.getRecommendationsForChild(
      childId: _currentChildId,
      interests: interests,
      favoriteGenre: _profileGenre,
      favoriteTheme: _profileTheme,
      readingLevel: _profileLevel,
      age: _profileAge,
      gender: _profileGender,
      count: 4,
      forceRefresh: forceRefresh,
    );

    if (!mounted || reqToken != _recsRequestToken) return;
    setState(() {
      _promptIdeas = recommended;
      _isLoadingPromptIdeas = false;
      _lastRecsSlotKey = StoryRecommendationsService.buildDailySlotKey(DateTime.now());
    });
  }

  void _checkDailyRecommendationsSlot() {
    final currentSlot = StoryRecommendationsService.buildDailySlotKey(DateTime.now());
    if (currentSlot != _lastRecsSlotKey) {
      _lastRecsSlotKey = currentSlot;
      _generateFreshRecommendations();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkDailyRecommendationsSlot();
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
  String _profileTheme = 'Dreamy Twilight';
  String _profileInterests = 'Dragons, Space, Stories about heroes';
  String _profileLevel = 'Beginner';
  String _profileStoryLength = 'Short (3–5 min)';
  String _profileNarratorVoice = 'Aria (Warm & Gentle)';
  int _profileAvatarIndex = 0;

  final List<int> _agesList = List.generate(10, (index) => index + 3);
  final List<String> _gendersList = ['Boy', 'Girl', 'Other'];
  final List<String> _themesList = [
    'Sunny Yellow',
    'Dreamy Twilight',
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
    _settingsNameController = TextEditingController();
    _seedChildDefaults(widget.childData);
    _parentChildren = (widget.initialParentChildren != null &&
            widget.initialParentChildren!.isNotEmpty)
        ? widget.initialParentChildren!
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : [Map<String, dynamic>.from(_childData)];
    for (final child in _parentChildren) {
      final cid = (child['id'] ?? '').toString();
      if (cid.isNotEmpty) {
        final rawAvatar = child['avatar_index'];
        if (rawAvatar is int) {
          _childAvatarIndices[cid] =
              rawAvatar.clamp(0, StoryAvatars.all.length - 1);
        }
      }
    }
    if (widget.initialPastStories != null) {
      _pastStories = List<Map<String, dynamic>>.from(widget.initialPastStories!);
    }
    if (widget.initialPromptIdeas != null && widget.initialPromptIdeas!.isNotEmpty) {
      _promptIdeas = List<String>.from(widget.initialPromptIdeas!);
    }

    WidgetsBinding.instance.addObserver(this);
    _recsSlotCheckTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) => _checkDailyRecommendationsSlot(),
    );

    _isInStoryReader = false;
    _isMusicMutedByUser = false;
    BgMusicService.register(
      _bgAudioPlayer,
      onStopped: () {
        _isInStoryReader = true;
        if (mounted) {
          setState(() => _isBgAudioPlaying = false);
        } else {
          _isBgAudioPlaying = false;
        }
      },
    );
    BgMusicService.allowResume();
    _loadRecentPickedStories();
    _loadCachedPastStories();
    _loadChildrenForParent();
    _loadLocalPreferencesAndStartMusic();
    _initializeProfileAndPreferences();
    _fetchPastStories();
    _searchFocusNode.addListener(() {
      if (mounted) {
        setState(() => _isSearchFocused = _searchFocusNode.hasFocus);
      }
    });
  }

  String _toDbReadingLevel(String uiOrDbLevel) {
    if (uiOrDbLevel == 'Beginner' || uiOrDbLevel == 'Little Reader') {
      return 'Little Reader';
    }
    if (uiOrDbLevel == 'Advanced' || uiOrDbLevel == 'Master Reader') {
      return 'Master Reader';
    }
    return 'Story Explorer';
  }

  String _toUiReadingLevel(String dbLevel) {
    if (dbLevel == 'Little Reader' || dbLevel == 'Beginner') {
      return 'Beginner';
    }
    if (dbLevel == 'Master Reader' || dbLevel == 'Advanced') {
      return 'Advanced';
    }
    return 'Story Explorer';
  }

  Future<void> _persistLocalPreferencesNow({bool? musicMuted}) async {
    final name = _settingsNameController.text.trim();
    final dbLevel = _toDbReadingLevel(_profileLevel);
    await UserPreferencesStorage.saveForChild(
      _currentChildId,
      ChildPreferences(
        name: name.isNotEmpty ? name : (_childData['name'] ?? '').toString(),
        age: _profileAge,
        gender: _profileGender,
        interests: _profileInterests,
        avatarIndex: _profileAvatarIndex,
        preferredStoryLength: _profileStoryLength,
        readingLevel: dbLevel,
        favoriteGenre: _profileGenre,
        favoriteTheme: _profileTheme,
        narratorVoice: _profileNarratorVoice,
        musicMuted: musicMuted ?? _isMusicMutedByUser,
      ),
    );
  }

  Future<void> _loadLocalPreferencesAndStartMusic() async {
    await _applyLocalPreferences();
    if (mounted) {
      _startBgHarmonyMusic();
    }
  }

  Future<void> _applyLocalPreferences() async {
    try {
      final local = await UserPreferencesStorage.loadForChild(_currentChildId);
      if (!mounted) return;
      setState(() {
        if (local != null) {
          if (local.name != null && local.name!.isNotEmpty) {
            _childData['name'] = local.name;
            _settingsNameController.text = local.name!;
          }
          if (local.age != null && _agesList.contains(local.age)) {
            _profileAge = local.age!;
            _settingsAge = local.age!;
            _childData['age'] = local.age!;
          }
          if (local.gender != null && _gendersList.contains(local.gender)) {
            _profileGender = local.gender!;
            _settingsGender = local.gender!;
            _childData['gender'] = local.gender!;
          }
          if (local.favoriteGenre != null && local.favoriteGenre!.isNotEmpty) {
            _profileGenre = local.favoriteGenre!;
          }
          if (local.favoriteTheme != null && local.favoriteTheme!.isNotEmpty) {
            _profileTheme = local.favoriteTheme!;
            appThemeNotifier.value = _profileTheme;
            _settingsTheme = _themesList.contains(_profileTheme) ? _profileTheme : _themesList.first;
          }
          if (local.interests != null && local.interests!.isNotEmpty) {
            final stripped = ActiveChildStorage.stripAvatarPrefix(local.interests);
            _profileInterests = stripped.isNotEmpty ? stripped : local.interests!;
          }
          if (local.avatarIndex != null) {
            _profileAvatarIndex = local.avatarIndex!.clamp(0, StoryAvatars.all.length - 1);
            if (_currentChildId.isNotEmpty) {
              _childAvatarIndices[_currentChildId] = _profileAvatarIndex;
            }
          }
          if (local.readingLevel != null && local.readingLevel!.isNotEmpty) {
            final dbLvl = _toDbReadingLevel(local.readingLevel!);
            _settingsLevel = _levelsList.contains(dbLvl) ? dbLvl : _levelsList.first;
            _profileLevel = _toUiReadingLevel(dbLvl);
          }
          if (local.preferredStoryLength != null && local.preferredStoryLength!.isNotEmpty) {
            _profileStoryLength = local.preferredStoryLength!;
          }
          if (local.narratorVoice != null &&
              AzureTtsService.narratorVoiceOptions.contains(local.narratorVoice)) {
            _profileNarratorVoice = local.narratorVoice!;
            AzureTtsService.selectedNarratorVoiceNotifier.value = _profileNarratorVoice;
          }
        }
      });
      if (local != null) {
        _generateFreshRecommendations();
      }
    } catch (e) {
      debugPrint('Error applying local preferences: $e');
    }
  }

  void _seedChildDefaults(Map<String, dynamic> childData) {
    _childData = Map<String, dynamic>.from(childData);
    _settingsNameController.text = (_childData['name'] ?? '').toString();
    final rawAge = _childData['age'];
    final int? parsedAge = rawAge is int ? rawAge : int.tryParse('$rawAge');
    _profileAge =
        (parsedAge != null && _agesList.contains(parsedAge)) ? parsedAge : 8;
    final rawGender = (_childData['gender'] ?? 'Boy').toString();
    _profileGender = _gendersList.contains(rawGender) ? rawGender : 'Boy';
    _settingsAge = _profileAge;
    _settingsGender = _profileGender;
    _profileGenre = 'Adventure, Fantasy';
    _profileTheme = 'Dreamy Twilight';
    _profileInterests = 'Dragons, Space, Stories about heroes';
    _profileLevel = 'Beginner';
    _profileStoryLength = 'Short (3–5 min)';
    _profileNarratorVoice = AzureTtsService.narratorVoiceOptions.first;
    final rawAvatar = _childData['avatar_index'];
    final cid = _currentChildId;
    if (rawAvatar is int) {
      _profileAvatarIndex = rawAvatar.clamp(0, StoryAvatars.all.length - 1);
    } else if (cid.isNotEmpty && _childAvatarIndices.containsKey(cid)) {
      _profileAvatarIndex =
          _childAvatarIndices[cid]!.clamp(0, StoryAvatars.all.length - 1);
    } else {
      _profileAvatarIndex = 0;
    }
    _settingsTheme = _themesList.first;
    _settingsLevel = _levelsList.first;
  }

  void _syncActiveChildLocally({
    String? name,
    int? age,
    String? gender,
    int? avatarIndex,
  }) {
    if (name != null && name.isNotEmpty) _childData['name'] = name;
    if (age != null) _childData['age'] = age;
    if (gender != null) _childData['gender'] = gender;
    final activeId = _currentChildId;
    if (avatarIndex != null && activeId.isNotEmpty) {
      _childAvatarIndices[activeId] =
          avatarIndex.clamp(0, StoryAvatars.all.length - 1);
    }
    if (activeId.isEmpty) return;
    final idx = _parentChildren
        .indexWhere((c) => (c['id'] ?? '').toString() == activeId);
    final updated = Map<String, dynamic>.from(_childData);
    if (idx >= 0) {
      _parentChildren[idx] = updated;
    } else {
      _parentChildren.add(updated);
    }
  }

  Future<void> _loadChildrenForParent() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      final children = await ActiveChildStorage.fetchChildrenForParent(user.id);
      if (children.isEmpty) return;
      final ids = children
          .map((c) => (c['id'] ?? '').toString())
          .where((id) => id.isNotEmpty)
          .toList();
      final avatars = await ActiveChildStorage.fetchAvatarIndicesForChildren(ids);
      if (!mounted) return;
      setState(() {
        _parentChildren = children;
        _childAvatarIndices.addAll(avatars);
        if (_childAvatarIndices.containsKey(_currentChildId)) {
          _profileAvatarIndex = _childAvatarIndices[_currentChildId]!
              .clamp(0, StoryAvatars.all.length - 1);
        }
      });
    } catch (e) {
      debugPrint('Error loading parent children: $e');
    }
  }

  Future<void> _switchActiveChild(Map<String, dynamic> targetChild) async {
    final targetId = (targetChild['id'] ?? '').toString();
    if (targetId.isEmpty || targetId == _currentChildId) return;
    if (_isGenerating) {
      CustomToast.showWarning(
        context,
        'Please wait a moment or pause the active story before switching children.',
      );
      return;
    }

    _autoSaveTimer?.cancel();
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        await ActiveChildStorage.saveActiveChild(user.id, targetChild);
      }
    } catch (_) {}

    setState(() {
      _seedChildDefaults(targetChild);
      _pastStories = [];
      _recentPickedEntries = [];
      _favoriteStoryIds.clear();
      _hasRecordedLivePick = false;
      _selectedHomeCategory = 'All';
      _hasPickedHomeCategory = false;
      _searchController.clear();
      _searchQuery = '';
      _librarySearchController.clear();
      _librarySearchQuery = '';
      _syncActiveChildLocally();
    });

    _generateFreshRecommendations();
    _loadRecentPickedStories();
    _loadCachedPastStories();
    _applyLocalPreferences();
    _initializeProfileAndPreferences();
    _fetchPastStories();

    if (mounted) {
      CustomToast.showSuccess(
        context,
        'Now reading as ${(targetChild['name'] ?? 'your child').toString()}!',
      );
    }
  }

  Future<bool> _confirmDeleteChild(Map<String, dynamic> targetChild) async {
    final targetId = (targetChild['id'] ?? '').toString();
    final targetName = (targetChild['name'] ?? 'this child').toString();
    final bool isLastChild = _parentChildren.length <= 1;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 380),
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: const Color(0xFFFECDD3),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFE11D48).withValues(alpha: 0.16),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFFE4E6), Color(0xFFFEF2F2)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFFDA4AF),
                          width: 1.5,
                        ),
                      ),
                      child: _buildIcons8Icon(
                        'assets/images/icons8-remove-child-96.png',
                        fallbackIcon: Icons.person_remove_rounded,
                        fallbackColor: const Color(0xFFE11D48),
                        size: 38,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Remove $targetName?',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.baloo2(
                      color: const Color(0xFF1E1038),
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isLastChild
                        ? 'This will remove $targetName\'s child profile, preferences, and saved stories, and take you to create a new child profile.'
                        : 'This will remove $targetName\'s child profile, preferences, and saved stories from this parent account.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFF475569),
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFECDD3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          color: Color(0xFFE11D48),
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'This action cannot be undone.',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF9F1239),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(dialogCtx, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF475569),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              'Cancel',
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFE11D48),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () => Navigator.pop(dialogCtx, true),
                            child: Text(
                              'Remove',
                              style: GoogleFonts.baloo2(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (confirmed != true || !mounted) return false;

    try {
      if (widget.onDeleteChildOverride != null) {
        await widget.onDeleteChildOverride!(targetId);
      } else {
        await ActiveChildStorage.deleteChildProfile(targetId);
        try {
          final client = Supabase.instance.client;
          final userEmail = (client.auth.currentUser?.email ?? 'Parent').trim();
          await client.from('admin_incidents').insert({
            'stage': 'Child Profile Removed',
            'severity': 'info',
            'title': 'Child Profile Removed',
            'message': '$userEmail removed child profile "$targetName".',
            'suggestion': '',
            'acknowledged': false,
          });
        } catch (_) {}
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showError(
          context,
          'Could not remove profile: ${CustomToast.friendlyError(e)}',
        );
      }
      return false;
    }

    if (!mounted) return false;
    final wasActive = targetId == _currentChildId;
    setState(() {
      _parentChildren.removeWhere((c) => (c['id'] ?? '').toString() == targetId);
      _childAvatarIndices.remove(targetId);
    });

    if (widget.onDeleteChildOverride == null) {
      RecentStoriesStorage.save(targetId, const []).then((_) {}, onError: (_) {});
    }

    if (_parentChildren.isEmpty) {
      try {
        final user = Supabase.instance.client.auth.currentUser;
        if (user != null) {
          await ActiveChildStorage.clearActiveChild(user.id);
        }
      } catch (_) {}
      if (mounted) {
        CustomToast.showSuccess(context, "$targetName's child profile has been removed.");
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const ChildSetupScreen()),
          (route) => false,
        );
      }
      return true;
    }

    if (wasActive && _parentChildren.isNotEmpty) {
      await _switchActiveChild(_parentChildren.first);
    }
    if (mounted) {
      CustomToast.showSuccess(context, 'Removed $targetName\'s profile.');
    }
    return true;
  }

  Future<void> _showRemoveChildBottomSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF2E0836),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE11D48).withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFFB7185).withValues(alpha: 0.45),
                            ),
                          ),
                          padding: const EdgeInsets.all(8),
                          child: _buildIcons8Icon(
                            'assets/images/icons8-remove-child-96.png',
                            fallbackIcon: Icons.person_remove_rounded,
                            fallbackColor: const Color(0xFFFB7185),
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Remove Child Profile',
                                style: GoogleFonts.baloo2(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  height: 1.1,
                                ),
                              ),
                              Text(
                                'Tap a child profile below to permanently remove it.',
                                style: GoogleFonts.nunito(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha: 0.72),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(sheetCtx).size.height * 0.55,
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const BouncingScrollPhysics(),
                        itemCount: _parentChildren.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final child = _parentChildren[idx];
                          final cid = (child['id'] ?? '').toString();
                          final isActive = cid == _currentChildId;
                          final name = (child['name'] ?? 'Buddy').toString();
                          final age = isActive ? _profileAge : (child['age'] ?? 7);
                          final gender = isActive ? _profileGender : (child['gender'] ?? 'Boy');
                          final avatarIdx = isActive
                              ? _profileAvatarIndex
                              : (_childAvatarIndices[cid] ?? 0)
                                  .clamp(0, StoryAvatars.all.length - 1);

                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              children: [
                                StoryAvatars.buildCircle(index: avatarIdx, size: 42),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.baloo2(
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                          height: 1.15,
                                        ),
                                      ),
                                      Text(
                                        '$age yrs • $gender${isActive ? ' • Active' : ''}',
                                        style: GoogleFonts.nunito(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: isActive
                                              ? const Color(0xFFFDE047)
                                              : Colors.white.withValues(alpha: 0.72),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                BouncyButton(
                                  key: ValueKey('remove_sheet_child_btn_$cid'),
                                  onTap: () async {
                                    Navigator.pop(sheetCtx);
                                    await _confirmDeleteChild(child);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE11D48).withValues(alpha: 0.22),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: const Color(0xFFFB7185).withValues(alpha: 0.65),
                                        width: 1.2,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _buildIcons8Icon(
                                          'assets/images/icons8-remove-child-96.png',
                                          fallbackIcon: Icons.delete_outline_rounded,
                                          fallbackColor: Colors.white,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          'Remove',
                                          style: GoogleFonts.baloo2(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmDeactivateAccount() async {
    bool isProcessing = false;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 400),
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2E0836), Color(0xFF1F0A30)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.50),
                      blurRadius: 28,
                      offset: const Offset(0, 14),
                    ),
                    BoxShadow(
                      color: const Color(0xFF38BDF8).withValues(alpha: 0.14),
                      blurRadius: 20,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  const Color(0xFF38BDF8).withValues(alpha: 0.25),
                                  const Color(0xFF0284C7).withValues(alpha: 0.14),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFF7DD3FC).withValues(alpha: 0.45),
                                width: 1.2,
                              ),
                            ),
                            child: _buildIcons8Icon(
                              'assets/images/icons8-status-paused-96.png',
                              fallbackIcon: Icons.pause_circle_outline_rounded,
                              fallbackColor: const Color(0xFF7DD3FC),
                              size: 30,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Deactivate Account?',
                                  style: GoogleFonts.baloo2(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 22,
                                    height: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Safe pause • Keep all stories',
                                  style: GoogleFonts.nunito(
                                    color: const Color(0xFF7DD3FC),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: isProcessing ? null : () => Navigator.pop(dialogCtx, false),
                            icon: Icon(
                              Icons.close_rounded,
                              color: Colors.white.withValues(alpha: 0.72),
                            ),
                            tooltip: 'Close',
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Your parent account will be paused right away. Your children\'s profiles, preferences, and saved stories stay completely safe until you return.',
                        style: GoogleFonts.nunito(
                          color: Colors.white.withValues(alpha: 0.84),
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: const Color(0xFF38BDF8).withValues(alpha: 0.30),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                _buildIcons8Icon(
                                  'assets/images/icons8-status-shield-96.png',
                                  fallbackIcon: Icons.shield_outlined,
                                  fallbackColor: const Color(0xFF34D399),
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Nothing is deleted — all profiles & stories stay protected',
                                    style: GoogleFonts.nunito(
                                      color: Colors.white.withValues(alpha: 0.92),
                                      fontSize: 12.6,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Container(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                            Row(
                              children: [
                                _buildIcons8Icon(
                                  'assets/images/icons8-status-cloud-96.png',
                                  fallbackIcon: Icons.all_inclusive_rounded,
                                  fallbackColor: const Color(0xFF7DD3FC),
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'No deadline or auto-deletion — stay paused as long as needed',
                                    style: GoogleFonts.nunito(
                                      color: Colors.white.withValues(alpha: 0.92),
                                      fontSize: 12.6,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Container(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                            Row(
                              children: [
                                _buildIcons8Icon(
                                  'assets/images/icons8-status-play-96.png',
                                  fallbackIcon: Icons.restart_alt_rounded,
                                  fallbackColor: const Color(0xFFFDE047),
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Reactivate anytime in one tap from the paused screen',
                                    style: GoogleFonts.nunito(
                                      color: Colors.white.withValues(alpha: 0.92),
                                      fontSize: 12.6,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 46,
                              child: OutlinedButton(
                                onPressed: isProcessing ? null : () => Navigator.pop(dialogCtx, false),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white.withValues(alpha: 0.88),
                                  backgroundColor: Colors.white.withValues(alpha: 0.06),
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.22),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: Text(
                                  'Cancel',
                                  style: GoogleFonts.nunito(fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SizedBox(
                              height: 46,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0284C7),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: isProcessing
                                    ? null
                                    : () {
                                        setDialogState(() => isProcessing = true);
                                        Navigator.pop(dialogCtx, true);
                                      },
                                child: Text(
                                  'Deactivate',
                                  style: GoogleFonts.baloo2(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      String accountEmail = 'Parent Account';
      String? accountUserId;
      final nowUtc = DateTime.now().toUtc();

      if (widget.onDeactivateAccountOverride != null) {
        await widget.onDeactivateAccountOverride!();
      } else {
        final client = Supabase.instance.client;
        final user = client.auth.currentUser;
        accountUserId = user?.id;
        if (user?.email != null && user!.email!.trim().isNotEmpty) {
          accountEmail = user.email!.trim();
        }
        await client.rpc('deactivate_my_account');
        if (user != null) {
          try {
            await ActiveChildStorage.clearActiveChild(user.id);
          } catch (_) {}
        }
      }

      await AccountStatusStorage.save(
        SavedAccountStatus(
          mode: AccountStatusMode.deactivated,
          email: accountEmail,
          userId: accountUserId,
          requestedAt: nowUtc,
        ),
      );

      if (mounted) {
        CustomToast.showInfo(
          context,
          'Your account is paused safely — reactivate anytime or switch accounts.',
        );
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (context) => AccountStatusScreen(
              mode: AccountStatusMode.deactivated,
              email: accountEmail,
              userId: accountUserId,
              requestedAt: nowUtc,
            ),
          ),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showError(
          context,
          'Could not deactivate account: ${CustomToast.friendlyError(e)}',
        );
      }
    }
  }

  Future<void> _confirmTerminateAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (_) => const _TerminateAccountDialog(),
    );

    if (confirmed != true || !mounted) return;

    try {
      String accountEmail = 'Parent Account';
      String? accountUserId;
      DateTime requestedAt = DateTime.now().toUtc();
      DateTime scheduledFor = requestedAt.add(
        const Duration(days: AccountStatusStorage.defaultGraceDays),
      );

      if (widget.onTerminateAccountOverride != null) {
        await widget.onTerminateAccountOverride!();
      } else {
        final client = Supabase.instance.client;
        final user = client.auth.currentUser;
        accountUserId = user?.id;
        if (user?.email != null && user!.email!.trim().isNotEmpty) {
          accountEmail = user.email!.trim();
        }
        final res = await client.functions.invoke(
          'terminate-account',
          body: {'action': 'schedule'},
        );
        if (res.status != 200) {
          throw Exception('Server returned status ${res.status}');
        }
        if (res.data is Map) {
          final map = Map<String, dynamic>.from(res.data as Map);
          final parsedReq = map['deletion_requested_at'] != null
              ? DateTime.tryParse(map['deletion_requested_at'].toString())?.toUtc()
              : null;
          final parsedSched = map['deletion_scheduled_for'] != null
              ? DateTime.tryParse(map['deletion_scheduled_for'].toString())?.toUtc()
              : null;
          if (parsedReq != null) requestedAt = parsedReq;
          if (parsedSched != null) scheduledFor = parsedSched;
        }
        if (user != null) {
          try {
            await ActiveChildStorage.clearActiveChild(user.id);
          } catch (_) {}
        }
      }

      await AccountStatusStorage.save(
        SavedAccountStatus(
          mode: AccountStatusMode.terminatedPending,
          email: accountEmail,
          userId: accountUserId,
          requestedAt: requestedAt,
          scheduledFor: scheduledFor,
        ),
      );

      if (mounted) {
        CustomToast.showSuccess(
          context,
          'Your account is scheduled for permanent deletion in 7 days. You can restore it anytime before then.',
        );
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (context) => AccountStatusScreen(
              mode: AccountStatusMode.terminatedPending,
              email: accountEmail,
              userId: accountUserId,
              requestedAt: requestedAt,
              scheduledFor: scheduledFor,
            ),
          ),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showError(
          context,
          'Could not terminate account: ${CustomToast.friendlyError(e)}',
        );
      }
    }
  }

  Future<void> _startBgHarmonyMusic() async {
    if (!mounted || _isInStoryReader || _isMusicMutedByUser || BgMusicService.isSuppressed) {
      return;
    }
    try {
      try {
        await _bgAudioPlayer.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              isSpeakerphoneOn: false,
              stayAwake: false,
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.gain,
            ),
          ),
        );
      } catch (_) {}
      await _bgAudioPlayer.setReleaseMode(ReleaseMode.loop);
      await _bgAudioPlayer.setVolume(0.35); // Pleasant background volume
      if (!mounted || _isInStoryReader || _isMusicMutedByUser || BgMusicService.isSuppressed) {
        return;
      }
      await _bgAudioPlayer.play(AssetSource('sounds/freesound_community-harmony-73533.mp3'));
      if (!mounted || _isInStoryReader || _isMusicMutedByUser || BgMusicService.isSuppressed) {
        await _stopBgHarmonyMusic();
        return;
      }
      setState(() => _isBgAudioPlaying = true);
    } catch (e) {
      debugPrint('Background harmony audio error: $e');
    }
  }

  Future<void> _stopBgHarmonyMusic() async {
    if (mounted) {
      setState(() => _isBgAudioPlaying = false);
    } else {
      _isBgAudioPlaying = false;
    }
    try {
      await _bgAudioPlayer.setVolume(0.0).timeout(const Duration(milliseconds: 300));
    } catch (_) {}
    try {
      await _bgAudioPlayer.pause().timeout(const Duration(milliseconds: 300));
    } catch (_) {}
    try {
      await _bgAudioPlayer.stop().timeout(const Duration(milliseconds: 500));
    } catch (e) {
      debugPrint('Error stopping background harmony audio: $e');
    }
  }

  Future<void> _toggleBgHarmonyMusic() async {
    try {
      if (_isBgAudioPlaying) {
        _isMusicMutedByUser = true;
        await UserPreferencesStorage.saveForChild(
          _currentChildId,
          const ChildPreferences(musicMuted: true),
        );
        await UserPreferencesStorage.saveMusicMuted(true);
        await _bgAudioPlayer.pause();
        if (mounted) setState(() => _isBgAudioPlaying = false);
      } else {
        _isMusicMutedByUser = false;
        await UserPreferencesStorage.saveForChild(
          _currentChildId,
          const ChildPreferences(musicMuted: false),
        );
        await UserPreferencesStorage.saveMusicMuted(false);
        BgMusicService.allowResume();
        await _bgAudioPlayer.setVolume(0.35);
        await _bgAudioPlayer.resume();
        if (_bgAudioPlayer.state != PlayerState.playing) {
          await _bgAudioPlayer.play(AssetSource('sounds/freesound_community-harmony-73533.mp3'));
        }
        if (mounted) setState(() => _isBgAudioPlaying = true);
      }
    } catch (e) {
      debugPrint('Error toggling background music: $e');
    }
  }

  Future<void> _initializeProfileAndPreferences() async {
    try {
      final localPrefs = await UserPreferencesStorage.loadForChild(_currentChildId);
      final profileQueries = await Future.wait<dynamic>([
        Supabase.instance.client
            .from('children')
            .select()
            .eq('id', _childData['id'])
            .single(),
        Supabase.instance.client
            .from('preferences')
            .select()
            .eq('child_id', _childData['id'])
            .maybeSingle(),
      ]);
      final childProfile = profileQueries[0] as Map<String, dynamic>;
      final prefResponse = profileQueries[1] as Map<String, dynamic>?;

      if (mounted) {
        setState(() {
          _childData = childProfile;
          _settingsNameController.text = _childData['name'] ?? '';
          try {
            final user = Supabase.instance.client.auth.currentUser;
            if (user != null) {
              ActiveChildStorage.saveActiveChild(user.id, childProfile);
            }
          } catch (_) {}
          
          int dbAge = localPrefs?.age ?? _childData['age'] ?? 8;
          _profileAge = dbAge;
          _settingsAge = _agesList.contains(dbAge) ? dbAge : _agesList.first;
          
          String dbGender = localPrefs?.gender ?? _childData['gender'] ?? 'Boy';
          _profileGender = dbGender;
          _settingsGender = _gendersList.contains(dbGender) ? dbGender : _gendersList.first;

          if (prefResponse != null) {
            _profileGenre = localPrefs?.favoriteGenre ??
                prefResponse['favorite_genre'] ??
                'Adventure, Fantasy';
            _profileTheme = localPrefs?.favoriteTheme ??
                prefResponse['favorite_theme'] ??
                'Sunny Yellow';
            appThemeNotifier.value = _profileTheme;
            _settingsTheme = _themesList.contains(_profileTheme) ? _profileTheme : _themesList.first;
            String dbInterests = prefResponse['interests'] ?? 'Dragons, Space, Stories about heroes';
            _profileAvatarIndex = (localPrefs?.avatarIndex ??
                    ActiveChildStorage.parseAvatarIndex(dbInterests))
                .clamp(0, StoryAvatars.all.length - 1);
            final stripped = ActiveChildStorage.stripAvatarPrefix(dbInterests);
            _profileInterests = (localPrefs?.interests != null && localPrefs!.interests!.isNotEmpty)
                ? (ActiveChildStorage.stripAvatarPrefix(localPrefs.interests).isNotEmpty
                    ? ActiveChildStorage.stripAvatarPrefix(localPrefs.interests)
                    : localPrefs.interests!)
                : (stripped.isNotEmpty ? stripped : dbInterests);
            _childAvatarIndices[_currentChildId] = _profileAvatarIndex;
            _syncActiveChildLocally();
            
            final level = localPrefs?.readingLevel ??
                prefResponse['reading_level'] ??
                'Story Explorer';
            final normalizedDbLevel = _toDbReadingLevel(level);
            _settingsLevel = _levelsList.contains(normalizedDbLevel) ? normalizedDbLevel : _levelsList.first;
            _profileLevel = _toUiReadingLevel(normalizedDbLevel);
            
            _profileStoryLength = localPrefs?.preferredStoryLength ??
                prefResponse['preferred_story_length'] ??
                'Short (3–5 min)';
            String dbVoice = localPrefs?.narratorVoice ??
                prefResponse['narrator_voice'] ??
                _childData['narrator_voice'] ??
                AzureTtsService.selectedNarratorVoiceNotifier.value;
            if (AzureTtsService.narratorVoiceOptions.contains(dbVoice)) {
              _profileNarratorVoice = dbVoice;
              AzureTtsService.selectedNarratorVoiceNotifier.value = dbVoice;
            }
          } else if (localPrefs != null) {
            if (localPrefs.favoriteGenre != null && localPrefs.favoriteGenre!.isNotEmpty) {
              _profileGenre = localPrefs.favoriteGenre!;
            }
            if (localPrefs.favoriteTheme != null && localPrefs.favoriteTheme!.isNotEmpty) {
              _profileTheme = localPrefs.favoriteTheme!;
              appThemeNotifier.value = _profileTheme;
              _settingsTheme = _themesList.contains(_profileTheme) ? _profileTheme : _themesList.first;
            }
            if (localPrefs.interests != null && localPrefs.interests!.isNotEmpty) {
              _profileInterests = localPrefs.interests!;
            }
            if (localPrefs.avatarIndex != null) {
              _profileAvatarIndex = localPrefs.avatarIndex!.clamp(0, StoryAvatars.all.length - 1);
              _childAvatarIndices[_currentChildId] = _profileAvatarIndex;
            }
            if (localPrefs.readingLevel != null && localPrefs.readingLevel!.isNotEmpty) {
              final normalizedDbLevel = _toDbReadingLevel(localPrefs.readingLevel!);
              _settingsLevel = _levelsList.contains(normalizedDbLevel) ? normalizedDbLevel : _levelsList.first;
              _profileLevel = _toUiReadingLevel(normalizedDbLevel);
            }
            if (localPrefs.preferredStoryLength != null && localPrefs.preferredStoryLength!.isNotEmpty) {
              _profileStoryLength = localPrefs.preferredStoryLength!;
            }
            if (localPrefs.narratorVoice != null &&
                AzureTtsService.narratorVoiceOptions.contains(localPrefs.narratorVoice)) {
              _profileNarratorVoice = localPrefs.narratorVoice!;
              AzureTtsService.selectedNarratorVoiceNotifier.value = _profileNarratorVoice;
            }
          }
        });
        await _persistLocalPreferencesNow();
        _generateFreshRecommendations();
      }
    } catch (e) {
      debugPrint('Error loading child profile or preferences: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recsSlotCheckTimer?.cancel();
    _autoSaveTimer?.cancel();
    BgMusicService.unregister(_bgAudioPlayer);
    _bgAudioPlayer.stop();
    _bgAudioPlayer.dispose();
    _searchController.dispose();
    _librarySearchController.dispose();
    _promptController.dispose();
    _settingsNameController.dispose();
    super.dispose();
  }

  String get _currentChildId => (_childData['id'] ?? '').toString();

  Future<void> _loadRecentPickedStories() async {
    final loaded = await RecentStoriesStorage.load(_currentChildId);
    if (!mounted || loaded.isEmpty) return;
    if (_hasRecordedLivePick) {
      // Merge disk picks after any picks tapped during startup, keeping max 4.
      List<RecentPickedStory> merged = List<RecentPickedStory>.from(_recentPickedEntries);
      for (final item in loaded) {
        if (merged.length >= RecentStoriesStorage.maxRecentStories) break;
        if (!merged.any((e) => e.entryKey == item.entryKey)) {
          merged.add(item);
        }
      }
      setState(() => _recentPickedEntries = merged);
    } else {
      setState(() => _recentPickedEntries = loaded);
    }
  }

  void _recordRecentPick(RecentPickedStory picked) {
    if (picked.id.trim().isEmpty) return;
    _hasRecordedLivePick = true;
    final updated = RecentStoriesStorage.addPick(_recentPickedEntries, picked);
    if (mounted) {
      setState(() => _recentPickedEntries = updated);
    } else {
      _recentPickedEntries = updated;
    }
    RecentStoriesStorage.save(_currentChildId, updated);
  }

  void _removeGeneratedFromRecentPicks(String storyId) {
    final updated = RecentStoriesStorage.removeGeneratedById(_recentPickedEntries, storyId);
    if (updated.length == _recentPickedEntries.length) return;
    if (mounted) {
      setState(() => _recentPickedEntries = updated);
    } else {
      _recentPickedEntries = updated;
    }
    RecentStoriesStorage.save(_currentChildId, updated);
  }

  Future<void> _loadCachedPastStories() async {
    final childId = _currentChildId;
    if (childId.trim().isEmpty || widget.initialPastStories != null) return;
    final cached = await LocalStoryCache.loadStories(childId);
    if (!mounted || cached.isEmpty) return;
    if (_pastStories.isEmpty) {
      setState(() {
        _pastStories = cached;
      });
    }
    final hydrated = await StoryCoverService.hydrateCoversFromLocalCache(cached);
    if (hydrated && mounted) {
      setState(() {});
    }
  }

  static const String _storySummaryColumns =
      'id, child_id, parent_id, title, prompt, created_at, cover_image, generation_source';

  Future<void> _fetchPastStories() async {
    setState(() => _isLoadingStories = true);
    try {
      final response = await Supabase.instance.client
          .from('stories')
          .select(_storySummaryColumns)
          .eq('child_id', _childData['id'])
          .order('created_at', ascending: false);

      final existingById = <String, Map<String, dynamic>>{
        for (final s in _pastStories)
          if ((s['id'] ?? '').toString().isNotEmpty) (s['id']).toString(): s,
      };
      final fetched = List<Map<String, dynamic>>.from(response).map((row) {
        final sid = (row['id'] ?? '').toString();
        final prev = existingById[sid];
        if (prev != null && prev['content'] != null) {
          return <String, dynamic>{
            ...prev,
            ...row,
          };
        }
        return row;
      }).toList();
      final byId = <String, Map<String, dynamic>>{
        for (final s in fetched)
          if ((s['id'] ?? '').toString().isNotEmpty) (s['id']).toString(): s,
      };
      // Sync generated picks with live Supabase records (update snapshots & drop deleted rows).
      final syncedPicks = <RecentPickedStory>[];
      for (final entry in _recentPickedEntries) {
        if (entry.kind == 'generated') {
          final live = byId[entry.id];
          if (live != null) {
            syncedPicks.add(RecentPickedStory.generated(live));
          }
        } else {
          syncedPicks.add(entry);
        }
      }

      if (mounted) {
        setState(() {
          _pastStories = fetched;
          _recentPickedEntries = syncedPicks;
        });
      }
      RecentStoriesStorage.save(_currentChildId, syncedPicks);
      LocalStoryCache.saveStories(_currentChildId, fetched);
      StoryCoverService.hydrateCoversFromLocalCache(
        fetched,
        onNetworkCached: () {
          if (mounted) setState(() {});
        },
      ).then((hydrated) {
        if (hydrated && mounted) setState(() {});
      });
    } catch (e) {
      debugPrint('Error fetching stories: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingStories = false);
      }
    }
  }

  Future<void> _refreshData() async {
    try {
      await Future.wait([
        _initializeProfileAndPreferences(),
        _fetchPastStories(),
      ]);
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
    StoryProgressiveCoordinator.instance.cancelStory(storyId);
    try {
      await Supabase.instance.client
          .from('stories')
          .delete()
          .eq('id', storyId);

      _removeGeneratedFromRecentPicks(storyId);
      if (mounted) {
        setState(() {
          _pastStories.removeWhere((s) => s['id']?.toString() == storyId);
        });
        LocalStoryCache.saveStories(_currentChildId, _pastStories);
        CustomToast.showSuccess(context, 'Removed cleanly from My Stories.');
      }
      _fetchPastStories();
    } catch (e) {
      debugPrint('Error deleting story: $e');
    }
  }

  Future<void> _deleteCancelledStoryAssets(String storyId) async {
    StoryProgressiveCoordinator.instance.cancelStory(storyId);
    StoryCoverService.memoryCache.remove(storyId);
    _removeGeneratedFromRecentPicks(storyId);
    if (widget.onDeleteStoryOverride != null) {
      await widget.onDeleteStoryOverride!(storyId);
      return;
    }
    if (widget.onGenerateStoryOverride != null) return;
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user != null) {
        try {
          final files = await client.storage.from('story-covers').list(path: user.id);
          final toRemove = files
              .map((f) => f.name)
              .where((name) => name.startsWith(storyId))
              .map((name) => '${user.id}/$name')
              .toList();
          if (toRemove.isNotEmpty) {
            await client.storage.from('story-covers').remove(toRemove);
          }
        } catch (_) {}
        try {
          final ttsFiles = await client.storage.from('story-tts').list(path: user.id);
          final ttsToRemove = ttsFiles
              .map((f) => f.name)
              .where((name) => name.startsWith(storyId))
              .map((name) => '${user.id}/$name')
              .toList();
          if (ttsToRemove.isNotEmpty) {
            await client.storage.from('story-tts').remove(ttsToRemove);
          }
        } catch (_) {}
      }
      await client.from('stories').delete().eq('id', storyId);
      if (mounted) {
        setState(() {
          _pastStories.removeWhere((s) => s['id']?.toString() == storyId);
        });
      }
    } catch (e) {
      debugPrint('Error deleting cancelled story: $e');
    }
  }

  Future<void> _cancelStoryGeneration() async {
    if (!_isGenerating) return;
    final int cancelledToken = _generationNonce;
    _cancelledGenerationTokens.add(cancelledToken);
    _generationNonce++;
    final String? storyIdToDelete = _activeGeneratingStoryId;
    _activeGeneratingStoryId = null;

    setState(() {
      _isGenerating = false;
      _generatingLabel = null;
    });

    if (storyIdToDelete != null && storyIdToDelete.isNotEmpty) {
      await _deleteCancelledStoryAssets(storyIdToDelete);
    }

    if (mounted) {
      CustomToast.showInfo(
        context,
        'Story creation paused — your idea is still waiting whenever you are ready.',
      );
    }
  }

  // --- Story Generator Trigger ---
  Future<void> _generateStory() async {
    final submittedPrompt = _promptController.text.trim();
    if (submittedPrompt.isEmpty) {
      CustomToast.showWarning(
        context,
        'Share a magical idea or pick a spark below to begin your story!',
      );
      return;
    }

    final int sessionToken = ++_generationNonce;
    _activeGeneratingStoryId = null;

    setState(() {
      _isGenerating = true;
    });

    // Wake up Modal FLUX.1-schnell A100 GPU in parallel while OpenAI writes the story
    final Future<bool>? fluxWarmupFuture = widget.onGenerateStoryOverride == null
        ? FluxImageService().checkFluxHealth()
        : null;

    try {
      final Map<String, dynamic> data;
      if (widget.onGenerateStoryOverride != null) {
        data = await widget.onGenerateStoryOverride!(_promptController.text.trim());
      } else {
        final user = Supabase.instance.client.auth.currentUser;
        if (user == null) throw Exception("User not logged in");

        data = await AgenticStoryGeneratorService().generateStory(
          prompt: _promptController.text.trim(),
          childAge: _childData['age'] ?? 5,
          gender: _childData['gender'] ?? 'Boy',
          preferredStoryLength: _profileStoryLength,
          childId: _childData['id'].toString(),
          parentId: user.id,
          isCancelled: () => !mounted || _isSessionCancelled(sessionToken),
        );
      }

      final String? savedStoryId = data['story_id']?.toString();
      if (!mounted || _isSessionCancelled(sessionToken)) {
        // Delete any story row that the backend or generator already inserted before cancel took effect.
        if (savedStoryId != null && savedStoryId.isNotEmpty) {
          await _deleteCancelledStoryAssets(savedStoryId);
          if (mounted && widget.onGenerateStoryOverride == null) {
            await _fetchPastStories();
          }
        }
        return;
      }
      _activeGeneratingStoryId = savedStoryId;

      final introPages = List<dynamic>.from(data['introduction_pages'] ?? []);
      final choices = List<Map<String, dynamic>>.from(data['choices'] ?? []);
      final choiceStages = StoryCoverService.parseChoiceStages(data['choice_stages']);
      final allChoices = <Map<String, dynamic>>[
        ...choices,
        ...choiceStages.expand((s) => s),
      ];

        // --- Collect ALL unique image prompts from intro + all choice stages ---
        final List<String> allPrompts = [];
        final List<ProgressiveImageJob> uniqueImageJobs = [];
        final Set<String> seenImageKeys = {};
        void addPromptEntry(String p) {
          allPrompts.add(p);
          final idx = allPrompts.length - 1;
          final norm = StoryCoverService.normalizePromptKey(p);
          if (norm.isNotEmpty && seenImageKeys.add(norm)) {
            uniqueImageJobs.add((index: idx, prompt: p, normKey: norm));
          }
        }
        for (final page in introPages) {
          if (page is Map) addPromptEntry(page['image_prompt']?.toString() ?? page['page_text']?.toString() ?? '');
        }
        for (final choice in allChoices) {
          for (final cp in (choice['continuation_pages'] as List? ?? [])) {
            if (cp is Map) addPromptEntry(cp['image_prompt']?.toString() ?? cp['page_text']?.toString() ?? '');
          }
        }

        // --- Lock voice cast & pre-build ALL SSML sequentially in RAM so pronoun continuity is 100% preserved ---
        final String resolvedTitle = (data['title'] ?? 'A New Adventure').toString();
        final Map<String, dynamic>? lockedVoiceCast =
            StoryCoverService.parseVoiceCast(data['voice_cast']);
        if (lockedVoiceCast != null && lockedVoiceCast.isNotEmpty) {
          AzureTtsService.loadSavedVoiceCast(resolvedTitle, lockedVoiceCast);
        }

        final List<ProgressiveTtsJob> allTtsJobs = [];
        if (widget.onGenerateStoryOverride == null) {
          final spokenPages = StoryCoverService.collectAllSpokenPages(
            introductionPages: introPages,
            choices: choices,
            choiceStages: choiceStages,
          );
          final Set<String> seenTtsKeys = {};
          for (final pageSpokenText in spokenPages) {
            final normKey = StoryCoverService.normalizePromptKey(pageSpokenText);
            if (normKey.isEmpty || !seenTtsKeys.add(normKey)) continue;
            final ssml = AzureTtsService.buildMultiVoiceSsml(
              text: pageSpokenText,
              storyTitle: resolvedTitle,
            );
            allTtsJobs.add((normKey: normKey, ssml: ssml));
          }
        }

        // --- Ready-Early Strategy: generate opening 2 scenes + first 3 TTS tracks now,
        // then open the book immediately while remaining scenes/voices stream & merge in background! ---
        const int initialSceneLimit = 2;
        const int initialTtsLimit = 3;
        final initialImageJobs = uniqueImageJobs.take(initialSceneLimit).toList();
        final remainingImageJobs = uniqueImageJobs.length > initialSceneLimit
            ? uniqueImageJobs.sublist(initialSceneLimit)
            : <ProgressiveImageJob>[];
        final initialTtsJobs = allTtsJobs.take(initialTtsLimit).toList();
        final remainingTtsJobs = allTtsJobs.length > initialTtsLimit
            ? allTtsJobs.sublist(initialTtsLimit)
            : <ProgressiveTtsJob>[];

        final Map<int, Uint8List> preloadedImages = {};
        final Map<String, Uint8List> preloadedTtsAudio = {};
        final List<dynamic> storyCharacters = List<dynamic>.from(
          data['characters'] ?? data['audit_summary']?['characters_checked'] ?? [],
        );
        final int storyImageSeed = (resolvedTitle.hashCode.abs() % 900000) + 1000;
        final int initialImageTarget = initialImageJobs.length;
        final int initialTtsTarget = initialTtsJobs.length;
        int doneImages = 0;
        int doneTts = 0;

        void refreshMediaProgressLabel() {
          if (!mounted || _isSessionCancelled(sessionToken)) return;
          setState(() {
            _isGenerating = true;
            _generatingLabel =
                'Preparing opening scenes ($doneImages/$initialImageTarget) & voices ($doneTts/$initialTtsTarget)... 🎨✨';
          });
        }

        Future<void> runInitialImages() async {
          if (widget.onGenerateStoryOverride != null || initialImageJobs.isEmpty) return;
          if (fluxWarmupFuture != null) {
            if (mounted && !_isSessionCancelled(sessionToken)) {
              setState(() {
                _isGenerating = true;
                _generatingLabel = 'Waking up illustration studio... 🎨';
              });
            }
            await fluxWarmupFuture.timeout(
              const Duration(seconds: 35),
              onTimeout: () => false,
            );
            if (!mounted || _isSessionCancelled(sessionToken)) return;
          }

          refreshMediaProgressLabel();
          await Future.wait(initialImageJobs.map((job) async {
            final bytes = await FluxImageService().generateImage(
              prompt: job.prompt,
              seed: storyImageSeed,
            );
            if (bytes != null) {
              preloadedImages[job.index] = bytes;
            }
            doneImages++;
          }));

          if (!mounted || _isSessionCancelled(sessionToken)) return;
          refreshMediaProgressLabel();
        }

        Future<void> runInitialTts() async {
          if (widget.onGenerateStoryOverride != null || initialTtsJobs.isEmpty) return;
          refreshMediaProgressLabel();
          final ttsEngine = AzureTtsService();
          await Future.wait(initialTtsJobs.map((job) async {
            final audioBytes = await ttsEngine.synthesizeSsml(job.ssml);
            if (audioBytes != null && audioBytes.isNotEmpty) {
              preloadedTtsAudio[job.normKey] = audioBytes;
              StoryCoverService.ttsMemoryCache[job.normKey] = audioBytes;
            }
            doneTts++;
          }));

          if (!mounted || _isSessionCancelled(sessionToken)) return;
          refreshMediaProgressLabel();
        }

        // Synthesize opening scenes + opening voices concurrently before launching reader
        await Future.wait([
          runInitialImages(),
          runInitialTts(),
        ]);

        if (!mounted || _isSessionCancelled(sessionToken)) return;

        // --- Persist opening scenes + initial TTS + locked voice cast to Supabase ---
        Map<String, String> savedPageImages = {};
        final Map<String, String> savedPageTtsAudio = {};

        if (widget.onGenerateStoryOverride == null &&
            savedStoryId != null &&
            savedStoryId.isNotEmpty) {
          if (mounted) {
            setState(() {
              _generatingLabel = 'Opening your magical storybook... 📖✨';
            });
          }
          savedPageImages = await StoryCoverService.saveAllStoryAssets(
            storyId: savedStoryId,
            allPrompts: allPrompts,
            preloadedImages: preloadedImages,
            voiceCast: lockedVoiceCast,
            preloadedTtsAudio: preloadedTtsAudio,
            outSavedTtsUrls: savedPageTtsAudio,
            storyTitle: resolvedTitle,
          );
          if (!mounted || _isSessionCancelled(sessionToken)) {
            await _deleteCancelledStoryAssets(savedStoryId);
            return;
          }
        }

        // --- Launch background worker to stream & merge remaining scenes + TTS simultaneously ---
        if (widget.onGenerateStoryOverride == null &&
            savedStoryId != null &&
            savedStoryId.isNotEmpty &&
            (remainingImageJobs.isNotEmpty || remainingTtsJobs.isNotEmpty)) {
          StoryProgressiveCoordinator.instance.startBackgroundMerge(
            storyId: savedStoryId,
            remainingImages: remainingImageJobs,
            remainingTts: remainingTtsJobs,
            accumulatedImageUrls: Map<String, String>.from(savedPageImages),
            accumulatedTtsUrls: Map<String, String>.from(savedPageTtsAudio),
            generatedImagesByIndex: Map<int, Uint8List>.from(preloadedImages),
            totalImages: uniqueImageJobs.length,
            doneImages: doneImages,
            totalTts: allTtsJobs.length,
            doneTts: doneTts,
            imageSeed: storyImageSeed,
            shouldAbort: () => _cancelledGenerationTokens.contains(sessionToken),
            onBatchMerged: (mergedImages, mergedTts) async {
              if (!mounted) return;
              final idx = _pastStories.indexWhere((s) => s['id']?.toString() == savedStoryId);
              if (idx != -1) {
                final sceneCoverUrl = StoryCoverService.resolveFirstSceneCoverUrl(
                  _pastStories[idx],
                  parsedPageImages: mergedImages,
                );
                setState(() {
                  _pastStories[idx] = {
                    ..._pastStories[idx],
                    if (sceneCoverUrl != null && sceneCoverUrl.isNotEmpty)
                      'cover_image': sceneCoverUrl,
                    'page_images': Map<String, String>.from(mergedImages),
                    'page_tts_audio': Map<String, String>.from(mergedTts),
                  };
                });
                LocalStoryCache.saveStories(_currentChildId, _pastStories);
              }
            },
          );
        }

        if (mounted && !_isSessionCancelled(sessionToken)) {
          final isDashboardActive = ModalRoute.of(context)?.isCurrent ?? true;
          _activeGeneratingStoryId = null;
          setState(() {
            _isGenerating = false;
            _generatingLabel = null;
            _promptController.clear();
            if (isDashboardActive) {
              _currentIndex = 0;
            }
          });
          if (widget.onGenerateStoryOverride == null) {
            await _fetchPastStories();
          }

          if (!mounted || _isSessionCancelled(sessionToken)) return;

          if (savedStoryId != null && savedStoryId.isNotEmpty) {
            final generatedContent = jsonEncode({
              'introduction_pages': introPages,
              'choices': choices,
              if (choiceStages.isNotEmpty) 'choice_stages': choiceStages,
              'characters': storyCharacters,
            });
            final firstSceneCover = StoryCoverService.resolveFirstSceneCoverUrl(
              {'content': generatedContent},
              parsedPageImages: savedPageImages,
            );
            _recordRecentPick(
              RecentPickedStory.generated({
                'id': savedStoryId,
                'title': data['title'] ?? 'A New Adventure',
                'prompt': (data['prompt'] ?? submittedPrompt).toString(),
                'content': generatedContent,
                'cover_image': firstSceneCover,
                'page_images': savedPageImages,
                'page_tts_audio': savedPageTtsAudio,
                'voice_cast': lockedVoiceCast,
                'created_at': DateTime.now().toIso8601String(),
              }),
            );
          }

          // If the user opened another story or modal while waiting, avoid interrupting them.
          final canLaunchNow = ModalRoute.of(context)?.isCurrent ?? true;
          if (!canLaunchNow) {
            CustomToast.showSuccess(
              context,
              '"${data['title'] ?? 'Your Adventure'}" is ready to read in My Stories!',
            );
            return;
          }

          _isInStoryReader = true;
          await BgMusicService.stopCompletely();
          await _stopBgHarmonyMusic();
          if (!mounted || _isSessionCancelled(sessionToken)) {
            _isInStoryReader = false;
            BgMusicService.allowResume();
            return;
          }

          await Navigator.push(
            context,
            PageRouteBuilder(
              transitionDuration: const Duration(milliseconds: 300),
              pageBuilder: (context, animation, secondaryAnimation) => BookTransitionScreen(
                title: data['title'] ?? 'A New Adventure',
                introductionPages: introPages,
                choices: choices,
                childName: _childData['name'],
              ),
              transitionsBuilder: (context, animation, secondaryAnimation, child) {
                return FadeTransition(opacity: animation, child: child);
              },
            ),
          );

          await BgMusicService.stopCompletely();
          if (mounted) {
            await Navigator.push(
              context,
              PageRouteBuilder(
                transitionDuration: const Duration(milliseconds: 350),
                pageBuilder: (context, animation, secondaryAnimation) => StoryModeScreen(
                  storyId: savedStoryId,
                  title: data['title'] ?? 'A New Adventure',
                  introductionPages: introPages,
                  choices: choices,
                  choiceStages: choiceStages,
                  characters: storyCharacters,
                  childName: _childData['name'],
                  preloadedImages: preloadedImages,
                  savedPageImages: savedPageImages,
                  savedPageTtsAudio: savedPageTtsAudio,
                  savedVoiceCast: lockedVoiceCast,
                ),
                transitionsBuilder: (context, animation, secondaryAnimation, child) {
                  return FadeTransition(opacity: animation, child: child);
                },
              ),
            );
          }

          _isInStoryReader = false;
          BgMusicService.allowResume();
          if (mounted) _startBgHarmonyMusic();
        }
    } on StoryGenerationCancelledException {
      if (mounted && _generationNonce == sessionToken) {
        setState(() {
          _isGenerating = false;
          _generatingLabel = null;
        });
      }
    } on StoryPromptBlockedException catch (blocked) {
      if (mounted && _generationNonce == sessionToken) {
        _activeGeneratingStoryId = null;
        setState(() {
          _isGenerating = false;
          _generatingLabel = null;
        });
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
      if (_isSessionCancelled(sessionToken)) return;
      if (mounted && _generationNonce == sessionToken) {
        _activeGeneratingStoryId = null;
        setState(() {
          _isGenerating = false;
          _generatingLabel = null;
        });
        CustomToast.showError(
          context,
          'Could not craft your story right now: ${CustomToast.friendlyError(e)}',
        );
      }
    }
  }

  Timer? _autoSaveTimer;

  void _scheduleAutoSave() {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(milliseconds: 600), () {
      _saveProfileSettings(silent: true);
    });
  }

  // --- Auto-Save Child Profile & Settings ---
  Future<void> _saveProfileSettings({bool silent = true}) async {
    final name = _settingsNameController.text.trim();
    if (name.isEmpty) {
      if (!silent && mounted) {
        CustomToast.showWarning(
          context,
          "Please give your child's profile a name before saving.",
        );
      }
      return;
    }

    if (!silent && mounted) {
      setState(() => _isSavingSettings = true);
    }

    // Persist immediately to local disk so preferences survive app close even if offline or fast exit
    AzureTtsService.selectedNarratorVoiceNotifier.value = _profileNarratorVoice;
    _childData['narrator_voice'] = _profileNarratorVoice;
    appThemeNotifier.value = _profileTheme;
    await _persistLocalPreferencesNow();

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

      AzureTtsService.selectedNarratorVoiceNotifier.value = _profileNarratorVoice;
      _childData['narrator_voice'] = _profileNarratorVoice;

      // 4. Reload child info and trigger update
      final data = await Supabase.instance.client
          .from('children')
          .select()
          .eq('id', _childData['id'])
          .single();

      if (mounted) {
        setState(() {
          _childData = data;
          _syncActiveChildLocally(
            name: name,
            age: _profileAge,
            gender: _profileGender,
            avatarIndex: _profileAvatarIndex,
          );
          _isSavingSettings = false;
        });
        appThemeNotifier.value = _profileTheme;
        _generateFreshRecommendations();
        if (!silent) {
          CustomToast.showSuccess(
            context,
            'Profile details and story preferences saved cleanly!',
          );
        }
      }
    } catch (e) {
      debugPrint('Auto-save settings error: $e');
      if (mounted) {
        setState(() => _isSavingSettings = false);
        if (!silent) {
          CustomToast.showError(
            context,
            'Could not save settings: ${CustomToast.friendlyError(e)}',
          );
        }
      }
    }
  }

  // --- Helper to open StoryView from past story JSON payload ---
  Future<void> _openStory(Map<String, dynamic> rawStory) async {
    if (_isInStoryReader) return;
    _isInStoryReader = true;
    var story = Map<String, dynamic>.from(rawStory);
    final pickedStoryId = (story['id'] ?? '').toString();

    // Dashboard fetches lightweight summary rows first; hydrate full content/media on-demand when opened.
    if (story['content'] == null && pickedStoryId.isNotEmpty) {
      try {
        final fullRow = await Supabase.instance.client
            .from('stories')
            .select()
            .eq('id', pickedStoryId)
            .maybeSingle()
            .timeout(const Duration(seconds: 8));
        if (fullRow != null) {
          story = Map<String, dynamic>.from(fullRow);
          final idx = _pastStories.indexWhere((s) => s['id']?.toString() == pickedStoryId);
          if (idx != -1 && mounted) {
            setState(() {
              _pastStories[idx] = story;
            });
            LocalStoryCache.saveStories(_currentChildId, _pastStories);
          }
        }
      } catch (e) {
        debugPrint('Lazy story hydration note: $e');
      }
    }

    if (!mounted) {
      _isInStoryReader = false;
      return;
    }

    if (pickedStoryId.isNotEmpty) {
      _recordRecentPick(RecentPickedStory.generated(story));
    }

    List<dynamic> introPages = [];
    List<Map<String, dynamic>> choicesList = [];
    List<List<Map<String, dynamic>>> choiceStagesList = [];
    List<dynamic> charactersList = [];
    String? savedCastReferencePrompt;
    
    final contentStr = story['content'];
    if (contentStr != null) {
      try {
        final dynamic decoded = contentStr is String ? jsonDecode(contentStr) : contentStr;
        if (decoded is Map<String, dynamic>) {
          if (decoded['introduction_pages'] != null && decoded['introduction_pages'] is List) {
            introPages = List<dynamic>.from(decoded['introduction_pages']);
          } else if (decoded['content'] != null) {
            introPages = [decoded['content']];
          }
          if (decoded['choices'] != null && decoded['choices'] is List) {
            choicesList = List<Map<String, dynamic>>.from(decoded['choices']);
          }
          if (decoded['choice_stages'] != null) {
            choiceStagesList = StoryCoverService.parseChoiceStages(decoded['choice_stages']);
          }
          if (decoded['characters'] != null && decoded['characters'] is List) {
            charactersList = List<dynamic>.from(decoded['characters']);
          } else if (decoded['audit_summary']?['characters_checked'] != null && decoded['audit_summary']['characters_checked'] is List) {
            charactersList = List<dynamic>.from(decoded['audit_summary']['characters_checked']);
          }
          if (decoded['cast_reference_prompt'] != null) {
            savedCastReferencePrompt = decoded['cast_reference_prompt'].toString();
          }
        } else if (decoded is List) {
          introPages = List<dynamic>.from(decoded);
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

    await BgMusicService.stopCompletely();
    await _stopBgHarmonyMusic();
    if (!mounted) {
      _isInStoryReader = false;
      return;
    }

    // 1. Show 1-second Book Transition Screen
    await Navigator.push(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (context, animation, secondaryAnimation) => BookTransitionScreen(
          title: story['title'] ?? 'A Fun Story',
          introductionPages: introPages,
          choices: choicesList,
          childName: _childData['name'],
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );

    await BgMusicService.stopCompletely();
    // 2. Open StoryModeScreen — user picks Read or Listen
    final storyId = (story['id'] ?? '').toString();
    final cachedCover = StoryCoverService.memoryCache[storyId];
    final cachedCastRef = StoryCoverService.castReferenceMemoryCache[storyId];
    final savedPageImages = StoryCoverService.parsePageImages(story['page_images']);
    final savedPageTtsAudio = StoryCoverService.parsePageTtsAudio(story['page_tts_audio']);
    final savedVoiceCast = StoryCoverService.parseVoiceCast(story['voice_cast']);
    if (mounted) {
      await Navigator.push(
        context,
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 350),
          pageBuilder: (context, animation, secondaryAnimation) => StoryModeScreen(
            storyId: storyId.isNotEmpty ? storyId : null,
            title: story['title'] ?? 'A Fun Story',
            introductionPages: introPages,
            choices: choicesList,
            choiceStages: choiceStagesList,
            characters: charactersList,
            castReferenceBytes: cachedCastRef,
            castReferencePrompt: savedCastReferencePrompt,
            childName: _childData['name'],
            coverImage: StoryCoverService.resolveFirstSceneCoverUrl(
              story,
              parsedPageImages: savedPageImages,
            ),
            preloadedImages: cachedCover != null ? {0: cachedCover} : null,
            savedPageImages: savedPageImages,
            savedPageTtsAudio: savedPageTtsAudio,
            savedVoiceCast: savedVoiceCast,
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );
    }

    // 3. Refresh stories list & resume music when returning to dashboard
    _isInStoryReader = false;
    BgMusicService.allowResume();
    if (mounted) {
      _fetchPastStories();
      _startBgHarmonyMusic();
    }
  }

  // --- Helper to open predefined story ---
  Future<void> _openPredefinedStory(PredefinedStory predefined) async {
    await BgMusicService.stopCompletely();
    await _stopBgHarmonyMusic();
    if (!mounted) {
      _isInStoryReader = false;
      return;
    }

    // 1. Show 1-second Book Transition Screen
    await Navigator.push(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (context, animation, secondaryAnimation) => BookTransitionScreen(
          title: predefined.title,
          introductionPages: predefined.pages,
          choices: const [],
          childName: _childData['name'],
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );

    await BgMusicService.stopCompletely();
    // 2. Open StoryModeScreen — user picks Read or Listen
    if (mounted) {
      await Navigator.push(
        context,
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 350),
          pageBuilder: (context, animation, secondaryAnimation) => StoryModeScreen(
            title: predefined.title,
            introductionPages: predefined.pages,
            choices: const [],
            characters: predefined.characters ?? const [],
            childName: _childData['name'],
            coverImage: predefined.firstSceneCoverImage,
            pageAssetImages: predefined.pageAssetImages,
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );
    }

    // 3. Resume background harmony music when user closes story & returns to home dashboard
    _isInStoryReader = false;
    BgMusicService.allowResume();
    if (mounted) {
      _startBgHarmonyMusic();
    }
  }

  // --- Dynamic Tab View Switcher ---
  Widget _buildBody() {
    switch (_currentIndex) {
      case 1:
        return WebCenteredContainer(maxWidth: 780, child: _buildCreateTab());
      case 2:
        return WebCenteredContainer(maxWidth: 1180, child: _buildLibraryTab());
      case 3:
        return WebCenteredContainer(maxWidth: 860, child: _buildSettingsTab());
      case 0:
      default:
        return WebCenteredContainer(maxWidth: 1180, child: _buildHomeTab());
    }
  }

  static const List<Map<String, dynamic>> _homeCategories = [
    {
      'id': 'All',
      'label': 'All',
      'image': 'assets/images/cat_all.jpg',
      'emoji': '📚',
    },
    {
      'id': 'Magic',
      'label': 'Magic',
      'image': 'assets/images/cat_magic.jpg',
      'emoji': '🦄',
    },
    {
      'id': 'Animals',
      'label': 'Animal',
      'image': 'assets/images/cat_animal.jpg',
      'emoji': '🦁',
    },
    {
      'id': 'Adventure',
      'label': 'Adventure',
      'image': 'assets/images/cat_adventure.jpg',
      'emoji': '🎈',
    },
    {
      'id': 'Bedtime',
      'label': 'Bedtime',
      'image': 'assets/images/cat_bedtime.jpg',
      'emoji': '🌙',
    },
    {
      'id': 'Funny',
      'label': 'Funny',
      'image': 'assets/images/cat_funny.jpg',
      'emoji': '🦖',
    },
    {
      'id': 'Space',
      'label': 'Space',
      'image': 'assets/images/cat_space.jpg',
      'emoji': '🚀',
    },
    {
      'id': 'Ocean',
      'label': 'Ocean',
      'image': 'assets/images/cat_ocean.jpg',
      'emoji': '🐬',
    },
  ];

  bool _matchesCategoryFilter(String text, String categoryId) {
    if (categoryId == 'All') return true;
    final lower = text.toLowerCase();
    switch (categoryId) {
      case 'Bedtime':
        return lower.contains('bedtime') ||
            lower.contains('sleep') ||
            lower.contains('moon') ||
            lower.contains('dream') ||
            lower.contains('night') ||
            lower.contains('lullaby') ||
            lower.contains('pillow');
      case 'Space':
        return lower.contains('space') ||
            lower.contains('planet') ||
            lower.contains('star') ||
            lower.contains('rocket') ||
            lower.contains('comet') ||
            lower.contains('astro') ||
            lower.contains('cosmo') ||
            lower.contains('galaxy') ||
            lower.contains('alien');
      case 'Magic':
        return lower.contains('magic') ||
            lower.contains('fairy') ||
            lower.contains('dragon') ||
            lower.contains('princess') ||
            lower.contains('crystal') ||
            lower.contains('enchant') ||
            lower.contains('wizard') ||
            lower.contains('wand') ||
            lower.contains('spell') ||
            lower.contains('unicorn') ||
            lower.contains('castle');
      case 'Animals':
        return lower.contains('animal') ||
            lower.contains('bear') ||
            lower.contains('squirrel') ||
            lower.contains('bunny') ||
            lower.contains('cat') ||
            lower.contains('puppy') ||
            lower.contains('dog') ||
            lower.contains('fox') ||
            lower.contains('lion') ||
            lower.contains('tiger') ||
            lower.contains('jungle') ||
            lower.contains('owl') ||
            lower.contains('otter');
      case 'Adventure':
        return lower.contains('adventure') ||
            lower.contains('jungle') ||
            lower.contains('quest') ||
            lower.contains('explore') ||
            lower.contains('island') ||
            lower.contains('clock') ||
            lower.contains('mystery') ||
            lower.contains('treasure') ||
            lower.contains('pirate') ||
            lower.contains('forest');
      case 'Ocean':
        return lower.contains('ocean') ||
            lower.contains('sea') ||
            lower.contains('mermaid') ||
            lower.contains('dolphin') ||
            lower.contains('coral') ||
            lower.contains('pearl') ||
            lower.contains('whale') ||
            lower.contains('fish') ||
            lower.contains('shark');
      case 'Funny':
        return lower.contains('funny') ||
            lower.contains('dino') ||
            lower.contains('silly') ||
            lower.contains('laugh') ||
            lower.contains('giggle') ||
            lower.contains('joke') ||
            lower.contains('monkey') ||
            lower.contains('band');
      case 'Mystery':
        return lower.contains('mystery') ||
            lower.contains('clock') ||
            lower.contains('detective') ||
            lower.contains('secret') ||
            lower.contains('puzzle');
      default:
        return lower.contains(categoryId.toLowerCase());
    }
  }

  // ==========================================
  // TAB 0: HOME VIEW (Premium Dashboard)
  // ==========================================
  Widget _buildHomeTab() {
    final q = _searchQuery.trim().toLowerCase();
    final Map<String, Map<String, dynamic>> pastById = {
      for (final s in _pastStories)
        if ((s['id'] ?? '').toString().isNotEmpty) (s['id']).toString(): s,
    };

    // Recent Stories strictly contains ONLY the 4 most recently viewed generated stories.
    final List<RecentPickedStory> recentGeneratedEntries = _recentPickedEntries
        .where((e) => e.kind == 'generated')
        .take(RecentStoriesStorage.maxRecentStories)
        .toList();

    final List<Widget> recentStoryCards = [];
    for (final entry in recentGeneratedEntries) {
      final story = pastById[entry.id] ?? entry.generatedStory;
      if (story == null) continue;
      final combined =
          '${story['title'] ?? ''} ${story['prompt'] ?? ''} ${story['favorite_theme'] ?? ''}';
      final matchesSearch = q.isEmpty || combined.toLowerCase().contains(q);
      final matchesCategory =
          _matchesCategoryFilter(combined, _selectedHomeCategory);
      if (matchesSearch && matchesCategory) {
        recentStoryCards.add(
          KeyedSubtree(
            key: ValueKey('recent_card_${entry.entryKey}'),
            child: _build3DBookCard(story),
          ),
        );
      }
    }

    final isSearchActive = _isSearchFocused || _searchQuery.isNotEmpty;
    final childTheme = ChildAppTheme.getTheme(appThemeNotifier.value);
    final rawChildName = (_childData['name'] ?? 'Sam').toString().trim();
    final childName = rawChildName.isEmpty ? 'Sam' : rawChildName;

    final childInterests = _getSelectedInterestList();
    final rankedStories = List<PredefinedStory>.from(predefinedStoriesList)
      ..retainWhere((s) {
        final combined = '${s.title} ${s.description} ${s.category}';
        final matchesSearch = q.isEmpty || combined.toLowerCase().contains(q);
        final matchesCategory = _matchesCategoryFilter(combined, _selectedHomeCategory);
        return matchesSearch && matchesCategory;
      })
      ..sort((a, b) {
        final scoreA = InterestRecommendations.scoreRelevance(
          '${a.title} ${a.description} ${a.category}',
          childInterests,
        );
        final scoreB = InterestRecommendations.scoreRelevance(
          '${b.title} ${b.description} ${b.category}',
          childInterests,
        );
        return scoreB.compareTo(scoreA);
      });

    final bool showGeneratedInCategory =
        _hasPickedHomeCategory ||
        _selectedHomeCategory != 'All' ||
        q.isNotEmpty;

    final List<Widget> matchingGeneratedCards = showGeneratedInCategory
        ? _pastStories
            .where((s) {
              final combined =
                  '${s['title'] ?? ''} ${s['prompt'] ?? ''} ${s['favorite_theme'] ?? ''} ${s['category'] ?? ''}';
              final matchesSearch = q.isEmpty || combined.toLowerCase().contains(q);
              final matchesCategory = _matchesCategoryFilter(
                combined,
                _selectedHomeCategory,
              );
              return matchesSearch && matchesCategory;
            })
            .map(
              (s) => KeyedSubtree(
                key: ValueKey('cat_gen_${s['id']}'),
                child: _build3DBookCard(s),
              ),
            )
            .toList()
        : const [];

    final List<Widget> matchingPredefinedCards = rankedStories
        .map(
          (p) => KeyedSubtree(
            key: ValueKey('cat_pre_${p.id}'),
            child: _buildPredefinedStoryCard(p),
          ),
        )
        .toList();

    final List<Widget> combinedCategoryCards = [
      ...matchingGeneratedCards,
      ...matchingPredefinedCards,
    ];

    final double screenWidth = MediaQuery.of(context).size.width;
    final int gridColumns = (kIsWeb && screenWidth >= 1100)
        ? 5
        : (screenWidth >= 820 ? 4 : (screenWidth >= 550 ? 3 : 2));

    final int recentCount = recentStoryCards.length > RecentStoriesStorage.maxRecentStories
        ? RecentStoriesStorage.maxRecentStories
        : recentStoryCards.length;

    return RefreshIndicator(
      onRefresh: _refreshData,
      color: childTheme.primaryColor,
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.only(left: 20, right: 20, top: 6),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Pill-Shaped Search Bar
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: isSearchActive
                          ? childTheme.cardBgColor
                          : Colors.white.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(
                        color: isSearchActive
                            ? childTheme.primaryColor
                            : childTheme.subtextColor.withValues(alpha: 0.25),
                        width: isSearchActive ? 1.5 : 1.1,
                      ),
                    ),
                    child: Row(
                      children: [
                        RepaintBoundary(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: ColorFiltered(
                              colorFilter: ColorFilter.mode(
                                isSearchActive
                                    ? const Color(0xFFFDE047)
                                    : childTheme.subtextColor,
                                BlendMode.srcIn,
                              ),
                              child: Lottie.asset(
                                'assets/animations/icons8_search_animated.json',
                                fit: BoxFit.contain,
                                frameRate: const FrameRate(30),
                                repeat: true,
                                errorBuilder: (_, __, ___) => Icon(
                                  Icons.search_rounded,
                                  color: childTheme.subtextColor,
                                  size: 21,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            focusNode: _searchFocusNode,
                            onChanged: (val) => setState(() => _searchQuery = val),
                            style: GoogleFonts.nunito(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: childTheme.textColor,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Search',
                              hintStyle: GoogleFonts.nunito(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: childTheme.subtextColor.withValues(alpha: 0.58),
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 8),
                            ),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            child: Icon(
                              Icons.close_rounded,
                              color: childTheme.subtextColor.withValues(alpha: 0.85),
                              size: 20,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. Hero Banner
                  Container(
                    height: 156,
                    padding: const EdgeInsets.fromLTRB(22, 16, 14, 16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF2E1065),
                          Color(0xFF4C1D95),
                          Color(0xFF6D28D9),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: const Color(0xFFA78BFA).withValues(alpha: 0.45),
                        width: 1.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF2E1065).withValues(alpha: 0.45),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Hello $childName',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.baloo2(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFFC4B5FD),
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Ready For Your\nAdventure',
                                style: GoogleFonts.baloo2(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  height: 1.15,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 5,
                          child: Center(
                            child: RepaintBoundary(
                              child: SizedBox(
                                height: 132,
                                child: Lottie.asset(
                                  'assets/animations/cat_lottie_funny.json',
                                  fit: BoxFit.contain,
                                  frameRate: const FrameRate(30),
                                  repeat: true,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.auto_stories_rounded,
                                    size: 56,
                                    color: Color(0xFFFDE047),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 3. Categories Heading + Circular Avatars
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Categories',
                        style: GoogleFonts.baloo2(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      if (_selectedHomeCategory != 'All' ||
                          _hasPickedHomeCategory ||
                          _searchQuery.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                              _selectedHomeCategory = 'All';
                              _hasPickedHomeCategory = false;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: childTheme.primaryColor.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: childTheme.primaryColor.withValues(alpha: 0.6),
                              ),
                            ),
                            child: Text(
                              'Show All ✕',
                              style: GoogleFonts.nunito(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 98,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: _homeCategories.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 14),
                      itemBuilder: (context, index) {
                        final cat = _homeCategories[index];
                        final catId = cat['id'] as String;
                        final label = cat['label'] as String;
                        final imagePath = cat['image'] as String;
                        final emoji = cat['emoji'] as String;
                        final isSelected = _selectedHomeCategory == catId;

                        return BouncyButton(
                          onTap: () => setState(() {
                            _selectedHomeCategory = catId;
                            _hasPickedHomeCategory = true;
                          }),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: 66,
                                height: 66,
                                padding: const EdgeInsets.all(2.5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isSelected
                                        ? childTheme.primaryColor
                                        : Colors.white.withValues(alpha: 0.45),
                                    width: isSelected ? 2.6 : 1.5,
                                  ),
                                  boxShadow: isSelected
                                      ? [
                                          BoxShadow(
                                            color: childTheme.primaryColor.withValues(alpha: 0.45),
                                            blurRadius: 10,
                                            offset: const Offset(0, 3),
                                          ),
                                        ]
                                      : [],
                                ),
                                child: ClipOval(
                                  child: Image.asset(
                                    imagePath,
                                    fit: BoxFit.cover,
                                    cacheWidth: 200,
                                    errorBuilder: (_, __, ___) => Container(
                                      color: childTheme.primaryColor.withValues(alpha: 0.3),
                                      alignment: Alignment.center,
                                      child: Text(
                                        emoji,
                                        style: const TextStyle(fontSize: 26),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                label,
                                style: GoogleFonts.nunito(
                                  fontSize: 12.5,
                                  fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white.withValues(alpha: 0.78),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 4. Recent Stories Header
                  Text(
                    'Recent Stories',
                    style: GoogleFonts.baloo2(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),

          if (recentStoryCards.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: Text(
                    recentGeneratedEntries.isEmpty
                        ? 'No recent stories yet — view one of your generated stories!'
                        : 'No recent stories match your filter',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.nunito(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: gridColumns,
                  childAspectRatio: 0.78,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 18,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => BouncyListEntry(
                    index: index,
                    child: recentStoryCards[index],
                  ),
                  childCount: recentCount,
                ),
              ),
            ),

          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
            sliver: SliverToBoxAdapter(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      _selectedHomeCategory == 'All'
                          ? (_hasPickedHomeCategory
                              ? 'All Stories 🌟'
                              : 'Featured Adventures 🌟')
                          : '$_selectedHomeCategory Stories 🌟',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.baloo2(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFBBF24).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFBBF24).withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      _selectedHomeCategory == 'All' ? 'Explore' : _selectedHomeCategory,
                      style: GoogleFonts.nunito(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFFFBBF24),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (combinedCategoryCards.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: Text(
                    'No stories match this category yet',
                    style: GoogleFonts.nunito(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: gridColumns,
                  childAspectRatio: 0.78,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 18,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => BouncyListEntry(
                    index: index,
                    child: combinedCategoryCards[index],
                  ),
                  childCount: combinedCategoryCards.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPredefinedStoryCard(PredefinedStory predefined) {
    final spineColor = predefined.themeColor;

    // Determine cover graphic: always use scene 1 image when available, else rich theme cover
    Widget buildFallbackPredefinedCover() => Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            predefined.themeColor,
            const Color(0xFF1E1B4B),
          ],
        ),
      ),
      child: Center(
        child: Text(
          predefined.coverEmoji,
          style: const TextStyle(fontSize: 48),
        ),
      ),
    );

    final firstSceneCover = predefined.firstSceneCoverImage;
    Widget coverGraphic;
    if (firstSceneCover != null && firstSceneCover.isNotEmpty) {
      if (firstSceneCover.startsWith('http://') || firstSceneCover.startsWith('https://')) {
        coverGraphic = Image.network(
          firstSceneCover,
          fit: BoxFit.cover,
          alignment: Alignment.center,
          cacheWidth: 420,
          errorBuilder: (_, __, ___) => buildFallbackPredefinedCover(),
        );
      } else {
        coverGraphic = Image.asset(
          firstSceneCover,
          fit: BoxFit.cover,
          alignment: Alignment.center,
          cacheWidth: 420,
          errorBuilder: (_, __, ___) => buildFallbackPredefinedCover(),
        );
      }
    } else {
      coverGraphic = buildFallbackPredefinedCover();
    }

    return BouncyButton(
      onTap: () => _openPredefinedStory(predefined),
      child: Container(
        margin: const EdgeInsets.only(right: 6, bottom: 6),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // 1. 3D Spine / Page Edge protruding on the right edge
            Positioned(
              top: 5,
              bottom: 5,
              right: -7,
              child: Container(
                width: 12,
                decoration: BoxDecoration(
                  color: spineColor,
                  borderRadius: const BorderRadius.only(
                    topRight: Radius.circular(8),
                    bottomRight: Radius.circular(8),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 8,
                      offset: const Offset(4, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Container(width: 1, color: Colors.white.withValues(alpha: 0.4)),
                    Container(width: 1, color: Colors.black.withValues(alpha: 0.2)),
                  ],
                ),
              ),
            ),

            // 2. Main Hardcover Book Front Cover
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    // Full bleed cover illustration
                    Positioned.fill(child: coverGraphic),

                    // Dark gradient overlay at bottom for title text readability
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.2, 0.6, 1.0],
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.3),
                              Colors.black.withValues(alpha: 0.9),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Clean Story Title Only at Bottom
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 12,
                      child: Text(
                        predefined.title,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.baloo2(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          height: 1.15,
                          shadows: const [
                            Shadow(color: Colors.black, blurRadius: 6, offset: Offset(0, 1)),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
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

  Widget _build3DBookCard(Map<String, dynamic> story) {
    final storyId = story['id'].toString();
    final isFav = _favoriteStoryIds.contains(storyId);
    final title = story['title'] ?? 'A Fun Story';

    // Spine page edge accent colors matching reference image (Emerald, Purple, Cyan, Magenta, Gold)
    final spineColors = [
      const Color(0xFF10B981), // Emerald green
      const Color(0xFF8B5CF6), // Royal Purple
      const Color(0xFF38BDF8), // Bright Sky Blue
      const Color(0xFFEC4899), // Hot Pink
      const Color(0xFFFBBF24), // Golden Amber
    ];
    final spineColor = spineColors[storyId.hashCode.abs() % spineColors.length];

    // Use the story's first generated scene image as its book cover (with graceful fallback)
    final Widget coverGraphic = StoryCoverService.buildCoverWidget(
      story: story,
      fit: BoxFit.cover,
    );

    return BouncyButton(
      onTap: () => _openStory(story),
      child: Container(
        margin: const EdgeInsets.only(right: 6, bottom: 6),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // 1. 3D Spine / Page Edge protruding on the right edge
            Positioned(
              top: 5,
              bottom: 5,
              right: -7,
              child: Container(
                width: 12,
                decoration: BoxDecoration(
                  color: spineColor,
                  borderRadius: const BorderRadius.only(
                    topRight: Radius.circular(8),
                    bottomRight: Radius.circular(8),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.4),
                      blurRadius: 8,
                      offset: const Offset(4, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Container(width: 1, color: Colors.white.withOpacity(0.4)),
                    Container(width: 1, color: Colors.black.withOpacity(0.2)),
                  ],
                ),
              ),
            ),

            // 2. Main Hardcover Book Front Cover
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.45),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    // Full bleed cover illustration
                    Positioned.fill(child: coverGraphic),

                    // Dark gradient overlay at bottom for crisp title text
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.25, 0.65, 1.0],
                            colors: [
                              Colors.transparent,
                              Colors.black.withOpacity(0.25),
                              Colors.black.withOpacity(0.88),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Top Right 3-dot Action Menu (Favorite & Delete)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: const Color(0xB30F172A), // Midnight translucent glass
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0x66FDE047), // Soft golden starlight border
                            width: 1.2,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Theme(
                          data: Theme.of(context).copyWith(
                            popupMenuTheme: PopupMenuThemeData(
                              color: const Color(0xF20F172A),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: const BorderSide(
                                  color: Color(0x55FDE047),
                                  width: 1.2,
                                ),
                              ),
                              elevation: 12,
                              shadowColor: Colors.black54,
                            ),
                          ),
                          child: PopupMenuButton<String>(
                            padding: EdgeInsets.zero,
                            iconSize: 18,
                            icon: const Icon(
                              Icons.more_vert_rounded,
                              color: Color(0xFFFDE047),
                            ),
                            offset: const Offset(0, 34),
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
                              PopupMenuItem<String>(
                                value: 'fav',
                                height: 38,
                                child: Row(
                                  children: [
                                    Icon(
                                      isFav ? Icons.favorite_rounded : Icons.favorite_outline_rounded,
                                      color: const Color(0xFFEC4899),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      isFav ? 'Unfavorite' : 'Favorite',
                                      style: GoogleFonts.baloo2(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const PopupMenuDivider(height: 1),
                              PopupMenuItem<String>(
                                value: 'delete',
                                height: 38,
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.delete_outline_rounded,
                                      color: Color(0xFFFB7185),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Delete Story',
                                      style: GoogleFonts.baloo2(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFFFB7185),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Book Title Only at Bottom
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 12,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.baloo2(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          height: 1.15,
                          shadows: [
                            const Shadow(
                              color: Colors.black,
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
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
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 56,
            height: 56,
            child: StoryCoverService.buildCoverWidget(
              story: story,
              fit: BoxFit.cover,
            ),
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
            Theme(
              data: Theme.of(context).copyWith(
                popupMenuTheme: PopupMenuThemeData(
                  color: const Color(0xF20F172A),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(
                      color: Color(0x55FDE047),
                      width: 1.2,
                    ),
                  ),
                  elevation: 12,
                  shadowColor: Colors.black54,
                ),
              ),
              child: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, color: Color(0xFFFDE047)),
                offset: const Offset(0, 40),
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
                  PopupMenuItem<String>(
                    value: 'fav',
                    height: 38,
                    child: Row(
                      children: [
                        Icon(
                          isFav ? Icons.favorite_rounded : Icons.favorite_outline_rounded,
                          color: const Color(0xFFEC4899),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isFav ? 'Unfavorite' : 'Favorite',
                          style: GoogleFonts.baloo2(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(height: 1),
                  PopupMenuItem<String>(
                    value: 'delete',
                    height: 38,
                    child: Row(
                      children: [
                        const Icon(
                          Icons.delete_outline_rounded,
                          color: Color(0xFFFB7185),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Delete Story',
                          style: GoogleFonts.baloo2(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFFFB7185),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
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
          Center(
            child: SizedBox(
              width: 170,
              height: 160,
              child: Lottie.asset(
                'assets/animations/Yay Jump.json',
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => const Icon(
                  Icons.auto_awesome_rounded,
                  size: 70,
                  color: Color(0xFFEC4899),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Need an idea?',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.baloo2(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              InkWell(
                key: const ValueKey('create_refresh_ai_recs_btn'),
                onTap: _isLoadingPromptIdeas
                    ? null
                    : () => _generateFreshRecommendations(forceRefresh: true),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.refresh_rounded,
                    size: 20,
                    color: _isLoadingPromptIdeas
                        ? Colors.white38
                        : const Color(0xFFFDE047),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_isLoadingPromptIdeas && _promptIdeas.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: const Color(0xFFD8B4FE).withValues(alpha: 0.4),
                  width: 1.4,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Color(0xFFFDE047),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      'Generating fresh ideas from your interests...',
                      style: GoogleFonts.nunito(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (_promptIdeas.isEmpty)
            BouncyButton(
              onTap: () => _generateFreshRecommendations(forceRefresh: true),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: const Color(0xFFD8B4FE).withValues(alpha: 0.5),
                    width: 1.4,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.refresh_rounded, color: Color(0xFFFDE047), size: 20),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Could not load AI story ideas. Tap to retry.',
                        style: GoogleFonts.nunito(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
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
              );
            }),
          ),
          const SizedBox(height: 36),
          BouncyButton(
            onTap: _isGenerating ? null : _generateStory,
            child: Container(
              height: 60,
              decoration: BoxDecoration(
                color: const Color(0xFF8B5CF6),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF8B5CF6).withValues(alpha: 0.45),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  )
                ],
              ),
              alignment: Alignment.center,
              child: Text(
                _isGenerating ? 'Writing Magic...' : 'Create Story',
                style: GoogleFonts.baloo2(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 2: GENERATED STORIES & FAVORITES LIBRARY VIEW
  // ==========================================
  Widget _buildLibraryTab() {
    final childTheme = ChildAppTheme.getTheme(appThemeNotifier.value);
    final q = _librarySearchQuery.trim().toLowerCase();
    final allFiltered = _pastStories.where((s) {
      final title = (s['title'] ?? '').toString().toLowerCase();
      final prompt = (s['prompt'] ?? '').toString().toLowerCase();
      return q.isEmpty || title.contains(q) || prompt.contains(q);
    }).toList();

    final filteredStories = _libraryFilterIndex == 0
        ? allFiltered
        : allFiltered
            .where((s) => _favoriteStoryIds.contains(s['id'].toString()))
            .toList();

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
                      color: _libraryFilterIndex == 0
                          ? const Color(0xFF7C3AED)
                          : Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _libraryFilterIndex == 0
                            ? const Color(0xFF8B5CF6)
                            : Colors.white.withValues(alpha: 0.12),
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        'All Stories',
                        style: GoogleFonts.baloo2(
                          fontWeight: FontWeight.bold,
                          color: _libraryFilterIndex == 0
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.6),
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
                      color: _libraryFilterIndex == 1
                          ? const Color(0xFF7C3AED)
                          : Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _libraryFilterIndex == 1
                            ? const Color(0xFF8B5CF6)
                            : Colors.white.withValues(alpha: 0.12),
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        'Favorites',
                        style: GoogleFonts.baloo2(
                          fontWeight: FontWeight.bold,
                          color: _libraryFilterIndex == 1
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.6),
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
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 1.3,
              ),
            ),
            child: TextField(
              controller: _librarySearchController,
              onChanged: (val) {
                setState(() {
                  _librarySearchQuery = val;
                });
              },
              style: GoogleFonts.nunito(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
              decoration: InputDecoration(
                hintText: 'Search generated stories...',
                hintStyle: GoogleFonts.nunito(
                  color: Colors.white.withValues(alpha: 0.4),
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: Colors.white.withValues(alpha: 0.55),
                ),
                suffixIcon: _librarySearchQuery.isNotEmpty
                    ? GestureDetector(
                        onTap: () {
                          _librarySearchController.clear();
                          setState(() => _librarySearchQuery = '');
                        },
                        child: Icon(
                          Icons.close_rounded,
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      )
                    : null,
                border: InputBorder.none,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refreshData,
            color: childTheme.primaryColor,
            child: _isLoadingStories && _pastStories.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF7C3AED)),
                  )
                : filteredStories.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        children: [
                          Container(
                            constraints: BoxConstraints(
                              minHeight:
                                  MediaQuery.of(context).size.height * 0.45,
                            ),
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 24,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (q.isNotEmpty)
                                  SizedBox(
                                    key: const ValueKey(
                                      'empty_search_stories_animation',
                                    ),
                                    width: 100,
                                    height: 100,
                                    child: ColorFiltered(
                                      colorFilter: const ColorFilter.mode(
                                        Color(0xFFC4B5FD),
                                        BlendMode.srcIn,
                                      ),
                                      child: Lottie.asset(
                                        'assets/animations/icons8_search_animated.json',
                                        fit: BoxFit.contain,
                                        repeat: true,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(
                                          Icons.search_off_rounded,
                                          size: 56,
                                          color: Color(0xFFC4B5FD),
                                        ),
                                      ),
                                    ),
                                  )
                                else if (_libraryFilterIndex == 1)
                                  SizedBox(
                                    key: const ValueKey(
                                      'empty_favorites_animation',
                                    ),
                                    width: 120,
                                    height: 120,
                                    child: Lottie.network(
                                      'https://assets-v2.lottiefiles.com/a/d5ca9f14-1150-11ee-833c-7b3f8e11973e/7rh2IY8LZZ.json',
                                      fit: BoxFit.contain,
                                      repeat: true,
                                      errorBuilder: (_, __, ___) =>
                                          Lottie.asset(
                                        'assets/animations/empty_favorites_star.json',
                                        fit: BoxFit.contain,
                                        repeat: true,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(
                                          Icons.star_rounded,
                                          size: 64,
                                          color: Color(0xFFFDE047),
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  SizedBox(
                                    key: const ValueKey(
                                      'empty_all_stories_animation',
                                    ),
                                    width: 150,
                                    height: 150,
                                    child: Lottie.asset(
                                      'assets/animations/reading_book.json',
                                      fit: BoxFit.contain,
                                      repeat: true,
                                      errorBuilder: (_, __, ___) =>
                                          const Icons8AnimatedIcon(
                                        iconId: 'Gvq4CL3hxDVR',
                                        fallbackAsset:
                                            'assets/animations/icons8_stories_book.json',
                                        fallbackIcon:
                                            Icons.auto_stories_rounded,
                                        fallbackColor: Color(0xFFFDE047),
                                        size: 96,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 14),
                                Text(
                                  q.isNotEmpty
                                      ? 'No matching generated stories.'
                                      : _libraryFilterIndex == 1
                                          ? 'No favorite stories yet.'
                                          : 'No generated stories yet.',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.nunito(
                                    color: Colors.white.withValues(alpha: 0.72),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : GridView.builder(
                        key: const ValueKey('generated_stories_grid'),
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.only(
                          left: 16,
                          right: 24,
                          bottom: 32,
                          top: 8,
                        ),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: (kIsWeb && MediaQuery.of(context).size.width >= 1100)
                              ? 5
                              : (MediaQuery.of(context).size.width >= 820
                                  ? 4
                                  : (MediaQuery.of(context).size.width >= 550
                                      ? 3
                                      : 2)),
                          childAspectRatio: 0.76,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 20,
                        ),
                        itemCount: filteredStories.length,
                        itemBuilder: (context, index) {
                          final story = filteredStories[index];
                          return KeyedSubtree(
                            key: ValueKey('lib_${story['id'] ?? index}'),
                            child: BouncyListEntry(
                              index: index,
                              child: _build3DBookCard(story),
                            ),
                          );
                        },
                      ),
          ),
        ),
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
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C3AED).withOpacity(0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                )
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Lottie.asset(
                      'assets/animations/Castle dragon palace.json',
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFF2E0836), Color(0xFF701A75)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.black.withValues(alpha: 0.4),
                            Colors.transparent,
                          ],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                      ),
                    ),
                  ),
                  Padding(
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
                        child: ClipOval(
                          child: StoryAvatars.buildCircle(
                            index: _profileAvatarIndex,
                            size: 88,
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
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ).animate().fade(duration: 300.ms).scale(begin: const Offset(0.95, 0.95)),

          const SizedBox(height: 28),

          // 2. Basic Information Section Title
          _buildSectionHeader(
            icon: Icons.person_rounded,
            iconAsset: 'assets/images/icons8-settings-basic.png',
            label: 'Basic Information',
          ),
          const SizedBox(height: 12),

          // Basic Info Matching Child Profile Screen (3 Separate Styled Containers)
          _buildBasicInfoMatchingChildProfile(),

          const SizedBox(height: 28),

          // 3. Preferences Section Title
          _buildSectionHeader(
            icon: Icons.favorite_rounded,
            iconAsset: 'assets/images/icons8-settings-preferences.png',
            label: 'Preferences',
          ),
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
                // Interests Row
                _buildClickablePreferenceRow(
                  icon: Icons.favorite_rounded,
                  iconAsset: 'assets/images/icons8-settings-interests.png',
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
          _buildSectionHeader(
            icon: Icons.menu_book_rounded,
            iconAsset: 'assets/images/icons8-book-100.png',
            label: 'Reading Preferences',
          ),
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
                // Preferred Story Length Row
                _buildClickablePreferenceRow(
                  icon: Icons.access_time_rounded,
                  iconAsset: 'assets/images/icons8-settings-length.png',
                  iconBg: const Color(0xFFFFF7ED),
                  iconColor: const Color(0xFFEA580C),
                  title: 'Preferred Story Length',
                  subtitle: _profileStoryLength,
                  onTap: _showLengthPicker,
                ),
              ],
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
                          _saveProfileSettings(silent: true);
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
                          appThemeNotifier.value = t;
                          _saveProfileSettings(silent: true);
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
    final selected = _getSelectedInterestList().toSet();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF2E0836),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(32),
          topRight: Radius.circular(32),
        ),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Pick Interests',
                          style: GoogleFonts.baloo2(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          '${selected.length} selected',
                          style: GoogleFonts.nunito(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFFFDE047),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(context).size.height * 0.5,
                      ),
                      child: SingleChildScrollView(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 10,
                          children: InterestRecommendations.allInterests.map((item) {
                            final isPicked = selected.contains(item.title);
                            return GestureDetector(
                              onTap: () {
                                setSheetState(() {
                                  if (isPicked && selected.length > 1) {
                                    selected.remove(item.title);
                                  } else {
                                    selected.add(item.title);
                                  }
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: isPicked
                                      ? const Color(0xFF8B5CF6)
                                      : Colors.white.withOpacity(0.08),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isPicked
                                        ? const Color(0xFFFDE047)
                                        : Colors.white.withOpacity(0.18),
                                    width: isPicked ? 1.8 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Image.asset(
                                      item.iconAsset,
                                      width: 20,
                                      height: 20,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => Text(item.emoji),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      item.title,
                                      style: GoogleFonts.nunito(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF8B5CF6),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: () {
                        setState(() {
                          _profileInterests = selected.join(', ');
                        });
                        _generateFreshRecommendations();
                        _saveProfileSettings(silent: true);
                        Navigator.pop(sheetCtx);
                      },
                      child: Text(
                        'Done',
                        style: GoogleFonts.baloo2(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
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
                          _saveProfileSettings(silent: true);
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
    final storyLengths = const [
      {'key': 'Short', 'sub': '3–5 min', 'db': 'Short (3–5 min)'},
      {'key': 'Medium', 'sub': '5–10 min', 'db': 'Medium (5–10 min)'},
      {'key': 'Long', 'sub': '10–15 min', 'db': 'Long (10–15 min)'},
    ];

    String currentKey = 'Short';
    if (_profileStoryLength.toLowerCase().startsWith('medium')) {
      currentKey = 'Medium';
    } else if (_profileStoryLength.toLowerCase().startsWith('long')) {
      currentKey = 'Long';
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF2E0836),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(32),
          topRight: Radius.circular(32),
        ),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Image.asset(
                          'assets/images/icons8-settings-length.png',
                          width: 26,
                          height: 26,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.access_time_rounded,
                            color: Color(0xFFFDE047),
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Story Length',
                          style: GoogleFonts.baloo2(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: storyLengths.map((len) {
                        final key = len['key']!;
                        final isSelected = currentKey == key;
                        return Expanded(
                          child: GestureDetector(
                            onTap: () {
                              setSheetState(() => currentKey = key);
                              setState(() {
                                _profileStoryLength = len['db']!;
                                _childData['preferred_story_length'] = len['db']!;
                              });
                              _saveProfileSettings(silent: true);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              margin: EdgeInsets.only(right: key != 'Long' ? 10 : 0),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0xFF8B5CF6).withValues(alpha: 0.85)
                                    : const Color(0xFF4A0E4E).withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isSelected
                                      ? const Color(0xFFFDE047)
                                      : Colors.white.withValues(alpha: 0.2),
                                  width: isSelected ? 2.0 : 1.1,
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: const Color(0xFF8B5CF6).withValues(alpha: 0.45),
                                          blurRadius: 12,
                                          offset: const Offset(0, 4),
                                        ),
                                      ]
                                    : [],
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    key,
                                    style: GoogleFonts.baloo2(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    len['sub']!,
                                    style: GoogleFonts.nunito(
                                      fontSize: 12,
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
                    const SizedBox(height: 20),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF8B5CF6),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: () => Navigator.pop(sheetCtx),
                      child: Text(
                        'Done',
                        style: GoogleFonts.baloo2(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showNarratorVoicePicker() {
    String selectedVoice = _profileNarratorVoice;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF2E0836),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(32),
          topRight: Radius.circular(32),
        ),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Image.asset(
                          'assets/images/icons8-mic-100.png',
                          width: 28,
                          height: 28,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.record_voice_over_rounded,
                            color: Color(0xFFFDE047),
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Narrator Voice',
                          style: GoogleFonts.baloo2(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(context).size.height * 0.45,
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          children: AzureTtsService.narratorVoiceOptions.map((voice) {
                            final isSelected = selectedVoice == voice;
                            return GestureDetector(
                              onTap: () {
                                setSheetState(() => selectedVoice = voice);
                                setState(() => _profileNarratorVoice = voice);
                                AzureTtsService.selectedNarratorVoiceNotifier.value = voice;
                                _saveProfileSettings(silent: true);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 13,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? const Color(0xFF8B5CF6).withValues(alpha: 0.85)
                                      : const Color(0xFF4A0E4E).withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isSelected
                                        ? const Color(0xFFFDE047)
                                        : Colors.white.withValues(alpha: 0.2),
                                    width: isSelected ? 2.0 : 1.1,
                                  ),
                                  boxShadow: isSelected
                                      ? [
                                          BoxShadow(
                                            color: const Color(0xFF8B5CF6)
                                                .withValues(alpha: 0.45),
                                            blurRadius: 12,
                                            offset: const Offset(0, 4),
                                          ),
                                        ]
                                      : [],
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.graphic_eq_rounded,
                                      color: isSelected
                                          ? const Color(0xFFFDE047)
                                          : Colors.white70,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        voice,
                                        style: GoogleFonts.nunito(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    if (isSelected)
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        color: Color(0xFFFDE047),
                                        size: 22,
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF8B5CF6),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: () => Navigator.pop(sheetCtx),
                      child: Text(
                        'Done',
                        style: GoogleFonts.baloo2(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // --- Widget helper for section headers (Basic Info, Preferences) ---
  Widget _buildIcons8Icon(
    String assetPath, {
    required IconData fallbackIcon,
    required Color fallbackColor,
    double size = 24,
  }) {
    return Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => Icon(fallbackIcon, color: fallbackColor, size: size),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required String label,
    String? iconAsset,
  }) {
    return Row(
      children: [
        if (iconAsset != null)
          _buildIcons8Icon(
            iconAsset,
            fallbackIcon: icon,
            fallbackColor: const Color(0xFFA78BFA),
            size: 26,
          )
        else
          Icon(icon, color: const Color(0xFFA78BFA), size: 20),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.baloo2(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  // --- Widget helper for simple list item options inside Cozy Dark Glass cards ---
  Widget _buildClickablePreferenceRow({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    String? iconAsset,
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
            _buildPreferenceIconBg(icon, iconBg, iconColor, iconAsset: iconAsset),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.baloo2(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.nunito(
                      fontSize: 12.5,
                      height: 1.25,
                      color: Colors.white.withOpacity(0.72),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.white.withOpacity(0.7)),
          ],
        ),
      ),
    );
  }

  Widget _buildPreferenceIconBg(
    IconData icon,
    Color bg,
    Color itemColor, {
    String? iconAsset,
  }) {
    if (iconAsset != null) {
      return Container(
        width: 44,
        height: 44,
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: bg.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: itemColor.withValues(alpha: 0.28),
            width: 1,
          ),
        ),
        child: _buildIcons8Icon(
          iconAsset,
          fallbackIcon: icon,
          fallbackColor: itemColor,
          size: 28,
        ),
      );
    }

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
      isScrollControlled: true,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF2E0836),
            borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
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
                  const SizedBox(height: 18),
                  Text(
                    'Choose Avatar',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.baloo2(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    'Pick a storybook companion that matches your child best! ✨',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.nunito(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: 20),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      childAspectRatio: 0.78,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 14,
                    ),
                    itemCount: StoryAvatars.all.length,
                    itemBuilder: (context, index) {
                      final avatar = StoryAvatars.all[index];
                      final isSelected = _profileAvatarIndex == index;

                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _profileAvatarIndex = index;
                            _syncActiveChildLocally(avatarIndex: index);
                          });
                          _saveProfileSettings(silent: true);
                          Navigator.pop(context);
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.all(2.5),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSelected
                                          ? const Color(0xFFFDE047)
                                          : Colors.white.withValues(alpha: 0.2),
                                      width: isSelected ? 2.6 : 1.2,
                                    ),
                                    boxShadow: isSelected
                                        ? [
                                            BoxShadow(
                                              color: const Color(0xFFEC4899)
                                                  .withValues(alpha: 0.4),
                                              blurRadius: 10,
                                              offset: const Offset(0, 3),
                                            ),
                                          ]
                                        : [],
                                  ),
                                  child: StoryAvatars.buildCircle(
                                    index: index,
                                    size: 62,
                                  ),
                                ),
                                if (isSelected)
                                  Positioned(
                                    top: 0,
                                    right: 0,
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFFDE047),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.check,
                                        color: Color(0xFF2E0836),
                                        size: 11,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              avatar.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.baloo2(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: isSelected
                                    ? const Color(0xFFFDE047)
                                    : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
            ],
          ),
        ),
      ),
        );
      },
    );
  }

  // ==========================================
  // TAB 4: SETTINGS VIEW
  // ==========================================
  Widget _buildChildProfileCard(
    Map<String, dynamic> child, {
    BuildContext? dialogContext,
    VoidCallback? onDeleted,
  }) {
    final cid = (child['id'] ?? '').toString();
    final isActive = cid == _currentChildId;
    final displayName = isActive && _settingsNameController.text.trim().isNotEmpty
        ? _settingsNameController.text.trim()
        : (child['name'] ?? 'Buddy').toString();
    final displayAge = isActive ? _profileAge : (child['age'] ?? 7);
    final displayGender =
        isActive ? _profileGender : (child['gender'] ?? 'Boy').toString();
    final avatarIndex = isActive
        ? _profileAvatarIndex
        : (_childAvatarIndices[cid] ??
                (child['avatar_index'] is int ? child['avatar_index'] as int : 0))
            .clamp(0, StoryAvatars.all.length - 1);

    return BouncyButton(
      key: ValueKey('child_profile_card_$cid'),
      onTap: () async {
        await _switchActiveChild(child);
        if (dialogContext != null && dialogContext.mounted) {
          Navigator.pop(dialogContext);
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isActive
                ? [
                    const Color(0xFF8B5CF6).withValues(alpha: 0.52),
                    const Color(0xFFEC4899).withValues(alpha: 0.36),
                  ]
                : [
                    Colors.white.withValues(alpha: 0.08),
                    Colors.white.withValues(alpha: 0.03),
                  ],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isActive
                ? const Color(0xFFFDE047)
                : Colors.white.withValues(alpha: 0.16),
            width: isActive ? 2.0 : 1.2,
          ),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: const Color(0xFFEC4899).withValues(alpha: 0.25),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [],
        ),
        child: Row(
          children: [
            StoryAvatars.buildCircle(
              index: avatarIndex,
              size: 48,
              animate: isActive,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.baloo2(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.15,
                    ),
                  ),
                  Text(
                    '$displayAge yrs • $displayGender',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.nunito(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.74),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isActive
                    ? const Color(0xFFFDE047)
                    : Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                isActive ? 'Active' : 'Switch',
                style: GoogleFonts.nunito(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: isActive
                      ? const Color(0xFF2E0836)
                      : Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ),
            if (_parentChildren.length > 1) ...[
              const SizedBox(width: 8),
              GestureDetector(
                key: ValueKey('delete_child_btn_$cid'),
                onTap: () async {
                  final removed = await _confirmDeleteChild(child);
                  if (removed) onDeleted?.call();
                },
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.42),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    color: Colors.white70,
                    size: 14,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showChildrenSwitcherPopup() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Dialog(
              key: const ValueKey('children_picker_popup'),
              backgroundColor: const Color(0xFF2E0836),
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 22,
                vertical: 28,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
                side: BorderSide(
                  color: Colors.white.withValues(alpha: 0.22),
                  width: 1.5,
                ),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 440,
                  maxHeight: MediaQuery.of(ctx).size.height * 0.72,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          _buildIcons8Icon(
                            'assets/images/icons8-family-96.png',
                            fallbackIcon: Icons.family_restroom_rounded,
                            fallbackColor: const Color(0xFFFDE047),
                            size: 26,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Children Accounts (${_parentChildren.length})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.baloo2(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(dialogCtx),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Colors.white70,
                            ),
                            tooltip: 'Close',
                          ),
                        ],
                      ),
                      Text(
                        'Tap any child card below to switch profiles.',
                        style: GoogleFonts.nunito(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const BouncingScrollPhysics(),
                          itemCount: _parentChildren.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, idx) => _buildChildProfileCard(
                            _parentChildren[idx],
                            dialogContext: dialogCtx,
                            onDeleted: () {
                              if (dialogCtx.mounted) {
                                setDialogState(() {});
                              }
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      BouncyButton(
                        onTap: () {
                          Navigator.pop(dialogCtx);
                          _showAddChildBottomSheet();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF8B5CF6),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF8B5CF6).withValues(alpha: 0.45),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _buildIcons8Icon(
                                'assets/images/icons8-add-child-96.png',
                                fallbackIcon: Icons.person_add_alt_1_rounded,
                                fallbackColor: Colors.white,
                                size: 22,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Add Another Child',
                                style: GoogleFonts.baloo2(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildChildrenProfilesSection() {
    final activeName = _settingsNameController.text.trim().isNotEmpty
        ? _settingsNameController.text.trim()
        : (_childData['name'] ?? 'Buddy').toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeader(
          icon: Icons.family_restroom_rounded,
          iconAsset: 'assets/images/icons8-family-96.png',
          label: 'Children Profiles (${_parentChildren.length})',
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.08),
                Colors.white.withValues(alpha: 0.02),
              ],
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.14),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF7C3AED).withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  StoryAvatars.buildCircle(
                    index: _profileAvatarIndex,
                    size: 46,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.baloo2(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            height: 1.15,
                          ),
                        ),
                        Text(
                          '$_profileAge yrs • $_profileGender • Active',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.nunito(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFFFDE047),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  BouncyButton(
                    key: const ValueKey('settings_view_children_btn'),
                    onTap: _showChildrenSwitcherPopup,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF7C3AED).withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFFA78BFA).withValues(alpha: 0.8),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.9),
                              shape: BoxShape.circle,
                            ),
                            child: _buildIcons8Icon(
                              'assets/images/icons8-visible-96.png',
                              fallbackIcon: Icons.visibility_rounded,
                              fallbackColor: const Color(0xFF7C3AED),
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'View',
                            style: GoogleFonts.baloo2(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14.0),
                child: Divider(height: 1, color: Colors.white.withValues(alpha: 0.1)),
              ),
              Row(
                children: [
                  Expanded(
                    child: BouncyButton(
                      key: const ValueKey('settings_add_child_btn'),
                      onTap: _showAddChildBottomSheet,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF8B5CF6).withValues(alpha: 0.24),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0xFFA78BFA).withValues(alpha: 0.55),
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildIcons8Icon(
                              'assets/images/icons8-add-child-96.png',
                              fallbackIcon: Icons.person_add_alt_1_rounded,
                              fallbackColor: Colors.white,
                              size: 24,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Add Child',
                                  maxLines: 1,
                                  style: GoogleFonts.baloo2(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: BouncyButton(
                      key: const ValueKey('settings_remove_child_btn'),
                      onTap: _showRemoveChildBottomSheet,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE11D48).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0xFFFB7185).withValues(alpha: 0.5),
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildIcons8Icon(
                              'assets/images/icons8-remove-child-96.png',
                              fallbackIcon: Icons.person_remove_rounded,
                              fallbackColor: const Color(0xFFFB7185),
                              size: 24,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Remove Child',
                                  maxLines: 1,
                                  style: GoogleFonts.baloo2(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<String> _submitNewChildFromSettings(Map<String, dynamic> input) async {
    final childName = (input['name'] ?? '').toString().trim();
    final int selectedAge = (input['age'] as int?) ?? 7;
    final String selectedGender = (input['gender'] ?? 'Boy').toString();
    final int selectedAvatarIndex = (input['avatar_index'] as int?) ?? 0;
    final List<String> selectedInterests =
        List<String>.from(input['interests'] ?? const ['Dinosaurs']);
    final String selectedLength =
        (input['preferred_story_length'] ?? 'Short (3–5 min)').toString();
    final String selectedLevel =
        (input['reading_level'] ?? 'Story Explorer').toString();
    final String selectedVoice =
        (input['narrator_voice'] ?? _profileNarratorVoice).toString();

    final Map<String, dynamic> created;
    if (widget.onAddChildOverride != null) {
      created = await widget.onAddChildOverride!(input);
    } else {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        throw Exception('Parent session expired');
      }
      created = await ActiveChildStorage.createChildProfile(
        parentId: user.id,
        parentEmail: user.email ?? '',
        name: childName,
        age: selectedAge,
        gender: selectedGender,
        avatarIndex: selectedAvatarIndex,
        interests: selectedInterests,
        readingLevel: selectedLevel,
        storyLength: selectedLength,
      );
    }

    final createdId = (created['id'] ?? '').toString();
    if (createdId.isNotEmpty) {
      _childAvatarIndices[createdId] = selectedAvatarIndex;
    }
    AzureTtsService.selectedNarratorVoiceNotifier.value = selectedVoice;

    if (mounted) {
      setState(() {
        _parentChildren.add(created);
        _seedChildDefaults(created);
        _profileAvatarIndex = selectedAvatarIndex;
        _profileInterests = selectedInterests.join(', ');
        _profileStoryLength = selectedLength;
        _profileNarratorVoice = selectedVoice;
        _profileLevel = selectedLevel == 'Little Reader'
            ? 'Beginner'
            : selectedLevel == 'Master Reader'
                ? 'Advanced'
                : 'Story Explorer';
        _pastStories = [];
        _recentPickedEntries = [];
        _favoriteStoryIds.clear();
        _hasRecordedLivePick = false;
      });
      _generateFreshRecommendations();
      if (widget.onAddChildOverride == null) {
        _loadRecentPickedStories();
        _initializeProfileAndPreferences();
        _fetchPastStories();
      }
    }
    return childName;
  }

  Future<void> _showAddChildBottomSheet() async {
    final addedName = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF2E0836),
      isScrollControlled: true,
      enableDrag: true,
      isDismissible: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (_) {
        return _AddChildSetupSheet(
          initialAvatarIndex: _parentChildren.length % StoryAvatars.all.length,
          initialVoice: _profileNarratorVoice,
          onSubmit: _submitNewChildFromSettings,
        );
      },
    );

    if (addedName != null && addedName.isNotEmpty && mounted) {
      CustomToast.showSuccess(
        context,
        'Added $addedName to your family! 🎉',
      );
    }
  }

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
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C3AED).withOpacity(0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                )
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Lottie.asset(
                      'assets/animations/Castle dragon palace.json',
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFF2E0836), Color(0xFF701A75)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.black.withValues(alpha: 0.4),
                            Colors.transparent,
                          ],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                      ),
                    ),
                  ),
                  Padding(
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
                          child: ClipOval(
                            child: StoryAvatars.buildCircle(
                              index: _profileAvatarIndex,
                              size: 88,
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
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ).animate().fade(duration: 300.ms).scale(begin: const Offset(0.95, 0.95)),

          const SizedBox(height: 22),

          // 2. Family Children Switcher & Add Child Setup
          _buildChildrenProfilesSection(),

          const SizedBox(height: 26),

          // 2. Basic Information Section Title
          _buildSectionHeader(
            icon: Icons.person_rounded,
            iconAsset: 'assets/images/icons8-settings-basic.png',
            label: 'Basic Information',
          ),
          const SizedBox(height: 12),

          // Basic Info Matching Child Profile Screen (3 Separate Styled Containers)
          _buildBasicInfoMatchingChildProfile(),

          const SizedBox(height: 28),

          // 3. Preferences Section Title
          _buildSectionHeader(
            icon: Icons.favorite_rounded,
            iconAsset: 'assets/images/icons8-settings-preferences.png',
            label: 'Preferences',
          ),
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
                // Interests Row
                _buildClickablePreferenceRow(
                  icon: Icons.favorite_rounded,
                  iconAsset: 'assets/images/icons8-settings-interests.png',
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
          _buildSectionHeader(
            icon: Icons.menu_book_rounded,
            iconAsset: 'assets/images/icons8-book-100.png',
            label: 'Reading Preferences',
          ),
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
                // Preferred Story Length Row
                _buildClickablePreferenceRow(
                  icon: Icons.access_time_rounded,
                  iconAsset: 'assets/images/icons8-settings-length.png',
                  iconBg: const Color(0xFFFFF7ED),
                  iconColor: const Color(0xFFEA580C),
                  title: 'Preferred Story Length',
                  subtitle: _profileStoryLength,
                  onTap: _showLengthPicker,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14.0),
                  child: Divider(height: 1, color: Colors.white.withOpacity(0.1)),
                ),
                // Narrator Voice Row
                _buildClickablePreferenceRow(
                  icon: Icons.record_voice_over_rounded,
                  iconAsset: 'assets/images/icons8-mic-100.png',
                  iconBg: const Color(0xFFF3E8FF),
                  iconColor: const Color(0xFF9333EA),
                  title: 'Narrator Voice',
                  subtitle: _profileNarratorVoice,
                  onTap: _showNarratorVoicePicker,
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),

          // 5. Account & Privacy Section Title
          _buildSectionHeader(
            icon: Icons.admin_panel_settings_rounded,
            iconAsset: 'assets/images/icons8-privacy-96.png',
            label: 'Account & Privacy',
          ),
          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.08),
                  Colors.white.withValues(alpha: 0.02),
                ],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                )
              ],
            ),
            child: Column(
              children: [
                KeyedSubtree(
                  key: const ValueKey('settings_deactivate_account_btn'),
                  child: _buildClickablePreferenceRow(
                    icon: Icons.pause_circle_outline_rounded,
                    iconAsset: 'assets/images/icons8-deactivate-account-96.png',
                    iconBg: const Color(0xFF38BDF8),
                    iconColor: const Color(0xFF38BDF8),
                    title: 'Deactivate Account',
                    subtitle: 'Pause your account & reactivate anytime on login',
                    onTap: _confirmDeactivateAccount,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10.0),
                  child: Divider(height: 1, color: Colors.white.withValues(alpha: 0.1)),
                ),
                KeyedSubtree(
                  key: const ValueKey('settings_terminate_account_btn'),
                  child: _buildClickablePreferenceRow(
                    icon: Icons.delete_forever_rounded,
                    iconAsset: 'assets/images/icons8-terminate-account-96.png',
                    iconBg: const Color(0xFFFB7185),
                    iconColor: const Color(0xFFFB7185),
                    title: 'Terminate Account',
                    subtitle: 'Permanently erase account, profiles & stories',
                    onTap: _confirmTerminateAccount,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Logout Button
          Center(
            child: SizedBox(
              width: 260,
              child: BouncyButton(
                onTap: _signOut,
                child: Container(
                  height: 54,
                  decoration: BoxDecoration(
                    color: const Color(0xFF8B5CF6),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF8B5CF6).withOpacity(0.45),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      )
                    ],
                  ),
                  alignment: Alignment.center,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.92),
                              shape: BoxShape.circle,
                            ),
                            child: _buildIcons8Icon(
                              'assets/images/icons8-logout-96.png',
                              fallbackIcon: Icons.logout_rounded,
                              fallbackColor: const Color(0xFF7C3AED),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Logout Account',
                            style: GoogleFonts.baloo2(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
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

  BoxDecoration _buildBasicInfoCardDecoration() {
    return BoxDecoration(
      color: const Color(0xFF4A0E4E).withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.28),
        width: 1.3,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.3),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
        BoxShadow(
          color: const Color(0xFFEC4899).withValues(alpha: 0.2),
          blurRadius: 14,
          spreadRadius: 1,
        ),
      ],
    );
  }

  Widget _buildBasicGenderAnimationCard({
    required String label,
    required String lottieAsset,
    required bool isSelected,
    required Color accentColor,
    required IconData fallbackIcon,
    required VoidCallback onTap,
    bool compact = false,
  }) {
    return _ChildGenderOptionCard(
      label: label,
      lottieAsset: lottieAsset,
      isSelected: isSelected,
      accentColor: accentColor,
      fallbackIcon: fallbackIcon,
      compact: compact,
      onTap: onTap,
    );
  }

  Widget _buildBasicInfoMatchingChildProfile() {
    return Container(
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
          BoxShadow(
            color: const Color(0xFF7C3AED).withOpacity(0.05),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Child's Name Text Field
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF2E0836).withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.2),
                width: 1.2,
              ),
            ),
            child: TextField(
              controller: _settingsNameController,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) {
                setState(() {
                  _syncActiveChildLocally(
                    name: _settingsNameController.text.trim(),
                  );
                });
                _scheduleAutoSave();
              },
              style: GoogleFonts.nunito(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
              decoration: InputDecoration(
                hintText: "Enter your child's name",
                hintStyle: GoogleFonts.nunito(
                  fontSize: 15,
                  color: Colors.white.withValues(alpha: 0.55),
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 15,
                ),
              ),
            ),
          ),

          const SizedBox(height: 18),

          // 2. Cute Boy & Girl Lottie Animations (Compact)
          Row(
            children: [
              Expanded(
                child: _buildBasicGenderAnimationCard(
                  label: 'Boy',
                  lottieAsset: 'assets/animations/cute_boy.json',
                  isSelected: _profileGender == 'Boy',
                  accentColor: const Color(0xFF38BDF8),
                  fallbackIcon: Icons.face_rounded,
                  compact: true,
                  onTap: () {
                    setState(() {
                      _profileGender = 'Boy';
                      _syncActiveChildLocally(gender: 'Boy');
                    });
                    _saveProfileSettings(silent: true);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildBasicGenderAnimationCard(
                  label: 'Girl',
                  lottieAsset: 'assets/animations/cute_girl.json',
                  isSelected: _profileGender == 'Girl',
                  accentColor: const Color(0xFFF472B6),
                  fallbackIcon: Icons.face_3_rounded,
                  compact: true,
                  onTap: () {
                    setState(() {
                      _profileGender = 'Girl';
                      _syncActiveChildLocally(gender: 'Girl');
                    });
                    _saveProfileSettings(silent: true);
                  },
                ),
              ),
            ],
          ),

          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16.0),
            child: Divider(height: 1, color: Colors.white.withOpacity(0.1)),
          ),

          // 3. Age Selector with Icons8 + and - Icons
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              BouncyButton(
                onTap: () {
                  if (_profileAge > 3) {
                    setState(() {
                      _profileAge--;
                      _syncActiveChildLocally(age: _profileAge);
                    });
                    _saveProfileSettings(silent: true);
                  }
                },
                child: Opacity(
                  opacity: _profileAge > 3 ? 1.0 : 0.4,
                  child: Image.asset(
                    'assets/images/icons8-minus-100.png',
                    width: 54,
                    height: 54,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.remove_circle_rounded,
                      color: Colors.redAccent,
                      size: 46,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 30.0),
                child: Column(
                  children: [
                    Text(
                      '$_profileAge',
                      style: GoogleFonts.baloo2(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFFFDE047),
                        height: 1.05,
                      ),
                    ),
                    Text(
                      'Years',
                      style: GoogleFonts.nunito(
                        fontSize: 13,
                        color: Colors.white70,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              BouncyButton(
                onTap: () {
                  if (_profileAge < 12) {
                    setState(() {
                      _profileAge++;
                      _syncActiveChildLocally(age: _profileAge);
                    });
                    _saveProfileSettings(silent: true);
                  }
                },
                child: Opacity(
                  opacity: _profileAge < 12 ? 1.0 : 0.4,
                  child: Image.asset(
                    'assets/images/icons8-plus-100.png',
                    width: 54,
                    height: 54,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.add_circle_rounded,
                      color: Colors.greenAccent,
                      size: 46,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- Dynamic Header Builder with Top-Right Music Toggle Icon ---
  Widget _buildTopBar() {
    final isCreate = _currentIndex == 1;
    final isStories = _currentIndex == 2;
    final isSettings = _currentIndex == 3;
    final isHome = !isCreate && !isStories && !isSettings;
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;

    final Widget musicToggleBtn = BouncyButton(
            onTap: _toggleBgHarmonyMusic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 46,
              height: 46,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: _isBgAudioPlaying
                      ? [
                          const Color(0xFF4C1D95),
                          ChildAppTheme.getTheme(appThemeNotifier.value)
                              .primaryColor
                              .withValues(alpha: 0.65),
                        ]
                      : [
                          Colors.white.withValues(alpha: 0.14),
                          Colors.white.withValues(alpha: 0.06),
                        ],
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: _isBgAudioPlaying
                      ? const Color(0xFFFDE047)
                      : Colors.white.withValues(alpha: 0.35),
                  width: _isBgAudioPlaying ? 1.8 : 1.3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _isBgAudioPlaying
                        ? ChildAppTheme.getTheme(appThemeNotifier.value)
                            .primaryColor
                            .withValues(alpha: 0.42)
                        : Colors.black.withValues(alpha: 0.16),
                    blurRadius: _isBgAudioPlaying ? 12 : 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        _isBgAudioPlaying
                            ? const Color(0xFFFDE047)
                            : Colors.white.withValues(alpha: 0.55),
                        BlendMode.srcIn,
                      ),
                      child: Lottie.asset(
                        'assets/animations/icons8_music_animated.json',
                        fit: BoxFit.contain,
                        frameRate: const FrameRate(30),
                        repeat: true,
                        animate: _isBgAudioPlaying,
                        errorBuilder: (_, __, ___) => Icon(
                          _isBgAudioPlaying
                              ? Icons.music_note_rounded
                              : Icons.music_off_rounded,
                          color: _isBgAudioPlaying
                              ? const Color(0xFFFDE047)
                              : Colors.white.withValues(alpha: 0.6),
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  if (!_isBgAudioPlaying)
                    CustomPaint(
                      painter: _MusicMutedSlashPainter(),
                    ),
                ],
              ),
            ),
          );

    if (isDesktopWebLayout(context)) {
      return _buildDesktopWebTopBar(
        musicToggleBtn: musicToggleBtn,
        isHome: isHome,
        isCreate: isCreate,
        isStories: isStories,
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 20.0,
        vertical: isLandscape ? 6.0 : 12.0,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: isHome
            ? [
                SizedBox(
                  width: 48,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: _showAvatarPickerBottomSheet,
                      child: Container(
                        width: 48,
                        height: 48,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white,
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.18),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: StoryAvatars.buildCircle(
                          index: _profileAvatarIndex,
                          size: 44,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Row(
                      key: const ValueKey('welcome_centered_group'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            'Welcome!',
                            key: const ValueKey('welcome_animated_text'),
                            style: GoogleFonts.baloo2(
                              fontSize: isLandscape ? 19 : 22,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.1,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        RepaintBoundary(
                          child: SizedBox(
                            key: const ValueKey('welcome_waving_animation'),
                            width: isLandscape ? 32 : 38,
                            height: isLandscape ? 32 : 38,
                            child: Lottie.asset(
                              'assets/animations/welcome_waving_character.json',
                              fit: BoxFit.contain,
                              frameRate: const FrameRate(30),
                              repeat: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: musicToggleBtn,
                  ),
                ),
              ]
            : [
                if (isCreate)
                  const SizedBox.shrink()
                else
                  Flexible(
                    child: isStories
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icons8AnimatedIcon(
                                key: const ValueKey('my_stories_header_logo'),
                                iconId: 'kyonAJDT8Lp6',
                                fallbackAsset:
                                    'assets/animations/icons8_literature_book.json',
                                fallbackIcon: Icons.auto_stories_rounded,
                                fallbackColor: const Color(0xFFFDE047),
                                size: isLandscape ? 28 : 32,
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'My Stories',
                                  style: GoogleFonts.baloo2(
                                    fontSize: isLandscape ? 20 : 24,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    height: 1.1,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          )
                        : Text(
                            'Child\'s Settings ⚙️',
                            style: GoogleFonts.baloo2(
                              fontSize: isLandscape ? 20 : 24,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.1,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                  ),
                musicToggleBtn,
              ],
      ),
    );
  }

  Widget _buildDesktopWebTopBar({
    required Widget musicToggleBtn,
    required bool isHome,
    required bool isCreate,
    required bool isStories,
  }) {
    final childTheme = ChildAppTheme.getTheme(appThemeNotifier.value);
    const navTabs = <({int index, IconData icon, String label})>[
      (index: 0, icon: Icons.home_rounded, label: 'Home'),
      (index: 1, icon: Icons.edit_rounded, label: 'Create'),
      (index: 2, icon: Icons.auto_stories_rounded, label: 'Stories'),
      (index: 3, icon: Icons.settings_rounded, label: 'Settings'),
    ];
    final String sectionTitle = isHome
        ? 'Welcome!'
        : isCreate
            ? 'Create Story'
            : isStories
                ? 'My Stories'
                : 'Child\'s Settings';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: _showAvatarPickerBottomSheet,
                      child: Container(
                        width: 44,
                        height: 44,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: StoryAvatars.buildCircle(
                          index: _profileAvatarIndex,
                          size: 40,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        sectionTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.baloo2(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: navTabs.map((tab) {
                    final selected = _currentIndex == tab.index;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => setState(() => _currentIndex = tab.index),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? childTheme.primaryColor.withValues(alpha: 0.35)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: selected
                                    ? childTheme.accentColor.withValues(alpha: 0.85)
                                    : Colors.transparent,
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  tab.icon,
                                  size: 18,
                                  color: selected
                                      ? childTheme.accentColor
                                      : Colors.white70,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  tab.label,
                                  style: GoogleFonts.nunito(
                                    fontSize: 13.5,
                                    fontWeight: selected
                                        ? FontWeight.w800
                                        : FontWeight.w700,
                                    color: selected
                                        ? childTheme.accentColor
                                        : Colors.white.withValues(alpha: 0.82),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: musicToggleBtn,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- Bottom Navigation Tab Item Builder ---
  BottomNavigationBarItem _buildNavItem({
    required IconData icon,
    required String label,
    required int index,
    String? lottieAsset,
    String? icons8Id,
  }) {
    final isSelected = _currentIndex == index;
    final childTheme = ChildAppTheme.getTheme(appThemeNotifier.value);
    return BottomNavigationBarItem(
      icon: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? childTheme.primaryColor.withValues(alpha: 0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: isSelected
              ? Border.all(color: childTheme.primaryColor, width: 1.5)
              : Border.all(color: Colors.transparent, width: 1.5),
        ),
        child: RepaintBoundary(
          child: icons8Id != null && lottieAsset != null
              ? Icons8AnimatedIcon(
                  iconId: icons8Id,
                  fallbackAsset: lottieAsset,
                  fallbackIcon: icon,
                  fallbackColor: isSelected
                      ? childTheme.accentColor
                      : Colors.white.withValues(alpha: 0.35),
                  size: 26,
                )
              : lottieAsset != null
                  ? SizedBox(
                      width: 26,
                      height: 26,
                      child: Lottie.asset(
                        lottieAsset,
                        fit: BoxFit.contain,
                        frameRate: const FrameRate(30),
                        repeat: true,
                      ),
                    )
                  : Icon(
                      icon,
                      color: isSelected
                          ? childTheme.accentColor
                          : Colors.white.withValues(alpha: 0.35),
                      size: 24,
                    ),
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
            body: Stack(
              children: [
                SafeArea(
                  child: Column(
                    children: [
                      _buildTopBar(),
                      Expanded(child: _buildBody()),
                    ],
                  ),
                ),
                // Show cat loading overlay ONLY inside the Create Story body so the
                // bottom navigation bar stays visible/interactive and other tabs don't see it.
                if (_isGenerating && _currentIndex == 1)
                  Positioned.fill(
                    child: Stack(
                      children: [
                        AbsorbPointer(
                          absorbing: true,
                          child: Container(
                            key: const ValueKey('create_story_cat_loading_overlay'),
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
                        // Top-left Cancel button to cancel generation and remove created story
                        Positioned(
                          top: 0,
                          left: 0,
                          child: SafeArea(
                            bottom: false,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 20.0,
                                vertical: MediaQuery.of(context).orientation ==
                                        Orientation.landscape
                                    ? 6.0
                                    : 12.0,
                              ),
                              child: BouncyButton(
                                key: const ValueKey('cancel_story_generation_btn'),
                                onTap: _cancelStoryGeneration,
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color(0xFF9F1239),
                                        Color(0xFF581C87),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(22),
                                    border: Border.all(
                                      color: const Color(0xFFFDA4AF).withValues(alpha: 0.85),
                                      width: 1.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF881337).withValues(alpha: 0.45),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.close_rounded,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Cancel',
                                        style: GoogleFonts.baloo2(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                          height: 1.1,
                                        ),
                                      ),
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
              ],
            ),
            bottomNavigationBar: isDesktopWebLayout(context)
                ? null
                : Container(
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
                  _buildNavItem(
                    icon: Icons.home_rounded,
                    lottieAsset: 'assets/animations/icons8-home-50.json',
                    label: 'Home',
                    index: 0,
                  ),
                  _buildNavItem(
                    icon: Icons.edit_rounded,
                    lottieAsset: 'assets/animations/icons8-pencil.json',
                    label: 'Create',
                    index: 1,
                  ),
                  _buildNavItem(
                    icon: Icons.auto_stories_rounded,
                    icons8Id: 'Gvq4CL3hxDVR',
                    lottieAsset: 'assets/animations/icons8_stories_book.json',
                    label: 'Stories',
                    index: 2,
                  ),
                  _buildNavItem(
                    icon: Icons.settings_rounded,
                    icons8Id: 'SeZvXPpZBoFn',
                    lottieAsset: 'assets/animations/icons8_settings_gears.json',
                    label: 'Settings',
                    index: 3,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Reusable Boy/Girl Lottie selection card shared across Settings and Add Child modal.
class _ChildGenderOptionCard extends StatelessWidget {
  final String label;
  final String lottieAsset;
  final bool isSelected;
  final Color accentColor;
  final IconData fallbackIcon;
  final VoidCallback onTap;
  final bool compact;

  const _ChildGenderOptionCard({
    required this.label,
    required this.lottieAsset,
    required this.isSelected,
    required this.accentColor,
    required this.fallbackIcon,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final double animSize = compact ? 54 : 96;
    final double badgeSize = compact ? 18 : 22;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedScale(
        scale: isSelected ? 1.03 : 0.96,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: compact
              ? const EdgeInsets.symmetric(vertical: 8, horizontal: 8)
              : const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? accentColor.withValues(alpha: 0.24)
                : const Color(0xFF2E0836).withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(compact ? 16 : 20),
            border: Border.all(
              color: isSelected
                  ? accentColor
                  : Colors.white.withValues(alpha: 0.18),
              width: isSelected ? 2.2 : 1.2,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: accentColor.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : [],
          ),
          child: Stack(
            alignment: Alignment.topRight,
            children: [
              SizedBox(
                width: double.infinity,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: animSize,
                      height: animSize,
                      child: AnimatedOpacity(
                        opacity: isSelected ? 1.0 : 0.72,
                        duration: const Duration(milliseconds: 200),
                        child: Lottie.asset(
                          lottieAsset,
                          fit: BoxFit.contain,
                          animate: isSelected,
                          repeat: true,
                          errorBuilder: (_, __, ___) => Icon(
                            fallbackIcon,
                            size: compact ? 34 : 52,
                            color: isSelected ? accentColor : Colors.white38,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: compact ? 4 : 6),
                    Text(
                      label,
                      style: GoogleFonts.baloo2(
                        fontSize: compact ? 14.5 : 17,
                        fontWeight: FontWeight.w800,
                        color: isSelected ? Colors.white : Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Container(
                  width: badgeSize,
                  height: badgeSize,
                  decoration: BoxDecoration(
                    color: accentColor,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: compact ? 11 : 14,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Complete Add-Child setup sheet hosted inside Settings. Owns its own
/// [TextEditingController] lifecycle so pop transitions never read a disposed controller.
class _AddChildSetupSheet extends StatefulWidget {
  final int initialAvatarIndex;
  final String initialVoice;
  final Future<String> Function(Map<String, dynamic> input) onSubmit;

  const _AddChildSetupSheet({
    required this.initialAvatarIndex,
    required this.initialVoice,
    required this.onSubmit,
  });

  @override
  State<_AddChildSetupSheet> createState() => _AddChildSetupSheetState();
}

class _AddChildSetupSheetState extends State<_AddChildSetupSheet> {
  final TextEditingController _nameCtrl = TextEditingController();
  late int _selectedAvatarIndex;
  late String _selectedVoice;
  int _selectedAge = 7;
  String _selectedGender = 'Boy';
  final Set<String> _selectedInterests = {
    'Dinosaurs',
    'Space & Rockets',
    'Cute Animals',
  };
  String _selectedLength = 'Short (3–5 min)';
  bool _isSaving = false;
  double _edgeOverscroll = 0.0;
  bool _didScrollDismiss = false;

  bool _handleScrollDismiss(ScrollNotification notification) {
    if (_isSaving || _didScrollDismiss) return false;
    if (notification is ScrollStartNotification ||
        notification is ScrollEndNotification ||
        notification is ScrollUpdateNotification) {
      _edgeOverscroll = 0.0;
      return false;
    }
    if (notification is OverscrollNotification &&
        notification.dragDetails != null &&
        notification.metrics.axis == Axis.vertical) {
      final delta = notification.overscroll;
      if ((_edgeOverscroll > 0 && delta < 0) ||
          (_edgeOverscroll < 0 && delta > 0)) {
        _edgeOverscroll = delta;
      } else {
        _edgeOverscroll += delta;
      }
      if (_edgeOverscroll.abs() >= 60.0) {
        _didScrollDismiss = true;
        if (mounted) {
          Navigator.pop(context);
        }
      }
    }
    return false;
  }

  static const List<Map<String, String>> _lengthOptions = [
    {'label': 'Short (3–5 min)', 'short': 'Short'},
    {'label': 'Medium (5–10 min)', 'short': 'Medium'},
    {'label': 'Long (10–15 min)', 'short': 'Long'},
  ];

  @override
  void initState() {
    super.initState();
    _selectedAvatarIndex = widget.initialAvatarIndex;
    _selectedVoice = widget.initialVoice;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    final childName = _nameCtrl.text.trim();
    if (childName.isEmpty) {
      CustomToast.showWarning(
        context,
        'Give your young explorer a name to add their profile.',
      );
      return;
    }
    setState(() => _isSaving = true);
    try {
      final addedName = await widget.onSubmit({
        'name': childName,
        'age': _selectedAge,
        'gender': _selectedGender,
        'avatar_index': _selectedAvatarIndex,
        'interests': _selectedInterests.toList(),
        'reading_level': 'Story Explorer',
        'preferred_story_length': _selectedLength,
        'narrator_voice': _selectedVoice,
      });
      if (mounted) {
        Navigator.pop(context, addedName);
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showError(
          context,
          'Could not add child profile: ${CustomToast.friendlyError(e)}',
        );
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottomInset),
          child: NotificationListener<ScrollNotification>(
            onNotification: _handleScrollDismiss,
            child: SingleChildScrollView(
              key: const ValueKey('add_child_scroll_view'),
              physics: const ClampingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 48,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Add Child Profile',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.baloo2(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                Text(
                  'Set up your child\'s name, avatar, age, and story preferences right here.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.nunito(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  child: TextField(
                    key: const ValueKey('add_child_name_field'),
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    style: GoogleFonts.nunito(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                    decoration: InputDecoration(
                      hintText: "Enter child's name",
                      hintStyle: GoogleFonts.nunito(
                        fontSize: 15,
                        color: Colors.white.withValues(alpha: 0.55),
                      ),
                      prefixIcon: Padding(
                        padding: const EdgeInsets.all(11),
                        child: Image.network(
                          'https://img.icons8.com/color/96/children.png',
                          width: 24,
                          height: 24,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Image.asset(
                            'assets/images/icons8-settings-basic.png',
                            width: 24,
                            height: 24,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.child_care_rounded,
                              color: Color(0xFFFDE047),
                            ),
                          ),
                        ),
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 15,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Avatar',
                  style: GoogleFonts.baloo2(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 82,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: StoryAvatars.all.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, index) {
                      final av = StoryAvatars.all[index];
                      final picked = _selectedAvatarIndex == index;
                      return GestureDetector(
                        onTap: () => setState(() => _selectedAvatarIndex = index),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: picked
                                      ? const Color(0xFFFDE047)
                                      : Colors.white.withValues(alpha: 0.2),
                                  width: picked ? 2.4 : 1.0,
                                ),
                              ),
                              child: StoryAvatars.buildCircle(
                                index: index,
                                size: 50,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              av.label,
                              style: GoogleFonts.nunito(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: picked
                                    ? const Color(0xFFFDE047)
                                    : Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _ChildGenderOptionCard(
                        label: 'Boy',
                        lottieAsset: 'assets/animations/cute_boy.json',
                        isSelected: _selectedGender == 'Boy',
                        accentColor: const Color(0xFF38BDF8),
                        fallbackIcon: Icons.face_rounded,
                        compact: true,
                        onTap: () => setState(() => _selectedGender = 'Boy'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ChildGenderOptionCard(
                        label: 'Girl',
                        lottieAsset: 'assets/animations/cute_girl.json',
                        isSelected: _selectedGender == 'Girl',
                        accentColor: const Color(0xFFF472B6),
                        fallbackIcon: Icons.face_3_rounded,
                        compact: true,
                        onTap: () => setState(() => _selectedGender = 'Girl'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      BouncyButton(
                        onTap: () {
                          if (_selectedAge > 3) {
                            setState(() => _selectedAge--);
                          }
                        },
                        child: Opacity(
                          opacity: _selectedAge > 3 ? 1.0 : 0.4,
                          child: Image.network(
                            'https://img.icons8.com/color/96/minus.png',
                            width: 38,
                            height: 38,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Image.asset(
                              'assets/images/icons8-minus-100.png',
                              width: 38,
                              height: 38,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.remove_circle_rounded,
                                color: Colors.redAccent,
                                size: 36,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          children: [
                            Text(
                              '$_selectedAge',
                              style: GoogleFonts.baloo2(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFFFDE047),
                                height: 1.05,
                              ),
                            ),
                            Text(
                              'Years',
                              style: GoogleFonts.nunito(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                      BouncyButton(
                        onTap: () {
                          if (_selectedAge < 12) {
                            setState(() => _selectedAge++);
                          }
                        },
                        child: Opacity(
                          opacity: _selectedAge < 12 ? 1.0 : 0.4,
                          child: Image.network(
                            'https://img.icons8.com/color/96/plus--v1.png',
                            width: 38,
                            height: 38,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Image.asset(
                              'assets/images/icons8-plus-100.png',
                              width: 38,
                              height: 38,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.add_circle_rounded,
                                color: Colors.greenAccent,
                                size: 36,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Interests (${_selectedInterests.length} picked)',
                  style: GoogleFonts.baloo2(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: InterestRecommendations.allInterests.map((item) {
                    final picked = _selectedInterests.contains(item.title);
                    return GestureDetector(
                      onTap: () => setState(() {
                        if (picked && _selectedInterests.length > 1) {
                          _selectedInterests.remove(item.title);
                        } else {
                          _selectedInterests.add(item.title);
                        }
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: picked
                              ? const Color(0xFF8B5CF6)
                              : Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: picked
                                ? const Color(0xFFFDE047)
                                : Colors.white.withValues(alpha: 0.16),
                            width: picked ? 1.6 : 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              item.iconAsset,
                              width: 18,
                              height: 18,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Text(item.emoji),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              item.title,
                              style: GoogleFonts.nunito(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Text(
                  'Preferred Story Length',
                  style: GoogleFonts.baloo2(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: _lengthOptions.map((opt) {
                    final dbVal = opt['label']!;
                    final picked = _selectedLength == dbVal;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedLength = dbVal),
                        child: Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: picked
                                ? const Color(0xFF8B5CF6)
                                : Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: picked
                                  ? const Color(0xFFFDE047)
                                  : Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Text(
                            opt['short']!,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.nunito(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text(
                  'Narrator Voice',
                  style: GoogleFonts.baloo2(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: AzureTtsService.narratorVoiceOptions.map((v) {
                    final picked = _selectedVoice == v;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedVoice = v),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: picked
                              ? const Color(0xFF7C3AED)
                              : Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: picked
                                ? const Color(0xFFFDE047)
                                : Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        child: Text(
                          v,
                          style: GoogleFonts.nunito(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white70,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.28),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed:
                            _isSaving ? null : () => Navigator.pop(context),
                        child: Text(
                          'Cancel',
                          style: GoogleFonts.baloo2(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        key: const ValueKey('add_child_submit_btn'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF8B5CF6),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: _isSaving ? null : _handleSubmit,
                        child: _isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                'Create Child Profile',
                                style: GoogleFonts.baloo2(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                    ),
                  ],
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

/// Draws a crisp diagonal mute slash across the circular music icon when music is OFF.
class _MusicMutedSlashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final start = Offset(size.width * 0.12, size.height * 0.12);
    final end = Offset(size.width * 0.88, size.height * 0.88);

    // Subtle dark backing stroke for contrast against the music note strokes
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = const Color(0xFF2E0836).withValues(alpha: 0.78)
        ..strokeWidth = 4.2
        ..strokeCap = StrokeCap.round,
    );

    // Clean crisp foreground cross line
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = const Color(0xFFFBCFE8)
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TerminateAccountDialog extends StatefulWidget {
  const _TerminateAccountDialog();

  @override
  State<_TerminateAccountDialog> createState() => _TerminateAccountDialogState();
}

class _TerminateAccountDialogState extends State<_TerminateAccountDialog> {
  final TextEditingController _confirmController = TextEditingController();
  String? _errorMsg;

  @override
  void dispose() {
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 400),
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF2E0836), Color(0xFF1F0A30)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: const Color(0xFFFB7185).withValues(alpha: 0.40),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.52),
              blurRadius: 28,
              offset: const Offset(0, 14),
            ),
            BoxShadow(
              color: const Color(0xFFE11D48).withValues(alpha: 0.16),
              blurRadius: 22,
              spreadRadius: 1,
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          const Color(0xFFE11D48).withValues(alpha: 0.30),
                          const Color(0xFF9F1239).withValues(alpha: 0.16),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFFFDA4AF).withValues(alpha: 0.45),
                        width: 1.2,
                      ),
                    ),
                    child: Image.asset(
                      'assets/images/icons8-status-terminated-96.png',
                      width: 30,
                      height: 30,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.delete_forever_rounded,
                        color: Color(0xFFFDA4AF),
                        size: 26,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Terminate Account?',
                          style: GoogleFonts.baloo2(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 22,
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '7-day recovery window',
                          style: GoogleFonts.nunito(
                            color: const Color(0xFFFDA4AF),
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context, false),
                    icon: Icon(
                      Icons.close_rounded,
                      color: Colors.white.withValues(alpha: 0.72),
                    ),
                    tooltip: 'Close',
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Your parent account, child profiles, preferences, illustrations, and stories will be paused now and permanently deleted after 7 days.',
                style: GoogleFonts.nunito(
                  color: Colors.white.withValues(alpha: 0.84),
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 13),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE11D48).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: const Color(0xFFFB7185).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Image.asset(
                        'assets/images/icons8-status-hourglass-96.png',
                        width: 20,
                        height: 20,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.schedule_rounded,
                          color: Color(0xFFFDE047),
                          size: 17,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '7-day grace period: sign back in within 7 days to cancel. Type DELETE below to confirm.',
                        style: GoogleFonts.nunito(
                          fontSize: 12.2,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.94),
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('terminate_confirm_field'),
                controller: _confirmController,
                textCapitalization: TextCapitalization.characters,
                style: GoogleFonts.nunito(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  letterSpacing: 1.4,
                ),
                cursorColor: const Color(0xFFFDE047),
                decoration: InputDecoration(
                  hintText: 'Type DELETE',
                  hintStyle: GoogleFonts.nunito(
                    color: Colors.white.withValues(alpha: 0.42),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                  errorText: _errorMsg,
                  errorStyle: GoogleFonts.nunito(
                    color: const Color(0xFFFDA4AF),
                    fontWeight: FontWeight.w700,
                  ),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.08),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: Color(0xFFFB7185),
                      width: 1.6,
                    ),
                  ),
                  errorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: Color(0xFFFDA4AF),
                      width: 1.4,
                    ),
                  ),
                  focusedErrorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: Color(0xFFFB7185),
                      width: 1.6,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context, false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white.withValues(alpha: 0.88),
                          backgroundColor: Colors.white.withValues(alpha: 0.06),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          'Cancel',
                          style: GoogleFonts.nunito(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: ElevatedButton(
                        key: const ValueKey('terminate_confirm_submit_btn'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE11D48),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () {
                          if (_confirmController.text.trim().toUpperCase() != 'DELETE') {
                            setState(() {
                              _errorMsg = 'Please type DELETE to continue';
                            });
                            return;
                          }
                          Navigator.pop(context, true);
                        },
                        child: Text(
                          'Terminate',
                          style: GoogleFonts.baloo2(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
