import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:salamanca/data/models/task.dart';
import 'package:salamanca/features/tasks/providers/tasks_provider.dart';
import 'package:salamanca/features/tasks/statistics_screen.dart' show taskDeadline;

/// Ближайший дедлайн: сначала задачи с высоким приоритетом, иначе любая.
final nextDeadlineProvider = Provider<Task?>((ref) {
  final now = DateTime.now();
  Task? high, any;
  for (final t in ref.watch(calendarTasksProvider)) {
    if (t.isDone || !taskDeadline(t).isAfter(now)) continue;
    if (any == null || taskDeadline(t).isBefore(taskDeadline(any))) any = t;
    if (t.priority == TaskPriority.high &&
        (high == null || taskDeadline(t).isBefore(taskDeadline(high)))) {
      high = t;
    }
  }
  return high ?? any;
});

String _left(Duration d) {
  final m = d.inMinutes;
  if (m >= 1440) return '${m ~/ 1440} д. ${m ~/ 60 % 24} ч.';
  if (m >= 60) return '${m ~/ 60} ч. ${m % 60} мин.';
  return '${m < 1 ? 1 : m} мин.';
}

/// Компактный блок «осталось … · название» для главного экрана.
class NextDeadlineChip extends ConsumerStatefulWidget {
  const NextDeadlineChip({super.key});

  @override
  ConsumerState<NextDeadlineChip> createState() => _NextDeadlineChipState();
}

class _NextDeadlineChipState extends ConsumerState<NextDeadlineChip> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      ref.invalidate(nextDeadlineProvider);
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final task = ref.watch(nextDeadlineProvider);
    if (task == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final left = taskDeadline(task).difference(DateTime.now());
    final fg = scheme.onSecondaryContainer;

    return Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/task/${task.id}'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.timer_outlined, size: 16, color: fg),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${_left(left)} · ${task.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600, color: fg),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
