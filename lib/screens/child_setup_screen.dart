import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';
import 'login_screen.dart';
import 'preferences_screen.dart';
import '../utils/active_child_storage.dart';
import '../utils/user_preferences_storage.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/custom_toast.dart';

class ChildSetupScreen extends StatefulWidget {
  const ChildSetupScreen({super.key});

  @override
  State<ChildSetupScreen> createState() => _ChildSetupScreenState();
}

class _ChildSetupScreenState extends State<ChildSetupScreen> {
  final _nameController = TextEditingController();
  int _selectedAge = 8;
  String _selectedGender = 'Boy';
  bool _isLoading = false;

  Future<void> _saveChildProfile() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      CustomToast.showWarning(
        context,
        'Give your young explorer a name to personalize their stories.',
      );
      return;
    }

    final auth = Supabase.instance.client.auth;
    final user = auth.currentUser ?? auth.currentSession?.user;
    if (user == null) {
      if (mounted) {
        CustomToast.showWarning(
          context,
          'Please sign in with a verified Gmail account first.',
        );
        Navigator.pushAndRemoveUntil(
          context,
          BouncyPageRoute(page: const LoginScreen()),
          (route) => false,
        );
      }
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Ensure parent profile row exists (especially for Google OAuth sign-ins)
      try {
        await Supabase.instance.client.from('profiles').upsert({
          'id': user.id,
          'email': user.email ?? '',
        }, onConflict: 'id');
      } catch (profileErr) {
        debugPrint('Profile upsert note: $profileErr');
      }

      final response = await Supabase.instance.client.from('children').insert({
        'parent_id': user.id,
        'name': name,
        'age': _selectedAge,
        'gender': _selectedGender,
      }).select().single();

      final childId = (response['id'] ?? '').toString();
      await ActiveChildStorage.saveActiveChild(
        user.id,
        Map<String, dynamic>.from(response),
      );
      await UserPreferencesStorage.saveForChild(
        childId,
        ChildPreferences(
          name: name,
          age: _selectedAge,
          gender: _selectedGender,
        ),
      );

      if (mounted) {
        Navigator.pushReplacement(
          context,
          BouncyPageRoute(page: PreferencesScreen(childId: childId)),
        );
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showError(
          context,
          'Could not save profile: ${CustomToast.friendlyError(e)}',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final canGoBack = Navigator.canPop(context);

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF2E0836), // Deep Magenta Night (matches Login/Signup)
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
            // Full-Screen Starry Background Animation (isolated & frame-capped)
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

            // Main Foreground Content
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: EdgeInsets.symmetric(
                      horizontal: size.width < 600 ? 22.0 : 32.0,
                      vertical: 16.0,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (canGoBack)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: GestureDetector(
                              onTap: () => Navigator.pop(context),
                              child: Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    width: 1.2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.arrow_back_ios_new_rounded,
                                  color: Colors.white,
                                  size: 16,
                                ),
                              ),
                            ),
                          ),

                        const SizedBox(height: 12),

                        // Golden Starlight Title (matches StoryNest Login/Signup)
                        ShaderMask(
                          shaderCallback: (bounds) {
                            return const LinearGradient(
                              colors: [
                                Colors.white,
                                Color(0xFFFDE047), // Golden starlight
                                Colors.white,
                              ],
                            ).createShader(bounds);
                          },
                          child: Text(
                            'Child Profile',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.baloo2(
                              fontSize: size.width < 600 ? 34 : 38,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ).animate().fade(duration: 500.ms).slideY(begin: -0.1, end: 0),

                        const SizedBox(height: 24),

                        // Container 1: Child's Name Text Field
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          decoration: _buildSectionCardDecoration(),
                          child: TextField(
                            controller: _nameController,
                            textCapitalization: TextCapitalization.words,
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
                                vertical: 16,
                              ),
                            ),
                          ),
                        ).animate().fade(duration: 450.ms, delay: 100.ms).slideY(begin: 0.05, end: 0),

                        const SizedBox(height: 18),

                        // Container 2: Cute Boy & Girl Animations
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: _buildSectionCardDecoration(),
                          child: Row(
                            children: [
                              Expanded(
                                child: _buildGenderAnimationCard(
                                  label: 'Boy',
                                  lottieAsset: 'assets/animations/cute_boy.json',
                                  isSelected: _selectedGender == 'Boy',
                                  accentColor: const Color(0xFF38BDF8),
                                  fallbackIcon: Icons.face_rounded,
                                  onTap: () => setState(() => _selectedGender = 'Boy'),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: _buildGenderAnimationCard(
                                  label: 'Girl',
                                  lottieAsset: 'assets/animations/cute_girl.json',
                                  isSelected: _selectedGender == 'Girl',
                                  accentColor: const Color(0xFFF472B6),
                                  fallbackIcon: Icons.face_3_rounded,
                                  onTap: () => setState(() => _selectedGender = 'Girl'),
                                ),
                              ),
                            ],
                          ),
                        ).animate().fade(duration: 450.ms, delay: 180.ms).slideY(begin: 0.05, end: 0),

                        const SizedBox(height: 18),

                        // Container 3: Age Selector with Icons8 + and - Icons
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                          decoration: _buildSectionCardDecoration(),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // Icons8 Minus Button
                              BouncyButton(
                                onTap: () {
                                  if (_selectedAge > 3) {
                                    setState(() => _selectedAge--);
                                  }
                                },
                                child: Opacity(
                                  opacity: _selectedAge > 3 ? 1.0 : 0.4,
                                  child: Image.asset(
                                    'assets/images/icons8-minus-100.png',
                                    width: 56,
                                    height: 56,
                                    fit: BoxFit.contain,
                                    errorBuilder: (context, error, stackTrace) => const Icon(
                                      Icons.remove_circle_rounded,
                                      color: Colors.redAccent,
                                      size: 48,
                                    ),
                                  ),
                                ),
                              ),

                              // Central Age Display
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 30.0),
                                child: Column(
                                  children: [
                                    Text(
                                      '$_selectedAge',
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

                              // Icons8 Plus Button
                              BouncyButton(
                                onTap: () {
                                  if (_selectedAge < 12) {
                                    setState(() => _selectedAge++);
                                  }
                                },
                                child: Opacity(
                                  opacity: _selectedAge < 12 ? 1.0 : 0.4,
                                  child: Image.asset(
                                    'assets/images/icons8-plus-100.png',
                                    width: 56,
                                    height: 56,
                                    fit: BoxFit.contain,
                                    errorBuilder: (context, error, stackTrace) => const Icon(
                                      Icons.add_circle_rounded,
                                      color: Colors.greenAccent,
                                      size: 48,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ).animate().fade(duration: 450.ms, delay: 260.ms).slideY(begin: 0.05, end: 0),

                        const SizedBox(height: 26),

                        // Save Profile Button (matches Login Button theme)
                        BouncyButton(
                          onTap: _isLoading ? null : _saveChildProfile,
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
                                ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 3,
                                    ),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.save_rounded,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Save Profile',
                                        style: GoogleFonts.baloo2(
                                          fontSize: 19,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ).animate().fade(duration: 450.ms, delay: 320.ms).scaleXY(
                              begin: 0.95,
                              end: 1.0,
                              curve: Curves.easeOutBack,
                            ),

                        const SizedBox(height: 16),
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

  BoxDecoration _buildSectionCardDecoration() {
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

  Widget _buildGenderAnimationCard({
    required String label,
    required String lottieAsset,
    required bool isSelected,
    required Color accentColor,
    required IconData fallbackIcon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedScale(
        scale: isSelected ? 1.03 : 0.96,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? accentColor.withValues(alpha: 0.24)
                : const Color(0xFF2E0836).withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(20),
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
                      width: 96,
                      height: 96,
                      child: AnimatedOpacity(
                        opacity: isSelected ? 1.0 : 0.72,
                        duration: const Duration(milliseconds: 200),
                        child: RepaintBoundary(
                          child: Lottie.asset(
                            lottieAsset,
                            fit: BoxFit.contain,
                            frameRate: const FrameRate(30),
                            animate: isSelected,
                            repeat: true,
                            errorBuilder: (context, error, stackTrace) => Icon(
                              fallbackIcon,
                              size: 52,
                              color: isSelected ? accentColor : Colors.white38,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      style: GoogleFonts.baloo2(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: isSelected ? Colors.white : Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: accentColor,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 14,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
