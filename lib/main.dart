import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'screens/splash_screen.dart';
import 'services/azure_tts_service.dart';
import 'theme/child_theme.dart';
import 'utils/user_preferences_storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  await Supabase.initialize(
    url: 'https://voxngdnfdoiixwskuvye.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZveG5nZG5mZG9paXh3c2t1dnllIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Nzg3ODM1MDYsImV4cCI6MjA5NDM1OTUwNn0.uIlSod7noss74lyy6tRhSknEDIvwU56Ye4UwM73pVis',
  );

  // Restore saved theme & narrator voice immediately before rendering UI
  try {
    final globalPrefs = await UserPreferencesStorage.loadGlobal();
    if (globalPrefs.favoriteTheme != null && globalPrefs.favoriteTheme!.isNotEmpty) {
      appThemeNotifier.value = globalPrefs.favoriteTheme!;
    }
    if (globalPrefs.narratorVoice != null &&
        AzureTtsService.narratorVoiceOptions.contains(globalPrefs.narratorVoice)) {
      AzureTtsService.selectedNarratorVoiceNotifier.value = globalPrefs.narratorVoice!;
    }
  } catch (_) {}

  runApp(const StoryNestApp());
}

class StoryNestApp extends StatelessWidget {
  const StoryNestApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appThemeNotifier,
      builder: (context, currentThemeName, _) {
        final childTheme = ChildAppTheme.getTheme(currentThemeName);

        return MaterialApp(
          title: 'StoryNest | AI Fairytale Hub & Admin Portal',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            scaffoldBackgroundColor: childTheme.bgGradientColors.first,
            colorScheme: ColorScheme.fromSeed(
              seedColor: childTheme.primaryColor,
              brightness: childTheme.brightness,
            ),
            textTheme: GoogleFonts.nunitoTextTheme(
              Theme.of(context).textTheme.apply(
                bodyColor: childTheme.textColor,
                displayColor: childTheme.textColor,
              ),
            ),
          ),
          home: const SplashScreen(),
        );
      },
    );
  }
}

