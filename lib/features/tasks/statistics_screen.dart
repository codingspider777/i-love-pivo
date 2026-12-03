import 'package:salamanca/features/calendar/planner_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:salamanca/data/models/task.dart';
import 'package:salamanca/features/tasks/providers/tasks_provider.dart';

DateTime taskDeadline(Task task) => task.time == null
    ? DateTime(task.date.year, task.date.month, task.date.day + 1)
    : task.dueTime;

class StatisticsScreen extends ConsumerStatefulWidget {
  const StatisticsScreen({super.key});

  @override
  ConsumerState<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends ConsumerState<StatisticsScreen> {
  bool _month = false;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final start = _month
        ? DateTime(now.year, now.month)
        : DateTime(now.year, now.month, now.day - now.weekday + 1);
    final end = _month
        ? DateTime(now.year, now.month + 1)
        : DateTime(start.year, start.month, start.day + 7);
    final tasks = ref
        .watch(tasksProvider)
        .where((task) => !task.date.isBefore(start) && task.date.isBefore(end))
        .toList();
    final complete = tasks.where((task) => task.isDone).length;
    final overdue = tasks
        .where((task) => !task.isDone && !taskDeadline(task).isAfter(now))
        .length;
    final progress = tasks.isEmpty ? 0.0 : complete / tasks.length;
    return Scaffold(
      appBar: plannerAppBar(context, 'Статистика'),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Неделя')),
              ButtonSegment(value: true, label: Text('Месяц')),
            ],
            selected: {_month},
            onSelectionChanged: (value) =>
                setState(() => _month = value.single),
          ),
          const SizedBox(height: 24),
          ListTile(title: const Text('Выполнено'), trailing: Text('$complete')),
          ListTile(title: const Text('Просрочено'), trailing: Text('$overdue')),
          ListTile(
            title: const Text('Всего задач'),
            trailing: Text('${tasks.length}'),
          ),
          Text('Выполнено ${(progress * 100).round()}%'),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: progress),
        ],
      ),
    );
  }
}
