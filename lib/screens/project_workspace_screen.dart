import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants/app_icons.dart';
import '../models/project.dart';
import '../models/task_item.dart';
import '../services/supabase_service.dart';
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

  // Local optimistic state cache
  List<TaskItem>? _optimisticTasks;

  bool get _isDesktopPlatform {
    if (kIsWeb) return true;
    return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);

    // Auto-focus quick-add field on desktop for rapid-fire task entry
    if (_isDesktopPlatform) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _quickAddFocusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _quickAddController.dispose();
    _quickAddFocusNode.dispose();
    _tabController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Optimistic UI Handlers
  // ---------------------------------------------------------------------------

  void _onQuickAddSubmit(String value) {
    final text = value.trim();
    if (text.isEmpty) return;

    // Immediately clear text field and preserve focus for rapid-fire entries
    _quickAddController.clear();
    _quickAddFocusNode.requestFocus();

    final tempId = 'optimistic-${DateTime.now().microsecondsSinceEpoch}';
    final optimisticTask = TaskItem(
      id: tempId,
      projectId: widget.project.id,
      content: text,
      status: TaskStatus.idea,
      createdAt: DateTime.now(),
    );

    setState(() {
      _optimisticTasks ??= [];
      _optimisticTasks!.insert(0, optimisticTask);
    });

    _supabase
        .createTask(
      projectId: widget.project.id,
      content: text,
      status: TaskStatus.idea,
    )
        .then((realTask) {
      if (mounted) {
        setState(() {
          final index =
              _optimisticTasks?.indexWhere((t) => t.id == tempId) ?? -1;
          if (index != -1) {
            _optimisticTasks![index] = realTask;
          }
        });
      }
    }).catchError((error) {
      if (mounted) {
        setState(() {
          _optimisticTasks?.removeWhere((t) => t.id == tempId);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to add task: $error'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    });
  }

  void _advanceTask(TaskItem task) {
    final nextStatus = task.status.next;
    if (task.status == nextStatus) return;

    setState(() {
      final index =
          _optimisticTasks?.indexWhere((t) => t.id == task.id) ?? -1;
      if (index != -1) {
        _optimisticTasks![index] = task.copyWith(status: nextStatus);
      }
    });

    _supabase
        .updateTaskStatus(taskId: task.id, newStatus: nextStatus)
        .catchError((error) {
      if (mounted) {
        setState(() {
          final index =
              _optimisticTasks?.indexWhere((t) => t.id == task.id) ?? -1;
          if (index != -1) {
            _optimisticTasks![index] = task; // revert
          }
        });
      }
    });
  }

  void _finishTask(TaskItem task) {
    // Instant jump: if idea or working_on -> jump directly to done; if done -> tested
    final targetStatus = (task.status == TaskStatus.done)
        ? TaskStatus.tested
        : TaskStatus.done;

    setState(() {
      final index =
          _optimisticTasks?.indexWhere((t) => t.id == task.id) ?? -1;
      if (index != -1) {
        _optimisticTasks![index] = task.copyWith(status: targetStatus);
      }
    });

    _supabase
        .updateTaskStatus(taskId: task.id, newStatus: targetStatus)
        .catchError((error) {
      if (mounted) {
        setState(() {
          final index =
              _optimisticTasks?.indexWhere((t) => t.id == task.id) ?? -1;
          if (index != -1) {
            _optimisticTasks![index] = task; // revert
          }
        });
      }
    });
  }

  void _deleteTask(TaskItem task) {
    final originalIndex =
        _optimisticTasks?.indexWhere((t) => t.id == task.id) ?? -1;

    setState(() {
      _optimisticTasks?.removeWhere((t) => t.id == task.id);
    });

    _supabase.deleteTask(task.id).catchError((error) {
      if (mounted && originalIndex != -1) {
        setState(() {
          _optimisticTasks?.insert(originalIndex, task); // revert
        });
      }
    });
  }

  Future<void> _clearTestedTasks() async {
    setState(() {
      _optimisticTasks?.removeWhere((t) => t.status == TaskStatus.tested);
    });

    try {
      await _supabase.clearTestedTasks(widget.project.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to clear tested tasks: $e'),
            backgroundColor: Colors.redAccent,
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

    return StreamBuilder<List<TaskItem>>(
      key: ValueKey('workspace-tasks-${widget.project.id}-${_supabase.currentUser?.id ?? 'guest'}'),
      stream: _supabase.streamTasks(widget.project.id),
      builder: (context, snapshot) {
        // Sync incoming realtime stream into optimistic local cache
        if (snapshot.hasData) {
          final serverTasks = snapshot.data!;
          final optimisticOnly = (_optimisticTasks ?? [])
              .where((t) => t.id.startsWith('optimistic-'))
              .toList();

          _optimisticTasks = [...optimisticOnly, ...serverTasks];
        }

        final currentTasks = _optimisticTasks ?? [];

        final ideaTasks = currentTasks
            .where((t) => t.status == TaskStatus.idea)
            .toList();
        final workingTasks = currentTasks
            .where((t) => t.status == TaskStatus.workingOn)
            .toList();
        final doneTasks = currentTasks
            .where((t) => t.status == TaskStatus.done)
            .toList();
        final testedTasks = currentTasks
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
                            '${ideaTasks.length + workingTasks.length} active',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 11,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Clear Tested Bulk-Delete Button (Adaptive: icon on mobile, text button on desktop)
                  MediaQuery.of(context).size.width < 600
                      ? IconButton(
                          tooltip: testedTasks.isNotEmpty
                              ? 'Clear Tested (${testedTasks.length})'
                              : 'No tested tasks to clear',
                          splashRadius: 18,
                          onPressed:
                              testedTasks.isEmpty ? null : _clearTestedTasks,
                          icon: Badge(
                            isLabelVisible: testedTasks.isNotEmpty,
                            label: Text(
                              '${testedTasks.length}',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 9,
                                color: isDark ? Colors.black : Colors.white,
                              ),
                            ),
                            backgroundColor: isDark
                                ? Colors.white
                                : Colors.black,
                            child: Icon(
                              AppIcons.trash,
                              size: 17,
                              color: testedTasks.isNotEmpty
                                  ? (isDark
                                      ? Colors.white70
                                      : Colors.black87)
                                  : (isDark ? Colors.white24 : Colors.black26),
                            ),
                          ),
                        )
                      : TextButton.icon(
                          onPressed:
                              testedTasks.isEmpty ? null : _clearTestedTasks,
                          icon: Icon(
                            AppIcons.trash,
                            size: 15,
                            color: testedTasks.isNotEmpty
                                ? (isDark
                                    ? Colors.white70
                                    : Colors.black87)
                                : (isDark ? Colors.white24 : Colors.black26),
                          ),
                          label: Text(
                            'Clear Tested (${testedTasks.length})',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: testedTasks.isNotEmpty
                                  ? (isDark
                                      ? Colors.white70
                                      : Colors.black87)
                                  : (isDark ? Colors.white24 : Colors.black26),
                            ),
                          ),
                        ),
                ],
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
                    hintText:
                        'Capture task into Idea... (Press Enter for rapid entry)',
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
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF27272A)
                      : const Color(0xFFE4E4E7),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'ENTER ↵',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white60 : Colors.black54,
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
          child: tasks.isEmpty
              ? _buildEmptyState(title: title, isDark: isDark)
              : ListView.builder(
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
    if (tasks.isEmpty) {
      return _buildEmptyState(title: title, isDark: isDark);
    }

    return ListView.builder(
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
