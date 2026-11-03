import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/app_icons.dart';
import '../models/project.dart';
import '../models/task_item.dart';
import '../services/supabase_service.dart';
import '../widgets/auth_dialog.dart';
import '../widgets/new_project_card.dart';
import '../widgets/profile_sidebar.dart';
import '../widgets/sync_button.dart';
import '../utils/error_helper.dart';
import 'project_workspace_screen.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback? onToggleTheme;

  const DashboardScreen({super.key, this.onToggleTheme});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Project "$name" created',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: const Color(0xFF18181B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final desc = ErrorHelper.describe(e, action: 'create project');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to create project: $desc',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: const Color(0xFF18181B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _renameProject(Project project) async {
    final controller = TextEditingController(text: project.name);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF141416) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7),
              width: 1,
            ),
          ),
          title: Text(
            'Rename Project',
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            style: GoogleFonts.inter(
              fontSize: 14,
              color: isDark ? Colors.white : Colors.black,
            ),
            decoration: InputDecoration(
              hintText: 'Project name...',
              hintStyle: GoogleFonts.inter(
                color: isDark ? Colors.white38 : Colors.black38,
              ),
              filled: true,
              fillColor: isDark
                  ? const Color(0xFF09090B)
                  : const Color(0xFFF4F4F5),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: isDark ? const Color(0xFF3F3F46) : const Color(0xFFD4D4D8),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: isDark ? Colors.white : Colors.black,
                  width: 1.5,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            onSubmitted: (val) {
              final trimmed = val.trim();
              if (trimmed.isNotEmpty) {
                Navigator.of(ctx).pop(trimmed);
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: Text(
                'Cancel',
                style: GoogleFonts.inter(
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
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
              onPressed: () {
                final text = controller.text.trim();
                if (text.isNotEmpty) {
                  Navigator.of(ctx).pop(text);
                }
              },
              child: Text(
                'Save',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (updated != null && updated.isNotEmpty && updated != project.name && mounted) {
      try {
        await _supabase.updateProject(projectId: project.id, newName: updated);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Project renamed to "$updated"',
                style: GoogleFonts.inter(),
              ),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          final desc = ErrorHelper.describe(e, action: 'rename project');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Failed to rename project: $desc',
                style: GoogleFonts.inter(color: Colors.white),
              ),
              backgroundColor: const Color(0xFF18181B),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _confirmDeleteProject(Project project) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF141416) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7),
              width: 1,
            ),
          ),
          title: Text(
            'Delete "${project.name}"?',
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            'Are you sure you want to delete this project and all its tasks? This action cannot be undone.',
            style: GoogleFonts.inter(
              fontSize: 13,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                'Cancel',
                style: GoogleFonts.inter(
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                'Delete',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await _deleteProject(project);
    }
  }

  Future<void> _deleteProject(Project project) async {
    try {
      await _supabase.deleteProject(project.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Project "${project.name}" deleted',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: const Color(0xFF18181B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final desc = ErrorHelper.describe(e, action: 'delete project');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to delete project: $desc',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: const Color(0xFF18181B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _toggleBookmark(Project project) async {
    final nextState = !project.isBookmarked;
    await _supabase.toggleProjectBookmark(project.id);
    if (mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nextState
                ? 'Bookmarked "${project.name}" (pinned to top)'
                : 'Removed bookmark for "${project.name}"',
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
    }
  }

  DateTime _getProjectEffectiveModified(
    Project project,
    List<TaskItem> allTasks,
  ) {
    DateTime latest = project.updatedAt;
    for (final task in allTasks) {
      if (task.projectId == project.id) {
        if (task.createdAt.isAfter(latest)) {
          latest = task.createdAt;
        }
      }
    }
    return latest;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final borderColor = isDark
        ? const Color(0xFF27272A) // Zinc 800
        : const Color(0xFFE4E4E7); // Zinc 200

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: theme.scaffoldBackgroundColor,
      endDrawer: ProfileSidebar(onToggleTheme: widget.onToggleTheme),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(60),
        child: Container(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            border: Border(
              bottom: BorderSide(color: borderColor, width: 1),
            ),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: MediaQuery.sizeOf(context).width < 400 ? 10 : 16,
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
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
                  const SizedBox(width: 8),
                  Text(
                    'TaDa',
                    style: GoogleFonts.inter(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),
                  if (MediaQuery.sizeOf(context).width > 480) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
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
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SyncButton(isDense: true),
                  if (widget.onToggleTheme != null) ...[
                    const SizedBox(width: 2),
                    IconButton(
                      icon: Icon(
                        isDark ? AppIcons.sun : AppIcons.moon,
                        size: 18,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                      tooltip: 'Toggle Theme',
                      splashRadius: 16,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                      onPressed: widget.onToggleTheme,
                    ),
                  ],
                  const SizedBox(width: 2),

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
                          borderRadius:
                              BorderRadius.circular(isAuthenticated ? 16 : 6),
                          onTap: () {
                            if (isAuthenticated) {
                              _scaffoldKey.currentState?.openEndDrawer();
                            } else {
                              showAuthOrProfileDialog(context);
                            }
                          },
                          child: isAuthenticated
                              ? Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isDark ? Colors.white : Colors.black,
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF3F3F46)
                                          : const Color(0xFFD4D4D8),
                                      width: 1.5,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    initial,
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? Colors.black
                                          : Colors.white,
                                    ),
                                  ),
                                )
                              : Container(
                                  height: 30,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.transparent,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: borderColor,
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        AppIcons.user,
                                        size: 15,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black87,
                                      ),
                                      if (MediaQuery.sizeOf(context).width > 380) ...[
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
                      final rawProjects = projectSnapshot.data ?? [];
                      final allTasks = taskSnapshot.data ?? [];

                      // Sort projects: bookmarked stay on top, then by most recently modified
                      final projects = List<Project>.from(rawProjects);
                      projects.sort((a, b) {
                        if (a.isBookmarked != b.isBookmarked) {
                          return a.isBookmarked ? -1 : 1;
                        }
                        final aMod = _getProjectEffectiveModified(a, allTasks);
                        final bMod = _getProjectEffectiveModified(b, allTasks);
                        final comp = bMod.compareTo(aMod);
                        if (comp != 0) return comp;
                        return b.createdAt.compareTo(a.createdAt);
                      });

                      // Calculate active count per project in realtime
                      final activeCounts = <String, int>{};
                      for (final task in allTasks) {
                        if (task.status.isActive) {
                          activeCounts[task.projectId] =
                              (activeCounts[task.projectId] ?? 0) + 1;
                        }
                      }

                      return RefreshIndicator(
                        onRefresh: () => _supabase.sync(isManual: true),
                        color: isDark ? Colors.white : Colors.black,
                        backgroundColor:
                            isDark ? const Color(0xFF1E1E22) : Colors.white,
                        child: CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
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
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Expanded(
                                      child: Column(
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
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      projects.length == 1
                                          ? '1 project'
                                          : '${projects.length} projects',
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

                                    return _buildProjectCard(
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
                        ),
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

  Widget _buildProjectCard({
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
                    // Bookmark quick toggle button
                    IconButton(
                      tooltip: project.isBookmarked
                          ? 'Unpin project'
                          : 'Bookmark (pin to top)',
                      icon: Icon(
                        project.isBookmarked
                            ? AppIcons.bookmark
                            : AppIcons.bookmarkOutline,
                        size: 18,
                        color: project.isBookmarked
                            ? const Color(0xFFF59E0B)
                            : (isDark ? Colors.white38 : Colors.black38),
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      splashRadius: 16,
                      onPressed: () => _toggleBookmark(project),
                    ),
                    const SizedBox(width: 2),
                    // Three-dot options menu (Open, Bookmark, Rename, Delete)
                    PopupMenuButton<String>(
                      tooltip: 'Project options',
                      icon: Icon(
                        AppIcons.moreVert,
                        size: 18,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      splashRadius: 16,
                      color: isDark ? const Color(0xFF18181B) : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(
                          color: isDark
                              ? const Color(0xFF27272A)
                              : const Color(0xFFE4E4E7),
                          width: 1,
                        ),
                      ),
                      onSelected: (value) {
                        switch (value) {
                          case 'open':
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ProjectWorkspaceScreen(
                                  project: project,
                                ),
                              ),
                            );
                            break;
                          case 'bookmark':
                            _toggleBookmark(project);
                            break;
                          case 'rename':
                            _renameProject(project);
                            break;
                          case 'delete':
                            _confirmDeleteProject(project);
                            break;
                        }
                      },
                      itemBuilder: (ctx) => [
                        PopupMenuItem<String>(
                          value: 'open',
                          height: 36,
                          child: Row(
                            children: [
                              Icon(
                                AppIcons.folder,
                                size: 15,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Open',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? Colors.white : Colors.black,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'bookmark',
                          height: 36,
                          child: Row(
                            children: [
                              Icon(
                                project.isBookmarked
                                    ? AppIcons.bookmark
                                    : AppIcons.bookmarkOutline,
                                size: 15,
                                color: project.isBookmarked
                                    ? const Color(0xFFF59E0B)
                                    : (isDark ? Colors.white70 : Colors.black87),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                project.isBookmarked
                                    ? 'Unpin from top'
                                    : 'Pin to top',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? Colors.white : Colors.black,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'rename',
                          height: 36,
                          child: Row(
                            children: [
                              Icon(
                                AppIcons.edit,
                                size: 15,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Rename',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? Colors.white : Colors.black,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuDivider(height: 1),
                        PopupMenuItem<String>(
                          value: 'delete',
                          height: 36,
                          child: Row(
                            children: [
                              const Icon(
                                AppIcons.trash,
                                size: 15,
                                color: Color(0xFFEF4444),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Delete',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFFEF4444),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (project.isBookmarked) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  AppIcons.bookmark,
                                  size: 10,
                                  color: Color(0xFFF59E0B),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'PINNED',
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.5,
                                    color: const Color(0xFFF59E0B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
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
                      ],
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
