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

enum WorkspaceTabType {
  overview,
  idea,
  todo,
  inProgress,
  testing,
  done,
}

class _WorkspaceTabDef {
  final WorkspaceTabType type;
  final String label;
  final Color dotColor;

  const _WorkspaceTabDef({
    required this.type,
    required this.label,
    required this.dotColor,
  });
}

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
    with TickerProviderStateMixin {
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

  List<_WorkspaceTabDef> _getActiveTabs(WorkflowSettings settings) {
    final tabs = <_WorkspaceTabDef>[];
    if (settings.enableOverview) {
      tabs.add(const _WorkspaceTabDef(
        type: WorkspaceTabType.overview,
        label: 'Overview',
        dotColor: Color(0xFF8B5CF6),
      ));
    }
    if (settings.enableIdea) {
      tabs.add(const _WorkspaceTabDef(
        type: WorkspaceTabType.idea,
        label: 'Idea',
        dotColor: Color(0xFF818CF8),
      ));
    }
    tabs.add(const _WorkspaceTabDef(
      type: WorkspaceTabType.todo,
      label: 'Todo',
      dotColor: Color(0xFF38BDF8),
    ));
    tabs.add(const _WorkspaceTabDef(
      type: WorkspaceTabType.inProgress,
      label: 'In Progress',
      dotColor: Color(0xFFF59E0B),
    ));
    if (settings.enableTesting) {
      tabs.add(const _WorkspaceTabDef(
        type: WorkspaceTabType.testing,
        label: 'Testing',
        dotColor: Color(0xFFEC4899),
      ));
    }
    tabs.add(const _WorkspaceTabDef(
      type: WorkspaceTabType.done,
      label: 'Done',
      dotColor: Color(0xFF10B981),
    ));
    return tabs;
  }

  @override
  void initState() {
    super.initState();
    final settings = _supabase.workflowSettingsNotifier.value;
    final tabs = _getActiveTabs(settings);
    _tabController = TabController(length: tabs.length, vsync: this);
    _tabController.addListener(_onTabSelectionChanged);
    _initStream();
    _supabase.currentUserNotifier.addListener(_onAuthChanged);
    _supabase.workflowSettingsNotifier.addListener(_onWorkflowSettingsChanged);

    // Auto-focus quick-add field on desktop for rapid-fire task entry
    if (_isDesktopPlatform) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _quickAddFocusNode.requestFocus();
      });
    }
  }

  void _onTabSelectionChanged() {
    if (mounted) setState(() {});
  }

  void _onWorkflowSettingsChanged() {
    final settings = _supabase.workflowSettingsNotifier.value;
    final tabs = _getActiveTabs(settings);
    if (tabs.length != _tabController.length) {
      final oldIndex = _tabController.index;
      _tabController.removeListener(_onTabSelectionChanged);
      _tabController.dispose();
      _tabController = TabController(
        length: tabs.length,
        vsync: this,
        initialIndex: oldIndex.clamp(0, tabs.length - 1),
      );
      _tabController.addListener(_onTabSelectionChanged);
    }
    if (mounted) setState(() {});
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
    _supabase.workflowSettingsNotifier.removeListener(_onWorkflowSettingsChanged);
    _quickAddController.dispose();
    _quickAddFocusNode.dispose();
    _tabController.removeListener(_onTabSelectionChanged);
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

    final settings = _supabase.workflowSettingsNotifier.value;
    final initialStatus = settings.enableIdea ? TaskStatus.idea : TaskStatus.todo;

    final newId = generateUuid();
    final newTask = TaskItem(
      id: newId,
      projectId: widget.project.id,
      content: text,
      status: initialStatus,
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
      status: initialStatus,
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
        final desc = ErrorHelper.describe(error, action: 'add task');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to add task: $desc',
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
    final settings = _supabase.workflowSettingsNotifier.value;
    final nextStatus = task.status.nextWith(hasTesting: settings.enableTesting);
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
    const targetStatus = TaskStatus.done;
    if (task.status == targetStatus) return;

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
    _pendingDeletionTimers[task.id]?.cancel();
    _deletedTaskCache[task.id] = task;

    setState(() {
      _pendingDeletions.add(task.id);
      _pendingTasks.removeWhere((t) => t.id == task.id);
    });

    final taskSnippet = task.content.length > 28
        ? '${task.content.substring(0, 28)}...'
        : task.content;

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

    _undoSnackbarDismissTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        messenger.hideCurrentSnackBar();
      }
    });

    _pendingDeletionTimers[task.id] = Timer(const Duration(seconds: 4), () {
      _finalizeTaskDeletion(task.id);
    });
  }

  void _undoDeleteTask(String taskId) {
    _undoSnackbarDismissTimer?.cancel();
    _pendingDeletionTimers.remove(taskId)?.cancel();
    final restoredTask = _deletedTaskCache.remove(taskId);

    if (restoredTask != null && mounted) {
      setState(() {
        _pendingDeletions.remove(taskId);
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

  void _navigateToTab(WorkspaceTabType type) {
    final settings = _supabase.workflowSettingsNotifier.value;
    final tabs = _getActiveTabs(settings);
    final idx = tabs.indexWhere((t) => t.type == type);
    if (idx != -1 && idx < _tabController.length) {
      _tabController.animateTo(idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);

    return StreamBuilder<List<TaskItem>>(
      stream: _tasksStream,
      builder: (context, snapshot) {
        final serverTasks = snapshot.data ?? [];

        final Map<String, TaskItem> mergedMap = {};
        for (final t in serverTasks) {
          if (!_pendingDeletions.contains(t.id)) {
            final effectiveStatus = _pendingStatusOverrides[t.id] ?? t.status;
            mergedMap[t.id] = t.copyWith(status: effectiveStatus);
          }
        }

        for (final pending in _pendingTasks) {
          if (!_pendingDeletions.contains(pending.id)) {
            final effectiveStatus =
                _pendingStatusOverrides[pending.id] ?? pending.status;
            mergedMap[pending.id] = pending.copyWith(status: effectiveStatus);
          }
        }

        _pendingDeletions.removeWhere(
            (delId) => !serverTasks.any((t) => t.id == delId));

        final allTasks = mergedMap.values.toList();
        allTasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));

        final ideaTasks =
            allTasks.where((t) => t.status == TaskStatus.idea).toList();
        final todoTasks =
            allTasks.where((t) => t.status == TaskStatus.todo).toList();
        final workingTasks =
            allTasks.where((t) => t.status == TaskStatus.workingOn).toList();
        final testedTasks =
            allTasks.where((t) => t.status == TaskStatus.tested).toList();
        final doneTasks =
            allTasks.where((t) => t.status == TaskStatus.done).toList();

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
                                    color:
                                        isDark ? Colors.white70 : Colors.black87,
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
                                    : (isDark
                                        ? Colors.white54
                                        : Colors.black54),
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
          body: ValueListenableBuilder<WorkflowSettings>(
            valueListenable: _supabase.workflowSettingsNotifier,
            builder: (context, settings, _) {
              final activeTabs = _getActiveTabs(settings);
              final currentTab = activeTabs.isNotEmpty &&
                      _tabController.index < activeTabs.length
                  ? activeTabs[_tabController.index].type
                  : WorkspaceTabType.overview;

              return LayoutBuilder(
                builder: (context, constraints) {
                  final isWideDesktop = constraints.maxWidth >= 950;

                  return Column(
                    children: [
                      // Persistent Quick-Add Bar
                      _buildQuickAddBar(isDark: isDark, borderColor: borderColor),

                      // Tactile Segmented Pill Track (TabBar)
                      _buildTabBarTrack(
                        activeTabs: activeTabs,
                        ideaTasks: ideaTasks,
                        todoTasks: todoTasks,
                        workingTasks: workingTasks,
                        testedTasks: testedTasks,
                        doneTasks: doneTasks,
                        allTasks: allTasks,
                        isDark: isDark,
                        borderColor: borderColor,
                      ),

                      // Workspace Content:
                      // If Overview is active tab -> show Overview View
                      // Otherwise: on wide desktop -> Desktop Columns; on mobile -> TabBarView
                      Expanded(
                        child: currentTab == WorkspaceTabType.overview
                            ? _buildOverviewView(
                                allTasks: allTasks,
                                ideaTasks: ideaTasks,
                                todoTasks: todoTasks,
                                workingTasks: workingTasks,
                                testedTasks: testedTasks,
                                doneTasks: doneTasks,
                                settings: settings,
                                isDark: isDark,
                                borderColor: borderColor,
                              )
                            : (isWideDesktop
                                ? _buildDesktopColumns(
                                    ideaTasks: ideaTasks,
                                    todoTasks: todoTasks,
                                    workingTasks: workingTasks,
                                    testedTasks: testedTasks,
                                    doneTasks: doneTasks,
                                    settings: settings,
                                    isDark: isDark,
                                    borderColor: borderColor,
                                  )
                                : TabBarView(
                                    controller: _tabController,
                                    children: activeTabs.map((tabDef) {
                                      switch (tabDef.type) {
                                        case WorkspaceTabType.overview:
                                          return _buildOverviewView(
                                            allTasks: allTasks,
                                            ideaTasks: ideaTasks,
                                            todoTasks: todoTasks,
                                            workingTasks: workingTasks,
                                            testedTasks: testedTasks,
                                            doneTasks: doneTasks,
                                            settings: settings,
                                            isDark: isDark,
                                            borderColor: borderColor,
                                          );
                                        case WorkspaceTabType.idea:
                                          return _buildTaskList(
                                            tasks: ideaTasks,
                                            title: 'Idea',
                                            isDark: isDark,
                                            hasTesting: settings.enableTesting,
                                          );
                                        case WorkspaceTabType.todo:
                                          return _buildTaskList(
                                            tasks: todoTasks,
                                            title: 'Todo',
                                            isDark: isDark,
                                            hasTesting: settings.enableTesting,
                                          );
                                        case WorkspaceTabType.inProgress:
                                          return _buildTaskList(
                                            tasks: workingTasks,
                                            title: 'In Progress',
                                            isDark: isDark,
                                            hasTesting: settings.enableTesting,
                                          );
                                        case WorkspaceTabType.testing:
                                          return _buildTaskList(
                                            tasks: testedTasks,
                                            title: 'Testing',
                                            isDark: isDark,
                                            hasTesting: settings.enableTesting,
                                          );
                                        case WorkspaceTabType.done:
                                          return _buildTaskList(
                                            tasks: doneTasks,
                                            title: 'Done',
                                            isDark: isDark,
                                            hasTesting: settings.enableTesting,
                                          );
                                      }
                                    }).toList(),
                                  )),
                      ),
                    ],
                  );
                },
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
  // Segmented Pill TabBar Track
  // ---------------------------------------------------------------------------

  Widget _buildTabBarTrack({
    required List<_WorkspaceTabDef> activeTabs,
    required List<TaskItem> ideaTasks,
    required List<TaskItem> todoTasks,
    required List<TaskItem> workingTasks,
    required List<TaskItem> testedTasks,
    required List<TaskItem> doneTasks,
    required List<TaskItem> allTasks,
    required bool isDark,
    required Color borderColor,
  }) {
    return Container(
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
        tabs: activeTabs.asMap().entries.map((entry) {
          final index = entry.key;
          final tabDef = entry.value;
          int count;
          switch (tabDef.type) {
            case WorkspaceTabType.overview:
              count = allTasks.length;
              break;
            case WorkspaceTabType.idea:
              count = ideaTasks.length;
              break;
            case WorkspaceTabType.todo:
              count = todoTasks.length;
              break;
            case WorkspaceTabType.inProgress:
              count = workingTasks.length;
              break;
            case WorkspaceTabType.testing:
              count = testedTasks.length;
              break;
            case WorkspaceTabType.done:
              count = doneTasks.length;
              break;
          }
          return _buildTabItem(
            index: index,
            label: tabDef.label,
            count: count,
            dotColor: tabDef.dotColor,
            isDark: isDark,
          );
        }).toList(),
      ),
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

  // ---------------------------------------------------------------------------
  // Project Overview Dashboard View
  // ---------------------------------------------------------------------------

  Widget _buildOverviewView({
    required List<TaskItem> allTasks,
    required List<TaskItem> ideaTasks,
    required List<TaskItem> todoTasks,
    required List<TaskItem> workingTasks,
    required List<TaskItem> testedTasks,
    required List<TaskItem> doneTasks,
    required WorkflowSettings settings,
    required bool isDark,
    required Color borderColor,
  }) {
    final totalCount = allTasks.length;
    final doneCount = doneTasks.length;
    final activeCount = allTasks.where((t) => t.status.isActive).length;
    final percent = totalCount > 0 ? (doneCount / totalCount) : 0.0;
    final percentFormatted = (percent * 100).round();

    final cardBg = isDark ? const Color(0xFF141416) : Colors.white;
    final statCardBg =
        isDark ? const Color(0xFF18181B) : const Color(0xFFF8FAFC);
    final innerBg = isDark ? const Color(0xFF1E1E22) : const Color(0xFFF1F5F9);

    return RefreshIndicator(
      onRefresh: () => _supabase.sync(isManual: true),
      color: isDark ? Colors.white : Colors.black,
      backgroundColor: isDark ? const Color(0xFF1E1E22) : Colors.white,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          // 1. Progress Banner Card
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Project Health & Progress',
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              color: isDark ? Colors.white : Colors.black,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            totalCount == 0
                                ? 'No tasks created yet'
                                : '$doneCount of $totalCount tasks completed',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E293B)
                            : const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.3)
                              : const Color(0xFF10B981).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        '$percentFormatted%',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF059669),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: totalCount == 0 ? 0.0 : percent,
                    minHeight: 8,
                    backgroundColor: innerBg,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isDark
                          ? const Color(0xFF10B981)
                          : const Color(0xFF059669),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _buildMetricPill(
                      label: '$activeCount Active',
                      color: const Color(0xFFF59E0B),
                      innerBg: innerBg,
                      borderColor: borderColor,
                      isDark: isDark,
                    ),
                    _buildMetricPill(
                      label: '$doneCount Completed',
                      color: const Color(0xFF10B981),
                      innerBg: innerBg,
                      borderColor: borderColor,
                      isDark: isDark,
                    ),
                    _buildMetricPill(
                      label: '$totalCount Total',
                      color: isDark ? Colors.white70 : Colors.black87,
                      innerBg: innerBg,
                      borderColor: borderColor,
                      isDark: isDark,
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 2. Stage Breakdown Metrics
          Text(
            'PIPELINE STAGES',
            style: GoogleFonts.jetBrainsMono(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ),
          const SizedBox(height: 8),

          LayoutBuilder(
            builder: (context, box) {
              final isWide = box.maxWidth >= 600;
              final cardWidth = isWide ? (box.maxWidth - 12) / 2 : box.maxWidth;

              return Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  if (settings.enableIdea)
                    _buildStageCard(
                      title: 'Idea',
                      subtitle: 'Backlog & capture',
                      count: ideaTasks.length,
                      dotColor: const Color(0xFF818CF8),
                      width: cardWidth,
                      statCardBg: statCardBg,
                      borderColor: borderColor,
                      isDark: isDark,
                      onTap: () => _navigateToTab(WorkspaceTabType.idea),
                    ),
                  _buildStageCard(
                    title: 'Todo',
                    subtitle: 'Ready to work on',
                    count: todoTasks.length,
                    dotColor: const Color(0xFF38BDF8),
                    width: cardWidth,
                    statCardBg: statCardBg,
                    borderColor: borderColor,
                    isDark: isDark,
                    onTap: () => _navigateToTab(WorkspaceTabType.todo),
                  ),
                  _buildStageCard(
                    title: 'In Progress',
                    subtitle: 'Currently working on',
                    count: workingTasks.length,
                    dotColor: const Color(0xFFF59E0B),
                    width: cardWidth,
                    statCardBg: statCardBg,
                    borderColor: borderColor,
                    isDark: isDark,
                    onTap: () => _navigateToTab(WorkspaceTabType.inProgress),
                  ),
                  if (settings.enableTesting)
                    _buildStageCard(
                      title: 'Testing',
                      subtitle: 'Quality verification',
                      count: testedTasks.length,
                      dotColor: const Color(0xFFEC4899),
                      width: cardWidth,
                      statCardBg: statCardBg,
                      borderColor: borderColor,
                      isDark: isDark,
                      onTap: () => _navigateToTab(WorkspaceTabType.testing),
                    ),
                  _buildStageCard(
                    title: 'Done',
                    subtitle: 'Completed tasks',
                    count: doneTasks.length,
                    dotColor: const Color(0xFF10B981),
                    width: cardWidth,
                    statCardBg: statCardBg,
                    borderColor: borderColor,
                    isDark: isDark,
                    onTap: () => _navigateToTab(WorkspaceTabType.done),
                  ),
                ],
              );
            },
          ),

          const SizedBox(height: 18),

          // 3. Unified All Tasks List
          Text(
            'ALL TASKS (${allTasks.length})',
            style: GoogleFonts.jetBrainsMono(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ),
          const SizedBox(height: 8),

          if (allTasks.isEmpty)
            _buildEmptyState(title: 'Tasks', isDark: isDark)
          else
            ...allTasks.map((t) => TaskTile(
                  task: t,
                  hasTesting: settings.enableTesting,
                  onAdvance: _advanceTask,
                  onFinish: _finishTask,
                  onDelete: _deleteTask,
                )),
        ],
      ),
    );
  }

  Widget _buildMetricPill({
    required String label,
    required Color color,
    required Color innerBg,
    required Color borderColor,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: innerBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStageCard({
    required String title,
    required String subtitle,
    required int count,
    required Color dotColor,
    required double width,
    required Color statCardBg,
    required Color borderColor,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: statCardBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dotColor,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: isDark ? Colors.white54 : Colors.black45,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: dotColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: dotColor,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Desktop Split View (Kanban Style)
  // ---------------------------------------------------------------------------

  Widget _buildDesktopColumns({
    required List<TaskItem> ideaTasks,
    required List<TaskItem> todoTasks,
    required List<TaskItem> workingTasks,
    required List<TaskItem> testedTasks,
    required List<TaskItem> doneTasks,
    required WorkflowSettings settings,
    required bool isDark,
    required Color borderColor,
  }) {
    final columns = <Widget>[];

    if (settings.enableIdea) {
      if (columns.isNotEmpty) {
        columns.add(VerticalDivider(width: 1, thickness: 1, color: borderColor));
      }
      columns.add(Expanded(
        child: _buildColumnSection(
          title: 'Idea',
          tasks: ideaTasks,
          status: TaskStatus.idea,
          hasTesting: settings.enableTesting,
          isDark: isDark,
          borderColor: borderColor,
        ),
      ));
    }

    if (columns.isNotEmpty) {
      columns.add(VerticalDivider(width: 1, thickness: 1, color: borderColor));
    }
    columns.add(Expanded(
      child: _buildColumnSection(
        title: 'Todo',
        tasks: todoTasks,
        status: TaskStatus.todo,
        hasTesting: settings.enableTesting,
        isDark: isDark,
        borderColor: borderColor,
      ),
    ));

    columns.add(VerticalDivider(width: 1, thickness: 1, color: borderColor));
    columns.add(Expanded(
      child: _buildColumnSection(
        title: 'In Progress',
        tasks: workingTasks,
        status: TaskStatus.workingOn,
        hasTesting: settings.enableTesting,
        isDark: isDark,
        borderColor: borderColor,
      ),
    ));

    if (settings.enableTesting) {
      columns.add(VerticalDivider(width: 1, thickness: 1, color: borderColor));
      columns.add(Expanded(
        child: _buildColumnSection(
          title: 'Testing',
          tasks: testedTasks,
          status: TaskStatus.tested,
          hasTesting: settings.enableTesting,
          isDark: isDark,
          borderColor: borderColor,
        ),
      ));
    }

    columns.add(VerticalDivider(width: 1, thickness: 1, color: borderColor));
    columns.add(Expanded(
      child: _buildColumnSection(
        title: 'Done',
        tasks: doneTasks,
        status: TaskStatus.done,
        hasTesting: settings.enableTesting,
        isDark: isDark,
        borderColor: borderColor,
      ),
    ));

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1600),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: columns,
        ),
      ),
    );
  }

  Widget _buildColumnSection({
    required String title,
    required List<TaskItem> tasks,
    required TaskStatus status,
    required bool hasTesting,
    required bool isDark,
    required Color borderColor,
  }) {
    return Column(
      children: [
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
                        hasTesting: hasTesting,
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
  // Mobile / Tab View
  // ---------------------------------------------------------------------------

  Widget _buildTaskList({
    required List<TaskItem> tasks,
    required String title,
    required bool isDark,
    required bool hasTesting,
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
                  hasTesting: hasTesting,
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
      case 'Todo':
        subtitle = 'Tasks queued up and ready to work on';
        icon = Icons.circle_outlined;
        break;
      case 'In Progress':
      case 'Working On':
      case 'Working':
        subtitle = 'Swipe right on a todo or tap to start working';
        icon = Icons.bolt_rounded;
        break;
      case 'Testing':
      case 'Tested':
        subtitle = 'Quality check and verify completed changes';
        icon = Icons.fact_check_outlined;
        break;
      case 'Done':
        subtitle = 'Finished and completed items';
        icon = AppIcons.check;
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
