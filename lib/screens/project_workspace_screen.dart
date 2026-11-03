import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants/app_icons.dart';
import '../models/project.dart';
import '../models/task_item.dart';
import '../services/supabase_service.dart';
import '../utils/error_helper.dart';
import '../utils/uuid.dart';
import '../widgets/task_tile.dart';

class ProjectWorkspaceScreen extends StatefulWidget {
  final Project project;

  const ProjectWorkspaceScreen({
    super.key,
    required this.project,
  });

  @override
  State<ProjectWorkspaceScreen> createState() => _ProjectWorkspaceScreenState();
}

class _ProjectWorkspaceScreenState extends State<ProjectWorkspaceScreen>
    with SingleTickerProviderStateMixin {
  final SupabaseService _supabase = SupabaseService.instance;
  final TextEditingController _quickAddController = TextEditingController();
  final FocusNode _quickAddFocusNode = FocusNode();

  late TabController _tabController;
  late Stream<List<TaskItem>> _tasksStream;

  // Track pending optimistic operations without mutation leaks
  final List<TaskItem> _pendingTasks = [];
  final Map<String, TaskStatus> _pendingStatusOverrides = {};
  final Set<String> _pendingDeletions = {};

  // Pending deletion timers for Undo functionality (4-second window)
  final Map<String, Timer> _pendingDeletionTimers = {};
  final Map<String, TaskItem> _deletedTaskCache = {};
  Timer? _undoSnackbarDismissTimer;

  bool _isSubmittingTask = false;

  bool get _isDesktopPlatform {
    if (kIsWeb) return true;
    return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _initStream();
    _supabase.currentUserNotifier.addListener(_onAuthChanged);

    // Auto-focus quick-add field on desktop for rapid-fire task entry
    if (_isDesktopPlatform) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _quickAddFocusNode.requestFocus();
      });
    }
  }

  void _initStream() {
    _tasksStream = _supabase.streamTasks(widget.project.id);
  }

  void _onAuthChanged() {
    if (mounted) {
      setState(() {
        _initStream();
      });
    }
  }

  @override
  void dispose() {
    _supabase.currentUserNotifier.removeListener(_onAuthChanged);
    _quickAddController.dispose();
    _quickAddFocusNode.dispose();
    _tabController.dispose();
    _undoSnackbarDismissTimer?.cancel();
    // Finalize any active deletion timers immediately on exit
    for (final timer in _pendingDeletionTimers.values) {
      timer.cancel();
    }
    for (final taskId in _deletedTaskCache.keys) {
      _supabase.deleteTask(taskId).catchError((_) {});
    }
    _pendingDeletionTimers.clear();
    _deletedTaskCache.clear();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Optimistic UI Handlers
  // ---------------------------------------------------------------------------

  void _onQuickAddSubmit(String value) {
    final text = value.trim();
    if (text.isEmpty || _isSubmittingTask) return;

    _isSubmittingTask = true;
    _quickAddController.clear();
    _quickAddFocusNode.requestFocus();

    final newId = generateUuid();
    final newTask = TaskItem(
      id: newId,
      projectId: widget.project.id,
      content: text,
      status: TaskStatus.idea,
      createdAt: DateTime.now(),
    );

    setState(() {
      _pendingTasks.insert(0, newTask);
    });

    _supabase
        .createTask(
      id: newId,
      projectId: widget.project.id,
      content: text,
      status: TaskStatus.idea,
    )
        .then((savedTask) {
      if (mounted) {
        if (savedTask.id != newId) {
          setState(() {
            _pendingTasks.removeWhere((t) => t.id == newId);
            _pendingTasks.insert(0, savedTask);
          });
        }
      }
    }).catchError((error) {
      if (mounted) {
        setState(() {
          _pendingTasks.removeWhere((t) => t.id == newId);
        });
        final desc = ErrorHelper.describe(error, action: 'add idea');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to add idea: $desc',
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
    }).whenComplete(() {
      _isSubmittingTask = false;
    });
  }

  void _advanceTask(TaskItem task) {
    final nextStatus = task.status.next;
    if (task.status == nextStatus) return;

    setState(() {
      _pendingStatusOverrides[task.id] = nextStatus;
    });

    _supabase
        .updateTaskStatus(taskId: task.id, newStatus: nextStatus)
        .catchError((error) {
      if (mounted) {
        setState(() {
          _pendingStatusOverrides.remove(task.id);
        });
        final desc = ErrorHelper.describe(error, action: 'update task');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to update task: $desc',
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
    });
  }

  void _finishTask(TaskItem task) {
    // Instant jump: if idea or working_on -> jump directly to done; if done -> tested
    final targetStatus = (task.status == TaskStatus.done)
        ? TaskStatus.tested
        : TaskStatus.done;

    setState(() {
      _pendingStatusOverrides[task.id] = targetStatus;
    });

    _supabase
        .updateTaskStatus(taskId: task.id, newStatus: targetStatus)
        .catchError((error) {
      if (mounted) {
        setState(() {
          _pendingStatusOverrides.remove(task.id);
        });
        final desc = ErrorHelper.describe(error, action: 'complete task');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to complete task: $desc',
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
    });
  }

  void _deleteTask(TaskItem task) {
    // If there is an existing pending deletion timer for this task, cancel it
    _pendingDeletionTimers[task.id]?.cancel();
    _deletedTaskCache[task.id] = task;

    setState(() {
      _pendingDeletions.add(task.id);
      _pendingTasks.removeWhere((t) => t.id == task.id);
    });

    final taskSnippet = task.content.length > 28
        ? '${task.content.substring(0, 28)}...'
        : task.content;

    // Show floating SnackBar with UNDO action for 4 seconds
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    _undoSnackbarDismissTimer?.cancel();

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Deleted "$taskSnippet"',
          style: GoogleFonts.inter(color: Colors.white, fontSize: 13),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        showCloseIcon: true,
        closeIconColor: Colors.white60,
        action: SnackBarAction(
          label: 'UNDO',
          textColor: Colors.white,
          onPressed: () => _undoDeleteTask(task.id),
        ),
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF18181B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: Color(0xFF3F3F46), width: 1),
        ),
      ),
    );

    // Explicit dismiss timer ensures SnackBar always auto-dismisses after 4 seconds
    // even on platforms or assistive setups (Windows, TalkBack) where SnackBarAction
    // causes Flutter to persist snackbars indefinitely.
    _undoSnackbarDismissTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        messenger.hideCurrentSnackBar();
      }
    });

    // Schedule actual persistent database delete after 4-second undo grace period
    _pendingDeletionTimers[task.id] = Timer(const Duration(seconds: 4), () {
      _finalizeTaskDeletion(task.id);
    });
  }

  void _undoDeleteTask(String taskId) {
    // Cancel timers and dismiss the undo snackbar immediately
    _undoSnackbarDismissTimer?.cancel();
    _pendingDeletionTimers.remove(taskId)?.cancel();
    final restoredTask = _deletedTaskCache.remove(taskId);

    if (restoredTask != null) {
      setState(() {
        _pendingDeletions.remove(taskId);
        if (!_pendingTasks.any((t) => t.id == taskId)) {
          _pendingTasks.insert(0, restoredTask);
        }
      });

      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Task restored',
            style: GoogleFonts.inter(color: Colors.white, fontSize: 13),
          ),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF18181B),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: Color(0xFF3F3F46), width: 1),
          ),
        ),
      );
    }
  }

  void _finalizeTaskDeletion(String taskId) {
    _pendingDeletionTimers.remove(taskId);
    _deletedTaskCache.remove(taskId);

    _supabase.deleteTask(taskId).catchError((error) {
      if (mounted) {
        setState(() {
          _pendingDeletions.remove(taskId);
        });
        final desc = ErrorHelper.describe(error, action: 'delete task');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to delete task: $desc',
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
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final borderColor = isDark
        ? const Color(0xFF27272A) // Zinc 800
        : const Color(0xFFE4E4E7); // Zinc 200

    return StreamBuilder<List<TaskItem>>(
      stream: _tasksStream,
      builder: (context, snapshot) {
        final serverTasks = snapshot.data ?? [];

        // Build deduplicated task map:
        final Map<String, TaskItem> mergedMap = {};

        // 1. Process server tasks
        for (final t in serverTasks) {
          // If server already contains our pending task, clear it from pending
          _pendingTasks.removeWhere((p) => p.id == t.id);

          // If server status caught up with local override, clear override
          if (_pendingStatusOverrides[t.id] == t.status) {
            _pendingStatusOverrides.remove(t.id);
          }

          // If user deleted this task locally, skip it
          if (_pendingDeletions.contains(t.id)) {
            continue;
          }

          // Apply local status override if pending
          if (_pendingStatusOverrides.containsKey(t.id)) {
            mergedMap[t.id] = t.copyWith(status: _pendingStatusOverrides[t.id]!);
          } else {
            mergedMap[t.id] = t;
          }
        }

        // 2. Add local pending tasks that haven't arrived from server yet
        for (final pending in _pendingTasks) {
          if (!mergedMap.containsKey(pending.id) && !_pendingDeletions.contains(pending.id)) {
            final effectiveStatus = _pendingStatusOverrides[pending.id] ?? pending.status;
            mergedMap[pending.id] = pending.copyWith(status: effectiveStatus);
          }
        }

        // Clean up pending deletions that are no longer on server
        _pendingDeletions.removeWhere((delId) => !serverTasks.any((t) => t.id == delId));

        final allTasks = mergedMap.values.toList();
        // Consistently sort newest first (most recently added tasks at the top)
        allTasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));

        final ideaTasks = allTasks
            .where((t) => t.status == TaskStatus.idea)
            .toList();
        final workingTasks = allTasks
            .where((t) => t.status == TaskStatus.workingOn)
            .toList();
        final doneTasks = allTasks
            .where((t) => t.status == TaskStatus.done)
            .toList();
        final testedTasks = allTasks
            .where((t) => t.status == TaskStatus.tested)
            .toList();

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
              child: SafeArea(
                bottom: false,
                child: SizedBox(
                  height: 60,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        IconButton(
                          icon: Icon(
                            AppIcons.arrowLeft,
                            size: 20,
                            color: isDark ? Colors.white : Colors.black,
                          ),
                          tooltip: 'Back to projects',
                          splashRadius: 20,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  widget.project.name,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                  style: GoogleFonts.inter(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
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
                                ),
                                child: Text(
                                  '${allTasks.where((t) => t.status.isActive).length} active',
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 11,
                                    color: isDark ? Colors.white70 : Colors.black87,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        StreamBuilder<List<Project>>(
                          stream: _supabase.streamProjects(),
                          builder: (context, projSnapshot) {
                            final liveProj = projSnapshot.data?.firstWhere(
                                  (p) => p.id == widget.project.id,
                                  orElse: () => widget.project,
                                ) ??
                                widget.project;
                            final isPinned = liveProj.isBookmarked;

                            return IconButton(
                              tooltip: isPinned
                                  ? 'Unpin project'
                                  : 'Bookmark (pin to top)',
                              icon: Icon(
                                isPinned
                                    ? AppIcons.bookmark
                                    : AppIcons.bookmarkOutline,
                                size: 20,
                                color: isPinned
                                    ? const Color(0xFFF59E0B)
                                    : (isDark ? Colors.white54 : Colors.black54),
                              ),
                              splashRadius: 18,
                              onPressed: () => _supabase
                                  .toggleProjectBookmark(widget.project.id),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isWideDesktop = constraints.maxWidth >= 950;

              return Column(
                children: [
                  // Persistent Quick-Add Bar
                  _buildQuickAddBar(isDark: isDark, borderColor: borderColor),

                  // Workspace content: Adaptive Split-Column on wide screens, Tabs on mobile
                  Expanded(
                    child: isWideDesktop
                        ? _buildDesktopColumns(
                            ideaTasks: ideaTasks,
                            workingTasks: workingTasks,
                            doneTasks: doneTasks,
                            testedTasks: testedTasks,
                            isDark: isDark,
                            borderColor: borderColor,
                          )
                        : _buildMobileTabs(
                            ideaTasks: ideaTasks,
                            workingTasks: workingTasks,
                            doneTasks: doneTasks,
                            testedTasks: testedTasks,
                            isDark: isDark,
                            borderColor: borderColor,
                          ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Persistent Quick-Add Bar
  // ---------------------------------------------------------------------------

  Widget _buildQuickAddBar({
    required bool isDark,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF121214) : const Color(0xFFFAFAFA),
        border: Border(bottom: BorderSide(color: borderColor, width: 1)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Row(
            children: [
              Icon(
                AppIcons.plus,
                size: 18,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _quickAddController,
                  focusNode: _quickAddFocusNode,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: isDark ? Colors.white : Colors.black,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Add a task...',
                    hintStyle: GoogleFonts.inter(
                      fontSize: 13,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    enabledBorder: InputBorder.none,
                  ),
                  textInputAction: TextInputAction.done,
                  onSubmitted: _onQuickAddSubmit,
                ),
              ),
              if (_quickAddController.text.isNotEmpty)
                IconButton(
                  icon: const Icon(AppIcons.close, size: 16),
                  splashRadius: 16,
                  onPressed: () {
                    _quickAddController.clear();
                    setState(() {});
                  },
                ),
              Tooltip(
                message: 'Add task',
                child: InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () => _onQuickAddSubmit(_quickAddController.text),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF27272A)
                          : const Color(0xFFE4E4E7),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Icon(
                      Icons.arrow_upward_rounded,
                      size: 16,
                      color: isDark ? Colors.white70 : Colors.black87,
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

  // ---------------------------------------------------------------------------
  // Desktop 4-Column Split View (Linear / Raycast Style)
  // ---------------------------------------------------------------------------

  Widget _buildDesktopColumns({
    required List<TaskItem> ideaTasks,
    required List<TaskItem> workingTasks,
    required List<TaskItem> doneTasks,
    required List<TaskItem> testedTasks,
    required bool isDark,
    required Color borderColor,
  }) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1400),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildColumnSection(
                title: 'Idea',
                tasks: ideaTasks,
                status: TaskStatus.idea,
                isDark: isDark,
                borderColor: borderColor,
              ),
            ),
            VerticalDivider(width: 1, thickness: 1, color: borderColor),
            Expanded(
              child: _buildColumnSection(
                title: 'Working On',
                tasks: workingTasks,
                status: TaskStatus.workingOn,
                isDark: isDark,
                borderColor: borderColor,
              ),
            ),
            VerticalDivider(width: 1, thickness: 1, color: borderColor),
            Expanded(
              child: _buildColumnSection(
                title: 'Done',
                tasks: doneTasks,
                status: TaskStatus.done,
                isDark: isDark,
                borderColor: borderColor,
              ),
            ),
            VerticalDivider(width: 1, thickness: 1, color: borderColor),
            Expanded(
              child: _buildColumnSection(
                title: 'Tested',
                tasks: testedTasks,
                status: TaskStatus.tested,
                isDark: isDark,
                borderColor: borderColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildColumnSection({
    required String title,
    required List<TaskItem> tasks,
    required TaskStatus status,
    required bool isDark,
    required Color borderColor,
  }) {
    return Column(
      children: [
        // Column Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: borderColor, width: 1)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF27272A)
                      : const Color(0xFFF4F4F5),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${tasks.length}',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ),
            ],
          ),
        ),
        // Task List
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _supabase.sync(isManual: true),
            color: isDark ? Colors.white : Colors.black,
            backgroundColor: isDark ? const Color(0xFF1E1E22) : Colors.white,
            child: tasks.isEmpty
                ? LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: ConstrainedBox(
                        constraints:
                            BoxConstraints(minHeight: constraints.maxHeight),
                        child: _buildEmptyState(title: title, isDark: isDark),
                      ),
                    ),
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(12),
                    itemCount: tasks.length,
                    itemBuilder: (context, index) {
                      final task = tasks[index];
                      return TaskTile(
                        task: task,
                        onAdvance: _advanceTask,
                        onFinish: _finishTask,
                        onDelete: _deleteTask,
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Mobile / Narrow View (Bespoke Segmented Capsule Tabs with TabBarView)
  // ---------------------------------------------------------------------------

  Widget _buildMobileTabs({
    required List<TaskItem> ideaTasks,
    required List<TaskItem> workingTasks,
    required List<TaskItem> doneTasks,
    required List<TaskItem> testedTasks,
    required bool isDark,
    required Color borderColor,
  }) {
    return Column(
      children: [
        // Tactile Segmented Pill Track
        Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          padding: const EdgeInsets.all(3.5),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131316) : const Color(0xFFF1F1F4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.zero,
            labelPadding: const EdgeInsets.symmetric(horizontal: 3),
            splashFactory: NoSplash.splashFactory,
            overlayColor: WidgetStateProperty.all(Colors.transparent),
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.tab,
            indicator: BoxDecoration(
              color: isDark ? const Color(0xFF242429) : Colors.white,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF38383E)
                    : const Color(0xFFE2E2E6),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
                  blurRadius: 5,
                  offset: const Offset(0, 1.5),
                ),
              ],
            ),
            onTap: (_) => HapticFeedback.selectionClick(),
            tabs: [
              _buildTabItem(
                index: 0,
                label: 'Idea',
                count: ideaTasks.length,
                dotColor: const Color(0xFF818CF8), // Indigo
                isDark: isDark,
              ),
              _buildTabItem(
                index: 1,
                label: 'Working',
                count: workingTasks.length,
                dotColor: const Color(0xFFF59E0B), // Amber
                isDark: isDark,
              ),
              _buildTabItem(
                index: 2,
                label: 'Done',
                count: doneTasks.length,
                dotColor: const Color(0xFF10B981), // Emerald
                isDark: isDark,
              ),
              _buildTabItem(
                index: 3,
                label: 'Tested',
                count: testedTasks.length,
                dotColor: const Color(0xFF38BDF8), // Sky
                isDark: isDark,
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildTaskList(tasks: ideaTasks, title: 'Idea', isDark: isDark),
              _buildTaskList(
                tasks: workingTasks,
                title: 'Working',
                isDark: isDark,
              ),
              _buildTaskList(tasks: doneTasks, title: 'Done', isDark: isDark),
              _buildTaskList(
                tasks: testedTasks,
                title: 'Tested',
                isDark: isDark,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTabItem({
    required int index,
    required String label,
    required int count,
    required Color dotColor,
    required bool isDark,
  }) {
    return Tab(
      height: 36,
      child: AnimatedBuilder(
        animation: _tabController.animation ?? _tabController,
        builder: (context, _) {
          final currentPos = _tabController.animation?.value ??
              _tabController.index.toDouble();
          final distance = (currentPos - index).abs();
          final isSelected = distance < 0.5;
          final activeFactor = (1.0 - distance).clamp(0.0, 1.0);

          final textColor = isDark
              ? Color.lerp(
                  const Color(0xFFA1A1AA),
                  Colors.white,
                  activeFactor,
                )!
              : Color.lerp(
                  const Color(0xFF71717A),
                  Colors.black,
                  activeFactor,
                )!;

          final badgeBg = count > 0
              ? (isDark
                  ? Color.lerp(
                      const Color(0xFF1E1E22),
                      const Color(0xFF323238),
                      activeFactor,
                    )!
                  : Color.lerp(
                      const Color(0xFFE4E4E7),
                      const Color(0xFFD4D4D8),
                      activeFactor,
                    )!)
              : Colors.transparent;

          final badgeTextColor = count > 0
              ? (isDark
                  ? Color.lerp(
                      const Color(0xFFD4D4D8),
                      Colors.white,
                      activeFactor,
                    )!
                  : Color.lerp(
                      const Color(0xFF52525B),
                      Colors.black,
                      activeFactor,
                    )!)
              : (isDark ? Colors.white30 : Colors.black26);

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Minimal glowing status dot
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dotColor.withValues(
                      alpha: isSelected ? 1.0 : (isDark ? 0.45 : 0.4),
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: dotColor.withValues(alpha: 0.55),
                              blurRadius: 4,
                              spreadRadius: 0.5,
                            ),
                          ]
                        : null,
                  ),
                ),
                const SizedBox(width: 7),

                // Label
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight:
                        isSelected ? FontWeight.w600 : FontWeight.w500,
                    letterSpacing: -0.2,
                    color: textColor,
                  ),
                ),
                const SizedBox(width: 6),

                // Micro count capsule
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(10),
                    border: count > 0
                        ? Border.all(
                            color: isDark
                                ? const Color(0xFF3F3F46)
                                    .withValues(alpha: activeFactor)
                                : const Color(0xFFD4D4D8)
                                    .withValues(alpha: activeFactor),
                            width: 1,
                          )
                        : null,
                  ),
                  child: Text(
                    '$count',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 10,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: badgeTextColor,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTaskList({
    required List<TaskItem> tasks,
    required String title,
    required bool isDark,
  }) {
    return RefreshIndicator(
      onRefresh: () => _supabase.sync(isManual: true),
      color: isDark ? Colors.white : Colors.black,
      backgroundColor: isDark ? const Color(0xFF1E1E22) : Colors.white,
      child: tasks.isEmpty
          ? LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: _buildEmptyState(title: title, isDark: isDark),
                ),
              ),
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              itemCount: tasks.length,
              itemBuilder: (context, index) {
                final task = tasks[index];
                return TaskTile(
                  task: task,
                  onAdvance: _advanceTask,
                  onFinish: _finishTask,
                  onDelete: _deleteTask,
                );
              },
            ),
    );
  }

  Widget _buildEmptyState({required String title, required bool isDark}) {
    String subtitle;
    IconData icon;
    switch (title) {
      case 'Idea':
        subtitle = 'Quick-capture ideas with the input bar above';
        icon = AppIcons.inbox;
        break;
      case 'Working On':
      case 'Working':
        subtitle = 'Swipe right on an idea or tap to start working';
        icon = Icons.bolt_rounded;
        break;
      case 'Done':
        subtitle = 'Completed items land here before testing';
        icon = AppIcons.check;
        break;
      case 'Tested':
        subtitle = 'Verified items ready to be cleared or archived';
        icon = Icons.verified_outlined;
        break;
      default:
        subtitle = 'No $title tasks';
        icon = AppIcons.inbox;
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF18181B)
                    : const Color(0xFFF4F4F5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF27272A)
                      : const Color(0xFFE4E4E7),
                  width: 1,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                icon,
                size: 20,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'No $title tasks',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: isDark ? Colors.white38 : Colors.black45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
