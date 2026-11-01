import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Centralized Supabase credentials and configuration for TaDa.
///
/// Priority order for resolution:
/// 1. `.env` file (never committed to git)
/// 2. `--dart-define` CLI arguments (e.g. CI/CD or production builds)
class SupabaseConfig {
  const SupabaseConfig._();

  /// Formats raw input (whether full URL or just reference ID) into a valid URL
  static String formatUrl(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'https://$trimmed.supabase.co';
  }

  /// Resolve Supabase URL from .env, falling back to --dart-define
  static String get url {
    if (dotenv.isInitialized) {
      final fromEnv = dotenv.maybeGet('SUPABASE_URL');
      if (fromEnv != null && fromEnv.trim().isNotEmpty) {
        return formatUrl(fromEnv.trim());
      }
    }
    const fromDefine = String.fromEnvironment('SUPABASE_URL', defaultValue: '');
    if (fromDefine.isNotEmpty) {
      return formatUrl(fromDefine);
    }
    return '';
  }

  /// Resolve Supabase anon key from .env, falling back to --dart-define
  static String get anonKey {
    if (dotenv.isInitialized) {
      final fromEnv = dotenv.maybeGet('SUPABASE_ANON_KEY');
      if (fromEnv != null && fromEnv.trim().isNotEmpty) {
        return fromEnv.trim();
      }
    }
    const fromDefine = String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');
    if (fromDefine.isNotEmpty) {
      return fromDefine.trim();
    }
    return '';
  }

  /// Checks if real credentials are provided
  static bool get isConfigured {
    final effectiveUrl = formatUrl(url);
    final effectiveKey = anonKey.trim();
    return effectiveUrl.isNotEmpty &&
        effectiveUrl.startsWith('https://') &&
        !effectiveUrl.contains('your-project-id') &&
        !effectiveUrl.contains('YOUR_PROJECT_ID') &&
        !effectiveUrl.contains('placeholder') &&
        effectiveKey.isNotEmpty &&
        effectiveKey != 'your-anon-key-here' &&
        effectiveKey != 'placeholder-anon-key' &&
        effectiveKey != 'YOUR_SUPABASE_ANON_KEY';
  }
}
