import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/custom_toast.dart';
import '../theme/child_theme.dart';

class SettingsScreen extends StatefulWidget {
  final Map<String, dynamic> childData;

  const SettingsScreen({super.key, required this.childData});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _nameController;
  late int _selectedAge;
  late String _selectedGender;
  late String _selectedTheme;
  late String _selectedLevel;
  bool _isLoading = false;

  final List<int> _ages = List.generate(10, (index) => index + 3);
  final List<String> _genders = ['Boy', 'Girl', 'Other'];
  final List<String> _themes = [
    'Space Adventure',
    'Magical Forest',
    'Ocean Explorer',
    'Dinosaur World'
  ];
  final List<String> _levels = [
    'Little Reader',
    'Story Explorer',
    'Master Reader'
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.childData['name'] ?? '');
    
    int dbAge = widget.childData['age'] ?? 5;
    _selectedAge = _ages.contains(dbAge) ? dbAge : _ages.first;
    
    String dbGender = widget.childData['gender'] ?? 'Boy';
    _selectedGender = _genders.contains(dbGender) ? dbGender : _genders.first;
    
    String dbTheme = widget.childData['favorite_theme'] ?? 'Magical Forest';
    _selectedTheme = _themes.contains(dbTheme) ? dbTheme : _themes.first;
    
    String dbLevel = widget.childData['reading_level'] ?? 'Story Explorer';
    _selectedLevel = _levels.contains(dbLevel) ? dbLevel : _levels.first;
  }

  Future<void> _updateProfile() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      CustomToast.showWarning(context, 'Name cannot be empty! ✏️');
      return;
    }

    setState(() => _isLoading = true);

    try {
      await Supabase.instance.client
          .from('children')
          .update({
            'name': name,
            'age': _selectedAge,
            'gender': _selectedGender,
            'favorite_theme': _selectedTheme,
            'reading_level': _selectedLevel,
          })
          .eq('id', widget.childData['id']);

      appThemeNotifier.value = _selectedTheme;

      if (mounted) {
        CustomToast.showSuccess(context, 'Profile Updated! 🎉');
        Navigator.pop(context); // Go back to dashboard
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showError(context, 'Failed to update profile: $e');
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
          appBar: AppBar(
            backgroundColor: childTheme.bgGradientColors.first,
            elevation: 0,
            leading: Padding(
              padding: const EdgeInsets.only(left: 16.0, top: 8.0, bottom: 8.0),
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.08),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                  ),
                  child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 14),
                ),
              ),
            ),
            title: Text(
              'Edit Profile',
              style: GoogleFonts.baloo2(fontWeight: FontWeight.bold, fontSize: 24, color: Colors.white),
            ),
            centerTitle: true,
          ),
          body: Stack(
            children: [
              // 1. Dynamic themed Gradient Background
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

              // 3. Main content area
              SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Container(
                      margin: const EdgeInsets.only(top: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 28.0),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.06),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(40),
                          topRight: Radius.circular(40),
                        ),
                        border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                      ),
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Child\'s Name',
                              style: GoogleFonts.baloo2(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _nameController,
                              style: GoogleFonts.nunito(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: Colors.white.withOpacity(0.05),
                                hintText: 'Enter name',
                                hintStyle: GoogleFonts.nunito(color: Colors.white.withOpacity(0.35)),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: childTheme.primaryColor, width: 1.5),
                                ),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              ),
                            ),
                            
                            const SizedBox(height: 20),
                            
                            Text(
                              'Age',
                              style: GoogleFonts.baloo2(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<int>(
                              value: _selectedAge,
                              dropdownColor: childTheme.bgGradientColors[1],
                              style: GoogleFonts.nunito(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold),
                              icon: const Icon(Icons.arrow_drop_down_rounded, color: Colors.white70, size: 28),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: Colors.white.withOpacity(0.05),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: childTheme.primaryColor, width: 1.5),
                                ),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              ),
                              items: _ages.map((age) {
                                return DropdownMenuItem(
                                  value: age,
                                  child: Text(
                                    '$age years old',
                                    style: GoogleFonts.nunito(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold),
                                  ),
                                );
                              }).toList(),
                              onChanged: (val) => setState(() => _selectedAge = val!),
                            ),

                            const SizedBox(height: 20),

                            Text(
                              'Gender',
                              style: GoogleFonts.baloo2(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<String>(
                              value: _selectedGender,
                              dropdownColor: childTheme.bgGradientColors[1],
                              style: GoogleFonts.nunito(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold),
                              icon: const Icon(Icons.arrow_drop_down_rounded, color: Colors.white70, size: 28),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: Colors.white.withOpacity(0.05),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: childTheme.primaryColor, width: 1.5),
                                ),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              ),
                              items: _genders.map((g) {
                                return DropdownMenuItem(
                                  value: g,
                                  child: Text(
                                    g,
                                    style: GoogleFonts.nunito(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold),
                                  ),
                                );
                              }).toList(),
                              onChanged: (val) => setState(() => _selectedGender = val!),
                            ),

                            const SizedBox(height: 20),

                            Text(
                              'Favorite Theme',
                              style: GoogleFonts.baloo2(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<String>(
                              value: _selectedTheme,
                              dropdownColor: childTheme.bgGradientColors[1],
                              style: GoogleFonts.nunito(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold),
                              icon: const Icon(Icons.arrow_drop_down_rounded, color: Colors.white70, size: 28),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: Colors.white.withOpacity(0.05),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: childTheme.primaryColor, width: 1.5),
                                ),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              ),
                              items: _themes.map((t) {
                                return DropdownMenuItem(
                                  value: t,
                                  child: Text(
                                    t,
                                    style: GoogleFonts.nunito(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold),
                                  ),
                                );
                              }).toList(),
                              onChanged: (val) => setState(() => _selectedTheme = val!),
                            ),

                            const SizedBox(height: 20),

                            Text(
                              'Reading Level',
                              style: GoogleFonts.baloo2(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<String>(
                              value: _selectedLevel,
                              dropdownColor: childTheme.bgGradientColors[1],
                              style: GoogleFonts.nunito(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold),
                              icon: const Icon(Icons.arrow_drop_down_rounded, color: Colors.white70, size: 28),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: Colors.white.withOpacity(0.05),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: childTheme.primaryColor, width: 1.5),
                                ),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              ),
                              items: _levels.map((l) {
                                return DropdownMenuItem(
                                  value: l,
                                  child: Text(
                                    l,
                                    style: GoogleFonts.nunito(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold),
                                  ),
                                );
                              }).toList(),
                              onChanged: (val) => setState(() => _selectedLevel = val!),
                            ),

                            const SizedBox(height: 36),

                            BouncyButton(
                              onTap: _isLoading ? null : _updateProfile,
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
                                            'Save Changes',
                                            style: GoogleFonts.baloo2(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
