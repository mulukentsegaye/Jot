import 'dart:io' show InternetAddress, Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/app_icons.dart';
import '../services/supabase_service.dart';

/// Shows either the AuthDialog (if signed out) or UserProfileDialog (if signed in).
void showAuthOrProfileDialog(
  BuildContext context, {
  VoidCallback? onOpenSupabaseConfig,
}) {
  final supabase = SupabaseService.instance;
  if (supabase.isAuthenticated) {
    showDialog(
      context: context,
      builder: (ctx) => UserProfileDialog(
        onOpenSupabaseConfig: onOpenSupabaseConfig,
      ),
    );
  } else {
    showDialog(
      context: context,
      builder: (ctx) => AuthDialog(
        onOpenSupabaseConfig: onOpenSupabaseConfig,
      ),
    );
  }
}

/// Minimalist monochrome Auth Dialog for Sign In / Sign Up
class AuthDialog extends StatefulWidget {
  final VoidCallback? onOpenSupabaseConfig;

  const AuthDialog({super.key, this.onOpenSupabaseConfig});

  @override
  State<AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<AuthDialog> {
  final SupabaseService _supabase = SupabaseService.instance;
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isSignUp = false;
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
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
      try {
        final lookup = await InternetAddress.lookup(domain)
            .timeout(const Duration(seconds: 2));
        if (lookup.isEmpty) {
          setState(() {
            _errorMessage =
                'The domain "@$domain" does not exist. Please check your spelling.';
            _isLoading = false;
          });
          return;
        }
      } catch (_) {
        setState(() {
          _errorMessage =
              'The domain "@$domain" could not be reached. Please check for spelling mistakes.';
          _isLoading = false;
        });
        return;
      }
    }

    try {
      if (_isSignUp) {
        final res = await _supabase.signUp(email: email, password: password);
        if (!mounted) return;
        nav.pop();

        final isCloud = _supabase.isLiveSupabase;
        final needsConfirmation =
            isCloud && res.session == null && res.user != null;

        messenger.showSnackBar(
          SnackBar(
            content: Text(
              needsConfirmation
                  ? 'Account created! Please check your email to confirm registration.'
                  : 'Account created and signed in as $email',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
      } else {
        await _supabase.signInWithPassword(email: email, password: password);
        if (!mounted) return;
        nav.pop();
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Signed in as $email',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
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
      try {
        final lookup = await InternetAddress.lookup(domain)
            .timeout(const Duration(seconds: 2));
        if (lookup.isEmpty) {
          setState(() {
            _errorMessage =
                'The domain "@$domain" does not exist. Please check your spelling.';
            _isLoading = false;
          });
          return;
        }
      } catch (_) {
        setState(() {
          _errorMessage =
              'The domain "@$domain" could not be reached. Please check for spelling mistakes.';
          _isLoading = false;
        });
        return;
      }
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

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
          _errorMessage = 'Could not send reset email: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF141416) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final isLive = _supabase.isLiveSupabase;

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
          child: Column(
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
                'Supabase Auth for cross-device sync & scratchpad backups.',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),

              // Local mode banner notice if Supabase credentials are not live
              if (!isLive) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E1A14)
                        : const Color(0xFFFEFCE8),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF78350F)
                          : const Color(0xFFFDE047),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: isDark
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFFD97706),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Running in local scratchpad mode.',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? const Color(0xFFFDE68A)
                                    : const Color(0xFF92400E),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'You can test sign-in locally, or connect your Supabase Cloud project for remote sync.',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: isDark
                                    ? const Color(0xFFFDE68A).withValues(alpha: 0.8)
                                    : const Color(0xFF92400E),
                              ),
                            ),
                            if (widget.onOpenSupabaseConfig != null) ...[
                              const SizedBox(height: 4),
                              InkWell(
                                onTap: () {
                                  Navigator.of(context).pop();
                                  widget.onOpenSupabaseConfig?.call();
                                },
                                child: Text(
                                  'Configure Supabase Credentials ->',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),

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
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                autofocus: true,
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
                controller: _passwordController,
                obscureText: _obscurePassword,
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
  final VoidCallback? onOpenSupabaseConfig;

  const UserProfileDialog({super.key, this.onOpenSupabaseConfig});

  @override
  Widget build(BuildContext context) {
    final supabase = SupabaseService.instance;
    final user = supabase.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF141416) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final email = user?.email ?? 'User';
    final initial = email.isNotEmpty ? email[0].toUpperCase() : 'U';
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
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isLive
                                    ? const Color(0xFF22C55E)
                                    : const Color(0xFFEAB308),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isLive ? 'Supabase Cloud' : 'Local Session',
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

            // Connection Settings shortcut
            if (onOpenSupabaseConfig != null) ...[
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: isDark ? Colors.white70 : Colors.black87,
                  side: BorderSide(color: borderColor, width: 1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                  minimumSize: const Size.fromHeight(38),
                ),
                icon: const Icon(Icons.settings_outlined, size: 14),
                label: Text(
                  'Connection Settings',
                  style: GoogleFonts.inter(fontSize: 12),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  onOpenSupabaseConfig?.call();
                },
              ),
              const SizedBox(height: 8),
            ],

            // Sign Out Button
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark
                    ? const Color(0xFF271A1A)
                    : const Color(0xFFFEE2E2),
                foregroundColor: const Color(0xFFEF4444),
                elevation: 0,
                minimumSize: const Size.fromHeight(38),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                  side: BorderSide(
                    color: isDark
                        ? const Color(0xFF7F1D1D)
                        : const Color(0xFFFCA5A5),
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
