import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Centralized utility to detect offline connectivity and provide
/// accurate, human-friendly error descriptions across the app.
class ErrorHelper {
  const ErrorHelper._();

  /// Asynchronously checks if the device is currently unable to reach the internet.
  /// Skips on web and inside unit/widget test environments.
  static Future<bool> isOffline() async {
    if (kIsWeb) return false;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;

    try {
      final res = await InternetAddress.lookup('google.com')
          .timeout(const Duration(seconds: 2));
      if (res.isNotEmpty && res.first.rawAddress.isNotEmpty) {
        return false;
      }
    } catch (_) {
      try {
        final fallback = await InternetAddress.lookup('one.one.one.one')
            .timeout(const Duration(seconds: 2));
        if (fallback.isNotEmpty && fallback.first.rawAddress.isNotEmpty) {
          return false;
        }
      } catch (_) {
        return true;
      }
    }
    return true;
  }

  /// Translates raw exceptions and technical errors into accurate,
  /// user-friendly descriptions that describe the true cause of the issue.
  static String describe(dynamic error, {String? action}) {
    if (error == null) return 'An unexpected error occurred.';

    final str = error.toString();
    final lower = str.toLowerCase();

    // 1. Offline / Network Connectivity Errors
    if (error is SocketException ||
        lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('network is unreachable') ||
        lower.contains('connection refused') ||
        lower.contains('connection closed') ||
        lower.contains('connection reset') ||
        lower.contains('connection timed out') ||
        lower.contains('read timed out') ||
        lower.contains('clientexception') ||
        lower.contains('cannot reach live supabase backend') ||
        lower.contains('handshakeexception') ||
        lower.contains('xmlhttprequest error') ||
        lower.contains('network error') ||
        lower.contains('offline')) {
      if (action != null && action.isNotEmpty) {
        return 'You are currently offline. Please check your internet connection to $action.';
      }
      return 'You are currently offline. Please check your internet connection and try again.';
    }

    // 2. Authentication Errors (AuthException)
    if (error is AuthException || lower.contains('authexception')) {
      final msg = error is AuthException ? error.message : str;
      final msgLower = msg.toLowerCase();

      if (msgLower.contains('invalid login credentials') ||
          msgLower.contains('invalid_grant') ||
          msgLower.contains('invalid username or password') ||
          msgLower.contains('invalid email or password')) {
        return 'Incorrect email or password. Please verify your credentials and try again.';
      }
      if (msgLower.contains('email not confirmed')) {
        return 'Email not confirmed yet. Please click the confirmation link sent to your email before signing in.';
      }
      if (msgLower.contains('already exists') ||
          msgLower.contains('already registered') ||
          msgLower.contains('user already registered')) {
        return 'An account with this email already exists. Please sign in instead.';
      }
      if (msgLower.contains('password') &&
          (msgLower.contains('weak') ||
              msgLower.contains('least 6') ||
              msgLower.contains('short'))) {
        return 'Password is too weak. Please use at least 6 characters.';
      }
      if (msgLower.contains('rate limit') ||
          msgLower.contains('too many requests') ||
          msgLower.contains('over_email_send_rate_limit')) {
        return 'Too many attempts. Please wait a few moments before trying again.';
      }
      if (msgLower.contains('otp expired') ||
          msgLower.contains('token has expired')) {
        return 'Verification code has expired. Please request a new code.';
      }
      if (msgLower.contains('invalid token') ||
          msgLower.contains('invalid code')) {
        return 'Invalid verification code. Please check your email and try again.';
      }
      if (msgLower.contains('invalid email') ||
          msgLower.contains('unable to validate email')) {
        return 'Please enter a valid email address.';
      }

      final clean = msg
          .replaceAll('AuthException: ', '')
          .replaceAll('Exception: ', '')
          .trim();
      return clean.isNotEmpty ? clean : 'Authentication failed. Please try again.';
    }

    // 3. Database & Supabase Postgrest Errors
    if (error is PostgrestException || lower.contains('postgrestexception')) {
      final msg = error is PostgrestException ? error.message : str;
      final msgLower = msg.toLowerCase();

      if (msgLower.contains('duplicate key') ||
          msgLower.contains('unique constraint')) {
        return 'An item with this name already exists. Please choose a different name.';
      }
      if (msgLower.contains('permission denied') ||
          msgLower.contains('row-level security')) {
        return 'Permission denied. Please sign in to save changes.';
      }
      if (msgLower.contains('not found')) {
        return 'The requested item was not found.';
      }
      final clean = msg
          .replaceAll('PostgrestException: ', '')
          .replaceAll('Exception: ', '')
          .trim();
      return clean.isNotEmpty ? clean : 'Database operation failed.';
    }

    // 4. Argument & State Errors
    if (error is ArgumentError) {
      return error.message?.toString() ?? 'Invalid input provided.';
    }
    if (error is StateError) {
      return error.message;
    }

    // 5. Clean Generic Fallback
    final clean = str
        .replaceAll(RegExp(r'^[A-Za-z]+Exception:\s*'), '')
        .replaceAll(RegExp(r'^[A-Za-z]+Error:\s*'), '')
        .trim();

    if (clean.isEmpty) {
      return 'An unexpected error occurred. Please try again.';
    }

    return clean[0].toUpperCase() + clean.substring(1);
  }
}
