import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'login_screen.dart';
import '../widgets/custom_toast.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  bool _isLoading = true;
  int _totalUsers = 0;
  int _totalChildren = 0;
  int _totalStories = 0;
  List<Map<String, dynamic>> _recentStories = [];
  List<Map<String, dynamic>> _allUsers = [];
  String _selectedTab = 'Overview'; // Overview, Users, Stories

  @override
  void initState() {
    super.initState();
    _fetchAdminStats();
  }

  Future<void> _fetchAdminStats() async {
    setState(() => _isLoading = true);
    try {
      final client = Supabase.instance.client;

      // 1. Fetch total users (profiles) excluding the system admin
      final profilesResponse = await client.from('profiles').select();
      _allUsers = List<Map<String, dynamic>>.from(profilesResponse)
          .where((u) => (u['email'] ?? '').toString().toLowerCase() != 'admin@gmail.com')
          .toList();
      _totalUsers = _allUsers.length;

      // 2. Fetch total children
      final childrenResponse = await client.from('children').select();
      _totalChildren = childrenResponse.length;

      // 3. Fetch total stories (representing API generations)
      final storiesResponse = await client
          .from('stories')
          .select()
          .order('created_at', ascending: false);
      
      _recentStories = List<Map<String, dynamic>>.from(storiesResponse);
      _totalStories = _recentStories.length;

    } catch (e) {
      debugPrint('Admin Fetch Error: $e');
      if (mounted) {
        CustomToast.showWarning(
          context, 
          'Failed to load stats. Check Supabase RLS policies. ⚠️',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
    if (mounted) {
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => const LoginScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
          transitionDuration: const Duration(milliseconds: 500),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isDesktop = size.width > 900;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF0F172A), // Deep night sky
              Color(0xFF312E81), // Twilight purple
            ],
          ),
        ),
        child: SafeArea(
          child: Row(
            children: [
              // Navigation Sidebar for desktop
              if (isDesktop) _buildSidebar(context),

              // Main Dashboard Area
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header
                      _buildHeader(context, isDesktop),
                      const SizedBox(height: 24),

                      // Tabs for Mobile (instead of sidebar)
                      if (!isDesktop) ...[
                        _buildMobileTabs(),
                        const SizedBox(height: 16),
                      ],

                      // Stats Grid (Overview)
                      if (_selectedTab == 'Overview') ...[
                        _isLoading 
                          ? _buildStatsGridSkeleton()
                          : _buildStatsGrid(),
                        const SizedBox(height: 24),
                        Expanded(
                          child: _isLoading 
                            ? _buildListSkeleton()
                            : _buildOverviewDetails(),
                        ),
                      ],

                      // Users List Tab
                      if (_selectedTab == 'Users') ...[
                        Expanded(
                          child: _isLoading 
                            ? _buildListSkeleton()
                            : _buildUsersList(),
                        ),
                      ],

                      // Stories Tab
                      if (_selectedTab == 'Stories') ...[
                        Expanded(
                          child: _isLoading 
                            ? _buildListSkeleton()
                            : _buildStoriesList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSidebar(BuildContext context) {
    return Container(
      width: 250,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        border: Border(right: BorderSide(color: Colors.white.withOpacity(0.1))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            child: Row(
              children: [
                const Text('👑', style: TextStyle(fontSize: 32)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'StoryNest',
                        style: GoogleFonts.baloo2(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      Text(
                        'Admin Hub',
                        style: GoogleFonts.nunito(fontSize: 14, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: Colors.white24, height: 1),
          const SizedBox(height: 20),
          _buildSidebarButton('Overview', Icons.dashboard_outlined),
          _buildSidebarButton('Users', Icons.people_outline),
          _buildSidebarButton('Stories', Icons.book_outlined),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: ElevatedButton.icon(
              onPressed: _signOut,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent.withOpacity(0.2),
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: Colors.redAccent),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              icon: const Icon(Icons.logout_rounded),
              label: Text('Logout', style: GoogleFonts.nunito(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebarButton(String tabName, IconData icon) {
    final isSelected = _selectedTab == tabName;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
      child: InkWell(
        onTap: () => setState(() => _selectedTab = tabName),
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF8B5CF6) : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(icon, color: isSelected ? Colors.white : Colors.white70),
              const SizedBox(width: 16),
              Text(
                tabName,
                style: GoogleFonts.baloo2(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileTabs() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: ['Overview', 'Users', 'Stories'].map((tab) {
          final isSelected = _selectedTab == tab;
          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: ChoiceChip(
              label: Text(tab, style: GoogleFonts.baloo2(fontWeight: FontWeight.bold, fontSize: 16)),
              selected: isSelected,
              onSelected: (val) => setState(() => _selectedTab = tab),
              selectedColor: const Color(0xFF8B5CF6),
              backgroundColor: Colors.white.withOpacity(0.1),
              labelStyle: TextStyle(color: isSelected ? Colors.white : Colors.white70),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isDesktop) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'System Dashboard',
              style: GoogleFonts.baloo2(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            Text(
              'Admin Hub • Real-time Stats',
              style: GoogleFonts.nunito(
                fontSize: 16,
                color: Colors.white70,
              ),
            ),
          ],
        ),
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 28),
              onPressed: _fetchAdminStats,
            ),
            if (!isDesktop) ...[
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.logout_rounded, color: Colors.redAccent, size: 28),
                onPressed: _signOut,
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildStatsGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 800 ? 3 : 1;
        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          childAspectRatio: crossAxisCount == 3 ? 1.6 : 3,
          children: [
            _buildStatCard(
              'Registered Parents',
              '$_totalUsers',
              '👥',
              const Color(0xFF8B5CF6),
            ),
            _buildStatCard(
              'Registered Children',
              '$_totalChildren',
              '🎈',
              const Color(0xFFFBBF24),
            ),
            _buildStatCard(
              'API Story Generations',
              '$_totalStories',
              '🪄',
              const Color(0xFF10B981),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStatCard(String label, String value, String emoji, Color color) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(emoji, style: const TextStyle(fontSize: 32)),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  value,
                  style: GoogleFonts.baloo2(
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    height: 1.1,
                  ),
                ),
                Text(
                  label,
                  style: GoogleFonts.nunito(
                    fontSize: 14,
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ).animate().fade(duration: 500.ms).slideY(begin: 0.1, end: 0, curve: Curves.easeOutBack);
  }

  Widget _buildOverviewDetails() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Recent stories generated
        Expanded(
          flex: 3,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Recent API Generations',
                  style: GoogleFonts.baloo2(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: _recentStories.isEmpty
                      ? _buildEmptyState('No stories generated yet.')
                      : ListView.builder(
                          itemCount: math.min(5, _recentStories.length),
                          itemBuilder: (context, index) {
                            final story = _recentStories[index];
                            return _buildStoryRow(story);
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUsersList() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'All Registered Parents',
            style: GoogleFonts.baloo2(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _allUsers.isEmpty
                ? _buildEmptyState('No registered parents found.')
                : ListView.builder(
                    itemCount: _allUsers.length,
                    itemBuilder: (context, index) {
                      final user = _allUsers[index];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.02),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white.withOpacity(0.05)),
                        ),
                        child: Row(
                          children: [
                            const CircleAvatar(
                              backgroundColor: Color(0xFF8B5CF6),
                              child: Icon(Icons.person, color: Colors.white),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    user['email'] ?? 'Unknown Parent',
                                    style: GoogleFonts.nunito(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Text(
                                    'Joined: ${user['created_at'] != null ? DateTime.parse(user['created_at']).toLocal().toString().substring(0, 16) : 'N/A'}',
                                    style: GoogleFonts.nunito(
                                      fontSize: 13,
                                      color: Colors.white60,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Parent',
                                style: GoogleFonts.baloo2(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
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
    );
  }

  Widget _buildStoriesList() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Complete API Usage History',
            style: GoogleFonts.baloo2(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _recentStories.isEmpty
                ? _buildEmptyState('No stories have been generated yet.')
                : ListView.builder(
                    itemCount: _recentStories.length,
                    itemBuilder: (context, index) {
                      final story = _recentStories[index];
                      return _buildStoryRow(story);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoryRow(Map<String, dynamic> story) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.02),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Row(
        children: [
          const Text('📖', style: TextStyle(fontSize: 28)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  story['title'] ?? 'Generated Story',
                  style: GoogleFonts.nunito(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Prompt: "${story['prompt'] ?? 'N/A'}"',
                  style: GoogleFonts.nunito(
                    fontSize: 14,
                    fontStyle: FontStyle.italic,
                    color: Colors.white70,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'SUCCESS',
                  style: GoogleFonts.baloo2(
                    color: const Color(0xFF10B981),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                story['created_at'] != null 
                    ? DateTime.parse(story['created_at']).toLocal().toString().substring(11, 16)
                    : '',
                style: GoogleFonts.nunito(fontSize: 12, color: Colors.white60),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String msg) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('🪐', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 12),
          Text(msg, style: GoogleFonts.nunito(color: Colors.white60, fontSize: 16)),
        ],
      ),
    );
  }

  Widget _buildStatsGridSkeleton() {
    return GridView.count(
      shrinkWrap: true,
      crossAxisCount: 3,
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      childAspectRatio: 1.6,
      children: List.generate(3, (index) => _buildSkeletonCard()),
    );
  }

  Widget _buildSkeletonCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.02),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
    ).animate(onPlay: (c) => c.repeat(reverse: true)).shimmer(duration: 1.5.seconds);
  }

  Widget _buildListSkeleton() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.02),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
    ).animate(onPlay: (c) => c.repeat(reverse: true)).shimmer(duration: 1.5.seconds);
  }
}
