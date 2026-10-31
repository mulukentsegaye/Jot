import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/app_icons.dart';
import '../models/project.dart';
import '../models/task_item.dart';
import '../services/supabase_service.dart';
import '../widgets/auth_dialog.dart';
import '../widgets/new_project_card.dart';
import 'project_workspace_screen.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback? onToggleTheme;

  const DashboardScreen({super.key, this.onToggleTheme});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final SupabaseService _supabase = SupabaseService.instance;

  Future<void> _createProject(String name) async {
    await _supabase.createProject(name);
  }

  Future<void> _deleteProject(String projectId) async {
    await _supabase.deleteProject(projectId);
  }

  void _showSupabaseConfigDialog(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final urlController = TextEditingController(
      text: _supabase.activeUrl?.contains('placeholder') == true
          ? ''
          : (_supabase.activeUrl ?? ''),
    );
    final keyController = TextEditingController(
      text: _supabase.activeAnonKey == 'YOUR_SUPABASE_ANON_KEY' ||
              _supabase.activeAnonKey?.contains('placeholder') == true
          ? ''
          : (_supabase.activeAnonKey ?? ''),
    );

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF141416) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7),
            width: 1,
          ),
        ),
        title: Row(
          children: [
            Icon(
              AppIcons.folder,
              size: 18,
              color: isDark ? Colors.white : Colors.black,
            ),
            const SizedBox(width: 8),
            Text(
              'Supabase Connection',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter your credentials to enable instant Realtime phone-to-PC sync. You can also edit lib/constants/supabase_config.dart directly.',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: urlController,
                style: GoogleFonts.inter(fontSize: 13),
                decoration: InputDecoration(
                  labelText: 'Project URL or Reference ID',
                  hintText: 'e.g. https://xyz.supabase.co or xyz',
                  hintStyle: GoogleFonts.inter(fontSize: 12),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: keyController,
                obscureText: true,
                style: GoogleFonts.inter(fontSize: 13),
                decoration: InputDecoration(
                  labelText: 'Anon / Public API Key',
                  hintText: 'eyJhbGciOiJIUzI1NiIsInR5cCI6...',
                  hintStyle: GoogleFonts.inter(fontSize: 12),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isDark ? Colors.white : Colors.black,
              foregroundColor: isDark ? Colors.black : Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            onPressed: () async {
              final url = urlController.text.trim();
              final key = keyController.text.trim();
              Navigator.of(dialogCtx).pop();

              if (url.isNotEmpty && key.isNotEmpty) {
                final success = await _supabase.updateCredentials(
                  url: url,
                  anonKey: key,
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        success
                            ? 'Connected to Supabase successfully!'
                            : 'Credentials saved. Check connection or SQL migration.',
                      ),
                      backgroundColor: success
                          ? const Color(0xFF16A34A)
                          : Colors.orangeAccent,
                    ),
                  );
                  setState(() {});
                }
              }
            },
            child: const Text('Save & Connect'),
          ),
        ],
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

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(60),
        child: Container(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            border: Border(
              bottom: BorderSide(color: borderColor, width: 1),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white : Colors.black,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'T',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.black : Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'TaDa',
                    style: GoogleFonts.inter(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF27272A)
                          : const Color(0xFFF4F4F5),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: borderColor, width: 1),
                    ),
                    child: Text(
                      'SCRATCHPAD',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  // Clickable Realtime Sync Status Indicator
                  ValueListenableBuilder<bool>(
                    valueListenable: _supabase.isLiveNotifier,
                    builder: (context, isLive, _) {
                      return InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => _showSupabaseConfigDialog(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF27272A)
                                  : const Color(0xFFE4E4E7),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: isLive
                                      ? const Color(0xFF22C55E) // Green
                                      : const Color(0xFFEAB308), // Amber (local/offline)
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                isLive ? 'Synced' : 'Local Mode',
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black87,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.settings_outlined,
                                size: 12,
                                color: isDark
                                    ? Colors.white38
                                    : Colors.black38,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 8),
                  if (widget.onToggleTheme != null)
                    IconButton(
                      icon: Icon(
                        isDark ? AppIcons.sun : AppIcons.moon,
                        size: 18,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                      tooltip: 'Toggle Theme',
                      onPressed: widget.onToggleTheme,
                    ),
                  const SizedBox(width: 4),

                  // Profile / Auth Button (Non-intrusive home page profile icon)
                  ValueListenableBuilder<User?>(
                    valueListenable: _supabase.currentUserNotifier,
                    builder: (context, user, _) {
                      final isAuthenticated = user != null;
                      final email = user?.email ?? '';
                      final initial =
                          email.isNotEmpty ? email[0].toUpperCase() : 'U';

                      return Tooltip(
                        message: isAuthenticated
                            ? 'Account ($email)'
                            : 'Sign In / Sign Up with Supabase',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => showAuthOrProfileDialog(
                            context,
                            onOpenSupabaseConfig: () =>
                                _showSupabaseConfigDialog(context),
                          ),
                          child: Container(
                            height: 30,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              color: isAuthenticated
                                  ? (isDark
                                      ? const Color(0xFF1E1E22)
                                      : const Color(0xFFF4F4F5))
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isAuthenticated
                                    ? (isDark
                                        ? const Color(0xFF3F3F46)
                                        : const Color(0xFFD4D4D8))
                                    : borderColor,
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isAuthenticated) ...[
                                  Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color:
                                          isDark ? Colors.white : Colors.black,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      initial,
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? Colors.black
                                            : Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 110),
                                    child: Text(
                                      email,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                  ),
                                ] else ...[
                                  Icon(
                                    AppIcons.user,
                                    size: 15,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black87,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Profile',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black87,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth > 800;
          final crossAxisCount = constraints.maxWidth > 1100
              ? 4
              : constraints.maxWidth > 750
                  ? 3
                  : constraints.maxWidth > 500
                      ? 2
                      : 1;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: StreamBuilder<List<Project>>(
                stream: _supabase.streamProjects(),
                builder: (context, projectSnapshot) {
                  return StreamBuilder<List<TaskItem>>(
                    stream: _supabase.streamAllTasks(),
                    builder: (context, taskSnapshot) {
                      final projects = projectSnapshot.data ?? [];
                      final allTasks = taskSnapshot.data ?? [];

                      // Calculate active count per project in realtime
                      final activeCounts = <String, int>{};
                      for (final task in allTasks) {
                        if (task.status.isActive) {
                          activeCounts[task.projectId] =
                              (activeCounts[task.projectId] ?? 0) + 1;
                        }
                      }

                      return CustomScrollView(
                        slivers: [
                          SliverPadding(
                            padding: EdgeInsets.symmetric(
                              horizontal: isDesktop ? 32 : 16,
                              vertical: 24,
                            ),
                            sliver: SliverToBoxAdapter(
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Projects',
                                        style: GoogleFonts.inter(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.5,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Instant capture scratchpads for your coding tasks',
                                        style: GoogleFonts.inter(
                                          fontSize: 13,
                                          color: isDark
                                              ? Colors.white54
                                              : Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '${projects.length} folders',
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white38
                                          : Colors.black38,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: EdgeInsets.symmetric(
                              horizontal: isDesktop ? 32 : 16,
                              vertical: 8,
                            ),
                            sliver: SliverGrid(
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 14,
                                mainAxisExtent: 120,
                              ),
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  // First slot is always the "+ New Project" card
                                  if (index == 0) {
                                    return NewProjectCard(
                                      onCreate: _createProject,
                                    );
                                  }

                                  final project = projects[index - 1];
                                  final activeCount =
                                      activeCounts[project.id] ??
                                          project.activeTaskCount;

                                  return _buildProjectFolderCard(
                                    context: context,
                                    project: project,
                                    activeCount: activeCount,
                                    isDark: isDark,
                                    borderColor: borderColor,
                                  );
                                },
                                childCount: projects.length + 1,
                              ),
                            ),
                          ),
                          const SliverToBoxAdapter(
                            child: SizedBox(height: 60),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildProjectFolderCard({
    required BuildContext context,
    required Project project,
    required int activeCount,
    required bool isDark,
    required Color borderColor,
  }) {
    final cardBg = isDark ? const Color(0xFF141416) : Colors.white;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ProjectWorkspaceScreen(
                  project: project,
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      AppIcons.folder,
                      size: 18,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        project.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          color: isDark ? Colors.white : Colors.black,
                        ),
                      ),
                    ),
                    // Quick-delete icon (instant delete)
                    IconButton(
                      icon: Icon(
                        AppIcons.trash,
                        size: 15,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                      splashRadius: 16,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: 'Delete folder immediately',
                      onPressed: () => _deleteProject(project.id),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: activeCount > 0
                            ? (isDark
                                ? const Color(0xFF27272A)
                                : const Color(0xFFF4F4F5))
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        activeCount == 1 ? '1 active' : '$activeCount active',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: activeCount > 0
                              ? (isDark ? Colors.white70 : Colors.black87)
                              : (isDark ? Colors.white38 : Colors.black38),
                        ),
                      ),
                    ),
                    Icon(
                      AppIcons.arrowRight,
                      size: 14,
                      color: isDark ? Colors.white24 : Colors.black26,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
