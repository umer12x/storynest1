import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lottie/lottie.dart';
import 'email_verification_screen.dart';
import 'login_screen.dart';
import '../utils/email_validator.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/custom_toast.dart';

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
  bool _isPasswordVisible = false;
  bool _isConfirmPasswordVisible = false;

  Future<void> _signUp() async {
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();

    final emailError = AuthEmailValidator.validateGmail(email);
    if (emailError != null) {
      CustomToast.showWarning(context, emailError);
      return;
    }

    if (password.isEmpty) {
      CustomToast.showWarning(
        context,
        'Choose a password to keep your family library safe.',
      );
      return;
    }

    if (password != confirmPassword) {
      CustomToast.showWarning(
        context,
        'Those passwords do not quite match — please try again.',
      );
      return;
    }

    if (password.length < 6) {
      CustomToast.showWarning(
        context,
        'Please pick a password with at least 6 characters.',
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final res = await Supabase.instance.client.auth.signUp(
        email: email,
        password: password,
        emailRedirectTo: AuthEmailValidator.redirectCallbackUrl,
        data: const {'storynest_verified': false},
      );

      // When email confirmation is enabled, Supabase returns an empty identities list
      // if the email is already registered.
      if (res.user != null &&
          res.user!.identities != null &&
          res.user!.identities!.isEmpty) {
        if (mounted) {
          CustomToast.showWarning(
            context,
            'An account with this email already exists — try signing in instead.',
          );
        }
        return;
      }

      // Never admit unverified signups directly:
      // If a DB auto-confirm trigger created a session without sending confirmation email,
      // immediately sign out that unverified session and dispatch a real OTP + link to Gmail.
      bool otpChallengeMode = false;
      if (res.session != null) {
        otpChallengeMode = true;
        try {
          await Supabase.instance.client.auth.signOut();
        } catch (_) {}
        await Supabase.instance.client.auth.signInWithOtp(
          email: email,
          shouldCreateUser: false,
          emailRedirectTo: AuthEmailValidator.redirectCallbackUrl,
        );
      }

      if (mounted) {
        CustomToast.showSuccess(
          context,
          'Verification link and code sent to $email — check your inbox!',
        );
        Navigator.pushReplacement(
          context,
          BouncyPageRoute(
            page: EmailVerificationScreen(
              email: email,
              password: password,
              isOtpChallengeMode: otpChallengeMode,
            ),
          ),
        );
      }
    } on AuthException catch (e) {
      debugPrint('Signup Auth Error (${e.statusCode}): ${e.message}');
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
      if (mounted) {
        final msg = e.message.toLowerCase();
        if (e.statusCode == '429' ||
            msg.contains('rate limit') ||
            msg.contains('too many')) {
          CustomToast.showError(
            context,
            'Hourly email limit reached on Supabase (2 emails/hr on default SMTP). Please wait ~1 hour or set up Custom SMTP in Supabase.',
          );
        } else if (e.statusCode == '500' ||
            msg.contains('unexpected_failure') ||
            msg.contains('sending') ||
            msg.contains('smtp')) {
          CustomToast.showError(
            context,
            'Could not send verification link to $email. Check email address or SMTP domain setup.',
          );
        } else {
          CustomToast.showError(context, e.message);
        }
      }
    } catch (e) {
      debugPrint('Signup General Error: $e');
      if (mounted) {
        CustomToast.showError(
          context,
          'Could not create your account right now. Check your connection and try again.',
        );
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
            // ✨ Full Screen Starry Background Animation (isolated & frame-capped to eliminate lag)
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

            // Foreground Content
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: size.width < 600 ? 20.0 : 32.0,
                      vertical: 16.0,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(height: 12),

                        // Title Row: Owls Branch on Left + StoryNest Title
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Owls Lottie Mascot coming out on the left side of StoryNest title
                            SizedBox(
                              width: size.width < 600 ? 82 : 105,
                              height: size.width < 600 ? 76 : 95,
                              child: Lottie.asset(
                                'assets/animations/owls.json',
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) => const SizedBox(),
                              ),
                            )
                                .animate()
                                .scaleXY(begin: 0.2, end: 1.0, duration: 800.ms, curve: Curves.elasticOut)
                                .slideX(begin: -0.3, end: 0, curve: Curves.easeOutBack),

                            const SizedBox(width: 4),

                            // Metallic Golden Starlight Title "StoryNest"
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
                                'StoryNest',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: size.width < 600 ? 34 : 40,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  letterSpacing: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ).animate().fade(duration: 700.ms, delay: 200.ms).slideY(begin: 0.2, end: 0, curve: Curves.easeOut),

                        const SizedBox(height: 4),
                        Text(
                          'Create Parent Account',
                          style: TextStyle(
                            fontSize: size.width < 600 ? 15 : 17,
                            color: Colors.white70,
                          ),
                        ).animate().fade(duration: 600.ms, delay: 300.ms).slideY(begin: 0.2, end: 0, curve: Curves.easeOut),

                        SizedBox(height: size.height < 700 ? 44 : 60),

                        // Email Field with Cat Playing Animation sitting directly on top edge!
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _buildTextField(
                              controller: _emailController,
                              hintText: 'Parent\'s Email',
                              iconAsset: 'assets/images/icons8-email-96.png',
                              keyboardType: TextInputType.emailAddress,
                            ),
                            // Cat playing animation sitting on top edge of email field
                            Positioned(
                              top: size.width < 600 ? -66 : -78,
                              right: size.width < 600 ? 10 : 16,
                              child: SizedBox(
                                width: size.width < 600 ? 140 : 170,
                                height: size.width < 600 ? 100 : 120,
                                child: Lottie.asset(
                                  'assets/animations/Cat playing animation.json',
                                  fit: BoxFit.contain,
                                  errorBuilder: (context, error, stackTrace) => const SizedBox(),
                                ),
                              ),
                            ),
                          ],
                        ).animate().fade(duration: 600.ms, delay: 400.ms).slideX(begin: -0.1, end: 0, curve: Curves.easeOut),

                        const SizedBox(height: 14),

                        // Password Field (with interactive show/hide toggle)
                        _buildTextField(
                          controller: _passwordController,
                          hintText: 'Password',
                          iconAsset: 'assets/images/icons8-lock-96.png',
                          obscureText: !_isPasswordVisible,
                          suffixIcon: IconButton(
                            icon: Image.asset(
                              _isPasswordVisible
                                  ? 'assets/images/icons8-visible-96.png'
                                  : 'assets/images/icons8-hide-96.png',
                              width: 22,
                              height: 22,
                            ),
                            onPressed: () {
                              setState(() {
                                _isPasswordVisible = !_isPasswordVisible;
                              });
                            },
                          ),
                        ).animate().fade(duration: 600.ms, delay: 500.ms).slideX(begin: 0.1, end: 0, curve: Curves.easeOut),

                        const SizedBox(height: 14),

                        // Confirm Password Field
                        _buildTextField(
                          controller: _confirmPasswordController,
                          hintText: 'Confirm Password',
                          iconAsset: 'assets/images/icons8-lock-check-96.png',
                          obscureText: !_isConfirmPasswordVisible,
                          suffixIcon: IconButton(
                            icon: Image.asset(
                              _isConfirmPasswordVisible
                                  ? 'assets/images/icons8-visible-96.png'
                                  : 'assets/images/icons8-hide-96.png',
                              width: 22,
                              height: 22,
                            ),
                            onPressed: () {
                              setState(() {
                                _isConfirmPasswordVisible = !_isConfirmPasswordVisible;
                              });
                            },
                          ),
                        ).animate().fade(duration: 600.ms, delay: 600.ms).slideX(begin: -0.1, end: 0, curve: Curves.easeOut),

                        SizedBox(height: size.height < 700 ? 20 : 26),

                        // Sign Up Button
                        BouncyButton(
                          onTap: _isLoading ? null : _signUp,
                          child: Container(
                            width: double.infinity,
                            height: size.height < 700 ? 52 : 56,
                            decoration: BoxDecoration(
                              color: const Color(0xFF8B5CF6),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.45),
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
                                    'Create Account',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                          ),
                        ).animate().fade(duration: 600.ms, delay: 700.ms).scaleXY(begin: 0.9, end: 1.0, curve: Curves.easeOutBack),

                        SizedBox(height: size.height < 700 ? 28 : 36),

                        // Navigate to Login
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          children: [
                            const Text(
                              'Already have an account?',
                              style: TextStyle(color: Colors.white70, fontSize: 15),
                            ),
                            TextButton(
                              onPressed: () {
                                if (Navigator.canPop(context)) {
                                  Navigator.pop(context);
                                } else {
                                  Navigator.pushReplacement(
                                    context,
                                    BouncyPageRoute(page: const LoginScreen()),
                                  );
                                }
                              },
                              child: const Text(
                                'Log In',
                                style: TextStyle(
                                  color: Color(0xFFFBBF24),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ],
                        ).animate().fade(duration: 600.ms, delay: 800.ms),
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

  Widget _buildTextField({
    required TextEditingController controller,
    FocusNode? focusNode,
    required String hintText,
    IconData? icon,
    String? iconAsset,
    bool obscureText = false,
    Widget? suffixIcon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF4A0E4E).withValues(alpha: 0.75), // Magenta solid high-contrast backdrop
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: const Color(0xFFEC4899).withValues(alpha: 0.25),
            blurRadius: 12,
            spreadRadius: 1,
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        obscureText: obscureText,
        keyboardType: keyboardType,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
          prefixIcon: iconAsset != null
              ? Padding(
                  padding: const EdgeInsets.all(13.0),
                  child: Image.asset(
                    iconAsset,
                    width: 22,
                    height: 22,
                    fit: BoxFit.contain,
                  ),
                )
              : (icon != null ? Icon(icon, color: Colors.white70) : null),
          suffixIcon: suffixIcon,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        ),
      ),
    );
  }
}
