import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'screens/admin_splash_screen.dart';

const String kAllowedAdminEmail = 'umerjadoon7007@gmail.com';
const String kSupabaseUrl = 'https://voxngdnfdoiixwskuvye.supabase.co';
const String kSupabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZveG5nZG5mZG9paXh3c2t1dnllIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Nzg3ODM1MDYsImV4cCI6MjA5NDM1OTUwNn0.uIlSod7noss74lyy6tRhSknEDIvwU56Ye4UwM73pVis';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: kSupabaseUrl,
    publishableKey: kSupabaseAnonKey,
  );

  runApp(const StoryNestAdminApp());
}

class StoryNestAdminApp extends StatelessWidget {
  const StoryNestAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StoryNest Admin',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF5F2FF),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF7C3AED),
          brightness: Brightness.light,
          surface: Colors.white,
        ),
        scrollbarTheme: ScrollbarThemeData(
          thumbColor: WidgetStateProperty.all(const Color(0xFF7C3AED).withValues(alpha: 0.32)),
          radius: const Radius.circular(8),
          thickness: WidgetStateProperty.all(5),
        ),
        textTheme: GoogleFonts.plusJakartaSansTextTheme(
          ThemeData.light().textTheme,
        ),
      ),
      home: const AdminSplashScreen(),
    );
  }
}
