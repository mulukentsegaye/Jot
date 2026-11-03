import '../screens/recycle_bin_screen.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/app_icons.dart';
import '../models/project.dart';
import '../models/task_item.dart';
import '../services/supabase_service.dart';
import '../utils/error_helper.dart';
import 'auth_dialog.dart';

/// A sleek side bar displaying user profile details and settings.
class ProfileSidebar extends StatelessWidget {
  final VoidCallback? onToggleTheme;

  const ProfileSidebar({
    super.key,
    this.onToggleTheme,
  });

  @override
  Widget build(BuildContext context) {
    final supabase = SupabaseService.instance;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bg = isDark ? const Color(0xFF101012) : Colors.white;
    final cardBg = isDark ? const Color(0xFF18181B) : const Color(0xFFF8FAFC);
    final innerBg = isDark ? const Color(0xFF121214) : const Color(0xFFF1F5F9);
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);

    return ValueListenableBuilder<User?>(
      valueListenable: supabase.currentUserNotifier,
      builder: (context, user, _) {
        final isAuthenticated = user != null;
        final displayName = user?.displayName ?? 'Guest User';
        final email = user?.email ?? '';
        final initial =
            displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U';
        final isLive = supabase.isLiveSupabase;
        final isEmailConfirmed = user?.emailConfirmedAt != null &&
            user!.emailConfirmedAt!.isNotEmpty;

        return Drawer(
          width: 340,
          backgroundColor: bg,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.horizontal(left: Radius.circular(16)),
          ),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // -------------------------------------------------------------
                // 1. Top Bar Header
                // -------------------------------------------------------------
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: borderColor, width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        AppIcons.user,
                        size: 18,
                        color: isDark ? Colors.white : Colors.black,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Account & Settings',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: isDark ? Colors.white : Colors.black,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(AppIcons.close, size: 18),
                        splashRadius: 18,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),

                // -------------------------------------------------------------
                // 2. Scrollable Body
                // -------------------------------------------------------------
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 20),
                    children: [
                      // User Identity Card
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderColor, width: 1),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 26,
                                  backgroundColor:
                                      isDark ? Colors.white : Colors.black,
                                  child: Text(
                                    initial,
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color:
                                          isDark ? Colors.black : Colors.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        displayName,
                                        style: GoogleFonts.inter(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        email.isNotEmpty
                                            ? email
                                            : (isAuthenticated
                                                ? 'No email provided'
                                                : 'Local guest session'),
                                        style: GoogleFonts.inter(
                                          fontSize: 12,
                                          color: isDark
                                              ? Colors.white60
                                              : Colors.black54,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            // Status Badges
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                // Cloud / Offline Sync Status Badge
                                ValueListenableBuilder<SyncStatusInfo>(
                                  valueListenable: supabase.syncStatusNotifier,
                                  builder: (context, syncStatus, _) {
                                    Color dotColor;
                                    switch (syncStatus.state) {
                                      case SyncState.synced:
                                        dotColor = const Color(0xFF22C55E);
                                        break;
                                      case SyncState.syncing:
                                        dotColor = isDark
                                            ? Colors.white
                                            : Colors.black;
                                        break;
                                      case SyncState.offline:
                                        dotColor = const Color(0xFFF59E0B);
                                        break;
                                      case SyncState.error:
                                        dotColor = const Color(0xFFEF4444);
                                        break;
                                      case SyncState.localOnly:
                                        dotColor = const Color(0xFFA1A1AA);
                                        break;
                                    }

                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: innerBg,
                                        borderRadius:
                                            BorderRadius.circular(6),
                                        border: Border.all(
                                            color: borderColor, width: 1),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: dotColor,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            syncStatus.label,
                                            style: GoogleFonts.jetBrainsMono(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: isDark
                                                  ? Colors.white70
                                                  : Colors.black87,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                                if (isAuthenticated && isEmailConfirmed)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: innerBg,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                          color: borderColor, width: 1),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          AppIcons.checkCircle,
                                          size: 11,
                                          color: isDark
                                              ? Colors.white70
                                              : Colors.black87,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          'Email Verified',
                                          style: GoogleFonts.jetBrainsMono(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: isDark
                                              ? Colors.white70
                                              : Colors.black87,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Section: Settings
                      Text(
                        'SETTINGS',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Material(
                        color: cardBg,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: borderColor, width: 1),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            // Theme Setting
                            ListTile(
                              dense: true,
                              leading: Icon(
                                isDark ? AppIcons.moon : AppIcons.sun,
                                size: 18,
                                color: isDark ? Colors.white : Colors.black,
                              ),
                              title: Text(
                                'Theme Mode',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                isDark ? 'Dark Mode' : 'Light Mode',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.white60
                                      : Colors.black54,
                                ),
                              ),
                              trailing: Switch.adaptive(
                                value: isDark,
                                activeTrackColor: const Color(0xFF27272A),
                                inactiveThumbColor: Colors.black,
                                inactiveTrackColor: const Color(0xFFE4E4E7),
                                onChanged: (val) {
                                  if (onToggleTheme != null) {
                                    onToggleTheme!();
                                  }
                                },
                              ),
                            ),
                            Divider(color: borderColor, height: 1),
                            // Sync Setting
                            ListTile(
                              dense: true,
                              leading: Icon(
                                isLive
                                    ? Icons.cloud_done_rounded
                                    : Icons.cloud_off_rounded,
                                size: 18,
                                color: isDark ? Colors.white : Colors.black,
                              ),
                              title: Text(
                                'Backend Sync',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                isLive
                                    ? 'Supabase Cloud Active'
                                    : 'Local Offline Scratchpad',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.white60
                                      : Colors.black54,
                                ),
                              ),
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: innerBg,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  isLive ? 'ONLINE' : 'OFFLINE',
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: isLive
                                        ? const Color(0xFF22C55E)
                                        : const Color(0xFFA1A1AA),
                                  ),
                                ),
                              ),
                            ),
                            Divider(color: borderColor, height: 1),
                            // Recycle Bin
                            StreamBuilder<List<Project>>(
                              stream: supabase.streamDeletedProjects(),
                              builder: (context, projSnap) {
                                return StreamBuilder<List<TaskItem>>(
                                  stream: supabase.streamDeletedTasks(),
                                  builder: (context, taskSnap) {
                                    final count = (projSnap.data ?? supabase.deletedProjects).length +
                                        (taskSnap.data ?? supabase.deletedTasks).length;
                                    return ListTile(
                                      dense: true,
                                      leading: const Icon(
                                        AppIcons.trash,
                                        size: 18,
                                      ),
                                      title: Text(
                                        'Recycle Bin',
                                        style: GoogleFonts.inter(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      subtitle: Text(
                                        count > 0 ? '$count item(s) • Kept for 30 days' : '30-day retention',
                                        style: GoogleFonts.inter(
                                          fontSize: 11,
                                          color: isDark ? Colors.white60 : Colors.black54,
                                        ),
                                      ),
                                      trailing: count > 0
                                          ? Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                '$count',
                                                style: GoogleFonts.jetBrainsMono(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: const Color(0xFFEF4444),
                                                ),
                                              ),
                                            )
                                          : const Icon(Icons.chevron_right_rounded, size: 18),
                                      onTap: () {
                                        Navigator.of(context).pop();
                                        Navigator.of(context).push(
                                          MaterialPageRoute(builder: (_) => const RecycleBinScreen()),
                                        );
                                      },
                                    );
                                  },
                                );
                              },
                            ),
                            Divider(color: borderColor, height: 1),
                            // About App
                            ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                              ),
                              title: Text(
                                'About TaDa',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                'Minimalist fast scratchpad • v1.0.0',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.white60
                                      : Colors.black54,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Section: Workflow & Pipeline Settings
                      Text(
                        'WORKFLOW & PIPELINE',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ValueListenableBuilder<WorkflowSettings>(
                        valueListenable: supabase.workflowSettingsNotifier,
                        builder: (context, settings, _) {
                          return Material(
                            color: cardBg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: borderColor, width: 1),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                // 1. Overview Tab Toggle
                                ListTile(
                                  dense: true,
                                  leading: Icon(
                                    Icons.dashboard_outlined,
                                    size: 18,
                                    color: isDark
                                        ? const Color(0xFF8B5CF6)
                                        : const Color(0xFF7C3AED),
                                  ),
                                  title: Text(
                                    'Project Overview',
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Dashboard tab with progress & health',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                    ),
                                  ),
                                  trailing: Switch.adaptive(
                                    value: settings.enableOverview,
                                    activeTrackColor: const Color(0xFF27272A),
                                    inactiveThumbColor: Colors.black,
                                    inactiveTrackColor: const Color(0xFFE4E4E7),
                                    onChanged: (val) {
                                      supabase.updateWorkflowSettings(
                                        settings.copyWith(enableOverview: val),
                                      );
                                    },
                                  ),
                                ),
                                Divider(color: borderColor, height: 1),

                                // 2. Idea Phase Toggle
                                ListTile(
                                  dense: true,
                                  leading: Icon(
                                    Icons.lightbulb_outline_rounded,
                                    size: 18,
                                    color: isDark
                                        ? const Color(0xFF818CF8)
                                        : const Color(0xFF4F46E5),
                                  ),
                                  title: Text(
                                    'Idea Phase',
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Quick idea capture before Todo',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                    ),
                                  ),
                                  trailing: Switch.adaptive(
                                    value: settings.enableIdea,
                                    activeTrackColor: const Color(0xFF27272A),
                                    inactiveThumbColor: Colors.black,
                                    inactiveTrackColor: const Color(0xFFE4E4E7),
                                    onChanged: (val) {
                                      supabase.updateWorkflowSettings(
                                        settings.copyWith(enableIdea: val),
                                      );
                                    },
                                  ),
                                ),
                                Divider(color: borderColor, height: 1),

                                // 3. Core Stages (Locked)
                                ListTile(
                                  dense: true,
                                  leading: Icon(
                                    Icons.lock_outline_rounded,
                                    size: 18,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54,
                                  ),
                                  title: Text(
                                    'Core Stages',
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Todo → In Progress → Done',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                    ),
                                  ),
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: innerBg,
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(
                                          color: borderColor, width: 1),
                                    ),
                                    child: Text(
                                      'LOCKED',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? Colors.white54
                                            : Colors.black45,
                                      ),
                                    ),
                                  ),
                                ),
                                Divider(color: borderColor, height: 1),

                                // 4. Testing Phase Toggle
                                ListTile(
                                  dense: true,
                                  leading: Icon(
                                    Icons.fact_check_outlined,
                                    size: 18,
                                    color: isDark
                                        ? const Color(0xFFEC4899)
                                        : const Color(0xFFDB2777),
                                  ),
                                  title: Text(
                                    'Testing Phase',
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Verification between In Progress & Done',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                    ),
                                  ),
                                  trailing: Switch.adaptive(
                                    value: settings.enableTesting,
                                    activeTrackColor: const Color(0xFF27272A),
                                    inactiveThumbColor: Colors.black,
                                    inactiveTrackColor: const Color(0xFFE4E4E7),
                                    onChanged: (val) {
                                      supabase.updateWorkflowSettings(
                                        settings.copyWith(enableTesting: val),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),

                // -------------------------------------------------------------
                // 3. Bottom Footer (Sign Out / Sign In)
                // -------------------------------------------------------------
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: borderColor, width: 1),
                    ),
                  ),
                  child: isAuthenticated
                      ? ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isDark
                                ? const Color(0xFF1E1E22)
                                : const Color(0xFFF4F4F5),
                            foregroundColor:
                                isDark ? Colors.white70 : Colors.black87,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                                vertical: 12, horizontal: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: BorderSide(color: borderColor, width: 1),
                            ),
                          ),
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            Navigator.of(context).pop();
                            try {
                              await supabase.signOut();
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Signed out successfully',
                                    style: GoogleFonts.inter(),
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: const Color(0xFF18181B),
                                ),
                              );
                            } catch (e) {
                              final desc = ErrorHelper.describe(e, action: 'sign out');
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Failed to sign out: $desc',
                                    style: GoogleFonts.inter(),
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: const Color(0xFF18181B),
                                ),
                              );
                            }
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(AppIcons.logout, size: 16),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Sign Out',
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                isDark ? Colors.white : Colors.black,
                            foregroundColor:
                                isDark ? Colors.black : Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                                vertical: 12, horizontal: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () {
                            Navigator.of(context).pop();
                            showDialog(
                              context: context,
                              builder: (ctx) => const AuthDialog(),
                            );
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(AppIcons.login, size: 16),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Sign In / Create Account',
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
