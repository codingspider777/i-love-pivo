import 'package:salamanca/features/calendar/planner_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:salamanca/core/utils/date_utils.dart';
import 'package:salamanca/features/tasks/providers/tasks_provider.dart';
import 'package:salamanca/features/tasks/quick_add/quick_add_sheet.dart';
import 'package:salamanca/features/tasks/widgets/task_tile.dart';

class TasksScreen extends ConsumerWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = [...ref.watch(tasksProvider)]
      ..sort((a, b) => a.dueTime.compareTo(b.dueTime));
    return Scaffold(
      appBar: plannerAppBar(
        context,
        'Задачи',
        actions: [
          IconButton(
            tooltip: 'Быстрая задача',
            onPressed: () =>
                QuickAddSheet.show(context, date: dateOnly(DateTime.now())),
            icon: const Icon(Icons.bolt_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Новая задача',
        onPressed: () => context.push('/task/new'),
        child: const Icon(Icons.add),
      ),
      body: tasks.isEmpty
          ? const Center(child: Text('Задач пока нет'))
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final task = tasks[index];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (index == 0 || tasks[index - 1].date != task.date)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          formatLongDate(
                            task.date,
                            Localizations.localeOf(context).toString(),
                          ),
                        ),
                      ),
                    TaskTile(
                      task: task,
                      onTap: () => context.push('/task/${task.id}'),
                      onToggle: () =>
                          ref.read(tasksActionsProvider).toggleDone(task),
                    ),
                  ],
                );
              },
            ),
    );
  }
}
