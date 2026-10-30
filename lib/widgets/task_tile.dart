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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final borderColor = isDark
        ? const Color(0xFF27272A) // Zinc 800
        : const Color(0xFFE4E4E7); // Zinc 200

    final cardBg = isDark
        ? const Color(0xFF121214)
        : const Color(0xFFFFFFFF);

    final isFinished = task.status.isCompleted;

    return Dismissible(
      key: ValueKey('task-${task.id}'),
      direction: DismissDirection.horizontal,
      onDismissed: (direction) {
        if (direction == DismissDirection.startToEnd) {
          onAdvance(task);
        } else {
          onDelete(task);
        }
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF14532D) : const Color(0xFFDCFCE7),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              AppIcons.arrowRight,
              size: 18,
              color: isDark ? Colors.greenAccent : const Color(0xFF15803D),
            ),
            const SizedBox(width: 8),
            Text(
              'Advance to ${task.status.next.label}',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.greenAccent : const Color(0xFF15803D),
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFEE2E2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Delete',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.redAccent : const Color(0xFFB91C1C),
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              AppIcons.trash,
              size: 18,
              color: isDark ? Colors.redAccent : const Color(0xFFB91C1C),
            ),
          ],
        ),
      ),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Advance Arrow Button (Single tap to advance stage)
                IconButton(
                  icon: Icon(
                    AppIcons.arrowRight,
                    size: 18,
                    color: isFinished
                        ? (isDark ? Colors.white38 : Colors.black38)
                        : (isDark ? Colors.white : Colors.black87),
                  ),
                  tooltip: task.status == TaskStatus.tested
                      ? 'Already in final stage'
                      : 'Advance to ${task.status.next.label}',
                  splashRadius: 18,
                  onPressed: task.status == TaskStatus.tested
                      ? null
                      : () => onAdvance(task),
                ),
                const SizedBox(width: 6),

                // Task Content Text
                Expanded(
                  child: Text(
                    task.content,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      height: 1.4,
                      color: isFinished
                          ? (isDark ? Colors.white38 : Colors.black38)
                          : (isDark ? Colors.white : Colors.black),
                      decoration: isFinished
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      decorationColor: isDark ? Colors.white38 : Colors.black38,
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // Instant Finish Checkmark Button
                IconButton(
                  icon: Icon(
                    AppIcons.check,
                    size: 18,
                    color: task.status == TaskStatus.tested
                        ? (isDark ? Colors.greenAccent : const Color(0xFF16A34A))
                        : (isDark ? Colors.white54 : Colors.black45),
                  ),
                  tooltip: task.status == TaskStatus.tested
                      ? 'Tested'
                      : 'Mark Done / Tested',
                  splashRadius: 18,
                  onPressed: () => onFinish(task),
                ),

                // Instant Delete Trash Button
                IconButton(
                  icon: Icon(
                    AppIcons.trash,
                    size: 17,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                  tooltip: 'Delete immediately',
                  splashRadius: 18,
                  onPressed: () => onDelete(task),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
