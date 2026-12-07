import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/task.dart';
import '../../../data/task_repository.dart';
import '../../../l10n/app_localizations.dart';
import '../work_providers.dart';
import '../../../core/errors/user_facing_error.dart';

class TaskTileWidget extends ConsumerStatefulWidget {
  final Task task;

  const TaskTileWidget({required this.task, super.key});

  @override
  ConsumerState<TaskTileWidget> createState() => _TaskTileWidgetState();
}

class _TaskTileWidgetState extends ConsumerState<TaskTileWidget> {
  bool _isToggling = false;

  Future<void> _toggleStatus() async {
    if (_isToggling) return;
    setState(() => _isToggling = true);

    final newStatus = widget.task.status == 'done' ? 'todo' : 'done';

    try {
      final repo = ref.read(taskRepositoryProvider);
      await repo.updateTaskStatus(widget.task.id, newStatus);
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.toastUpdateSuccess,
        );
        ref.invalidate(myTasksProvider);
      }
    } catch (e) {
      if (mounted) {
        showErrorToast(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => _isToggling = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDone = widget.task.status == 'done';
    final hasDueDate = widget.task.dueDate != null;

    bool isOverdue = false;
    if (hasDueDate && !isDone) {
      isOverdue = widget.task.dueDate!.isBefore(DateTime.now());
    }

    final dueDateText = hasDueDate
        ? DateFormat('dd/MM/yyyy HH:mm').format(widget.task.dueDate!.toLocal())
        : '';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      elevation: 0.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.divider),
      ),
      color: AppColors.paneBg,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Checkbox
            IconButton(
              onPressed: _isToggling ? null : _toggleStatus,
              icon: _isToggling
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation(AppColors.brandBlue),
                      ),
                    )
                  : Icon(
                      isDone
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: isDone
                          ? AppColors.onlineGreen
                          : AppColors.textSecondary,
                      size: 24,
                    ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
            const SizedBox(width: 12),

            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.task.title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isDone
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (widget.task.description != null &&
                      widget.task.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      widget.task.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                  if (hasDueDate) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.calendar_today,
                          size: 13,
                          color: isOverdue
                              ? AppColors.unreadRed
                              : AppColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isOverdue
                              ? '${l10n.overdue}: $dueDateText'
                              : dueDateText,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isOverdue
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isOverdue
                                ? AppColors.unreadRed
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
