import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:salamanca/core/utils/date_utils.dart';
import 'package:salamanca/data/models/category.dart';
import 'package:salamanca/data/models/task.dart';
import 'package:salamanca/features/settings/providers/settings_providers.dart';
import 'package:salamanca/features/tasks/providers/tasks_provider.dart';
import 'package:salamanca/features/tasks/quick_add/quick_add_sheet.dart';
import 'package:salamanca/features/tasks/widgets/day_task_list.dart';
import 'package:salamanca/features/tasks/widgets/next_deadline_chip.dart';
import 'package:salamanca/features/tasks/widgets/task_tile.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:salamanca/features/calendar/calendar_navigation.dart';
import 'package:salamanca/features/calendar/planner_menu.dart';
import 'package:salamanca/shared/widgets/glass_panel.dart';

class MonthScreen extends ConsumerStatefulWidget {
  const MonthScreen({super.key, this.initialDate});

  final DateTime? initialDate;

  @override
  ConsumerState<MonthScreen> createState() => _MonthScreenState();
}

class _MonthScreenState extends ConsumerState<MonthScreen> {
  late DateTime _focusedDay = widget.initialDate ?? DateTime.now();
  late DateTime _selectedDay = dateOnly(_focusedDay);

  @override
  void didUpdateWidget(MonthScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDate != null && widget.initialDate != oldWidget.initialDate) {
      _focusedDay = widget.initialDate!;
      _selectedDay = _focusedDay;
    }
  }

  void _goToToday() => setState(() {
    _focusedDay = DateTime.now();
    _selectedDay = dateOnly(DateTime.now());
  });

  void _addTask() =>
      context.push('/task/new?date=${dateToParam(_selectedDay)}');

  void _quickAdd() => QuickAddSheet.show(context, date: _selectedDay);

  @override
  Widget build(BuildContext context) {
    // Задачи уже разложены по дням (один проход вместо 42 фильтраций).
    final byDay = ref.watch(tasksByDayProvider);
    final cats = ref.watch(categoriesProvider);
    final priorities = ref.watch(priorityColorsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).toString();

    return Scaffold(
      drawer: const PlannerMenu(),
      appBar: AppBar(
        title: const Text('Календарь'),
        actions: [
          IconButton(
            tooltip: 'Сегодня',
            icon: const Icon(Icons.today),
            onPressed: _goToToday,
          ),
          IconButton.filledTonal(
            tooltip: 'Новая задача',
            icon: const Icon(Icons.add),
            onPressed: _addTask,
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Быстрая задача',
        onPressed: _quickAdd,
        child: const Icon(Icons.bolt_rounded),
      ),
      // «Ручка» внизу: свайп вверх открывает быстрое добавление.
      bottomNavigationBar: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _quickAdd,
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) < -250) _quickAdd();
          },
          child: SizedBox(
            height: 28,
            child: Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => Column(
        children: [
          CalendarNavigation(view: CalendarView.month, date: _selectedDay),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: GlassPanel(
              radius: 24,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: TableCalendar<Task>(
                  firstDay: kFirstDay,
                  lastDay: kLastDay,
                  focusedDay: _focusedDay,
                  locale: locale,
                  startingDayOfWeek: StartingDayOfWeek.monday,
                  availableCalendarFormats: const {
                    CalendarFormat.month: 'Месяц',
                  },
                  rowHeight: (constraints.maxHeight / 13).clamp(22.0, 46.0).toDouble(),
                  daysOfWeekHeight: 28,
                  selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
                  eventLoader: (day) => byDay[dateOnly(day)] ?? const <Task>[],
                  onDaySelected: (selected, focused) {
                    setState(() {
                      _selectedDay = dateOnly(selected);
                      _focusedDay = focused;
                    });
                    context.push(CalendarView.day.location(_selectedDay));
                  },
                  onPageChanged: (focused) => _focusedDay = focused,
                  calendarBuilders: CalendarBuilders<Task>(
                    // Маркеры окрашены в цвета категорий задач.
                    markerBuilder: (context, day, events) {
                      if (events.isEmpty) return null;
                      return Positioned(
                        bottom: 5,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final e in events.take(3))
                              Container(
                                width: 5.0 + e.priority.index * 2,
                                height: 5,
                                margin:
                                const EdgeInsets.symmetric(horizontal: 1),
                                decoration: BoxDecoration(
                                  color: categoryOf(cats, e.categoryId).color,
                                  border: Border.all(color: priorityColor(scheme, e.priority, priorities)),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                  headerStyle: HeaderStyle(
                    titleCentered: true,
                    formatButtonVisible: false,
                    headerPadding: const EdgeInsets.symmetric(vertical: 4),
                    titleTextStyle: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                    titleTextFormatter: (date, loc) =>
                    toBeginningOfSentenceCase(
                        DateFormat('LLLL yyyy', loc).format(date))!,
                  ),
                  daysOfWeekStyle: DaysOfWeekStyle(
                    weekdayStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                    weekendStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.error.withValues(alpha: 0.85),
                    ),
                  ),
                  calendarStyle: CalendarStyle(
                    outsideDaysVisible: false,
                    cellMargin: const EdgeInsets.all(4),
                    markersMaxCount: 3,
                    markerSize: 5,
                    defaultTextStyle: TextStyle(color: scheme.onSurface),
                    weekendTextStyle: TextStyle(color: scheme.error),
                    todayTextStyle: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                    selectedTextStyle: TextStyle(
                      color: scheme.onPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                    todayDecoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    selectedDecoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Заголовок дня + обратный отсчёт до ближайшего дедлайна
          // (в одной строке, чтобы не увеличивать высоту экрана).
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Row(
              children: [
                Text(
                  toBeginningOfSentenceCase(
                      formatDayTitle(_selectedDay, locale))!,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(width: 12),
                const Expanded(child: NextDeadlineChip()),
              ],
            ),
          ),
          // Плавная смена списка при переключении дня.
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.03),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: KeyedSubtree(
                key: ValueKey<DateTime>(_selectedDay),
                child: DayTaskList(day: _selectedDay),
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }
}
