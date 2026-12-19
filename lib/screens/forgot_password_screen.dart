import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/email_validator.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/custom_toast.dart';

/// Shared StoryNest Account Recovery bottom-sheet popup matching the
/// Preferred Story Length popup palette (`#2E0836`, `#4A0E4E`, `#8B5CF6`)
/// and solid purple Login-style buttons (zero golden text).
Future<String?> showForgotPasswordBottomSheet({
  required BuildContext context,
  String? prefilledEmail,
  bool recoveryLinkVerified = false,
  Future<void> Function(String email)? onSendResetEmailOverride,
  Future<void> Function(String email, String code, String newPassword)?
      onCompletePasswordResetOverride,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: const Color(0xFF2E0836),
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.only(
        topLeft: Radius.circular(32),
        topRight: Radius.circular(32),
      ),
    ),
    builder: (sheetCtx) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetCtx).viewInsets.bottom,
        ),
        child: _ForgotPasswordSheetBody(
          prefilledEmail: prefilledEmail,
          recoveryLinkVerified: recoveryLinkVerified,
          onSendResetEmailOverride: onSendResetEmailOverride,
          onCompletePasswordResetOverride: onCompletePasswordResetOverride,
        ),
      );
    },
  );
}

class _ForgotPasswordSheetBody extends StatefulWidget {
  final String? prefilledEmail;
  final bool recoveryLinkVerified;
  final Future<void> Function(String email)? onSendResetEmailOverride;
  final Future<void> Function(String email, String code, String newPassword)?
      onCompletePasswordResetOverride;

  const _ForgotPasswordSheetBody({
    this.prefilledEmail,
    this.recoveryLinkVerified = false,
    this.onSendResetEmailOverride,
    this.onCompletePasswordResetOverride,
  });

  @override
  State<_ForgotPasswordSheetBody> createState() =>
      _ForgotPasswordSheetBodyState();
}

class _ForgotPasswordSheetBodyState extends State<_ForgotPasswordSheetBody> {
  static const Color _cardBg = Color(0xFF4A0E4E);
  static const Color _accentPurple = Color(0xFF8B5CF6);
  static const Color _softLavender = Color(0xFFC4B5FD);
  static const Color _lightLavender = Color(0xFFE9D5FF);

  late final TextEditingController _emailController;
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  late bool _codeSent;
  bool _isSubmitting = false;
  bool _isResending = false;
  bool _obscureNewPass = true;
  bool _obscureConfirmPass = true;
  String? _inlineError;
  int _resendCooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(
      text: (widget.prefilledEmail ?? '').trim(),
    );
    _codeSent = widget.recoveryLinkVerified;
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailController.dispose();
    _codeController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _startResendCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _resendCooldownSeconds = 30);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldownSeconds <= 1) {
        timer.cancel();
        setState(() => _resendCooldownSeconds = 0);
      } else {
        setState(() => _resendCooldownSeconds--);
      }
    });
  }

  Future<void> _dispatchResetEmail({required bool isResend}) async {
    if (_isSubmitting || _isResending) return;
    final email = _emailController.text.trim().toLowerCase();
    final err = AuthEmailValidator.validateGmail(email);
    if (err != null) {
      setState(() => _inlineError = err);
      return;
    }

    setState(() {
      _inlineError = null;
      if (isResend) {
        _isResending = true;
      } else {
        _isSubmitting = true;
      }
    });

    try {
      if (widget.onSendResetEmailOverride != null) {
        await widget.onSendResetEmailOverride!(email);
      } else {
        await Supabase.instance.client.auth.resetPasswordForEmail(
          email,
          redirectTo: AuthEmailValidator.redirectCallbackUrl,
        );
      }
      if (isResend) {
        _codeController.clear();
      }
      if (!mounted) return;
      CustomToast.showSuccess(
        context,
        '6-digit recovery code sent to $email!',
      );
      setState(() {
        _codeSent = true;
        _isSubmitting = false;
        _isResending = false;
        _inlineError = null;
      });
      _startResendCooldown();
    } on AuthException catch (e) {
      if (!mounted) return;
      final lower = e.message.toLowerCase();
      final msg = (e.statusCode == '429' ||
              lower.contains('rate limit') ||
              lower.contains('too many'))
          ? 'Hourly email limit reached on Supabase (2 emails/hr on default SMTP). Please wait ~1 hour or configure Custom SMTP.'
          : e.message;
      setState(() {
        _inlineError = msg;
        _isSubmitting = false;
        _isResending = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inlineError =
            'Could not send the reset email right now. Check your connection and try again.';
        _isSubmitting = false;
        _isResending = false;
      });
    }
  }

  String _friendlyAuthError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('expired') ||
        lower.contains('invalid') ||
        lower.contains('otp')) {
      return 'Code expired or already used (e.g. if the Gmail Reset link was opened). Tap Resend 6-Digit Code and enter the newest 6 digits without clicking the link.';
    }
    if (lower.contains('same_password') || lower.contains('different from')) {
      return 'Please choose a new password different from your previous one.';
    }
    return raw;
  }

  Future<void> _submitNewPassword() async {
    if (_isSubmitting) return;
    final email = _emailController.text.trim().toLowerCase();
    final code = _codeController.text.replaceAll(RegExp(r'\s+'), '').trim();
    final newPass = _newPasswordController.text.trim();
    final confirmPass = _confirmPasswordController.text.trim();

    if (!widget.recoveryLinkVerified && code.length != 6) {
      setState(
        () => _inlineError = 'Please enter the 6-digit recovery code from Gmail.',
      );
      return;
    }
    if (newPass.length < 6) {
      setState(
        () => _inlineError = 'New password must be at least 6 characters.',
      );
      return;
    }
    if (newPass != confirmPass) {
      setState(
        () => _inlineError = 'Passwords do not match. Please re-enter carefully.',
      );
      return;
    }

    setState(() {
      _inlineError = null;
      _isSubmitting = true;
    });

    try {
      if (widget.onCompletePasswordResetOverride != null) {
        await widget.onCompletePasswordResetOverride!(email, code, newPass);
      } else {
        if (!widget.recoveryLinkVerified) {
          await Supabase.instance.client.auth.verifyOTP(
            type: OtpType.recovery,
            email: email,
            token: code,
          );
        }
        await Supabase.instance.client.auth.updateUser(
          UserAttributes(password: newPass),
        );
        await Supabase.instance.client.auth.signOut();
      }
      if (!mounted) return;
      CustomToast.showSuccess(
        context,
        'Password updated! You can now sign in with Email + Password (or Google).',
      );
      Navigator.pop(context, email);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _inlineError = _friendlyAuthError(e.message);
        _isSubmitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inlineError =
            'Code expired or invalid. Tap Resend 6-Digit Code and try again.';
        _isSubmitting = false;
      });
    }
  }

  Widget _icons8(String assetPath, IconData fallback, {double size = 22}) {
    return Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) =>
          Icon(fallback, color: _softLavender, size: size),
    );
  }

  Widget _buildPurpleInput({
    required TextEditingController controller,
    required String hintText,
    required String iconAsset,
    required IconData fallbackIcon,
    bool enabled = true,
    bool obscureText = false,
    TextInputType keyboardType = TextInputType.text,
    Widget? suffixIcon,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _cardBg.withValues(alpha: enabled ? 0.65 : 0.38),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: enabled ? 0.22 : 0.12),
          width: 1.2,
        ),
      ),
      child: TextField(
        controller: controller,
        enabled: enabled,
        obscureText: obscureText,
        keyboardType: keyboardType,
        style: GoogleFonts.nunito(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 15,
        ),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: GoogleFonts.nunito(
            color: Colors.white.withValues(alpha: 0.58),
            fontWeight: FontWeight.w600,
          ),
          prefixIcon: Padding(
            padding: const EdgeInsets.all(13),
            child: _icons8(iconAsset, fallbackIcon, size: 22),
          ),
          suffixIcon: suffixIcon,
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        ),
      ),
    );
  }

  Widget _buildStepIndicator(bool isStep2) {
    Widget pill(String numText, String label, bool active, bool done) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (active || done)
                  ? _accentPurple
                  : Colors.white.withValues(alpha: 0.10),
              border: Border.all(
                color: (active || done)
                    ? _lightLavender
                    : Colors.white.withValues(alpha: 0.25),
              ),
            ),
            alignment: Alignment.center,
            child: done
                ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                : Text(
                    numText,
                    style: GoogleFonts.baloo2(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.1,
                    ),
                  ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.nunito(
              fontSize: 12,
              fontWeight: (active || done) ? FontWeight.w800 : FontWeight.w600,
              color: (active || done)
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.60),
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _cardBg.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            pill('1', 'Gmail', !isStep2, isStep2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Container(
                width: 24,
                height: 2,
                decoration: BoxDecoration(
                  color: isStep2
                      ? _accentPurple
                      : Colors.white.withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            pill('2', 'Code & Password', isStep2, false),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isStep2 = _codeSent || widget.recoveryLinkVerified;
    final String titleText = isStep2 ? 'Set New Password' : 'Forgot Password';
    final String subText = widget.recoveryLinkVerified
        ? 'Choose a new password for ${_emailController.text.trim()}. Works for both Email & Google login.'
        : (_codeSent
            ? 'Enter the 6-digit recovery code sent to ${_emailController.text.trim()} and set your new password.'
            : 'Enter your StoryNest Gmail (works for Google Sign-In too) to receive a 6-digit recovery code.');

    return SafeArea(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Bottom-sheet drag handle
            Center(
              child: Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header matching Preferred Story Length popup (Icons8 icon + white Baloo2 title)
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _cardBg.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _accentPurple.withValues(alpha: 0.55),
                    ),
                  ),
                  child: _icons8(
                    isStep2
                        ? 'assets/images/icons8-lock-check-96.png'
                        : 'assets/images/icons8-lock-96.png',
                    isStep2
                        ? Icons.verified_user_rounded
                        : Icons.lock_reset_rounded,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titleText,
                        style: GoogleFonts.baloo2(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        widget.recoveryLinkVerified
                            ? 'LINK VERIFIED'
                            : (_codeSent ? 'STEP 2 OF 2' : 'STEP 1 OF 2'),
                        style: GoogleFonts.nunito(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _softLavender,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed:
                      _isSubmitting ? null : () => Navigator.pop(context),
                  icon: Icon(
                    Icons.close_rounded,
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            _buildStepIndicator(isStep2),
            const SizedBox(height: 12),

            Text(
              subText,
              style: GoogleFonts.nunito(
                color: Colors.white.withValues(alpha: 0.86),
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),

            if (!isStep2)
              _buildPurpleInput(
                controller: _emailController,
                hintText: 'Your registered Gmail',
                iconAsset: 'assets/images/icons8-email-96.png',
                fallbackIcon: Icons.alternate_email_rounded,
                keyboardType: TextInputType.emailAddress,
              )
            else
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: _cardBg.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _accentPurple.withValues(alpha: 0.55),
                  ),
                ),
                child: Row(
                  children: [
                    _icons8(
                      'assets/images/icons8-status-mail-96.png',
                      Icons.mark_email_read_rounded,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _emailController.text.trim(),
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.nunito(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (!widget.recoveryLinkVerified)
                      GestureDetector(
                        onTap: _isSubmitting
                            ? null
                            : () {
                                setState(() {
                                  _codeSent = false;
                                  _inlineError = null;
                                  _codeController.clear();
                                });
                              },
                        child: Text(
                          'Change',
                          style: GoogleFonts.nunito(
                            color: _lightLavender,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

            if (!isStep2) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: _cardBg.withValues(alpha: 0.50),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: _icons8(
                        'assets/images/icons8-status-shield-96.png',
                        Icons.verified_user_outlined,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'Signed in with Google before? Setting a password here links Email + Password login to your same family account.',
                        style: GoogleFonts.nunito(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _lightLavender.withValues(alpha: 0.92),
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_codeSent && !widget.recoveryLinkVerified) ...[
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      '6-DIGIT CODE FROM GMAIL',
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.nunito(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _softLavender,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: (_isResending ||
                            _isSubmitting ||
                            _resendCooldownSeconds > 0)
                        ? null
                        : () => _dispatchResetEmail(isResend: true),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_isResending)
                          const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _lightLavender,
                            ),
                          )
                        else
                          Icon(
                            Icons.refresh_rounded,
                            size: 14,
                            color: _resendCooldownSeconds > 0
                                ? Colors.white54
                                : _lightLavender,
                          ),
                        const SizedBox(width: 4),
                        Text(
                          _isResending
                              ? 'Sending...'
                              : (_resendCooldownSeconds > 0
                                  ? 'Resend (${_resendCooldownSeconds}s)'
                                  : 'Resend 6-Digit Code'),
                          style: GoogleFonts.nunito(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: _resendCooldownSeconds > 0
                                ? Colors.white54
                                : _lightLavender,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: _cardBg.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _accentPurple,
                    width: 1.6,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _accentPurple.withValues(alpha: 0.30),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _codeController,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: GoogleFonts.baloo2(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 12,
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '••••••',
                    hintStyle: GoogleFonts.baloo2(
                      color: Colors.white.withValues(alpha: 0.28),
                      fontSize: 25,
                      letterSpacing: 12,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Enter the 6 digits here — do not tap the Reset Password link in Gmail separately, or that link will use up the code.',
                style: GoogleFonts.nunito(
                  fontSize: 11.4,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.68),
                  height: 1.3,
                ),
              ),
            ],

            if (isStep2) ...[
              const SizedBox(height: 14),
              _buildPurpleInput(
                controller: _newPasswordController,
                hintText: 'New password (min 6 chars)',
                iconAsset: 'assets/images/icons8-lock-96.png',
                fallbackIcon: Icons.lock_outline_rounded,
                obscureText: _obscureNewPass,
                suffixIcon: IconButton(
                  icon: _icons8(
                    _obscureNewPass
                        ? 'assets/images/icons8-hide-96.png'
                        : 'assets/images/icons8-visible-96.png',
                    _obscureNewPass
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded,
                    size: 21,
                  ),
                  onPressed: () =>
                      setState(() => _obscureNewPass = !_obscureNewPass),
                ),
              ),
              const SizedBox(height: 12),
              _buildPurpleInput(
                controller: _confirmPasswordController,
                hintText: 'Confirm new password',
                iconAsset: 'assets/images/icons8-lock-check-96.png',
                fallbackIcon: Icons.verified_outlined,
                obscureText: _obscureConfirmPass,
                suffixIcon: IconButton(
                  icon: _icons8(
                    _obscureConfirmPass
                        ? 'assets/images/icons8-hide-96.png'
                        : 'assets/images/icons8-visible-96.png',
                    _obscureConfirmPass
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded,
                    size: 21,
                  ),
                  onPressed: () => setState(
                      () => _obscureConfirmPass = !_obscureConfirmPass),
                ),
              ),
            ],

            if (_inlineError != null && _inlineError!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFFF43F5E).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFF43F5E).withValues(alpha: 0.55),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.error_outline_rounded,
                        color: Color(0xFFFDA4AF),
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _inlineError!,
                        style: GoogleFonts.nunito(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 20),

            // Bottom buttons matching LoginScreen's solid #8B5CF6 purple button + Preferred Story Length Cancel
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 50,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed:
                          _isSubmitting ? null : () => Navigator.pop(context),
                      child: Text(
                        'Cancel',
                        style: GoogleFonts.baloo2(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: BouncyButton(
                    onTap: _isSubmitting
                        ? null
                        : () {
                            if (!isStep2) {
                              _dispatchResetEmail(isResend: false);
                            } else {
                              _submitNewPassword();
                            }
                          },
                    child: Container(
                      height: 50,
                      decoration: BoxDecoration(
                        color: _accentPurple,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: _accentPurple.withValues(alpha: 0.45),
                            blurRadius: 12,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  isStep2
                                      ? 'Update Password'
                                      : 'Send 6-Digit Code',
                                  style: GoogleFonts.baloo2(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Optional wrapper kept for compatibility if pushed as a route;
/// wraps the same Preferred-Story-Length-colored recovery card cleanly.
class ForgotPasswordScreen extends StatelessWidget {
  final String? prefilledEmail;
  final bool recoveryLinkVerified;
  final Future<void> Function(String email)? onSendResetEmailOverride;
  final Future<void> Function(String email, String code, String newPassword)?
      onCompletePasswordResetOverride;

  const ForgotPasswordScreen({
    super.key,
    this.prefilledEmail,
    this.recoveryLinkVerified = false,
    this.onSendResetEmailOverride,
    this.onCompletePasswordResetOverride,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2E0836),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: _ForgotPasswordSheetBody(
            prefilledEmail: prefilledEmail,
            recoveryLinkVerified: recoveryLinkVerified,
            onSendResetEmailOverride: onSendResetEmailOverride,
            onCompletePasswordResetOverride: onCompletePasswordResetOverride,
          ),
        ),
      ),
    );
  }
}
