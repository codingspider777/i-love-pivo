import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:salamanca/core/utils/date_utils.dart';
import 'package:salamanca/data/models/task.dart';
import 'package:salamanca/data/providers.dart';
import 'package:salamanca/data/repositories/task_repository.dart';
import 'package:salamanca/features/settings/settings.dart';

/// Реактивный поток задач из Drift.
final tasksStreamProvider = StreamProvider<List<Task>>((ref) {
  return ref
      .watch(taskRepositoryProvider)
      .watchAllTasks()
      .map((rows) => [for (final r in rows) Task.fromRow(r)]);
});

/// Синхронный список для UI (пока поток грузится, список пуст).
final tasksProvider = Provider<List<Task>>(
  (ref) => ref.watch(tasksStreamProvider).value ?? const [],
);

final calendarTasksProvider = Provider<List<Task>>((ref) {
  final hidden = ref.watch(hiddenCalendarsProvider).value ?? const <int>{};
  return ref
      .watch(tasksProvider)
      .where((task) => !task.fromSchedule && !hidden.contains(task.categoryId))
      .toList();
});

class TasksActions {
  TasksActions(this._repo);
  final TaskRepository _repo;

  Future<void> add(Task t) => _repo.addTask(t.toCompanion());
  Future<void> restore(Task t) =>
      _repo.addTask(t.toCompanion().copyWith(id: Value(t.id)));
  Future<void> update(Task t) => _repo.updateTaskById(t.id, t.toCompanion());
  Future<void> remove(int id) => _repo.deleteTask(id);
  Future<void> toggleDone(Task t) => _repo.setCompleted(t.id, !t.isDone);
}

final tasksActionsProvider = Provider<TasksActions>(
  (ref) => TasksActions(ref.watch(taskRepositoryProvider)),
);

int _minutes(Task t) {
  final time = t.time;
  // Задачи без времени идут в конец дня.
  return time == null ? 24 * 60 : time.hour * 60 + time.minute;
}

/// Сначала по времени, затем по приоритету.
int compareTasks(Task a, Task b) {
  final byTime = _minutes(a).compareTo(_minutes(b));
  if (byTime != 0) return byTime;
  return b.priority.index.compareTo(a.priority.index);
}

/// Задачи конкретного дня: сначала по времени, затем по приоритету.
List<Task> tasksOnDay(List<Task> tasks, DateTime day) {
  final d = dateOnly(day);
  final result = tasks.where((t) => dateOnly(t.date) == d).toList();
  result.sort(compareTasks);
  return result;
}

/// Все задачи, разложенные по дням один раз (а не фильтрация на каждый день).
final tasksByDayProvider = Provider<Map<DateTime, List<Task>>>((ref) {
  final map = <DateTime, List<Task>>{};
  for (final t in ref.watch(calendarTasksProvider)) {
    (map[dateOnly(t.date)] ??= []).add(t);
  }
  for (final list in map.values) {
    list.sort(compareTasks);
  }
  return map;
});

/// Передавать день в виде dateOnly(...).
final tasksForDayProvider = Provider.family<List<Task>, DateTime>(
  (ref, day) => ref.watch(tasksByDayProvider)[dateOnly(day)] ?? const [],
);

/// buildingId -> число невыполненных задач (для бейджей на карте).
final buildingTaskCountsProvider = Provider<Map<String, int>>((ref) {
  final counts = <String, int>{};
  for (final t in ref.watch(tasksProvider)) {
    final id = t.buildingId;
    if (id == null || t.isDone) continue;
    counts[id] = (counts[id] ?? 0) + 1;
  }
  return counts;
});

/// Невыполненные задачи здания, по дате.
final tasksForBuildingProvider = Provider.family<List<Task>, String>((ref, id) {
  return ref
      .watch(tasksProvider)
      .where((t) => t.buildingId == id && !t.isDone)
      .toList()
    ..sort((a, b) => a.dueTime.compareTo(b.dueTime));
});
