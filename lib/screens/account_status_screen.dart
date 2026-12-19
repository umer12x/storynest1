import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/account_status_storage.dart';
import '../utils/active_child_storage.dart';
import '../utils/remember_me_storage.dart';
import '../widgets/custom_toast.dart';
import 'child_setup_screen.dart';
import 'dashboard_screen.dart';
import 'login_screen.dart';
import 'signup_screen.dart';

class AccountStatusScreen extends StatefulWidget {
  final AccountStatusMode mode;
  final String email;
  final String? userId;
  final DateTime? requestedAt;
  final DateTime? scheduledFor;
  final Future<void> Function()? onRestoreOverride;
  final VoidCallback? onGoToLoginOverride;
  final VoidCallback? onGoToSignupOverride;

  const AccountStatusScreen({
    super.key,
    required this.mode,
    required this.email,
    this.userId,
    this.requestedAt,
    this.scheduledFor,
    this.onRestoreOverride,
    this.onGoToLoginOverride,
    this.onGoToSignupOverride,
  });

  @override
  State<AccountStatusScreen> createState() => _AccountStatusScreenState();
}

class _AccountStatusScreenState extends State<AccountStatusScreen> {
  bool _isRestoring = false;
  bool _isLeaving = false;
  Timer? _countdownTimer;

  bool get _isTerminated => widget.mode == AccountStatusMode.terminatedPending;

  DateTime get _effectiveScheduledFor =>
      widget.scheduledFor ??
      (widget.requestedAt ?? DateTime.now().toUtc())
          .toUtc()
          .add(const Duration(days: AccountStatusStorage.defaultGraceDays));

  @override
  void initState() {
    super.initState();
    if (_isTerminated) {
      _countdownTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _handleRestore() async {
    if (_isRestoring || _isLeaving) return;
    setState(() => _isRestoring = true);
    try {
      if (widget.onRestoreOverride != null) {
        await widget.onRestoreOverride!();
        if (mounted) setState(() => _isRestoring = false);
        return;
      }

      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) {
        await AccountStatusStorage.clear();
        if (!mounted) return;
        CustomToast.showInfo(
          context,
          'Please sign in with ${widget.email} to ${_isTerminated ? 'restore' : 'reactivate'} your account.',
        );
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
        return;
      }

      if (_isTerminated) {
        final restored = await client.rpc('cancel_account_deletion');
        if (restored == false) {
          try {
            await client.functions.invoke(
              'terminate-account',
              body: {'action': 'finalize_if_expired'},
            );
          } catch (_) {}
          await AccountStatusStorage.clear();
          try {
            await client.auth.signOut();
          } catch (_) {}
          if (!mounted) return;
          CustomToast.showError(
            context,
            'Your 7-day grace period ended, so this account has been permanently deleted.',
          );
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const LoginScreen()),
            (route) => false,
          );
          return;
        }
      } else {
        await client.rpc('reactivate_my_account');
      }

      await AccountStatusStorage.clear();
      if (!mounted) return;

      CustomToast.showSuccess(
        context,
        _isTerminated
            ? 'Deletion canceled! Your StoryNest family account is restored.'
            : 'Welcome back! Your StoryNest family account is active again.',
      );

      Map<String, dynamic>? initialChild;
      try {
        initialChild = await ActiveChildStorage.resolveInitialChild(
          user.id,
          timeout: const Duration(seconds: 3),
        );
      } catch (_) {}

      if (!mounted) return;
      final Widget target = initialChild != null
          ? DashboardScreen(childData: initialChild)
          : const ChildSetupScreen();
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => target),
        (route) => false,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isRestoring = false);
        CustomToast.showError(
          context,
          'Could not ${_isTerminated ? 'restore' : 'reactivate'} account: ${CustomToast.friendlyError(e)}',
        );
      }
    }
  }

  Future<void> _leaveToAuth({required bool goToSignup}) async {
    if (_isRestoring || _isLeaving) return;
    setState(() => _isLeaving = true);
    try {
      await AccountStatusStorage.clear();
      if (goToSignup && widget.onGoToSignupOverride != null) {
        widget.onGoToSignupOverride!();
        if (mounted) setState(() => _isLeaving = false);
        return;
      }
      if (!goToSignup && widget.onGoToLoginOverride != null) {
        widget.onGoToLoginOverride!();
        if (mounted) setState(() => _isLeaving = false);
        return;
      }

      try {
        final client = Supabase.instance.client;
        final uid = widget.userId ?? client.auth.currentUser?.id;
        if (uid != null && uid.isNotEmpty) {
          try {
            await ActiveChildStorage.clearActiveChild(uid);
          } catch (_) {}
        }
        try {
          await RememberMeStorage.save(rememberMe: false, email: '');
        } catch (_) {}
        await client.auth.signOut();
      } catch (_) {}

      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) =>
              goToSignup ? const SignupScreen() : const LoginScreen(),
        ),
        (route) => false,
      );
    } finally {
      if (mounted) setState(() => _isLeaving = false);
    }
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  Widget _icons8(
    String assetPath, {
    required double size,
    required IconData fallbackIcon,
    required Color fallbackColor,
  }) {
    return Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, __, ___) => Icon(
        fallbackIcon,
        color: fallbackColor,
        size: size * 0.85,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accentPrimary =
        _isTerminated ? const Color(0xFFE11D48) : const Color(0xFF0284C7);
    final accentSoft =
        _isTerminated ? const Color(0xFFFDA4AF) : const Color(0xFF7DD3FC);
    final accentGlow =
        _isTerminated ? const Color(0xFFFB7185) : const Color(0xFF38BDF8);
    final countdown = _isTerminated
        ? AccountStatusStorage.computeGraceCountdown(_effectiveScheduledFor)
        : null;

    return Scaffold(
      backgroundColor: const Color(0xFF120724),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF140828),
              Color(0xFF240938),
              Color(0xFF120624),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Stack(
          children: [
            // Subtle starry cosmic backdrop
            const Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _StarfieldBackdropPainter()),
              ),
            ),

            // Top ambient glow orb
            Positioned(
              top: -90,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    width: 340,
                    height: 340,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          accentGlow.withValues(alpha: 0.24),
                          accentPrimary.withValues(alpha: 0.08),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Bottom violet ambient orb
            Positioned(
              bottom: -110,
              right: -70,
              child: IgnorePointer(
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFF8B5CF6).withValues(alpha: 0.24),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),

            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Top Brand & Status Header Row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 30,
                                    height: 30,
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.10),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.18),
                                      ),
                                    ),
                                    child: _icons8(
                                      'assets/images/icons8-book-100.png',
                                      size: 20,
                                      fallbackIcon: Icons.auto_stories_rounded,
                                      fallbackColor: const Color(0xFFFDE047),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      'StoryNest',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.baloo2(
                                        color: Colors.white.withValues(alpha: 0.92),
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: accentPrimary.withValues(alpha: 0.20),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: accentGlow.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _icons8(
                                        _isTerminated
                                            ? 'assets/images/icons8-status-clock-96.png'
                                            : 'assets/images/icons8-status-pause-badge-96.png',
                                        size: 16,
                                        fallbackIcon: _isTerminated
                                            ? Icons.schedule_rounded
                                            : Icons.pause_circle_outline_rounded,
                                        fallbackColor: accentSoft,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        _isTerminated
                                            ? 'TERMINATION SCHEDULED'
                                            : 'ACCOUNT PAUSED',
                                        style: GoogleFonts.nunito(
                                          color: accentSoft,
                                          fontSize: 10.8,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.7,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),

                        // 2. Hero 3D Icons8 Emblem with Luminous Halo
                        Center(
                          child: Container(
                            width: 112,
                            height: 112,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  accentGlow.withValues(alpha: 0.28),
                                  accentPrimary.withValues(alpha: 0.08),
                                  Colors.transparent,
                                ],
                              ),
                              border: Border.all(
                                color: accentGlow.withValues(alpha: 0.24),
                                width: 1.2,
                              ),
                            ),
                            child: Center(
                              child: Container(
                                width: 84,
                                height: 84,
                                padding: const EdgeInsets.all(13),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF34104A),
                                      Color(0xFF1F0A32),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  border: Border.all(
                                    color: accentSoft.withValues(alpha: 0.55),
                                    width: 1.6,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: accentPrimary.withValues(alpha: 0.35),
                                      blurRadius: 24,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: _icons8(
                                  _isTerminated
                                      ? 'assets/images/icons8-status-terminated-96.png'
                                      : 'assets/images/icons8-status-paused-96.png',
                                  size: 56,
                                  fallbackIcon: _isTerminated
                                      ? Icons.delete_forever_rounded
                                      : Icons.pause_circle_outline_rounded,
                                  fallbackColor: accentSoft,
                                ),
                              ),
                            ),
                          ),
                        )
                            .animate()
                            .fadeIn(duration: 380.ms)
                            .scale(
                              begin: const Offset(0.92, 0.92),
                              end: const Offset(1.0, 1.0),
                              curve: Curves.easeOutBack,
                            ),
                        const SizedBox(height: 16),

                        // 3. Display Title + Subtitle
                        Text(
                          _isTerminated
                              ? 'Your Account Is Terminated'
                              : 'Your Account Is Deactivated',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.baloo2(
                            color: Colors.white,
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                            height: 1.12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _isTerminated
                              ? 'Your 7-day recovery window is active before permanent cleanup.'
                              : 'Your family library is safely resting until you decide to return.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.nunito(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 14),

                        // 4. Account Email Pill with 3D Icons8 Mail Icon
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _icons8(
                                  'assets/images/icons8-status-mail-96.png',
                                  size: 20,
                                  fallbackIcon: Icons.mail_outline_rounded,
                                  fallbackColor: const Color(0xFFFDE047),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    widget.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.nunito(
                                      color: Colors.white,
                                      fontSize: 13.8,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // 5. Mode-specific Hero Status Card
                        if (_isTerminated && countdown != null)
                          _buildTerminationCountdownCard(countdown)
                        else
                          _buildDeactivatedStatusCard(),

                        const SizedBox(height: 16),

                        // 6. Refined 3-Item Feature Card with Icons8 3D Icons
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                          child: Column(
                            children: _isTerminated
                                ? [
                                    _buildFeatureRow(
                                      iconPath:
                                          'assets/images/icons8-status-hourglass-96.png',
                                      fallbackIcon:
                                          Icons.hourglass_bottom_rounded,
                                      badgeTint: const Color(0xFFF59E0B),
                                      title: '7-Day Grace Period',
                                      subtitle:
                                          'You have ${countdown?.expired == true ? '0 days' : countdown?.headline ?? '7 days'} before your account and family data are permanently deleted.',
                                    ),
                                    _buildHairlineDivider(),
                                    _buildFeatureRow(
                                      iconPath:
                                          'assets/images/icons8-status-lock-96.png',
                                      fallbackIcon: Icons.lock_clock_rounded,
                                      badgeTint: const Color(0xFFFB7185),
                                      title: 'Family Data Locked Safely',
                                      subtitle:
                                          'Child profiles, illustrations, and stories stay locked during this window.',
                                    ),
                                    _buildHairlineDivider(),
                                    _buildFeatureRow(
                                      iconPath:
                                          'assets/images/icons8-status-restore-96.png',
                                      fallbackIcon: Icons.restore_rounded,
                                      badgeTint: const Color(0xFF4ADE80),
                                      title: 'Restore Anytime Before Expiry',
                                      subtitle:
                                          'Changed your mind? Cancel deletion in one tap to keep everything.',
                                    ),
                                  ]
                                : [
                                    _buildFeatureRow(
                                      iconPath:
                                          'assets/images/icons8-status-shield-96.png',
                                      fallbackIcon: Icons.shield_outlined,
                                      badgeTint: const Color(0xFF34D399),
                                      title: 'Everything Stays Protected',
                                      subtitle:
                                          'All child profiles, preferences, and saved stories remain securely stored.',
                                    ),
                                    _buildHairlineDivider(),
                                    _buildFeatureRow(
                                      iconPath:
                                          'assets/images/icons8-status-cloud-96.png',
                                      fallbackIcon: Icons.all_inclusive_rounded,
                                      badgeTint: const Color(0xFF38BDF8),
                                      title: 'No Automatic Deletion',
                                      subtitle:
                                          'There is no countdown or deadline — stay paused as long as you need.',
                                    ),
                                    _buildHairlineDivider(),
                                    _buildFeatureRow(
                                      iconPath:
                                          'assets/images/icons8-status-play-96.png',
                                      fallbackIcon: Icons.bolt_rounded,
                                      badgeTint: const Color(0xFFA78BFA),
                                      title: 'Instant One-Tap Return',
                                      subtitle:
                                          'Reactivate anytime to pick up right where your family left off.',
                                    ),
                                  ],
                          ),
                        ),
                        const SizedBox(height: 22),

                        // 7. Primary Glowing Gradient CTA Button
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: (countdown?.expired == true)
                                ? LinearGradient(
                                    colors: [
                                      Colors.white.withValues(alpha: 0.14),
                                      Colors.white.withValues(alpha: 0.10),
                                    ],
                                  )
                                : LinearGradient(
                                    colors: _isTerminated
                                        ? const [
                                            Color(0xFF8B5CF6),
                                            Color(0xFF6D28D9),
                                          ]
                                        : const [
                                            Color(0xFF0EA5E9),
                                            Color(0xFF7C3AED),
                                          ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: (countdown?.expired == true)
                                ? null
                                : [
                                    BoxShadow(
                                      color: (_isTerminated
                                              ? const Color(0xFF7C3AED)
                                              : const Color(0xFF0EA5E9))
                                          .withValues(alpha: 0.42),
                                      blurRadius: 20,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                          ),
                          child: SizedBox(
                            height: 54,
                            child: ElevatedButton(
                              key: const ValueKey('account_status_restore_btn'),
                              onPressed: (_isRestoring ||
                                      _isLeaving ||
                                      (countdown?.expired == true))
                                  ? null
                                  : _handleRestore,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                disabledBackgroundColor: Colors.transparent,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                ),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_isRestoring)
                                      const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.3,
                                          color: Colors.white,
                                        ),
                                      )
                                    else
                                      _icons8(
                                        _isTerminated
                                            ? 'assets/images/icons8-status-restore-96.png'
                                            : 'assets/images/icons8-status-play-96.png',
                                        size: 22,
                                        fallbackIcon: _isTerminated
                                            ? Icons.restore_rounded
                                            : Icons.play_circle_fill_rounded,
                                        fallbackColor: Colors.white,
                                      ),
                                    const SizedBox(width: 9),
                                    Text(
                                      _isTerminated
                                          ? 'Cancel Deletion & Restore Account'
                                          : 'Reactivate My Account',
                                      style: GoogleFonts.baloo2(
                                        fontSize: 17.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Divider caption
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Text(
                                'Or switch account',
                                style: GoogleFonts.nunito(
                                  color: Colors.white.withValues(alpha: 0.54),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Container(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // 8. Secondary Auth Actions (Go to Login & Sign Up) with Icons8 3D Icons
                        Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 48,
                                child: OutlinedButton(
                                  key: const ValueKey(
                                      'account_status_login_btn'),
                                  onPressed: (_isRestoring || _isLeaving)
                                      ? null
                                      : () => _leaveToAuth(goToSignup: false),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.08),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    side: BorderSide(
                                      color:
                                          Colors.white.withValues(alpha: 0.22),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(15),
                                    ),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _icons8(
                                          'assets/images/icons8-status-login-96.png',
                                          size: 20,
                                          fallbackIcon: Icons.login_rounded,
                                          fallbackColor: Colors.white,
                                        ),
                                        const SizedBox(width: 7),
                                        Text(
                                          'Go to Login',
                                          style: GoogleFonts.nunito(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.8,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: SizedBox(
                                height: 48,
                                child: OutlinedButton(
                                  key: const ValueKey(
                                      'account_status_signup_btn'),
                                  onPressed: (_isRestoring || _isLeaving)
                                      ? null
                                      : () => _leaveToAuth(goToSignup: true),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFFFDE047),
                                    backgroundColor: const Color(0xFFFDE047)
                                        .withValues(alpha: 0.11),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    side: BorderSide(
                                      color: const Color(0xFFFDE047)
                                          .withValues(alpha: 0.38),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(15),
                                    ),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _icons8(
                                          'assets/images/icons8-status-signup-96.png',
                                          size: 20,
                                          fallbackIcon:
                                              Icons.person_add_alt_1_rounded,
                                          fallbackColor:
                                              const Color(0xFFFDE047),
                                        ),
                                        const SizedBox(width: 7),
                                        Text(
                                          'Sign Up',
                                          style: GoogleFonts.nunito(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.8,
                                          ),
                                        ),
                                      ],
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
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTerminationCountdownCard(GraceCountdownInfo countdown) {
    final daysStr = countdown.days.toString().padLeft(2, '0');
    final hoursStr = countdown.hours.toString().padLeft(2, '0');
    final minsStr = countdown.minutes.toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFFE11D48).withValues(alpha: 0.22),
            const Color(0xFF3A1044).withValues(alpha: 0.65),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFFFB7185).withValues(alpha: 0.42),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFE11D48).withValues(alpha: 0.14),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          // 3 Flip-Style Countdown Tiles
          Row(
            children: [
              Expanded(child: _buildCountdownTile(daysStr, 'DAYS')),
              _buildCountdownColon(),
              Expanded(child: _buildCountdownTile(hoursStr, 'HOURS')),
              _buildCountdownColon(),
              Expanded(child: _buildCountdownTile(minsStr, 'MINS')),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            countdown.headline,
            textAlign: TextAlign.center,
            style: GoogleFonts.baloo2(
              color: const Color(0xFFFDE047),
              fontSize: 17.5,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            countdown.expired
                ? 'Permanent deletion is now finalizing'
                : 'Permanent deletion on ${countdown.dateLabel}',
            textAlign: TextAlign.center,
            style: GoogleFonts.nunito(
              color: Colors.white.withValues(alpha: 0.84),
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          // Smooth gradient progress bar
          LayoutBuilder(
            builder: (context, constraints) {
              final fillWidth = (constraints.maxWidth *
                      countdown.remainingFraction.clamp(0.04, 1.0))
                  .clamp(0.0, constraints.maxWidth);
              return Container(
                height: 8,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                alignment: Alignment.centerLeft,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  height: 8,
                  width: countdown.expired ? 0 : fillWidth,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFDE047), Color(0xFFFB7185)],
                    ),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFDE047).withValues(alpha: 0.45),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCountdownTile(String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1A082E).withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: GoogleFonts.baloo2(
                color: Colors.white,
                fontSize: 25,
                fontWeight: FontWeight.w800,
                height: 1.05,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.nunito(
              color: const Color(0xFFFDA4AF),
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.9,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCountdownColon() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Text(
        ':',
        style: GoogleFonts.baloo2(
          color: const Color(0xFFFDE047).withValues(alpha: 0.85),
          fontSize: 22,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildDeactivatedStatusCard() {
    final pausedDate =
        widget.requestedAt != null ? _formatDate(widget.requestedAt!) : null;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF0284C7).withValues(alpha: 0.25),
            const Color(0xFF28124B).withValues(alpha: 0.68),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFF38BDF8).withValues(alpha: 0.45),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0284C7).withValues(alpha: 0.18),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          // 3 Frosted Cosmic Status Tiles mirroring Terminated mode's countdown tiles
          Row(
            children: [
              Expanded(
                child: _buildPausedStatTile(
                  iconPath: 'assets/images/icons8-status-shield-96.png',
                  fallbackIcon: Icons.shield_outlined,
                  value: 'SAFE',
                  label: 'PROFILES',
                  accent: const Color(0xFF34D399),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildPausedStatTile(
                  iconPath: 'assets/images/icons8-status-cloud-96.png',
                  fallbackIcon: Icons.all_inclusive_rounded,
                  value: '∞',
                  label: 'NO EXPIRY',
                  accent: const Color(0xFF7DD3FC),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildPausedStatTile(
                  iconPath: 'assets/images/icons8-status-play-96.png',
                  fallbackIcon: Icons.play_arrow_rounded,
                  value: '1-TAP',
                  label: 'RESUME',
                  accent: const Color(0xFFC4B5FD),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Paused Safely • No Expiry',
            textAlign: TextAlign.center,
            style: GoogleFonts.baloo2(
              color: const Color(0xFF7DD3FC),
              fontSize: 18,
              fontWeight: FontWeight.w800,
              height: 1.12,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            pausedDate != null
                ? 'Paused on $pausedDate • All child profiles & stories stay intact'
                : 'Your family profiles and storybooks are safely waiting for you',
            textAlign: TextAlign.center,
            style: GoogleFonts.nunito(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            height: 8,
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF38BDF8), Color(0xFF8B5CF6)],
              ),
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.42),
                  blurRadius: 8,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPausedStatTile({
    required String iconPath,
    required IconData fallbackIcon,
    required String value,
    required String label,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF140A2C).withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: accent.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _icons8(
            iconPath,
            size: 22,
            fallbackIcon: fallbackIcon,
            fallbackColor: accent,
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: GoogleFonts.baloo2(
                color: Colors.white,
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                height: 1.05,
              ),
            ),
          ),
          const SizedBox(height: 1),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: GoogleFonts.nunito(
                color: accent,
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.7,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHairlineDivider() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Container(
        height: 1,
        color: Colors.white.withValues(alpha: 0.08),
      ),
    );
  }

  Widget _buildFeatureRow({
    required String iconPath,
    required IconData fallbackIcon,
    required Color badgeTint,
    required String title,
    required String subtitle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: badgeTint.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: badgeTint.withValues(alpha: 0.32),
            ),
          ),
          child: _icons8(
            iconPath,
            size: 24,
            fallbackIcon: fallbackIcon,
            fallbackColor: badgeTint,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.nunito(
                  color: Colors.white,
                  fontSize: 13.8,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: GoogleFonts.nunito(
                  color: Colors.white.withValues(alpha: 0.76),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.36,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StarfieldBackdropPainter extends CustomPainter {
  const _StarfieldBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(42);
    final paint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < 36; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      final r = 0.7 + rng.nextDouble() * 1.3;
      final alpha = 0.12 + rng.nextDouble() * 0.28;
      paint.color = Colors.white.withValues(alpha: alpha);
      canvas.drawCircle(Offset(x, y), r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
