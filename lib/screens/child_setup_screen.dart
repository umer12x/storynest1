import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'preferences_screen.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/custom_toast.dart';
import '../theme/child_theme.dart';

class ChildSetupScreen extends StatefulWidget {
  const ChildSetupScreen({super.key});

  @override
  State<ChildSetupScreen> createState() => _ChildSetupScreenState();
}

class _ChildSetupScreenState extends State<ChildSetupScreen> {
  final _nameController = TextEditingController();
  int _selectedAge = 8; // Default value matching mock
  String _selectedGender = 'Boy'; // Default value matching mock
  bool _isLoading = false;

  Future<void> _saveChildProfile() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      CustomToast.showWarning(context, "Please enter your child's name! ✏️");
      return;
    }

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    setState(() => _isLoading = true);

    try {
      final response = await Supabase.instance.client.from('children').insert({
        'parent_id': user.id,
        'name': name,
        'age': _selectedAge,
        'gender': _selectedGender,
      }).select().single();

      if (mounted) {
        Navigator.pushReplacement(
          context,
          BouncyPageRoute(page: PreferencesScreen(childId: response['id'])),
        );
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showError(context, 'Failed to save profile: $e');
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

    return ValueListenableBuilder<String>(
      valueListenable: appThemeNotifier,
      builder: (context, currentThemeName, _) {
        final childTheme = ChildAppTheme.getTheme(currentThemeName);

        return Scaffold(
          backgroundColor: childTheme.bgGradientColors.first,
          body: Stack(
            children: [
              // 1. Dynamic Bedtime Gradient Background
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: childTheme.bgGradientColors,
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),

          // 2. Dynamic, themed background particles
          Positioned.fill(
            child: DynamicParticleField(themeName: currentThemeName),
          ),

          // 3. Header and Input Cards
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
                      const SizedBox(width: 44), // Balances the space
                    ],
                  ),
                ),

                // Title & Subtitle Group
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Column(
                    children: [
                      Text(
                        'Child Profile',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.baloo2(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Add your child's basic information",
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

                const SizedBox(height: 28),

                // Cards Scroll Container
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 4),
                    child: Column(
                      children: [
                        // Card 1: Name Card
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
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              // Themed Rounded Icon Box
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: childTheme.primaryColor.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: childTheme.primaryColor.withOpacity(0.3), width: 1),
                                ),
                                child: Icon(Icons.person_rounded, color: childTheme.accentColor, size: 26),
                              ),
                              const SizedBox(width: 16),
                              
                              // Input Segment
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Name',
                                      style: GoogleFonts.baloo2(
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      height: 48,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.05),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: Colors.white.withOpacity(0.1)),
                                      ),
                                      child: TextField(
                                        controller: _nameController,
                                        style: GoogleFonts.nunito(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: "Enter child's name",
                                          hintStyle: GoogleFonts.nunito(fontSize: 14, color: Colors.white.withOpacity(0.35)),
                                          border: InputBorder.none,
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ).animate().fade(duration: 400.ms, delay: 100.ms).slideY(begin: 0.05, end: 0),

                        const SizedBox(height: 20),

                        // Card 2: Gender Card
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
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              // Themed Gender Icon Box
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: childTheme.primaryColor.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: childTheme.primaryColor.withOpacity(0.3), width: 1),
                                ),
                                child: Icon(Icons.wc_rounded, color: childTheme.accentColor, size: 26),
                              ),
                              const SizedBox(width: 16),
                              
                              // Gender Switch Segment
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Gender',
                                      style: GoogleFonts.baloo2(
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        // Boy Option Button
                                        Expanded(
                                          child: GestureDetector(
                                            onTap: () => setState(() => _selectedGender = 'Boy'),
                                            child: AnimatedContainer(
                                              duration: const Duration(milliseconds: 200),
                                              padding: const EdgeInsets.symmetric(vertical: 12),
                                              decoration: BoxDecoration(
                                                color: _selectedGender == 'Boy' ? childTheme.primaryColor.withOpacity(0.25) : Colors.white.withOpacity(0.05),
                                                borderRadius: BorderRadius.circular(16),
                                                border: Border.all(
                                                  color: _selectedGender == 'Boy' ? childTheme.primaryColor : Colors.white.withOpacity(0.1),
                                                  width: 1.5,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisAlignment: MainAxisAlignment.center,
                                                children: [
                                                  Icon(
                                                    Icons.face_rounded, 
                                                    color: _selectedGender == 'Boy' ? childTheme.accentColor : Colors.white24,
                                                    size: 20,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    'Boy',
                                                    style: GoogleFonts.nunito(
                                                      fontSize: 14,
                                                      fontWeight: FontWeight.bold,
                                                      color: _selectedGender == 'Boy' ? Colors.white : Colors.white60,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        // Girl Option Button
                                        Expanded(
                                          child: GestureDetector(
                                            onTap: () => setState(() => _selectedGender = 'Girl'),
                                            child: AnimatedContainer(
                                              duration: const Duration(milliseconds: 200),
                                              padding: const EdgeInsets.symmetric(vertical: 12),
                                              decoration: BoxDecoration(
                                                color: _selectedGender == 'Girl' ? childTheme.primaryColor.withOpacity(0.25) : Colors.white.withOpacity(0.05),
                                                borderRadius: BorderRadius.circular(16),
                                                border: Border.all(
                                                  color: _selectedGender == 'Girl' ? childTheme.primaryColor : Colors.white.withOpacity(0.1),
                                                  width: 1.5,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisAlignment: MainAxisAlignment.center,
                                                children: [
                                                  Icon(
                                                    Icons.face_3_rounded, 
                                                    color: _selectedGender == 'Girl' ? childTheme.accentColor : Colors.white24,
                                                    size: 20,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    'Girl',
                                                    style: GoogleFonts.nunito(
                                                      fontSize: 14,
                                                      fontWeight: FontWeight.bold,
                                                      color: _selectedGender == 'Girl' ? Colors.white : Colors.white60,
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
                          ),
                        ).animate().fade(duration: 400.ms, delay: 200.ms).slideY(begin: 0.05, end: 0),

                        const SizedBox(height: 20),

                        // Card 3: Age Card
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
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              // Themed Calendar Icon Box
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: childTheme.primaryColor.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: childTheme.primaryColor.withOpacity(0.3), width: 1),
                                ),
                                child: Icon(Icons.calendar_today_rounded, color: childTheme.accentColor, size: 26),
                              ),
                              const SizedBox(width: 16),
                              
                              // Age Counter Segment
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Age',
                                      style: GoogleFonts.baloo2(
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        // Minus Button
                                        GestureDetector(
                                          onTap: () {
                                            if (_selectedAge > 3) {
                                              setState(() => _selectedAge--);
                                            }
                                          },
                                          child: Container(
                                            width: 44,
                                            height: 44,
                                            decoration: BoxDecoration(
                                              color: Colors.white.withOpacity(0.08),
                                              shape: BoxShape.circle,
                                              border: Border.all(color: Colors.white.withOpacity(0.1)),
                                            ),
                                            child: const Icon(Icons.remove, color: Colors.white, size: 20),
                                          ),
                                        ),
                                        
                                        // Central Age Display
                                        Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 28.0),
                                          child: Column(
                                            children: [
                                              Text(
                                                '$_selectedAge',
                                                style: GoogleFonts.baloo2(
                                                  fontSize: 28,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white,
                                                  height: 1.1,
                                                ),
                                              ),
                                              Text(
                                                'Years',
                                                style: GoogleFonts.nunito(
                                                  fontSize: 12,
                                                  color: Colors.white60,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),

                                        // Plus Button
                                        GestureDetector(
                                          onTap: () {
                                            if (_selectedAge < 12) {
                                              setState(() => _selectedAge++);
                                            }
                                          },
                                          child: Container(
                                            width: 44,
                                            height: 44,
                                            decoration: BoxDecoration(
                                              color: Colors.white.withOpacity(0.08),
                                              shape: BoxShape.circle,
                                              border: Border.all(color: Colors.white.withOpacity(0.1)),
                                            ),
                                            child: const Icon(Icons.add, color: Colors.white, size: 20),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ).animate().fade(duration: 400.ms, delay: 300.ms).slideY(begin: 0.05, end: 0),

                        const SizedBox(height: 32),

                        // Card 4: Huge Themed Save Button
                        BouncyButton(
                          onTap: _isLoading ? null : _saveChildProfile,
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
                                      const Icon(Icons.save_rounded, color: Colors.white, size: 22),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Save Profile',
                                        style: GoogleFonts.baloo2(
                                          fontSize: 18, 
                                          fontWeight: FontWeight.bold, 
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ).animate().fade(duration: 400.ms, delay: 400.ms),
                        
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  },
);
  }
}
