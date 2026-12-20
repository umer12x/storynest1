import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/agentic_story_generator.dart';
import '../services/account_status_storage.dart';
import 'account_status_screen.dart';
import 'login_screen.dart';
import 'child_setup_screen.dart';
import 'dashboard_screen.dart';
import 'admin_dashboard_screen.dart';
import '../utils/active_child_storage.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _logoAnimationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _logoAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _logoAnimationController,
        curve: const Interval(0.0, 0.7, curve: Curves.easeIn),
      ),
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(
        parent: _logoAnimationController,
        curve: const Interval(0.0, 1.0, curve: Curves.easeOutCubic),
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _logoAnimationController.forward();
      _startSplashScreenSequence();
    });
  }

  Future<void> _startSplashScreenSequence() async {
    // 1. Resolve target route concurrently. If an OAuth PKCE callback (?code=...) is still
    // exchanging in the background on launch, wait briefly during the splash window before checking.
    final sessionCheckFuture = () async {
      final auth = Supabase.instance.client.auth;
      if (auth.currentSession == null &&
          Uri.base.queryParameters.containsKey('code')) {
        try {
          await auth.onAuthStateChange
              .firstWhere((data) => data.session != null)
              .timeout(const Duration(milliseconds: 2800));
        } catch (_) {}
      }
      final session = auth.currentSession;
      final user = session?.user ?? auth.currentUser;

      // If there is no active session, still restore any pending account status screen
      // saved locally (until the user taps Go to Login / Sign Up or grace expires).
      if (user == null) {
        final savedStatus = await AccountStatusStorage.load();
        if (savedStatus != null) {
          final expired =
              savedStatus.mode == AccountStatusMode.terminatedPending &&
                  savedStatus.scheduledFor != null &&
                  !savedStatus.scheduledFor!.isAfter(DateTime.now().toUtc());
          if (expired) {
            await AccountStatusStorage.clear();
          } else {
            return AccountStatusScreen(
              mode: savedStatus.mode,
              email: savedStatus.email,
              userId: savedStatus.userId,
              requestedAt: savedStatus.requestedAt,
              scheduledFor: savedStatus.scheduledFor,
            );
          }
        }
        return const LoginScreen();
      }

      final isAdmin = (user.email ?? '').toLowerCase() == 'admin@gmail.com';
      if (isAdmin) {
        return const AdminDashboardScreen();
      }

      // Reject unverified signup sessions so only verified email owners stay logged in
      final isPendingOtp = user.userMetadata?['storynest_verified'] == false;
      if (user.emailConfirmedAt == null || isPendingOtp) {
        try {
          await auth.signOut();
        } catch (_) {}
        return const LoginScreen();
      }

      // Check if parent account is pending deletion, deactivated, or suspended
      final savedStatus = await AccountStatusStorage.load();
      try {
        final profile = await Supabase.instance.client
            .from('profiles')
            .select(
              'is_suspended, is_deactivated, deactivated_at, suspended_reason, suspended_until, bad_prompt_count, deletion_requested_at, deletion_scheduled_for',
            )
            .eq('id', user.id)
            .maybeSingle()
            .timeout(const Duration(seconds: 2));
        final emailLabel = (user.email ?? savedStatus?.email ?? 'Parent Account').trim();
        final rawScheduledFor = profile?['deletion_scheduled_for'];
        if (rawScheduledFor != null) {
          final scheduledFor =
              DateTime.tryParse(rawScheduledFor.toString())?.toUtc();
          final requestedAt = profile?['deletion_requested_at'] != null
              ? DateTime.tryParse(profile!['deletion_requested_at'].toString())?.toUtc()
              : null;
          if (scheduledFor != null &&
              !scheduledFor.isAfter(DateTime.now().toUtc())) {
            try {
              await Supabase.instance.client.functions
                  .invoke(
                    'terminate-account',
                    body: {'action': 'finalize_if_expired'},
                  )
                  .timeout(const Duration(seconds: 3));
            } catch (_) {}
            await AccountStatusStorage.clear();
            await auth.signOut();
            return const LoginScreen();
          }
          await AccountStatusStorage.save(
            SavedAccountStatus(
              mode: AccountStatusMode.terminatedPending,
              email: emailLabel,
              userId: user.id,
              requestedAt: requestedAt,
              scheduledFor: scheduledFor,
            ),
          );
          return AccountStatusScreen(
            mode: AccountStatusMode.terminatedPending,
            email: emailLabel,
            userId: user.id,
            requestedAt: requestedAt,
            scheduledFor: scheduledFor,
          );
        }
        if (profile != null && profile['is_deactivated'] == true) {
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
          return AccountStatusScreen(
            mode: AccountStatusMode.deactivated,
            email: emailLabel,
            userId: user.id,
            requestedAt: deactivatedAt,
          );
        }
        if (profile != null) {
          await AccountStatusStorage.clear();
        }
        if (profile != null && profile['is_suspended'] == true) {
          final susp = await AgenticStoryGeneratorService.checkOrLiftSuspension(
            Supabase.instance.client,
            user.id,
            prefetchedProfile: profile,
          );
          if (susp.suspended) {
            await auth.signOut();
            return const LoginScreen();
          }
        }
      } catch (_) {
        if (savedStatus != null &&
            (savedStatus.userId == null || savedStatus.userId == user.id)) {
          final expired =
              savedStatus.mode == AccountStatusMode.terminatedPending &&
                  savedStatus.scheduledFor != null &&
                  !savedStatus.scheduledFor!.isAfter(DateTime.now().toUtc());
          if (!expired) {
            return AccountStatusScreen(
              mode: savedStatus.mode,
              email: savedStatus.email,
              userId: savedStatus.userId ?? user.id,
              requestedAt: savedStatus.requestedAt,
              scheduledFor: savedStatus.scheduledFor,
            );
          }
        }
      }

      // Read local cached child immediately so slow networks still resume right into Dashboard.
      Map<String, dynamic>? cachedChild;
      try {
        cachedChild = await ActiveChildStorage.loadCachedActiveChild(user.id);
      } catch (_) {}

      try {
        final initialChild = await ActiveChildStorage.resolveInitialChild(
          user.id,
          timeout: const Duration(milliseconds: 2200),
        );
        if (initialChild != null) {
          return DashboardScreen(childData: initialChild);
        }
        if (cachedChild != null) {
          return DashboardScreen(childData: cachedChild);
        }
        return const ChildSetupScreen();
      } catch (e) {
        debugPrint('Splash session resolution error: $e');
        if (cachedChild != null) {
          return DashboardScreen(childData: cachedChild);
        }
        return const ChildSetupScreen();
      }
    }();

    // 2. Consistent 3.0s splash display with slow icon emergence
    final results = await Future.wait([
      sessionCheckFuture,
      Future.delayed(const Duration(milliseconds: 3000)),
    ]);

    final Widget targetScreen = results[0] as Widget;
    if (!mounted) return;

    // 3. Smooth quick fade transition to target screen (Dashboard if logged in, Login if logged out)
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => targetScreen,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: animation,
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 350),
      ),
    );
  }

  @override
  void dispose() {
    _logoAnimationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
          children: [
            // ✨ Animated Starry Background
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

            // Centered Animated Circular Logo
            Center(
              child: AnimatedBuilder(
                animation: _logoAnimationController,
                builder: (context, child) {
                  return FadeTransition(
                    opacity: _fadeAnimation,
                    child: ScaleTransition(
                      scale: _scaleAnimation,
                      child: child,
                    ),
                  );
                },
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.white.withValues(alpha: 0.12),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/images/storynestlogo.png',
                      width: 140,
                      height: 140,
                      cacheWidth: 280,
                      cacheHeight: 280,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return const Icon(
                          Icons.auto_stories_rounded,
                          size: 60,
                          color: Color(0xFFFBBF24),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
    );
  }
}
