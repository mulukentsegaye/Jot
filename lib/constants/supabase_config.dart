import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Centralized Supabase credentials and configuration for TaDa.
///
/// Priority order for resolution:
/// 1. `.env` file (never committed to git)
/// 2. `--dart-define` CLI arguments (e.g. CI/CD or production builds)
/// 3. In-app persistent settings (saved via SharedPreferences)
class SupabaseConfig {
  const SupabaseConfig._();

  /// Resolve Supabase URL from .env, falling back to --dart-define
  static String get url {
    if (dotenv.isInitialized) {
      final fromEnv = dotenv.maybeGet('SUPABASE_URL');
      if (fromEnv != null && fromEnv.trim().isNotEmpty) {
        return fromEnv.trim();
      }
    }
    return const String.fromEnvironment(
      'SUPABASE_URL',
      defaultValue: 'https://placeholder.supabase.co',
    );
  }

  /// Resolve Supabase anon key from .env, falling back to --dart-define
  static String get anonKey {
    if (dotenv.isInitialized) {
      final fromEnv = dotenv.maybeGet('SUPABASE_ANON_KEY');
      if (fromEnv != null && fromEnv.trim().isNotEmpty) {
        return fromEnv.trim();
      }
    }
    return const String.fromEnvironment(
      'SUPABASE_ANON_KEY',
      defaultValue: 'placeholder-anon-key',
    );
  }

  /// Formats raw input (whether full URL or just reference ID) into a valid URL
  static String formatUrl(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'https://$trimmed.supabase.co';
  }

  /// Checks if credentials are real and not placeholder
  static bool get isConfigured {
    final effectiveUrl = formatUrl(url);
    final effectiveKey = anonKey.trim();
    return effectiveUrl.isNotEmpty &&
        !effectiveUrl.contains('your-project-id') &&
        !effectiveUrl.contains('placeholder') &&
        effectiveKey != 'your-anon-key-here' &&
        effectiveKey != 'placeholder-anon-key' &&
        effectiveKey.isNotEmpty;
  }
}
