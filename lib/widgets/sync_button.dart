import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/supabase_service.dart';

/// Interactive, status-aware Sync Button matching the monochrome/accent design system.
/// Displays synced, syncing, offline, and error states with descriptive tooltips and feedback.
class SyncButton extends StatelessWidget {
  final SupabaseService _supabase = SupabaseService.instance;
  final bool isDense;

  SyncButton({
    super.key,
    this.isDense = false,
  });

  Color _getStatusDotColor(SyncState state, bool isDark) {
    switch (state) {
      case SyncState.synced:
        return const Color(0xFF22C55E); // Green 500
      case SyncState.syncing:
        return isDark ? Colors.white : Colors.black;
      case SyncState.offline:
        return const Color(0xFFF59E0B); // Amber 500
      case SyncState.error:
        return const Color(0xFFEF4444); // Red 500
      case SyncState.localOnly:
        return isDark ? const Color(0xFF71717A) : const Color(0xFFA1A1AA); // Zinc
    }
  }

  Future<void> _handleTap(BuildContext context, SyncStatusInfo status) async {
    if (status.isSyncing) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Sync in progress...',
            style: GoogleFonts.inter(color: Colors.white),
          ),
          duration: const Duration(seconds: 2),
          backgroundColor: const Color(0xFF18181B),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: Color(0xFF3F3F46), width: 1),
          ),
        ),
      );
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    await _supabase.sync(isManual: true);

    final updated = _supabase.syncStatusNotifier.value;
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          updated.message,
          style: GoogleFonts.inter(color: Colors.white),
        ),
        duration: const Duration(seconds: 3),
        backgroundColor: const Color(0xFF18181B),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: Color(0xFF3F3F46), width: 1),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark
        ? const Color(0xFF27272A) // Zinc 800
        : const Color(0xFFE4E4E7); // Zinc 200

    return ValueListenableBuilder<SyncStatusInfo>(
      valueListenable: _supabase.syncStatusNotifier,
      builder: (context, status, _) {
        final dotColor = _getStatusDotColor(status.state, isDark);
        final isCompact = MediaQuery.sizeOf(context).width < 380;

        return Tooltip(
          message: status.message,
          child: InkWell(
            key: const ValueKey('sync_button'),
            borderRadius: BorderRadius.circular(6),
            onTap: () => _handleTap(context, status),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: isDense ? 6 : 8,
                vertical: isDense ? 4 : 5,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: borderColor,
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (status.isSyncing) ...[
                    SizedBox(
                      width: 9,
                      height: 9,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        color: isDark ? Colors.white : Colors.black,
                      ),
                    ),
                  ] else ...[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                  if (!isCompact) ...[
                    const SizedBox(width: 6),
                    Text(
                      status.label,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
