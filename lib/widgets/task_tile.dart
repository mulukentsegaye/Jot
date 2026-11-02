import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants/app_icons.dart';
import '../models/task_item.dart';

class TaskTile extends StatelessWidget {
  final TaskItem task;
  final ValueChanged<TaskItem> onAdvance;
  final ValueChanged<TaskItem> onFinish;
  final ValueChanged<TaskItem> onDelete;

  const TaskTile({
    super.key,
    required this.task,
    required this.onAdvance,
    required this.onFinish,
    required this.onDelete,
  });

  Widget _buildStatusIcon(TaskStatus status, bool isDark) {
    switch (status) {
      case TaskStatus.tested:
        return Tooltip(
          message: 'Tested (Completed)',
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? const Color(0xFF1E293B)
                  : const Color(0xFFF0FDF4),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: 0.6)
                    : const Color(0xFF10B981).withValues(alpha: 0.6),
                width: 1,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.check_rounded,
              size: 12,
              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF10B981),
            ),
          ),
        );
      case TaskStatus.done:
        return Tooltip(
          message: 'Done',
          child: Icon(
            AppIcons.checkCircle,
            size: 18,
            color: isDark ? Colors.white : Colors.black,
          ),
        );
      case TaskStatus.workingOn:
        return Tooltip(
          message: 'Working On',
          child: Icon(
            Icons.radio_button_checked,
            size: 18,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        );
      case TaskStatus.idea:
        return Tooltip(
          message: 'Idea',
          child: Icon(
            Icons.radio_button_unchecked,
            size: 18,
            color: isDark ? Colors.white38 : Colors.black38,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isTested = task.status == TaskStatus.tested;

    final borderColor = isDark
        ? const Color(0xFF27272A) // Zinc 800
        : const Color(0xFFE4E4E7); // Zinc 200

    final cardBg = isDark
        ? const Color(0xFF121214)
        : const Color(0xFFFFFFFF);

    return Container(
      key: ValueKey('task-${task.id}'),
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
                // Status icon describing the current stage
                _buildStatusIcon(task.status, isDark),
                const SizedBox(width: 12),

                // Clean task content text (subdued when tested as it is terminal)
                Expanded(
                  child: Text(
                    task.content,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      height: 1.4,
                      color: isDark
                          ? (isTested ? Colors.white60 : Colors.white)
                          : (isTested ? Colors.black54 : Colors.black),
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // Advance Arrow Button (ONLY shown if not already at terminal tested stage)
                if (!isTested)
                  IconButton(
                    icon: Icon(
                      AppIcons.arrowRight,
                      size: 17,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                    tooltip: 'Advance to ${task.status.next.label}',
                    splashRadius: 18,
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(),
                    onPressed: () => onAdvance(task),
                  ),

                // Instant Finish Checkmark Button (ONLY shown if not already at terminal tested stage)
                if (!isTested) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    icon: Icon(
                      AppIcons.check,
                      size: 17,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                    tooltip: task.status == TaskStatus.done
                        ? 'Advance to Tested'
                        : 'Mark Done',
                    splashRadius: 18,
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(),
                    onPressed: () => onFinish(task),
                  ),
                ],

                const SizedBox(width: 4),

                // Manual Delete Button (always available to delete items)
                IconButton(
                  icon: Icon(
                    AppIcons.trash,
                    size: 16,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                  tooltip: 'Delete',
                  splashRadius: 18,
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(),
                  onPressed: () => onDelete(task),
                ),
              ],
            ),
          ),
        ),
      );
  }
}
