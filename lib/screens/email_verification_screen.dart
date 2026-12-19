import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lottie/lottie.dart';
import 'child_setup_screen.dart';
import 'dashboard_screen.dart';
import 'login_screen.dart';
import '../utils/email_validator.dart';
import '../utils/active_child_storage.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/custom_toast.dart';

class EmailVerificationScreen extends StatefulWidget {
  final String email;
  final String? password;
  final bool isOtpChallengeMode;

  const EmailVerificationScreen({
    super.key,
    required this.email,
    this.password,
    this.isOtpChallengeMode = false,
  });

  @override
  State<EmailVerificationScreen> createState() => _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  final _otpController = TextEditingController();
  bool _isVerifying = false;
  bool _isResending = false;
  bool _isRouting = false;
  int _resendCooldown = 60;
  Timer? _cooldownTimer;
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    _startCooldown();

    // If the user clicks the confirmation / magic link in Gmail and returns via deep link
    try {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        final session = data.session;
        if (data.event == AuthChangeEvent.signedIn &&
            session != null &&
            session.user.emailConfirmedAt != null) {
          _showVerifiedSuccessPopup(session.user);
        }
      });
    } catch (_) {}
  }

  Future<void> _showVerifiedSuccessPopup(User user) async {
    if (!mounted || _isRouting) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (dialogCtx) {
        return Dialog(
          backgroundColor: const Color(0xFF2E0836),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
            side: BorderSide(
              color: const Color(0xFF8B5CF6).withValues(alpha: 0.55),
              width: 1.5,
            ),
          ),
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4A0E4E).withValues(alpha: 0.85),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF8B5CF6).withValues(alpha: 0.70),
                        width: 1.6,
                      ),
                    ),
                    child: Image.asset(
                      'assets/images/icons8-lock-check-96.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.verified_user_rounded,
                        color: Color(0xFFC4B5FD),
                        size: 34,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Email Verified!',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.baloo2(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your Gmail (${widget.email}) is confirmed and your StoryNest family account is ready.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.nunito(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFE9D5FF).withValues(alpha: 0.90),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  BouncyButton(
                    onTap: () => Navigator.pop(dialogCtx),
                    child: Container(
                      width: double.infinity,
                      height: 50,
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
                      child: Text(
                        'Continue to StoryNest',
                        style: GoogleFonts.baloo2(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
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
    if (mounted) {
      await _routeAuthenticatedUser(user);
    }
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _resendCooldown = 60);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown--);
      }
    });
  }

  Future<void> _routeAuthenticatedUser(User user) async {
    if (!mounted || _isRouting) return;
    _isRouting = true;
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'storynest_verified': true}),
      );
    } catch (_) {}

    if (!mounted) return;
    try {
      final initialChild = await ActiveChildStorage.resolveInitialChild(user.id);

      if (!mounted) return;
      final Widget nextPage = initialChild == null
          ? const ChildSetupScreen()
          : DashboardScreen(childData: initialChild);

      Navigator.pushAndRemoveUntil(
        context,
        BouncyPageRoute(page: nextPage),
        (route) => false,
      );
    } catch (_) {
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        BouncyPageRoute(page: const ChildSetupScreen()),
        (route) => false,
      );
    }
  }

  Future<void> _verifyOtp() async {
    final code = _otpController.text.replaceAll(RegExp(r'\s+'), '').trim();
    if (code.length < 6) {
      CustomToast.showWarning(context, 'Enter the 6-digit code sent to your email');
      return;
    }

    setState(() => _isVerifying = true);
    try {
      final res = await Supabase.instance.client.auth.verifyOTP(
        type: widget.isOtpChallengeMode ? OtpType.email : OtpType.signup,
        email: widget.email,
        token: code,
      );

      final user = res.user;
      if (user != null && res.session != null) {
        if (mounted) {
          await _showVerifiedSuccessPopup(user);
        }
      } else {
        if (mounted) {
          CustomToast.showSuccess(
            context,
            'Your email is verified — you can sign in anytime now!',
          );
          Navigator.pushAndRemoveUntil(
            context,
            BouncyPageRoute(page: const LoginScreen()),
            (route) => false,
          );
        }
      }
    } on AuthException catch (e) {
      if (mounted) {
        CustomToast.showError(context, e.message);
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showError(context, 'Verification failed. Please check the code.');
      }
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _checkLinkVerified() async {
    if (_isVerifying) return;
    setState(() => _isVerifying = true);
    try {
      final currentSession = Supabase.instance.client.auth.currentSession;
      if (currentSession != null && currentSession.user.emailConfirmedAt != null) {
        if (mounted) {
          await _showVerifiedSuccessPopup(currentSession.user);
        }
        return;
      }

      if (!widget.isOtpChallengeMode && widget.password != null && widget.password!.isNotEmpty) {
        final res = await Supabase.instance.client.auth.signInWithPassword(
          email: widget.email,
          password: widget.password!,
        );
        if (res.user != null && res.user!.emailConfirmedAt != null && res.session != null) {
          if (mounted) {
            await _showVerifiedSuccessPopup(res.user!);
          }
          return;
        }
      }

      if (mounted) {
        CustomToast.showWarning(
          context,
          'Not verified yet — click the link in ${widget.email} or enter the 6-digit code.',
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        if (e.message.toLowerCase().contains('not confirmed')) {
          CustomToast.showWarning(
            context,
            'Not verified yet — open ${widget.email} and click the verification link first.',
          );
        } else {
          CustomToast.showError(context, e.message);
        }
      }
    } catch (_) {
      if (mounted) {
        CustomToast.showWarning(
          context,
          'Please verify via the link or code sent to ${widget.email}.',
        );
      }
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _resendCode() async {
    if (_resendCooldown > 0 || _isResending) return;

    setState(() => _isResending = true);
    try {
      if (widget.isOtpChallengeMode) {
        await Supabase.instance.client.auth.signInWithOtp(
          email: widget.email,
          shouldCreateUser: false,
          emailRedirectTo: AuthEmailValidator.redirectCallbackUrl,
        );
      } else {
        await Supabase.instance.client.auth.resend(
          type: OtpType.signup,
          email: widget.email,
          emailRedirectTo: AuthEmailValidator.redirectCallbackUrl,
        );
      }
      if (mounted) {
        CustomToast.showSuccess(
          context,
          'A fresh verification link and code is on its way to ${widget.email}.',
        );
        _startCooldown();
      }
    } on AuthException catch (e) {
      if (mounted) {
        CustomToast.showError(context, e.message);
      }
    } catch (e) {
      if (mounted) {
        CustomToast.showError(context, 'Could not resend verification email.');
      }
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _authSub?.cancel();
    _otpController.dispose();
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
              Color(0xFF2E0836),
              Color(0xFF4A0E4E),
              Color(0xFF701A75),
              Color(0xFFC026D3),
            ],
            stops: [0.0, 0.35, 0.7, 1.0],
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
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
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: size.width < 600 ? 20.0 : 28.0,
                      vertical: 20.0,
                    ),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2E0836),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: const Color(0xFF8B5CF6).withValues(alpha: 0.45),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF14021A).withValues(alpha: 0.65),
                            blurRadius: 30,
                            offset: const Offset(0, 14),
                          ),
                          BoxShadow(
                            color: const Color(0xFF8B5CF6).withValues(alpha: 0.22),
                            blurRadius: 22,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 82,
                            height: 82,
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: const Color(0xFF4A0E4E).withValues(alpha: 0.85),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF8B5CF6).withValues(alpha: 0.70),
                                width: 2.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.28),
                                  blurRadius: 18,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                            child: Image.asset(
                              'assets/images/icons8-status-mail-96.png',
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.mark_email_read_rounded,
                                color: Color(0xFFC4B5FD),
                                size: 42,
                              ),
                            ),
                          ).animate().scale(duration: 500.ms, curve: Curves.easeOutBack),

                          const SizedBox(height: 18),

                          Text(
                            'Check Your Gmail',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.baloo2(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.1,
                            ),
                          ),

                          const SizedBox(height: 6),

                          Text(
                            'We sent a verification link & 6-digit code to:',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.nunito(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFE9D5FF).withValues(alpha: 0.88),
                            ),
                          ),

                          const SizedBox(height: 10),

                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF4A0E4E).withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFF8B5CF6).withValues(alpha: 0.50),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Image.asset(
                                  'assets/images/icons8-email-96.png',
                                  width: 17,
                                  height: 17,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.alternate_email_rounded,
                                    color: Color(0xFFC4B5FD),
                                    size: 16,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Flexible(
                                  child: Text(
                                    widget.email,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.nunito(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 14),

                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF4A0E4E).withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Text(
                              'Tap the verification link in your Gmail inbox, or enter the 6-digit code below to activate your StoryNest account.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.nunito(
                                fontSize: 12.8,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.86),
                                height: 1.4,
                              ),
                            ),
                          ),

                          const SizedBox(height: 20),

                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF4A0E4E).withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFF8B5CF6),
                                width: 1.6,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.28),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: TextField(
                              controller: _otpController,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              maxLength: 6,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              style: GoogleFonts.baloo2(
                                color: Colors.white,
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 12,
                              ),
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: '••••••',
                                hintStyle: GoogleFonts.baloo2(
                                  color: Colors.white.withValues(alpha: 0.28),
                                  fontSize: 26,
                                  letterSpacing: 12,
                                ),
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 14,
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 18),

                          BouncyButton(
                            onTap: _isVerifying ? null : _verifyOtp,
                            child: Container(
                              width: double.infinity,
                              height: 54,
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
                              child: _isVerifying
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 3,
                                      ),
                                    )
                                  : Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Image.asset(
                                              'assets/images/icons8-lock-check-96.png',
                                              width: 21,
                                              height: 21,
                                              fit: BoxFit.contain,
                                              errorBuilder: (_, __, ___) => const Icon(
                                                Icons.verified_user_rounded,
                                                color: Colors.white,
                                                size: 20,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              'Verify 6-Digit Code',
                                              style: GoogleFonts.baloo2(
                                                fontSize: 18,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: OutlinedButton(
                              onPressed: _isVerifying ? null : _checkLinkVerified,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                backgroundColor: const Color(0xFF4A0E4E).withValues(alpha: 0.65),
                                side: BorderSide(
                                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.65),
                                  width: 1.4,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Image.asset(
                                      'assets/images/icons8-status-shield-96.png',
                                      width: 20,
                                      height: 20,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => const Icon(
                                        Icons.mark_email_read_outlined,
                                        size: 20,
                                        color: Color(0xFFC4B5FD),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'I Clicked the Verification Link',
                                      style: GoogleFonts.nunito(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          TextButton.icon(
                            onPressed: (_resendCooldown > 0 || _isResending) ? null : _resendCode,
                            icon: Icon(
                              Icons.refresh_rounded,
                              size: 18,
                              color: _resendCooldown > 0
                                  ? Colors.white54
                                  : const Color(0xFFC4B5FD),
                            ),
                            label: Text(
                              _resendCooldown > 0
                                  ? 'Resend Email in ${_resendCooldown}s'
                                  : (_isResending ? 'Sending Email...' : 'Resend Verification Email'),
                              style: GoogleFonts.nunito(
                                color: _resendCooldown > 0
                                    ? Colors.white54
                                    : const Color(0xFFE9D5FF),
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                          ),

                          const Divider(color: Colors.white24, height: 18),

                          TextButton.icon(
                            onPressed: () {
                              Navigator.pushAndRemoveUntil(
                                context,
                                BouncyPageRoute(page: const LoginScreen()),
                                (route) => false,
                              );
                            },
                            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white70, size: 18),
                            label: Text(
                              'Back to Login',
                              style: GoogleFonts.nunito(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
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
    );
  }
}

