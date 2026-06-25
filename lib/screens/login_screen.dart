import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lottie/lottie.dart';
import 'signup_screen.dart';
import 'child_setup_screen.dart';
import 'dashboard_screen.dart';
import 'admin_dashboard_screen.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/custom_toast.dart';
import '../theme/child_theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  Future<void> _signIn() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      CustomToast.showWarning(context, 'Please enter email and password');
      return;
    }

    setState(() => _isLoading = true);
    final isAdmin = email.toLowerCase() == 'admin@gmail.com' && password == 'admin12';

    try {
      User? user;
      try {
        final response = await Supabase.instance.client.auth.signInWithPassword(
          email: email,
          password: password,
        );
        user = response.user;
      } on AuthException catch (e) {
        // If it is the admin and they don't exist yet, auto-register them in Supabase Auth
        if (isAdmin && (e.message.contains('Invalid login credentials') || e.message.contains('Email not confirmed') || e.message.contains('User not found'))) {
          // Attempt automatic signup
          await Supabase.instance.client.auth.signUp(
            email: email,
            password: password,
          );
          // Try to sign in again
          final response = await Supabase.instance.client.auth.signInWithPassword(
            email: email,
            password: password,
          );
          user = response.user;
        } else {
          rethrow;
        }
      }

      if (user != null) {
        if (mounted) {
          CustomToast.showSuccess(
            context,
            isAdmin ? 'Welcome, Admin!' : 'Login Successful! Welcome to StoryNest.',
          );

          if (isAdmin) {
            // Navigate to Admin Dashboard Screen
            Navigator.pushReplacement(
              context,
              BouncyPageRoute(page: const AdminDashboardScreen()),
            );
          } else {
            // Normal user routing
            final childrenData = await Supabase.instance.client
                .from('children')
                .select()
                .eq('parent_id', user.id)
                .limit(1);

            if (mounted) {
              if (childrenData.isEmpty) {
                // First time user: Navigate to Child Setup
                Navigator.pushReplacement(
                  context,
                  BouncyPageRoute(page: const ChildSetupScreen()),
                );
              } else {
                // Returning user: Navigate to Dashboard directly
                Navigator.pushReplacement(
                  context,
                  BouncyPageRoute(page: DashboardScreen(childData: childrenData[0])),
                );
              }
            }
          }
        }
      }
    } on AuthException catch (e) {
      if (mounted) {
        CustomToast.showError(context, e.message);
      }
    } catch (e) {
      if (mounted) {
        debugPrint('Login Error: $e');
        CustomToast.showError(context, 'Error: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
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

            // Responsive detection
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

            // Floating Characters positioned strictly outside center card boundaries on Android portrait
            Positioned(
              top: size.width < 600 ? size.height * 0.02 : size.height * 0.12,
              left: size.width < 600 ? size.width * 0.08 : 20,
              child: _buildFloatingCharacter('🐱', delayMs: 1000, durationMs: 2500, sizeMultiplier: size.width < 600 ? 0.75 : 1.0),
            ),
            Positioned(
              bottom: size.width < 600 ? size.height * 0.02 : size.height * 0.18,
              right: size.width < 600 ? size.width * 0.08 : 20,
              child: _buildFloatingCharacter('🐶', delayMs: 400, durationMs: 2800, sizeMultiplier: size.width < 600 ? 0.75 : 1.0),
            ),
            Positioned(
              top: size.width < 600 ? size.height * 0.14 : size.height * 0.35,
              right: 15,
              child: _buildFloatingCharacter('🦋', delayMs: 0, durationMs: 2000, sizeMultiplier: size.width < 600 ? 0.65 : 0.8),
            ),
            Positioned(
              bottom: size.width < 600 ? size.height * 0.14 : size.height * 0.35,
              left: 10,
              child: _buildFloatingCharacter('🦄', delayMs: 1500, durationMs: 3000, sizeMultiplier: size.width < 600 ? 0.7 : 0.9),
            ),
            Positioned(
              top: size.width < 600 ? size.height * 0.01 : size.height * 0.05,
              right: size.width * 0.3,
              child: _buildFloatingCharacter('🦁', delayMs: 800, durationMs: 2600, sizeMultiplier: size.width < 600 ? 0.55 : 0.7),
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
                      // Logo or Icon
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.12),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white.withOpacity(0.2), width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF38BDF8).withOpacity(0.3),
                              blurRadius: 30,
                              spreadRadius: 5,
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
                                Icons.menu_book_rounded,
                                size: 60,
                                color: Color(0xFFFBBF24),
                              );
                            },
                          ),
                        ),
                      )
                          .animate(onPlay: (controller) => controller.repeat(reverse: true))
                          .scaleXY(begin: 0.95, end: 1.05, duration: 2.seconds, curve: Curves.easeInOut)
                          .shimmer(color: Colors.white.withOpacity(0.3), duration: 2.seconds),
                          
                      const SizedBox(height: 32),
                      const Text(
                        'Welcome to StoryNest',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 1.2,
                        ),
                      ).animate().fade(duration: 600.ms, delay: 200.ms).slideY(begin: 0.2, end: 0, curve: Curves.easeOut),
                      
                      const SizedBox(height: 8),
                      const Text(
                        'Parental Login',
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
                      
                      const SizedBox(height: 32),

                      BouncyButton(
                        onTap: _isLoading ? null : _signIn,
                        child: Container(
                          width: double.infinity,
                          height: 56,
                          decoration: BoxDecoration(
                            color: const Color(0xFF8B5CF6),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF8B5CF6).withOpacity(0.4),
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
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                                )
                              : const Text(
                                  'Login',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                      ).animate().fade(duration: 600.ms, delay: 600.ms).scaleXY(begin: 0.9, end: 1.0, curve: Curves.easeOutBack),
                      
                      const SizedBox(height: 24),

                      // Navigate to Signup
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'New to StoryNest?',
                            style: TextStyle(color: Colors.white70),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                BouncyPageRoute(page: const SignupScreen()),
                              );
                            },
                            child: const Text(
                              'Create Account',
                              style: TextStyle(
                                color: Color(0xFFFBBF24),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ).animate().fade(duration: 600.ms, delay: 700.ms),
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
