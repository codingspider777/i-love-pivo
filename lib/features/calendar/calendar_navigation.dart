import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:salamanca/core/utils/date_utils.dart';

enum CalendarView {
  day('День'),
  week('Неделя'),
  month('Месяц'),
  year('Год');

  const CalendarView(this.label);
  final String label;

  String location(DateTime day) {
    final date = dateToParam(day);
    return switch (this) {
      CalendarView.day => '/day/$date',
      CalendarView.week => '/week?date=$date',
      CalendarView.month => '/?date=$date',
      CalendarView.year => '/year?date=$date',
    };
  }
}

class CalendarNavigation extends StatelessWidget {
  const CalendarNavigation({super.key, required this.view, required this.date});

  final CalendarView view;
  final DateTime date;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: SegmentedButton<CalendarView>(
          showSelectedIcon: false,
          style: const ButtonStyle(
            padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
            minimumSize: WidgetStatePropertyAll(Size(0, 40)),
            visualDensity: VisualDensity.compact,
          ),
          segments: [
            for (final option in CalendarView.values)
              ButtonSegment(value: option, label: Text(option.label)),
          ],
          selected: {view},
          onSelectionChanged: (value) => context.go(value.single.location(date)),
        ),
      );
}
