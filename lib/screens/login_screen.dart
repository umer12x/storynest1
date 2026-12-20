import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lottie/lottie.dart';
import 'signup_screen.dart';
import 'email_verification_screen.dart';
import 'forgot_password_screen.dart';
import 'child_setup_screen.dart';
import 'dashboard_screen.dart';
import 'admin_dashboard_screen.dart';
import 'account_status_screen.dart';
import '../services/account_status_storage.dart';
import '../utils/email_validator.dart';
import '../utils/remember_me_storage.dart';
import '../utils/active_child_storage.dart';
import '../widgets/bouncy_animations.dart';
import '../services/agentic_story_generator.dart';
import '../widgets/custom_toast.dart';

class LoginScreen extends StatefulWidget {
  final Future<void> Function(String email)? onSendResetEmailOverride;
  final Future<void> Function(String email, String code, String newPassword)?
      onCompletePasswordResetOverride;

  const LoginScreen({
    super.key,
    this.onSendResetEmailOverride,
    this.onCompletePasswordResetOverride,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  bool _isRoutingAfterLogin = false;
  bool _isPasswordVisible = false;
  bool _rememberMe = true;
  bool _isResettingPassword = false;
  bool _isRecoveryDialogOpen = false;
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    _loadRememberMe();
    try {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        final session = data.session;
        if (data.event == AuthChangeEvent.passwordRecovery && session != null) {
          if (!mounted || _isRecoveryDialogOpen) return;
          _showForgotPasswordDialog(
            prefilledEmail: session.user.email ?? _emailController.text.trim(),
            recoveryLinkVerified: true,
          );
          return;
        }
        if (data.event == AuthChangeEvent.signedIn && session != null) {
          if (!mounted || _isResettingPassword) return;
          final user = session.user;
          final isUnverifiedSignup =
              user.userMetadata?['storynest_verified'] == false ||
              user.emailConfirmedAt == null;
          if (isUnverifiedSignup) {
            return;
          }
          RememberMeStorage.save(
            rememberMe: _rememberMe,
            email: user.email ?? '',
          );
          _routeAfterLogin(user);
        }
      });

      final existingSession = Supabase.instance.client.auth.currentSession;
      if (existingSession != null) {
        final user = existingSession.user;
        final isUnverifiedSignup =
            user.userMetadata?['storynest_verified'] == false ||
            user.emailConfirmedAt == null;
        if (!isUnverifiedSignup) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_isResettingPassword) {
              _routeAfterLogin(user);
            }
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _loadRememberMe() async {
    final data = await RememberMeStorage.load();
    if (!mounted) return;
    setState(() {
      _rememberMe = data.rememberMe;
      if (data.rememberMe && data.savedEmail.isNotEmpty) {
        _emailController.text = data.savedEmail;
      }
    });
  }

  Future<void> _showForgotPasswordDialog({
    String? prefilledEmail,
    bool recoveryLinkVerified = false,
  }) async {
    if (_isRecoveryDialogOpen || !mounted) return;
    _isRecoveryDialogOpen = true;
    _isResettingPassword = true;
    try {
      final updatedEmail = await showForgotPasswordBottomSheet(
        context: context,
        prefilledEmail: (prefilledEmail ?? _emailController.text).trim(),
        recoveryLinkVerified: recoveryLinkVerified,
        onSendResetEmailOverride: widget.onSendResetEmailOverride,
        onCompletePasswordResetOverride:
            widget.onCompletePasswordResetOverride,
      );
      if (mounted && updatedEmail != null && updatedEmail.isNotEmpty) {
        _emailController.text = updatedEmail;
        _passwordController.clear();
      }
    } finally {
      _isResettingPassword = false;
      _isRecoveryDialogOpen = false;
    }
  }

  Future<void> _routeAfterLogin(User user) async {
    if (!mounted || _isRoutingAfterLogin) return;
    _isRoutingAfterLogin = true;
    if ((user.email ?? '').toLowerCase() == 'admin@gmail.com') {
      Navigator.pushReplacement(
        context,
        BouncyPageRoute(page: const AdminDashboardScreen()),
      );
      return;
    }
    try {
      // Check if parent account is deactivated or suspended before routing
      try {
        final profile = await Supabase.instance.client
            .from('profiles')
            .select(
              'is_suspended, is_deactivated, deactivated_at, suspended_reason, suspended_until, bad_prompt_count, deletion_requested_at, deletion_scheduled_for',
            )
            .eq('id', user.id)
            .maybeSingle();

        final emailLabel = (user.email ?? _emailController.text.trim()).isNotEmpty
            ? (user.email ?? _emailController.text.trim())
            : 'Parent Account';
        final rawScheduledFor = profile?['deletion_scheduled_for'];
        final scheduledFor = rawScheduledFor != null
            ? DateTime.tryParse(rawScheduledFor.toString())?.toUtc()
            : null;

        if (scheduledFor != null) {
          final nowUtc = DateTime.now().toUtc();
          if (!scheduledFor.isAfter(nowUtc)) {
            try {
              await Supabase.instance.client.functions.invoke(
                'terminate-account',
                body: {'action': 'finalize_if_expired'},
              );
            } catch (_) {}
            await AccountStatusStorage.clear();
            await Supabase.instance.client.auth.signOut();
            _isRoutingAfterLogin = false;
            if (mounted) {
              CustomToast.showError(
                context,
                'Your 7-day grace period ended, so this account has been permanently deleted.',
              );
            }
            return;
          }

          final requestedAt = profile?['deletion_requested_at'] != null
              ? DateTime.tryParse(profile!['deletion_requested_at'].toString())?.toUtc()
              : null;
          await AccountStatusStorage.save(
            SavedAccountStatus(
              mode: AccountStatusMode.terminatedPending,
              email: emailLabel,
              userId: user.id,
              requestedAt: requestedAt,
              scheduledFor: scheduledFor,
            ),
          );
          _isRoutingAfterLogin = false;
          if (!mounted) return;
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(
              builder: (_) => AccountStatusScreen(
                mode: AccountStatusMode.terminatedPending,
                email: emailLabel,
                userId: user.id,
                requestedAt: requestedAt,
                scheduledFor: scheduledFor,
              ),
            ),
            (route) => false,
          );
          return;
        } else if (profile != null && profile['is_deactivated'] == true) {
          final deactivatedAt = profile['deactivated_at'] != null
              ? DateTime.tryParse(profile['deactivated_at'].toString())?.toUtc()
              : null;
          await AccountStatusStorage.save(
            SavedAccountStatus(
              mode: AccountStatusMode.deactivated,
              email: emailLabel,
              userId: user.id,
              requestedAt: deactivatedAt,
            ),
          );
          _isRoutingAfterLogin = false;
          if (!mounted) return;
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(
              builder: (_) => AccountStatusScreen(
                mode: AccountStatusMode.deactivated,
                email: emailLabel,
                userId: user.id,
                requestedAt: deactivatedAt,
              ),
            ),
            (route) => false,
          );
          return;
        } else if (profile != null) {
          await AccountStatusStorage.clear();
        }
        if (profile != null && profile['is_suspended'] == true) {
          final susp = await AgenticStoryGeneratorService.checkOrLiftSuspension(
            Supabase.instance.client,
            user.id,
            prefetchedProfile: profile,
          );
          if (susp.suspended) {
            await Supabase.instance.client.auth.signOut();
            _isRoutingAfterLogin = false;
            if (mounted) {
              final untilNote = susp.until != null
                  ? ' (lifts ${susp.until!.toLocal().toString().substring(0, 16)})'
                  : '';
              CustomToast.showError(
                context,
                susp.reason.isEmpty
                    ? 'Your account is temporarily suspended$untilNote.'
                    : '${susp.reason}$untilNote',
              );
            }
            return;
          } else if (susp.liftedExpired && mounted) {
            CustomToast.showSuccess(
              context,
              'Suspension ended — you can create stories again (5 grace warnings granted).',
            );
          }
        }
      } catch (statusErr) {
        debugPrint('Login profile status check note: $statusErr');
      }

      final initialChild = await ActiveChildStorage.resolveInitialChild(user.id);

      if (!mounted) return;
      final Widget nextPage = initialChild == null
          ? const ChildSetupScreen()
          : DashboardScreen(childData: initialChild);

      Navigator.pushReplacement(
        context,
        BouncyPageRoute(page: nextPage),
      );
    } catch (dbErr) {
      debugPrint('Error fetching child profile: $dbErr');
      if (mounted) {
        Navigator.pushReplacement(
          context,
          BouncyPageRoute(page: const ChildSetupScreen()),
        );
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _isGoogleLoading = true);
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: AuthEmailValidator.redirectCallbackUrl,
      );
    } on AuthException catch (e) {
      debugPrint('Google OAuth Error: ${e.message}');
      if (mounted) {
        CustomToast.showError(
          context,
          'Google Sign-In is not enabled in Supabase yet: ${e.message}',
        );
      }
    } catch (e) {
      debugPrint('Google Sign-In General Error: $e');
      if (mounted) {
        CustomToast.showError(context, 'Google Sign-In failed. Check Supabase Google Provider.');
      }
    } finally {
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  Future<void> _signIn() async {
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text.trim();

    final emailError = AuthEmailValidator.validateGmail(email);
    if (emailError != null) {
      CustomToast.showWarning(context, emailError);
      return;
    }

    if (password.isEmpty) {
      CustomToast.showWarning(context, 'Please enter your password to continue.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final response = await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      final user = response.user;

      if (user == null) {
        if (mounted) {
          CustomToast.showError(
            context,
            'That email or password did not match. Please double-check and try again.',
          );
        }
        return;
      }

      // Block unverified accounts (including accounts created before trigger removal)
      final isPendingOtp = user.userMetadata?['storynest_verified'] == false;
      final isEmailConfirmed = user.emailConfirmedAt != null;
      if (!isEmailConfirmed || isPendingOtp) {
        try {
          await Supabase.instance.client.auth.signOut();
        } catch (_) {}
        try {
          if (isEmailConfirmed) {
            await Supabase.instance.client.auth.signInWithOtp(
              email: email,
              shouldCreateUser: false,
              emailRedirectTo: AuthEmailValidator.redirectCallbackUrl,
            );
          } else {
            await Supabase.instance.client.auth.resend(
              type: OtpType.signup,
              email: email,
              emailRedirectTo: AuthEmailValidator.redirectCallbackUrl,
            );
          }
          if (mounted) {
            CustomToast.showWarning(
              context,
              'Please verify your Gmail first. A verification code/link was sent to $email.',
            );
            Navigator.push(
              context,
              BouncyPageRoute(
                page: EmailVerificationScreen(
                  email: email,
                  password: password,
                  isOtpChallengeMode: isEmailConfirmed,
                ),
              ),
            );
          }
        } on AuthException catch (otpErr) {
          if (mounted) {
            CustomToast.showError(
              context,
              'Could not send verification email to $email: ${otpErr.message}',
            );
          }
        } catch (_) {
          if (mounted) {
            CustomToast.showError(
              context,
              'This email is not verified and verification link could not be sent to $email.',
            );
          }
        }
        return;
      }

      await RememberMeStorage.save(rememberMe: _rememberMe, email: email);

      if (mounted) {
        CustomToast.showSuccess(
          context,
          "You're signed in! Ready for tonight's story adventure.",
        );
        await _routeAfterLogin(user);
      }
    } on AuthException catch (e) {
      debugPrint('Login AuthException: ${e.message}');
      if (mounted) {
        if (e.message.toLowerCase().contains('email not confirmed')) {
          CustomToast.showWarning(
            context,
            'Email not verified yet. Enter the code or click the link sent to your inbox.',
          );
          Navigator.push(
            context,
            BouncyPageRoute(
              page: EmailVerificationScreen(
                email: email,
                password: password,
                isOtpChallengeMode: false,
              ),
            ),
          );
        } else {
          CustomToast.showError(context, e.message);
        }
      }
    } catch (e) {
      debugPrint('Login General Error: $e');
      if (mounted) {
        CustomToast.showError(
          context,
          'Unable to sign in right now. Please check your internet connection.',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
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
                        const SizedBox(height: 36),

                        // Title Row: Owls Branch on Left + StoryNest Title (Enlarged Owls)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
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
                          ),
                        ).animate().fade(duration: 700.ms, delay: 200.ms).slideY(begin: 0.2, end: 0, curve: Curves.easeOut),

                        const SizedBox(height: 4),
                        Text(
                          'Parental Login',
                          style: TextStyle(
                            fontSize: size.width < 600 ? 15 : 17,
                            color: Colors.white70,
                          ),
                        ).animate().fade(duration: 600.ms, delay: 300.ms).slideY(begin: 0.2, end: 0, curve: Curves.easeOut),

                        SizedBox(height: size.height < 700 ? 44 : 60),

                        // Email Field with Cat Playing Animation sitting directly on top edge (Enlarged Cat)!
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

                        const SizedBox(height: 10),

                        // Remember Me + Forgot Password (overflow-safe Wrap)
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    _rememberMe = !_rememberMe;
                                  });
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: Checkbox(
                                        value: _rememberMe,
                                        onChanged: (val) {
                                          setState(() {
                                            _rememberMe = val ?? false;
                                          });
                                        },
                                        activeColor: const Color(0xFFFBBF24),
                                        checkColor: const Color(0xFF2E0836),
                                        side: BorderSide(
                                          color: Colors.white.withValues(alpha: 0.7),
                                          width: 1.5,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    const Text(
                                      'Remember me',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: _showForgotPasswordDialog,
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text(
                                  'Forgot Password?',
                                  style: TextStyle(
                                    color: Color(0xFFFBBF24),
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ).animate().fade(duration: 600.ms, delay: 550.ms),

                        SizedBox(height: size.height < 700 ? 16 : 22),

                        // Login Button
                        BouncyButton(
                          onTap: _isLoading ? null : _signIn,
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
                                    'Login',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                          ),
                        ).animate().fade(duration: 600.ms, delay: 600.ms).scaleXY(begin: 0.9, end: 1.0, curve: Curves.easeOutBack),

                        const SizedBox(height: 16),

                        // Subtle OR Divider
                        Row(
                          children: [
                            Expanded(
                              child: Divider(
                                color: Colors.white.withValues(alpha: 0.28),
                                thickness: 1,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Text(
                                'OR',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.7),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Divider(
                                color: Colors.white.withValues(alpha: 0.28),
                                thickness: 1,
                              ),
                            ),
                          ],
                        ).animate().fade(duration: 600.ms, delay: 625.ms),

                        const SizedBox(height: 16),

                        // Authentic Google OAuth Sign-In Button
                        BouncyButton(
                          onTap: (_isLoading || _isGoogleLoading) ? null : _signInWithGoogle,
                          child: Container(
                            width: double.infinity,
                            height: size.height < 700 ? 50 : 54,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.25),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: _isGoogleLoading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: Color(0xFF4A0E4E),
                                      strokeWidth: 3,
                                    ),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Image.asset(
                                        'assets/images/google_logo.png',
                                        width: 24,
                                        height: 24,
                                        fit: BoxFit.contain,
                                      ),
                                      const SizedBox(width: 10),
                                      const Text(
                                        'Sign in with Google',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF1F2937),
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ).animate().fade(duration: 600.ms, delay: 650.ms).scaleXY(begin: 0.9, end: 1.0, curve: Curves.easeOutBack),

                        SizedBox(height: size.height < 700 ? 22 : 28),

                        // Navigate to Signup (overflow-safe Wrap)
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          children: [
                            const Text(
                              'New to StoryNest?',
                              style: TextStyle(color: Colors.white70, fontSize: 15),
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
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ],
                        ).animate().fade(duration: 600.ms, delay: 700.ms),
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
