import 'dart:io' show File, Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_fonts/google_fonts.dart';
import 'screens/dashboard_screen.dart';
import 'services/supabase_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load .env:
  // 1. Try direct File reading if on Desktop (Windows, macOS, Linux)
  // 2. Try loading via rootBundle (Flutter asset) for Android/iOS/Web
  bool loaded = false;
  if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
    try {
      final envFile = File('.env');
      if (envFile.existsSync()) {
        final content = envFile.readAsStringSync();
        dotenv.loadFromString(envString: content);
        loaded = true;
        debugPrint('[TaDa] Loaded .env directly from file system.');
      }
    } catch (e) {
      debugPrint('[TaDa] Direct file load notice: $e');
    }
  }

  if (!loaded) {
    try {
      await dotenv.load(fileName: '.env');
      debugPrint('[TaDa] Loaded .env from asset bundle.');
    } catch (e) {
      debugPrint('[TaDa] Notice: .env file asset not found: $e');
    }
  }

  // Set system UI overlay style for seamless edge-to-edge feel
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  // Initialize Supabase (connects directly to live Supabase using .env)
  await SupabaseService.instance.initialize();

  runApp(const TaDaApp());
}

class TaDaApp extends StatefulWidget {
  const TaDaApp({super.key});

  @override
  State<TaDaApp> createState() => _TaDaAppState();
}

class _TaDaAppState extends State<TaDaApp> {
  // Default to sleek dark monochrome aesthetic (Linear / Raycast vibe)
  ThemeMode _themeMode = ThemeMode.dark;

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TaDa',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: _buildLightTheme(),
      darkTheme: _buildDarkTheme(),
      home: DashboardScreen(onToggleTheme: _toggleTheme),
    );
  }

  // ---------------------------------------------------------------------------
  // Monochrome High-Contrast Minimalist Themes (0 elevation, 1px borders)
  // ---------------------------------------------------------------------------

  ThemeData _buildDarkTheme() {
    const bg = Color(0xFF09090B); // Zinc 950
    const surface = Color(0xFF121214);
    const border = Color(0xFF27272A); // Zinc 800

    final base = ThemeData.dark(useMaterial3: true);

    return base.copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(
        surface: surface,
        primary: Colors.white,
        onPrimary: Colors.black,
        secondary: Color(0xFFA1A1AA),
        outline: border,
        outlineVariant: border,
      ),
      dividerColor: border,
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
        bodyColor: Colors.white,
        displayColor: Colors.white,
      ),
      splashColor: Colors.white.withValues(alpha: 0.04),
      highlightColor: Colors.white.withValues(alpha: 0.02),
    );
  }

  ThemeData _buildLightTheme() {
    const bg = Color(0xFFF9FAFB);
    const surface = Colors.white;
    const border = Color(0xFFE4E4E7); // Zinc 200

    final base = ThemeData.light(useMaterial3: true);

    return base.copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.light(
        surface: surface,
        primary: Colors.black,
        onPrimary: Colors.white,
        secondary: Color(0xFF71717A),
        outline: border,
        outlineVariant: border,
      ),
      dividerColor: border,
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
        bodyColor: Colors.black,
        displayColor: Colors.black,
      ),
      splashColor: Colors.black.withValues(alpha: 0.04),
      highlightColor: Colors.black.withValues(alpha: 0.02),
    );
  }
}
