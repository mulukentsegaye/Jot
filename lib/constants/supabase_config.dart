/// Supabase credentials and configuration for TaDa.
///
/// You can paste your credentials directly in this file,
/// or pass them via command line:
///   flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
class SupabaseConfig {
  const SupabaseConfig._();

  /// Your Supabase Project URL or Project Reference ID.
  ///
  /// Examples:
  ///   - 'https://abcdefghijklm.supabase.co'
  ///   - 'abcdefghijklm' (will automatically resolve to https://abcdefghijklm.supabase.co)
  ///
  /// Found in: Supabase Dashboard -> Project Settings -> Configuration -> Data API -> Project URL
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://YOUR_PROJECT_ID.supabase.co', // <-- PASTE PROJECT URL OR ID HERE
  );

  /// Your Supabase anon (public) API key.
  ///
  /// Found in: Supabase Dashboard -> Project Settings -> Configuration -> Data API -> Project API keys -> anon (public)
  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'YOUR_SUPABASE_ANON_KEY', // <-- PASTE ANON KEY HERE
  );

  /// Formats raw input (whether full URL or just reference ID) into a valid URL
  static String formatUrl(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'https://$trimmed.supabase.co';
  }

  /// Checks if configured with real credentials
  static bool get isConfigured {
    final effectiveUrl = formatUrl(url);
    return effectiveUrl.isNotEmpty &&
        !effectiveUrl.contains('YOUR_PROJECT_ID') &&
        !effectiveUrl.contains('placeholder') &&
        anonKey != 'YOUR_SUPABASE_ANON_KEY' &&
        anonKey.isNotEmpty;
  }
}
