import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:salamanca/core/utils/date_utils.dart';
import 'package:salamanca/features/calendar/calendar_navigation.dart';
import 'package:salamanca/features/tasks/providers/tasks_provider.dart';

class YearScreen extends ConsumerStatefulWidget {
  const YearScreen({super.key, required this.date});

  final DateTime date;

  @override
  ConsumerState<YearScreen> createState() => _YearScreenState();
}

class _YearScreenState extends ConsumerState<YearScreen> {
  late int _year = widget.date.year;

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(calendarTasksProvider);
    final counts = <int, int>{};
    for (final task in tasks) {
      if (task.date.year == _year) {
        counts.update(task.date.month, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    final monthFormat = DateFormat.LLLL(Localizations.localeOf(context).toString());
    return Scaffold(
      appBar: AppBar(
        title: Text('$_year'),
        actions: [
          IconButton(
            tooltip: 'Предыдущий год',
            onPressed: _year <= kFirstDay.year ? null : () => setState(() => _year--),
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: 'Следующий год',
            onPressed: _year >= kLastDay.year ? null : () => setState(() => _year++),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      body: Column(
        children: [
          CalendarNavigation(view: CalendarView.year, date: DateTime(_year, widget.date.month, 1)),
          Expanded(
            child: GridView.count(
              crossAxisCount: MediaQuery.sizeOf(context).width > 650 ? 4 : 2,
              childAspectRatio: 1.65,
              padding: const EdgeInsets.all(12),
              children: [
                for (var month = 1; month <= 12; month++)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => context.go(CalendarView.month.location(DateTime(_year, month))),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(toBeginningOfSentenceCase(monthFormat.format(DateTime(_year, month)))!,
                                style: Theme.of(context).textTheme.titleMedium),
                            Text('Задач: ${counts[month] ?? 0}'),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
