import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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
                  // Clear Tested Bulk-Delete Button
                  TextButton.icon(
                    onPressed: testedTasks.isEmpty ? null : _clearTestedTasks,
                    icon: Icon(
                      AppIcons.trash,
                      size: 15,
                      color: testedTasks.isNotEmpty
                          ? (isDark ? Colors.redAccent : Colors.red.shade700)
                          : (isDark ? Colors.white24 : Colors.black26),
                    ),
                    label: Text(
                      'Clear Tested (${testedTasks.length})',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: testedTasks.isNotEmpty
                            ? (isDark ? Colors.redAccent : Colors.red.shade700)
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
  // Mobile / Narrow View (4 Tabs with TabBarView)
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
        Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: borderColor, width: 1)),
          ),
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            labelPadding: const EdgeInsets.symmetric(horizontal: 16),
            labelColor: isDark ? Colors.white : Colors.black,
            unselectedLabelColor: isDark ? Colors.white38 : Colors.black38,
            indicatorColor: isDark ? Colors.white : Colors.black,
            indicatorWeight: 2,
            tabs: [
              Tab(text: 'Idea (${ideaTasks.length})'),
              Tab(text: 'Working On (${workingTasks.length})'),
              Tab(text: 'Done (${doneTasks.length})'),
              Tab(text: 'Tested (${testedTasks.length})'),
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
                title: 'Working On',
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              AppIcons.inbox,
              size: 28,
              color: isDark ? Colors.white24 : Colors.black26,
            ),
            const SizedBox(height: 10),
            Text(
              'No $title tasks',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
