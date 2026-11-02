import 'dart:io' show InternetAddress, Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/app_icons.dart';
import '../services/supabase_service.dart';
import '../utils/error_helper.dart';

/// Shows either the AuthDialog (if signed out) or UserProfileDialog (if signed in).
void showAuthOrProfileDialog(BuildContext context) {
  final supabase = SupabaseService.instance;
  if (supabase.isAuthenticated) {
    showDialog(
      context: context,
      builder: (ctx) => const UserProfileDialog(),
    );
  } else {
    showDialog(
      context: context,
      builder: (ctx) => const AuthDialog(),
    );
  }
}

/// Minimalist monochrome Auth Dialog for Sign In / Sign Up
class AuthDialog extends StatefulWidget {
  const AuthDialog({super.key});

  @override
  State<AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<AuthDialog> {
  final SupabaseService _supabase = SupabaseService.instance;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();

  bool _isSignUp = false;
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _confirmationSent = false;
  String? _confirmedEmail;
  bool _isResending = false;
  bool _isVerifyingOtp = false;
  String? _errorMessage;
  String? _successMessage;
  bool _isOffline = false;

  @override
  void initState() {
    super.initState();
    _checkOfflineStatus();
  }

  Future<void> _checkOfflineStatus() async {
    final offline = await ErrorHelper.isOffline();
    if (mounted && offline) {
      setState(() {
        _isOffline = true;
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  /// Checks for common domain typos to prevent sending confirmation emails to misspelled accounts
  String? _checkCommonEmailTypo(String email) {
    final parts = email.split('@');
    if (parts.length != 2) return null;
    final domain = parts[1].toLowerCase().trim();

    const typoMap = {
      'gmial.com': 'gmail.com',
      'gmaill.com': 'gmail.com',
      'gamil.com': 'gmail.com',
      'gmai.com': 'gmail.com',
      'gmal.com': 'gmail.com',
      'gmaild.com': 'gmail.com',
      'gnail.com': 'gmail.com',
      'yaho.com': 'yahoo.com',
      'yahooo.com': 'yahoo.com',
      'yaho.co': 'yahoo.com',
      'hotmial.com': 'hotmail.com',
      'hotmaill.com': 'hotmail.com',
      'hotmale.com': 'hotmail.com',
      'outlok.com': 'outlook.com',
      'outloo.com': 'outlook.com',
      'outlock.com': 'outlook.com',
      'iclud.com': 'icloud.com',
      'icoud.com': 'icloud.com',
    };

    return typoMap[domain];
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    setState(() {
      _errorMessage = null;
      _successMessage = null;
    });

    if (email.isEmpty) {
      setState(() => _errorMessage = 'Please enter your email address.');
      return;
    }
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _errorMessage = 'Please enter a valid email address.');
      return;
    }

    final typo = _checkCommonEmailTypo(email);
    if (typo != null) {
      setState(() => _errorMessage =
          'Did you mean @$typo? Please check your email for typos.');
      return;
    }

    if (password.length < 6) {
      setState(() => _errorMessage = 'Password must be at least 6 characters.');
      return;
    }

    setState(() => _isLoading = true);

    // DNS pre-flight domain check (skips web & automated test environments)
    final domain = email.split('@').last.toLowerCase().trim();
    if (!kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST')) {
      final isOffline = await ErrorHelper.isOffline();
      if (isOffline) {
        setState(() {
          _errorMessage =
              'You appear to be offline. Please check your internet connection to ${_isSignUp ? 'create an account' : 'sign in'}.';
          _isLoading = false;
        });
        return;
      }
      try {
        final lookup = await InternetAddress.lookup(domain)
            .timeout(const Duration(seconds: 2));
        if (lookup.isEmpty) {
          final isOfflineNow = await ErrorHelper.isOffline();
          if (isOfflineNow) {
            setState(() {
              _errorMessage =
                  'You appear to be offline. Please check your internet connection to ${_isSignUp ? 'create an account' : 'sign in'}.';
              _isLoading = false;
            });
            return;
          }
          setState(() {
            _errorMessage =
                'The domain "@$domain" does not exist. Please check your spelling.';
            _isLoading = false;
          });
          return;
        }
      } catch (_) {
        final isOfflineNow = await ErrorHelper.isOffline();
        if (isOfflineNow) {
          setState(() {
            _errorMessage =
                'You appear to be offline. Please check your internet connection to ${_isSignUp ? 'create an account' : 'sign in'}.';
            _isLoading = false;
          });
          return;
        }
        setState(() {
          _errorMessage =
              'Could not reach "@$domain". Please check for spelling mistakes.';
          _isLoading = false;
        });
        return;
      }
    }

    try {
      if (_isSignUp) {
        final res = await _supabase.signUp(
          email: email,
          password: password,
          name: name.isNotEmpty ? name : null,
        );
        if (!mounted) return;

        if (res.user == null) {
          throw const AuthException('Account failed to create. No user returned by the server.');
        }

        final isCloud = _supabase.isLiveSupabase;
        final needsConfirmation =
            isCloud && res.session == null && res.user != null;

        if (needsConfirmation) {
          setState(() {
            _confirmationSent = true;
            _confirmedEmail = email;
            _isLoading = false;
            _errorMessage = null;
            _successMessage = null;
          });
          return;
        }

        if (res.session != null) {
          nav.pop();
          final displayName =
              res.user?.displayName ?? (name.isNotEmpty ? name : email);
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                'Account created and signed in as $displayName',
                style: GoogleFonts.inter(),
              ),
              backgroundColor: const Color(0xFF18181B),
            ),
          );
        } else {
          throw const AuthException(
            'Account failed to create. Could not establish an authenticated session.',
          );
        }
      } else {
        final res = await _supabase.signInWithPassword(email: email, password: password);
        if (!mounted) return;
        if (res.user == null) {
          throw const AuthException('Sign in failed. Invalid response from the server.');
        }
        nav.pop();
        final displayName = res.user?.displayName ?? email;
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Signed in as $displayName',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: const Color(0xFF18181B),
          ),
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        final desc = ErrorHelper.describe(e, action: _isSignUp ? 'create an account' : 'sign in');
        final msg = _isSignUp ? 'Account failed to create: $desc' : 'Sign in failed: $desc';
        setState(() {
          _errorMessage = msg;
          _isLoading = false;
        });
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              msg,
              style: GoogleFonts.inter(color: Colors.white),
            ),
            backgroundColor: const Color(0xFF18181B),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: Color(0xFF3F3F46), width: 1),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final desc = ErrorHelper.describe(e, action: _isSignUp ? 'create an account' : 'sign in');
        final msg = _isSignUp ? 'Account failed to create: $desc' : 'Sign in failed: $desc';
        setState(() {
          _errorMessage = msg;
          _isLoading = false;
        });
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              msg,
              style: GoogleFonts.inter(color: Colors.white),
            ),
            backgroundColor: const Color(0xFF18181B),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: Color(0xFF3F3F46), width: 1),
            ),
          ),
        );
      }
    } finally {
      if (mounted && !_confirmationSent) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _errorMessage = 'Enter your email above to receive a password reset link.';
      });
      return;
    }

    final typo = _checkCommonEmailTypo(email);
    if (typo != null) {
      setState(() => _errorMessage =
          'Did you mean @$typo? Please check your email for typos.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    // DNS pre-flight domain check (skips web & automated test environments)
    final domain = email.split('@').last.toLowerCase().trim();
    if (!kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST')) {
      final isOffline = await ErrorHelper.isOffline();
      if (isOffline) {
        setState(() {
          _errorMessage =
              'You appear to be offline. Please connect to the internet to reset your password.';
          _isLoading = false;
        });
        return;
      }
      try {
        final lookup = await InternetAddress.lookup(domain)
            .timeout(const Duration(seconds: 2));
        if (lookup.isEmpty) {
          final isOfflineNow = await ErrorHelper.isOffline();
          if (isOfflineNow) {
            setState(() {
              _errorMessage =
                  'You appear to be offline. Please connect to the internet to reset your password.';
              _isLoading = false;
            });
            return;
          }
          setState(() {
            _errorMessage =
                'The domain "@$domain" does not exist. Please check your spelling.';
            _isLoading = false;
          });
          return;
        }
      } catch (_) {
        final isOfflineNow = await ErrorHelper.isOffline();
        if (isOfflineNow) {
          setState(() {
            _errorMessage =
                'You appear to be offline. Please connect to the internet to reset your password.';
            _isLoading = false;
          });
          return;
        }
        setState(() {
          _errorMessage =
              'Could not reach "@$domain". Please check for spelling mistakes.';
          _isLoading = false;
        });
        return;
      }
    }

    try {
      await _supabase.resetPasswordForEmail(email);
      if (mounted) {
        setState(() {
          _successMessage = 'Password reset instructions sent to $email';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = ErrorHelper.describe(e, action: 'send password reset email');
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _verifyOtp() async {
    final code = _otpController.text.trim();
    if (code.isEmpty || _confirmedEmail == null) {
      setState(() {
        _errorMessage = 'Please enter the 6-digit code from your email.';
      });
      return;
    }

    setState(() {
      _isVerifyingOtp = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final res = await _supabase.verifyEmailOtp(
        email: _confirmedEmail!,
        token: code,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Email verified! Signed in as ${res.user?.email ?? _confirmedEmail}',
            style: GoogleFonts.inter(color: Colors.white),
          ),
          backgroundColor: const Color(0xFF18181B),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: Color(0xFF3F3F46), width: 1),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Verification failed: ${ErrorHelper.describe(e, action: 'verify code')}';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isVerifyingOtp = false);
      }
    }
  }

  Widget _buildConfirmationSentView(bool isDark, Color borderColor) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white : Colors.black,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    AppIcons.email,
                    size: 18,
                    color: isDark ? Colors.black : Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Confirm Your Email',
                  style: GoogleFonts.inter(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
            IconButton(
              icon: Icon(
                AppIcons.close,
                size: 16,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E22) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'We sent a verification link to:',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _confirmedEmail ?? '',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Please click the link in your email to activate your account. Once verified, sign in to sync your scratchpad in realtime across your phone, PC, and web.',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  height: 1.45,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // In-app 6-digit code verification option
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Or enter the 6-digit code from your email:',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _otpController,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 6,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 4,
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '123456',
                        hintStyle: GoogleFonts.jetBrainsMono(
                          fontSize: 13,
                          letterSpacing: 2,
                          color: isDark ? Colors.white30 : Colors.black38,
                        ),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 9,
                          horizontal: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      onSubmitted: (_) => _verifyOtp(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDark ? Colors.white : Colors.black,
                      foregroundColor: isDark ? Colors.black : Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    onPressed: _isVerifyingOtp ? null : _verifyOtp,
                    child: _isVerifyingOtp
                        ? SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: isDark ? Colors.black : Colors.white,
                            ),
                          )
                        : Text(
                            'Verify',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_successMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            _successMessage!,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF22C55E),
            ),
          ),
        ],
        if (_errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            _errorMessage!,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 12,
              color: const Color(0xFFEF4444),
            ),
          ),
        ],
        const SizedBox(height: 18),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: isDark ? Colors.white : Colors.black,
            foregroundColor: isDark ? Colors.black : Colors.white,
            elevation: 0,
            minimumSize: const Size.fromHeight(42),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          onPressed: () {
            setState(() {
              _confirmationSent = false;
              _isSignUp = false;
              _nameController.clear();
              _passwordController.clear();
              _errorMessage = null;
              _successMessage = null;
            });
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(AppIcons.login, size: 15),
              const SizedBox(width: 8),
              Text(
                'Proceed to Sign In',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: _isResending
                ? null
                : () async {
                    if (_confirmedEmail == null) return;
                    setState(() {
                      _isResending = true;
                      _errorMessage = null;
                      _successMessage = null;
                    });
                    try {
                      await _supabase.resendConfirmationEmail(_confirmedEmail!);
                      if (mounted) {
                        setState(() {
                          _successMessage =
                              'Confirmation link resent! Check your inbox.';
                        });
                      }
                    } catch (e) {
                      if (mounted) {
                        setState(() {
                          _errorMessage = 'Could not resend email: ${ErrorHelper.describe(e, action: 'resend confirmation email')}';
                        });
                      }
                    } finally {
                      if (mounted) {
                        setState(() => _isResending = false);
                      }
                    }
                  },
            child: Text(
              _isResending ? 'Resending...' : 'Resend confirmation email',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: isDark ? Colors.white54 : Colors.black54,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF141416) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);

    return AlertDialog(
      backgroundColor: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor, width: 1),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: _confirmationSent
              ? _buildConfirmationSentView(isDark, borderColor)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
              // Header Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white : Colors.black,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          _isSignUp ? AppIcons.plus : AppIcons.user,
                          size: 18,
                          color: isDark ? Colors.black : Colors.white,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _isSignUp ? 'Create Account' : 'Sign In',
                        style: GoogleFonts.inter(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: Icon(
                      AppIcons.close,
                      size: 16,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Sync your scratchpad across devices with zero friction.',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),

              const SizedBox(height: 16),

              if (_isOffline) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF2E2415) : const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isDark ? const Color(0xFF78350F) : const Color(0xFFFCD34D),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.wifi_off_rounded,
                        size: 15,
                        color: isDark ? const Color(0xFFFBBF24) : const Color(0xFF92400E),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'You are currently offline. Cloud sign-in requires an active internet connection.',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: isDark ? const Color(0xFFFBBF24) : const Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Segmented toggle: Sign In | Create Account
              Container(
                height: 36,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E1E22)
                      : const Color(0xFFF4F4F5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderColor, width: 1),
                ),
                padding: const EdgeInsets.all(2),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () {
                          setState(() {
                            _isSignUp = false;
                            _errorMessage = null;
                            _successMessage = null;
                          });
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: !_isSignUp
                                ? (isDark ? const Color(0xFF2E2E34) : Colors.white)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: !_isSignUp
                                ? [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.08),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    )
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Sign In',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight:
                                  !_isSignUp ? FontWeight.w600 : FontWeight.w500,
                              color: !_isSignUp
                                  ? (isDark ? Colors.white : Colors.black)
                                  : (isDark ? Colors.white54 : Colors.black54),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () {
                          setState(() {
                            _isSignUp = true;
                            _errorMessage = null;
                            _successMessage = null;
                          });
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: _isSignUp
                                ? (isDark ? const Color(0xFF2E2E34) : Colors.white)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: _isSignUp
                                ? [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.08),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    )
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Create Account',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight:
                                  _isSignUp ? FontWeight.w600 : FontWeight.w500,
                              color: _isSignUp
                                  ? (isDark ? Colors.white : Colors.black)
                                  : (isDark ? Colors.white54 : Colors.black54),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Name Input Field (Only in Create Account mode)
              if (_isSignUp) ...[
                Text(
                  'Name',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('auth_name_field'),
                  controller: _nameController,
                  keyboardType: TextInputType.name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  style: GoogleFonts.inter(fontSize: 13),
                  decoration: InputDecoration(
                    prefixIcon: Icon(
                      AppIcons.user,
                      size: 16,
                      color: isDark ? Colors.white54 : Colors.black45,
                    ),
                    hintText: 'e.g. Alex Johnson',
                    hintStyle: GoogleFonts.inter(
                      fontSize: 12,
                      color: isDark ? Colors.white30 : Colors.black38,
                    ),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 12),
              ],

              // Email Input Field
              Text(
                'Email',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                key: const ValueKey('auth_email_field'),
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                style: GoogleFonts.inter(fontSize: 13),
                decoration: InputDecoration(
                  prefixIcon: Icon(
                    AppIcons.email,
                    size: 16,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                  hintText: 'developer@example.com',
                  hintStyle: GoogleFonts.inter(
                    fontSize: 12,
                    color: isDark ? Colors.white30 : Colors.black38,
                  ),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                onSubmitted: (_) => _submit(),
              ),

              const SizedBox(height: 12),

              // Password Input Field
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Password',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                  if (!_isSignUp)
                    InkWell(
                      onTap: _isLoading ? null : _forgotPassword,
                      child: Text(
                        'Forgot?',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: isDark ? Colors.white54 : Colors.black54,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                key: const ValueKey('auth_password_field'),
                controller: _passwordController,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                style: GoogleFonts.inter(fontSize: 13),
                decoration: InputDecoration(
                  prefixIcon: Icon(
                    AppIcons.lock,
                    size: 16,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? AppIcons.visibilityOff
                          : AppIcons.visibility,
                      size: 16,
                      color: isDark ? Colors.white54 : Colors.black45,
                    ),
                    onPressed: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
                  ),
                  hintText: '••••••••',
                  hintStyle: GoogleFonts.inter(
                    fontSize: 12,
                    color: isDark ? Colors.white30 : Colors.black38,
                  ),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                onSubmitted: (_) => _submit(),
              ),

              // Error banner
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF2D1515)
                        : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF991B1B)
                          : const Color(0xFFF87171),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 14,
                        color: Color(0xFFEF4444),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: const Color(0xFFEF4444),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Success banner
              if (_successMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF142918)
                        : const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: const Color(0xFF22C55E),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        size: 14,
                        color: Color(0xFF22C55E),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _successMessage!,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: const Color(0xFF22C55E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 18),

              // Action button (Sign In / Create Account)
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark ? Colors.white : Colors.black,
                  foregroundColor: isDark ? Colors.black : Colors.white,
                  elevation: 0,
                  minimumSize: const Size.fromHeight(42),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                onPressed: _isLoading ? null : _submit,
                child: _isLoading
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: isDark ? Colors.black : Colors.white,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _isSignUp ? AppIcons.plus : AppIcons.login,
                            size: 15,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _isSignUp ? 'Create Account' : 'Sign In',
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
              ),

              const SizedBox(height: 12),

              // Continue as Guest Option
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'Continue as Guest',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Minimalist User Profile Dialog showing account info & Sign Out
class UserProfileDialog extends StatelessWidget {
  const UserProfileDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final supabase = SupabaseService.instance;
    final user = supabase.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF141416) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final displayName = user?.displayName ?? 'User';
    final email = user?.email ?? '';
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U';
    final isLive = supabase.isLiveSupabase;

    return AlertDialog(
      backgroundColor: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor, width: 1),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Bar
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Account Profile',
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                IconButton(
                  icon: Icon(
                    AppIcons.close,
                    size: 16,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Profile Card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E22) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: isDark ? Colors.white : Colors.black,
                    child: Text(
                      initial,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.black : Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (email.isNotEmpty && email != displayName) ...[
                          const SizedBox(height: 2),
                          Text(
                            email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isLive
                                    ? (isDark ? Colors.white : Colors.black)
                                    : (isDark
                                        ? const Color(0xFF71717A)
                                        : const Color(0xFFA1A1AA)),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isLive ? 'Cloud Synced' : 'Local Session',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 11,
                                color: isDark
                                    ? Colors.white54
                                    : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // User ID snippet
            if (user?.id != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF121214) : const Color(0xFFF4F4F5),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: [
                    Text(
                      'UID: ',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        user!.id,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 10,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Sign Out Button
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark
                    ? const Color(0xFF1E1E22)
                    : const Color(0xFFF4F4F5),
                foregroundColor: isDark ? Colors.white70 : Colors.black87,
                elevation: 0,
                minimumSize: const Size.fromHeight(38),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                  side: BorderSide(
                    color: borderColor,
                    width: 1,
                  ),
                ),
              ),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.of(context).pop();
                await supabase.signOut();
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      'Signed out successfully',
                      style: GoogleFonts.inter(),
                    ),
                  ),
                );
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(AppIcons.logout, size: 14),
                  const SizedBox(width: 6),
                  Text(
                    'Sign Out',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
