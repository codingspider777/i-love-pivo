import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:salamanca/core/utils/date_utils.dart';
import 'package:salamanca/data/models/task.dart';
import 'package:salamanca/features/tasks/providers/tasks_provider.dart';
import 'package:salamanca/features/tasks/quick_add/quick_add_sheet.dart';
import 'package:salamanca/features/tasks/widgets/task_tile.dart';
import 'package:salamanca/features/tasks/task_attachments.dart';
import 'package:salamanca/shared/widgets/empty_state.dart';

/// Список задач выбранного дня (из Drift) + пустое состояние.
class DayTaskList extends ConsumerStatefulWidget {
  const DayTaskList({
    super.key,
    required this.day,
    this.showTimeline = false,
    this.showEmptyState = true,
  });
  final DateTime day;
  final bool showTimeline;
  final bool showEmptyState;

  @override
  ConsumerState<DayTaskList> createState() => _DayTaskListState();
}

class _DayTaskListState extends ConsumerState<DayTaskList> {
  /// Скрываем удалённые сразу, пока Drift-поток не обновился
  /// (иначе Dismissible ругается на оставшийся в дереве виджет).
  final Set<int> _removed = {};

  void _onDismissed(Task task) {
    setState(() => _removed.add(task.id));
    final actions = ref.read(tasksActionsProvider);

    var restore = false;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final snackbar = messenger.showSnackBar(
      SnackBar(
        content: const Text('Задача удалена'),
        action: SnackBarAction(
          label: 'Отменить',
          onPressed: () async {
            restore = true;
            try {
              await actions.restore(task);
              if (mounted) setState(() => _removed.remove(task.id));
            } catch (_) {
              restore = false;
              await discardTaskAttachments(task.id);
              if (mounted) {
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Не удалось восстановить задачу'),
                  ),
                );
              }
            }
          },
        ),
      ),
    );
    snackbar.closed.then((_) async {
      if (!restore) await discardTaskAttachments(task.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(tasksForDayProvider(dateOnly(widget.day)));
    final tasks = all.where((t) => !_removed.contains(t.id)).toList();
    final scheme = Theme.of(context).colorScheme;
    final actions = ref.read(tasksActionsProvider);

    if (tasks.isEmpty && !widget.showTimeline) {
      if (!widget.showEmptyState) return const SizedBox.shrink();
      return EmptyState(
        icon: Icons.event_available,
        title: 'На этот день задач нет',
        message: 'Нажмите «+», чтобы добавить',
        actionLabel: 'Быстрая задача',
        actionIcon: Icons.bolt_rounded,
        onAction: () => QuickAddSheet.show(context, date: dateOnly(widget.day)),
      );
    }

    Widget taskTile(Task task) {
      return Dismissible(
        key: ValueKey(task.id),
        direction: DismissDirection.horizontal,
        confirmDismiss: (direction) async {
          try {
            if (direction == DismissDirection.startToEnd) {
              await actions.toggleDone(task);
              return false;
            }
            await actions.remove(task.id);
            return true;
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Не удалось сохранить изменение')),
              );
            }
            return false;
          }
        },
        secondaryBackground: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            color: scheme.error,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(Icons.delete_outline, color: scheme.onError),
        ),
        background: Container(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.only(left: 20),
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(
            task.isDone ? Icons.undo : Icons.check,
            color: scheme.onPrimary,
          ),
        ),
        onDismissed: (_) => _onDismissed(task),
        child: TaskTile(
          task: task,
          onTap: () => context.push('/task/${task.id}'),
          onToggle: () => actions.toggleDone(task),
        ),
      );
    }

    if (widget.showTimeline) {
      final slots = <int, List<Task>>{};
      for (final task in tasks) {
        (slots[task.time?.hour ?? -1] ??= []).add(task);
      }
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: 25,
        itemBuilder: (context, index) {
          final hour = index - 1;
          final time = hour < 0 ? null : TimeOfDay(hour: hour, minute: 0);
          final events = slots[hour] ?? const <Task>[];
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  dense: true,
                  title: Text(time?.format(context) ?? 'Весь день'),
                  trailing: IconButton(
                    tooltip: 'Добавить задачу',
                    onPressed: () => QuickAddSheet.show(
                      context,
                      date: widget.day,
                      time: time,
                    ),
                    icon: const Icon(Icons.add),
                  ),
                ),
                for (final task in events)
                  Padding(
                    key: ValueKey(task.id),
                    padding: const EdgeInsets.only(bottom: 6),
                    child: taskTile(task),
                  ),
              ],
            ),
          );
        },
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: tasks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) => taskTile(tasks[index]),
    );
  }
}
