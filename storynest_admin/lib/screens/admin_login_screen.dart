import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../main.dart';
import 'admin_dashboard_screen.dart';
import '../widgets/aesthetic_telemetry.dart';
import '../widgets/custom_toast.dart';
import '../widgets/icons8_icon.dart';

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _emailController = TextEditingController(text: kAllowedAdminEmail);
  final _passwordController = TextEditingController();
  StreamSubscription<AuthState>? _authSub;
  bool _isLoading = false;
  bool _isPasswordVisible = false;

  @override
  void initState() {
    super.initState();
    _listenForPasswordRecovery();
  }

  void _listenForPasswordRecovery() {
    try {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        if (!mounted) return;
        if (data.event == AuthChangeEvent.passwordRecovery) {
          _showSetNewPasswordDialog();
        }
      });
    } catch (_) {
      // Safe no-op when running widget tests without initialized Supabase.
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signInAdmin() async {
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text.trim();

    if (email != kAllowedAdminEmail) {
      CustomToast.showError(
        context,
        'Access denied. Only $kAllowedAdminEmail is authorized.',
      );
      return;
    }

    if (password.isEmpty) {
      CustomToast.showWarning(context, 'Please enter your administrator password');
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
          CustomToast.showError(context, 'Authentication failed. Please check your credentials.');
        }
        return;
      }

      final userEmail = (user.email ?? '').toLowerCase();
      if (userEmail != kAllowedAdminEmail) {
        await Supabase.instance.client.auth.signOut();
        if (mounted) {
          CustomToast.showError(
            context,
            'Access denied. Administrative privileges required.',
          );
        }
        return;
      }

      if (mounted) {
        CustomToast.showSuccess(
          context,
          'Signed in cleanly — StoryNest Admin telemetry is live.',
          title: 'Welcome Back, Admin',
        );
        Navigator.pushReplacement(
          context,
          PageRouteBuilder(
            pageBuilder: (context, anim, secAnim) => const AdminDashboardScreen(),
            transitionsBuilder: (context, anim, secAnim, child) {
              return FadeTransition(opacity: anim, child: child);
            },
            transitionDuration: const Duration(milliseconds: 350),
          ),
        );
      }
    } on AuthException catch (e) {
      if (mounted) CustomToast.showError(context, CustomToast.friendlyError(e));
    } catch (e) {
      if (mounted) {
        CustomToast.showError(
          context,
          'Could not connect to StoryNest servers. Check your internet and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showForgotPasswordDialog() async {
    final codeController = TextEditingController();
    final newPassController = TextEditingController();
    final confirmPassController = TextEditingController();
    bool codeSent = false;
    bool isSubmitting = false;
    bool obscureNew = true;
    bool obscureConfirm = true;

    await showDialog(
      context: context,
      barrierDismissible: !isSubmitting,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            Future<void> sendRecoveryEmail({bool isResend = false}) async {
              setDialogState(() => isSubmitting = true);
              try {
                await Supabase.instance.client.auth.resetPasswordForEmail(
                  kAllowedAdminEmail,
                  redirectTo: kIsWeb
                      ? '${Uri.base.origin}/admin/'
                      : 'io.supabase.storynest://login-callback',
                );
                if (mounted) {
                  CustomToast.showSuccess(
                    context,
                    isResend
                        ? 'New recovery code sent to $kAllowedAdminEmail'
                        : 'Recovery OTP code sent to $kAllowedAdminEmail',
                  );
                }
                if (isResend) codeController.clear();
                setDialogState(() {
                  codeSent = true;
                  isSubmitting = false;
                });
              } on AuthException catch (e) {
                if (mounted) CustomToast.showError(context, e.message);
                setDialogState(() => isSubmitting = false);
              } catch (_) {
                if (mounted) {
                  CustomToast.showError(context, 'Could not send reset email. Check connection.');
                }
                setDialogState(() => isSubmitting = false);
              }
            }

            Future<void> verifyAndResetPassword() async {
              final code = codeController.text.replaceAll(RegExp(r'\s+'), '').trim();
              final newPass = newPassController.text.trim();
              final confirmPass = confirmPassController.text.trim();

              if (code.length < 6) {
                CustomToast.showWarning(context, 'Enter the full recovery OTP code from email');
                return;
              }
              if (newPass.length < 6) {
                CustomToast.showWarning(context, 'Password must be at least 6 characters');
                return;
              }
              if (newPass != confirmPass) {
                CustomToast.showWarning(context, 'Passwords do not match');
                return;
              }

              setDialogState(() => isSubmitting = true);
              try {
                await Supabase.instance.client.auth.verifyOTP(
                  type: OtpType.recovery,
                  email: kAllowedAdminEmail,
                  token: code,
                );
                await Supabase.instance.client.auth.updateUser(
                  UserAttributes(password: newPass),
                );
                await Supabase.instance.client.auth.signOut();
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                if (mounted) {
                  _emailController.text = kAllowedAdminEmail;
                  _passwordController.clear();
                  CustomToast.showSuccess(context, 'Password updated. Sign in with your new password.');
                }
              } on AuthException catch (e) {
                final lower = e.message.toLowerCase();
                final friendly = (lower.contains('expired') || lower.contains('invalid'))
                    ? 'OTP expired or invalid. Use the latest code from your inbox or tap Resend.'
                    : e.message;
                if (mounted) CustomToast.showError(context, friendly);
                setDialogState(() => isSubmitting = false);
              } catch (_) {
                if (mounted) CustomToast.showError(context, 'Invalid recovery code or reset failed.');
                setDialogState(() => isSubmitting = false);
              }
            }

            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: GlassSurfaceCard(
                  padding: const EdgeInsets.all(22),
                  borderRadius: 22,
                  accentColor: const Color(0xFF8B5CF6),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Image.asset(
                              'assets/images/icons8-security-shield-96.png',
                              width: 24,
                              height: 24,
                              errorBuilder: (c, e, s) => const Icon(
                                Icons.lock_reset_rounded,
                                color: Color(0xFFA78BFA),
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                codeSent ? 'Reset Admin Password' : 'Forgot Password',
                                style: GoogleFonts.spaceGrotesk(
                                  color: const Color(0xFF1E1038),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Close',
                              onPressed: isSubmitting ? null : () => Navigator.pop(dialogCtx),
                              icon: const Icons8Icon(
                                assetPath: 'assets/images/icons8-fluency-close.png',
                                fallback: Icons.close_rounded,
                                size: 18,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          codeSent
                              ? 'Enter the full recovery OTP code sent to $kAllowedAdminEmail and choose a new password.'
                              : 'A recovery OTP code will be sent exclusively to the authorized admin email:',
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF475569),
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Locked Authorized Email Box
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAF7FF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF6D28D9).withValues(alpha: 0.25)),
                          ),
                          child: Row(
                            children: [
                              Image.asset(
                                'assets/images/icons8-email-96.png',
                                width: 18,
                                height: 18,
                                errorBuilder: (c, e, s) => const Icon(Icons.mail_outline_rounded, color: Color(0xFFA78BFA), size: 18),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  kAllowedAdminEmail,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.jetBrainsMono(
                                    color: const Color(0xFF1E1038),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const Icons8Icon(
                                assetPath: 'assets/images/icons8-fluency-verified.png',
                                fallback: Icons.verified_rounded,
                                size: 16,
                              ),
                            ],
                          ),
                        ),
                        if (codeSent) ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: codeController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            style: GoogleFonts.jetBrainsMono(
                              color: const Color(0xFF1E1038),
                              letterSpacing: 3.0,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                            decoration: _modalInputDecoration(
                              hint: 'Enter recovery OTP code',
                              iconAsset: 'assets/images/icons8-password-96.png',
                              fallback: Icons.pin_outlined,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: newPassController,
                            obscureText: obscureNew,
                            style: GoogleFonts.plusJakartaSans(color: const Color(0xFF1E1038), fontSize: 13.5),
                            decoration: _modalInputDecoration(
                              hint: 'New password (min 6 chars)',
                              iconAsset: 'assets/images/icons8-key-96.png',
                              fallback: Icons.lock_outline_rounded,
                              suffix: IconButton(
                                icon: _visibilityIcon(obscureNew),
                                onPressed: () => setDialogState(() => obscureNew = !obscureNew),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: confirmPassController,
                            obscureText: obscureConfirm,
                            style: GoogleFonts.plusJakartaSans(color: const Color(0xFF1E1038), fontSize: 13.5),
                            decoration: _modalInputDecoration(
                              hint: 'Confirm new password',
                              iconAsset: 'assets/images/icons8-lock-check-96.png',
                              fallback: Icons.check_circle_outline_rounded,
                              suffix: IconButton(
                                icon: _visibilityIcon(obscureConfirm),
                                onPressed: () => setDialogState(() => obscureConfirm = !obscureConfirm),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: isSubmitting ? null : () => sendRecoveryEmail(isResend: true),
                              child: Text(
                                'Resend Reset Email',
                                style: GoogleFonts.plusJakartaSans(
                                  color: const Color(0xFF4F46E5),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ] else
                          const SizedBox(height: 18),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: isSubmitting ? null : () => Navigator.pop(dialogCtx),
                              child: Text(
                                'Cancel',
                                style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: isSubmitting
                                  ? null
                                  : (codeSent ? verifyAndResetPassword : () => sendRecoveryEmail()),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF7C3AED),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: isSubmitting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : Text(
                                      codeSent ? 'Update Password' : 'Send Reset Email',
                                      style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 13),
                                    ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    codeController.dispose();
    newPassController.dispose();
    confirmPassController.dispose();
  }

  Future<void> _showSetNewPasswordDialog() async {
    final newPassController = TextEditingController();
    final confirmPassController = TextEditingController();
    bool isSaving = false;
    bool obscure = true;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 18),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: GlassSurfaceCard(
                  padding: const EdgeInsets.all(22),
                  borderRadius: 22,
                  accentColor: const Color(0xFF10B981),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Set New Password',
                        style: GoogleFonts.spaceGrotesk(color: const Color(0xFF1E1038), fontWeight: FontWeight.w800, fontSize: 18),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Update credentials for $kAllowedAdminEmail.',
                        style: GoogleFonts.plusJakartaSans(color: const Color(0xFF475569), fontSize: 12.5),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: newPassController,
                        obscureText: obscure,
                        style: GoogleFonts.plusJakartaSans(color: const Color(0xFF1E1038), fontSize: 13.5),
                        decoration: _modalInputDecoration(
                          hint: 'New password (min 6 chars)',
                          iconAsset: 'assets/images/icons8-key-96.png',
                          fallback: Icons.lock_outline_rounded,
                          suffix: IconButton(
                            icon: _visibilityIcon(obscure),
                            onPressed: () => setDialogState(() => obscure = !obscure),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: confirmPassController,
                        obscureText: obscure,
                        style: GoogleFonts.plusJakartaSans(color: const Color(0xFF1E1038), fontSize: 13.5),
                        decoration: _modalInputDecoration(
                          hint: 'Confirm password',
                          iconAsset: 'assets/images/icons8-lock-check-96.png',
                          fallback: Icons.check_circle_outline_rounded,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                final p1 = newPassController.text.trim();
                                final p2 = confirmPassController.text.trim();
                                if (p1.length < 6 || p1 != p2) {
                                  CustomToast.showWarning(context, 'Passwords must match and be 6+ chars');
                                  return;
                                }
                                setDialogState(() => isSaving = true);
                                try {
                                  await Supabase.instance.client.auth.updateUser(
                                    UserAttributes(password: p1),
                                  );
                                  await Supabase.instance.client.auth.signOut();
                                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                                  if (mounted) {
                                    CustomToast.showSuccess(context, 'Password updated. Sign in now.');
                                  }
                                } catch (e) {
                                  if (mounted) CustomToast.showError(context, 'Password update failed.');
                                  setDialogState(() => isSaving = false);
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text('Save Password', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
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

    newPassController.dispose();
    confirmPassController.dispose();
  }

  InputDecoration _modalInputDecoration({
    required String hint,
    required String iconAsset,
    required IconData fallback,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
      prefixIcon: Padding(
        padding: const EdgeInsets.all(12),
        child: Image.asset(
          iconAsset,
          width: 18,
          height: 18,
          errorBuilder: (c, e, s) => Icon(fallback, color: const Color(0xFFA78BFA), size: 18),
        ),
      ),
      suffixIcon: suffix,
      filled: true,
      fillColor: const Color(0xFFFAF7FF),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF8B5CF6), width: 1.5),
      ),
    );
  }

  Widget _visibilityIcon(bool obscured) {
    return Image.asset(
      obscured ? 'assets/images/icons8-hide-96.png' : 'assets/images/icons8-visible-96.png',
      width: 20,
      height: 20,
      color: const Color(0xFF64748B),
      errorBuilder: (c, e, s) => Icon(
        obscured ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        color: const Color(0xFF64748B),
        size: 19,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F2FF),
      body: Stack(
        children: [
          const Positioned.fill(child: AuroraMeshBackdrop()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
                child: SizedBox(
                  width: math.min(430.0, size.width * 0.92),
                  child: _buildLoginForm(size),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Clean Executive Glass Login Card powered by Icons8 Fluency icons
  Widget _buildLoginForm(Size size) {
    final isCompact = size.width < 400;
    return GlassSurfaceCard(
      padding: EdgeInsets.symmetric(
        horizontal: size.width > 420 ? 32.0 : 22.0,
        vertical: isCompact ? 26.0 : 30.0,
      ),
      borderRadius: 24,
      accentColor: const Color(0xFF8B5CF6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: OrbitalTelemetryHalo(
              size: isCompact ? 76 : 84,
              primaryColor: const Color(0xFF8B5CF6),
              secondaryColor: const Color(0xFF06B6D4),
              child: Container(
                width: isCompact ? 56 : 60,
                height: isCompact ? 56 : 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1A152F),
                  border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: 0.35)),
                ),
                padding: const EdgeInsets.all(6),
                child: Image.asset(
                  'assets/images/storynest_admin_mark.png',
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => Image.asset(
                    'assets/images/icons8-security-shield-96.png',
                    width: 28,
                    height: 28,
                  ),
                ),
              ),
            ),
          ).animate().scale(duration: 360.ms, curve: Curves.easeOutBack),

          const SizedBox(height: 16),

          Text(
            'StoryNest Admin',
            textAlign: TextAlign.center,
            style: GoogleFonts.spaceGrotesk(
              fontSize: isCompact ? 23 : 26,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1E1038),
              letterSpacing: -0.3,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Operations & Safety Portal',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              color: const Color(0xFF475569),
              fontWeight: FontWeight.w500,
            ),
          ),

          const SizedBox(height: 24),

          Text(
            'Admin Email',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 7),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            style: GoogleFonts.plusJakartaSans(color: const Color(0xFF1E1038), fontSize: 13.5),
            decoration: _modalInputDecoration(
              hint: kAllowedAdminEmail,
              iconAsset: 'assets/images/icons8-email-96.png',
              fallback: Icons.mail_outline_rounded,
            ),
          ),

          const SizedBox(height: 16),

          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                'Password',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white70,
                ),
              ),
              TextButton(
                onPressed: _isLoading ? null : _showForgotPasswordDialog,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Forgot Password?',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF4F46E5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          TextField(
            controller: _passwordController,
            obscureText: !_isPasswordVisible,
            onSubmitted: (_) => _isLoading ? null : _signInAdmin(),
            style: GoogleFonts.plusJakartaSans(color: const Color(0xFF1E1038), fontSize: 14),
            decoration: _modalInputDecoration(
              hint: '••••••••',
              iconAsset: 'assets/images/icons8-key-96.png',
              fallback: Icons.lock_outline_rounded,
              suffix: IconButton(
                icon: _visibilityIcon(!_isPasswordVisible),
                onPressed: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
              ),
            ),
          ),

          const SizedBox(height: 22),

          // Primary Sign In CTA with Icons8 Lock-Check Icon
          Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF8B5CF6), Color(0xFF4F46E5)],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(13),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.36),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ElevatedButton(
              onPressed: _isLoading ? null : _signInAdmin,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Image.asset(
                          'assets/images/icons8-lock-check-96.png',
                          width: 19,
                          height: 19,
                          errorBuilder: (c, e, s) => const Icon(Icons.lock_open_rounded, size: 18),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Sign In',
                          style: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
            ),
          ),

          const SizedBox(height: 16),

          Text(
            'Authorized: $kAllowedAdminEmail',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 10.5,
              color: const Color(0xFF64748B),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
