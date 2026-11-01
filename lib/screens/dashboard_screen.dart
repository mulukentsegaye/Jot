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
  late Stream<List<Project>> _projectsStream;
  late Stream<List<TaskItem>> _tasksStream;

  @override
  void initState() {
    super.initState();
    _initStreams();
    _supabase.currentUserNotifier.addListener(_onAuthChanged);
  }

  void _initStreams() {
    _projectsStream = _supabase.streamProjects();
    _tasksStream = _supabase.streamAllTasks();
  }

  @override
  void dispose() {
    _supabase.currentUserNotifier.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (mounted) {
      setState(() {
        _initStreams();
      });
    }
  }

  Future<void> _createProject(String name) async {
    try {
      await _supabase.createProject(name);
    } catch (e) {
      if (mounted) {
        final cleanError = e.toString().replaceAll('Exception: ', '').trim();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to create project: $cleanError',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: const Color(0xFF18181B),
          ),
        );
      }
    }
  }

  Future<void> _deleteProject(String projectId) async {
    try {
      await _supabase.deleteProject(projectId);
    } catch (e) {
      if (mounted) {
        final cleanError = e.toString().replaceAll('Exception: ', '').trim();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to delete project: $cleanError',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: const Color(0xFF18181B),
          ),
        );
      }
    }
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
                  // Realtime Sync Status Indicator
                  ValueListenableBuilder<bool>(
                    valueListenable: _supabase.isLiveNotifier,
                    builder: (context, isLive, _) {
                      return Tooltip(
                        message: isLive ? 'Realtime sync active' : 'Local scratchpad mode',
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
                                      ? (isDark ? Colors.white : Colors.black)
                                      : (isDark
                                          ? const Color(0xFF71717A)
                                          : const Color(0xFFA1A1AA)),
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
                      final displayName = user?.displayName ?? 'User';
                      final email = user?.email ?? '';
                      final initial =
                          displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U';

                      return Tooltip(
                        message: isAuthenticated
                            ? (email.isNotEmpty && email != displayName
                                ? 'Account ($displayName • $email)'
                                : 'Account ($displayName)')
                            : 'Sign In / Account',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => showAuthOrProfileDialog(context),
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
                                        const BoxConstraints(maxWidth: 120),
                                    child: Text(
                                      displayName,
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
                key: ValueKey('projects-${_supabase.currentUser?.id ?? 'guest'}'),
                stream: _projectsStream,
                builder: (context, projectSnapshot) {
                  return StreamBuilder<List<TaskItem>>(
                    key: ValueKey('tasks-${_supabase.currentUser?.id ?? 'guest'}'),
                    stream: _tasksStream,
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
                                      key: const ValueKey('new_project_card'),
                                      onCreate: _createProject,
                                    );
                                  }

                                  final project = projects[index - 1];
                                  final activeCount =
                                      activeCounts[project.id] ??
                                          project.activeTaskCount;

                                  return _buildProjectFolderCard(
                                    key: ValueKey('project-${project.id}'),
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
    Key? key,
    required BuildContext context,
    required Project project,
    required int activeCount,
    required bool isDark,
    required Color borderColor,
  }) {
    final cardBg = isDark ? const Color(0xFF141416) : Colors.white;

    return Container(
      key: key,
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
