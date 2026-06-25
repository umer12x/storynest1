import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lottie/lottie.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/custom_toast.dart';
import '../theme/child_theme.dart';


class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;

  Future<void> _signUp() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();

    if (password != confirmPassword) {
      CustomToast.showWarning(context, 'Passwords do not match');
      return;
    }

    setState(() => _isLoading = true);
    try {
      await Supabase.instance.client.auth.signUp(
        email: email,
        password: password,
      );
      if (mounted) {
        CustomToast.showSuccess(context, 'Signup Successful! Welcome to StoryNest.');
        Navigator.pop(context); // Go back to login
      }
    } on AuthException catch (e) {
      if (mounted) {
        debugPrint('Signup Auth Error: ${e.message}');
        CustomToast.showError(context, e.message);
      }
    } catch (e) {
      if (mounted) {
        debugPrint('Signup General Error: $e');
        CustomToast.showError(context, 'Signup Error: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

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
        child: Stack(
          children: [
            // Background Stars
            const DynamicParticleField(themeName: 'Space Adventure'),

            // Crocodile on a scooter riding in the background, carefully sized/placed on mobile to avoid overlapping the central form
            Positioned(
              left: size.width < 600 ? 12 : 24,
              top: size.width < 600 ? size.height * 0.04 : size.height * 0.30,
              child: SizedBox(
                width: size.width < 600 ? 90 : 140,
                height: size.width < 600 ? 90 : 140,
                child: Lottie.asset(
                  'assets/animations/crocodile_on_a_scooter.json',
                  fit: BoxFit.contain,
                ),
              )
                  .animate(onPlay: (c) => c.repeat(reverse: true))
                  .moveY(begin: -12, end: 12, duration: 2.5.seconds, curve: Curves.easeInOut),
            ),

            // Floating Characters strictly adjusted on mobile to prevent overlapping input form fields
            Positioned(
              top: size.width < 600 ? size.height * 0.02 : size.height * 0.25,
              left: size.width < 600 ? size.width * 0.08 : 15,
              child: _buildFloatingCharacter('🐰', delayMs: 500, durationMs: 2500, sizeMultiplier: size.width < 600 ? 0.75 : 1.0),
            ),
            Positioned(
              bottom: size.width < 600 ? size.height * 0.02 : size.height * 0.15,
              right: size.width < 600 ? size.width * 0.08 : 15,
              child: _buildFloatingCharacter('🐼', delayMs: 1500, durationMs: 2800, sizeMultiplier: size.width < 600 ? 0.75 : 1.0),
            ),
            Positioned(
              top: size.width < 600 ? size.height * 0.14 : size.height * 0.10,
              right: size.width * 0.2,
              child: _buildFloatingCharacter('🐸', delayMs: 0, durationMs: 2000, sizeMultiplier: size.width < 600 ? 0.55 : 0.7),
            ),
            Positioned(
              top: size.width < 600 ? size.height * 0.25 : size.height * 0.40,
              right: 10,
              child: _buildFloatingCharacter('🦊', delayMs: 1200, durationMs: 3200, sizeMultiplier: size.width < 600 ? 0.6 : 0.8),
            ),
            Positioned(
              bottom: size.width < 600 ? size.height * 0.25 : size.height * 0.30,
              left: 20,
              child: _buildFloatingCharacter('🐨', delayMs: 800, durationMs: 2600, sizeMultiplier: size.width < 600 ? 0.65 : 0.9),
            ),
            
            // Main content
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 32.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Back Button
                      Align(
                        alignment: Alignment.topLeft,
                        child: BouncyButton(
                          onTap: () => Navigator.pop(context),
                          child: const Padding(
                            padding: EdgeInsets.all(12.0),
                            child: Icon(Icons.arrow_back_ios, color: Colors.white),
                          ),
                        ),
                      ).animate().fade(duration: 400.ms).slideX(begin: -0.5, end: 0, curve: Curves.easeOut),
                      
                      const SizedBox(height: 10),
                      
                      // Icon
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.12),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white.withOpacity(0.2), width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFFBBF24).withOpacity(0.3),
                              blurRadius: 40,
                              spreadRadius: 10,
                            ),
                          ],
                        ),
                        child: SizedBox(
                          width: 85,
                          height: 85,
                          child: Lottie.asset(
                            'assets/animations/reading_book.json',
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) {
                              return const Icon(
                                Icons.child_care,
                                size: 65,
                                color: Color(0xFFFBBF24),
                              );
                            },
                          ),
                        ),
                      )
                          .animate(onPlay: (controller) => controller.repeat(reverse: true))
                          .scaleXY(begin: 0.95, end: 1.05, duration: 2.seconds, curve: Curves.easeInOut)
                          .shimmer(color: Colors.white.withOpacity(0.3), duration: 2.seconds),
                          
                      const SizedBox(height: 24),
                      const Text(
                        'Create Account',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 1.2,
                        ),
                      ).animate().fade(duration: 600.ms, delay: 200.ms).slideY(begin: 0.2, end: 0, curve: Curves.easeOut),
                      
                      const SizedBox(height: 8),
                      const Text(
                        'Parental Setup',
                        style: TextStyle(
                          fontSize: 18,
                          color: Colors.white70,
                        ),
                      ).animate().fade(duration: 600.ms, delay: 300.ms).slideY(begin: 0.2, end: 0, curve: Curves.easeOut),
                      
                      const SizedBox(height: 48),

                      // Email Field
                      _buildTextField(
                        controller: _emailController,
                        hintText: 'Parent\'s Email',
                        icon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                      ).animate().fade(duration: 600.ms, delay: 400.ms).slideX(begin: -0.1, end: 0, curve: Curves.easeOut),
                      
                      const SizedBox(height: 16),

                      // Password Field
                      _buildTextField(
                        controller: _passwordController,
                        hintText: 'Password',
                        icon: Icons.lock_outline,
                        obscureText: true,
                      ).animate().fade(duration: 600.ms, delay: 500.ms).slideX(begin: 0.1, end: 0, curve: Curves.easeOut),
                      
                      const SizedBox(height: 16),

                      // Confirm Password Field
                      _buildTextField(
                        controller: _confirmPasswordController,
                        hintText: 'Confirm Password',
                        icon: Icons.lock_reset,
                        obscureText: true,
                      ).animate().fade(duration: 600.ms, delay: 600.ms).slideX(begin: -0.1, end: 0, curve: Curves.easeOut),
                      
                      const SizedBox(height: 32),

                      BouncyButton(
                        onTap: _isLoading ? null : _signUp,
                        child: Container(
                          width: double.infinity,
                          height: 56,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFBBF24), // Star yellow for contrast
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFBBF24).withOpacity(0.4),
                                blurRadius: 12,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(color: Color(0xFF0F172A), strokeWidth: 3),
                                )
                              : const Text(
                                  'Sign Up',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                        ),
                      ).animate().fade(duration: 600.ms, delay: 700.ms).scaleXY(begin: 0.9, end: 1.0, curve: Curves.easeOutBack),
                      
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
                ), // Close ConstrainedBox
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingCharacter(String emoji, {int delayMs = 0, int durationMs = 2500, double sizeMultiplier = 1.0}) {
    return Container(
      width: 60 * sizeMultiplier,
      height: 60 * sizeMultiplier,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12),
        shape: BoxShape.circle,
        border: Border.all(
          color: const Color(0xFF38BDF8).withOpacity(0.5),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFEC4899).withOpacity(0.4),
            blurRadius: 15,
            spreadRadius: 2,
          ),
          BoxShadow(
            color: const Color(0xFF8B5CF6).withOpacity(0.4),
            blurRadius: 15,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Center(
        child: Text(
          emoji,
          style: TextStyle(fontSize: 32 * sizeMultiplier),
        ),
      ),
    )
        .animate(onPlay: (controller) => controller.repeat(reverse: true))
        .moveY(begin: -10, end: 10, duration: durationMs.ms, curve: Curves.easeInOut, delay: delayMs.ms)
        .rotate(begin: -0.05, end: 0.05, duration: (durationMs + 500).ms, curve: Curves.easeInOut);
  }



  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    bool obscureText = false,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.2)),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
          prefixIcon: Icon(icon, color: Colors.white70),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        ),
      ),
    );
  }
}
