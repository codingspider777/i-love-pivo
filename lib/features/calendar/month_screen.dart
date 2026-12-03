import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:salamanca/core/utils/date_utils.dart';
import 'package:salamanca/data/models/category.dart';
import 'package:salamanca/data/models/task.dart';
import 'package:salamanca/features/settings/providers/settings_providers.dart';
import 'package:salamanca/features/tasks/providers/tasks_provider.dart';
import 'package:salamanca/features/tasks/widgets/next_deadline_chip.dart';
import 'package:salamanca/features/tasks/widgets/task_tile.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:salamanca/features/calendar/calendar_navigation.dart';
import 'package:salamanca/features/calendar/calendar_date_card.dart';
import 'package:salamanca/features/calendar/calendar_task_sheet.dart';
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
    if (widget.initialDate != null &&
        widget.initialDate != oldWidget.initialDate) {
      _focusedDay = widget.initialDate!;
      _selectedDay = _focusedDay;
    }
  }

  void _goToToday() => setState(() {
    _focusedDay = DateTime.now();
    _selectedDay = dateOnly(_focusedDay);
  });

  void _addTask() => context.push(calendarTaskLocation(_selectedDay));

  void _openDate(BuildContext cellContext, DateTime day) {
    final navigator = Navigator.of(context, rootNavigator: true);
    final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
    final cell = cellContext.findRenderObject()! as RenderBox;
    final origin = cell.localToGlobal(
      cell.size.center(Offset.zero),
      ancestor: overlay,
    );
    final size = cell.size.shortestSide.clamp(1.0, 40.0).toDouble();
    setState(() => _selectedDay = dateOnly(day));
    showCalendarDateCard(
      context,
      _selectedDay,
      Rect.fromCenter(center: origin, width: size, height: size),
    );
  }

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
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GlassPanel(
                        radius: 26,
                        child: DrawerButton(
                          onPressed: () => PlannerMenu.show(context),
                        ),
                      ),
                      Flexible(
                        child: Builder(
                          builder: (buttonContext) => GlassPanel(
                            radius: 26,
                            child: TextButton(
                              onPressed: () {
                                final button =
                                    buttonContext.findRenderObject()!
                                        as RenderBox;
                                final overlay =
                                    Navigator.of(buttonContext).overlay!.context
                                            .findRenderObject()!
                                        as RenderBox;
                                final origin = button.localToGlobal(
                                  Offset.zero,
                                  ancestor: overlay,
                                );
                                context.push(
                                  '/schedule/import',
                                  extra: origin & button.size,
                                );
                              },
                              child: const Text(
                                'Расписание',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ),
                      GlassPanel(
                        radius: 26,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Сегодня',
                              icon: const Icon(Icons.today_outlined),
                              onPressed: _goToToday,
                            ),
                            IconButton(
                              tooltip: 'Новая задача',
                              icon: const Icon(Icons.add),
                              onPressed: _addTask,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CalendarNavigation(
                    view: CalendarView.month,
                    date: _selectedDay,
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final month = DateTime(
                          _focusedDay.year,
                          _focusedDay.month,
                        );
                        final days = DateUtils.getDaysInMonth(
                          month.year,
                          month.month,
                        );
                        final rows = (days + month.weekday + 5) ~/ 7;
                        final rowHeight = ((constraints.maxHeight - 112) / rows)
                            .clamp(42.0, double.infinity);
                        return SingleChildScrollView(
                          child: Padding(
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
                                  rowHeight: rowHeight,
                                  formatAnimationDuration: const Duration(
                                    milliseconds: 120,
                                  ),
                                  daysOfWeekHeight: 28,
                                  selectedDayPredicate: (day) =>
                                      isSameDay(_selectedDay, day),
                                  eventLoader: (day) =>
                                      byDay[dateOnly(day)] ?? const <Task>[],
                                  onPageChanged: (focused) =>
                                      setState(() => _focusedDay = focused),
                                  calendarBuilders: CalendarBuilders<Task>(
                                    prioritizedBuilder:
                                        (context, day, focused) {
                                          if (day.month != focused.month) {
                                            return null;
                                          }
                                          final selected = isSameDay(
                                            _selectedDay,
                                            day,
                                          );
                                          final today = isSameDay(
                                            day,
                                            DateTime.now(),
                                          );
                                          final weekend =
                                              day.weekday >= DateTime.saturday;
                                          final color = selected
                                              ? scheme.onPrimary
                                              : today
                                              ? scheme.primary
                                              : weekend
                                              ? scheme.error
                                              : scheme.onSurface;
                                          return Builder(
                                            builder: (cellContext) {
                                              void open() =>
                                                  _openDate(cellContext, day);
                                              return Semantics(
                                                button: true,
                                                selected: selected,
                                                label: formatDayTitle(
                                                  day,
                                                  locale,
                                                ),
                                                onTap: open,
                                                excludeSemantics: true,
                                                child: InkWell(
                                                  onTap: open,
                                                  customBorder:
                                                      const CircleBorder(),
                                                  child: Center(
                                                    child: Container(
                                                      width: 40,
                                                      height: 40,
                                                      alignment:
                                                          Alignment.center,
                                                      decoration: BoxDecoration(
                                                        shape: BoxShape.circle,
                                                        color: selected
                                                            ? scheme.primary
                                                            : today
                                                            ? scheme.primary
                                                                  .withValues(
                                                                    alpha: .13,
                                                                  )
                                                            : null,
                                                      ),
                                                      child: Text(
                                                        '${day.day}',
                                                        style: theme
                                                            .textTheme
                                                            .bodyLarge
                                                            ?.copyWith(
                                                              color: color,
                                                              fontWeight:
                                                                  selected ||
                                                                      today
                                                                  ? FontWeight
                                                                        .w700
                                                                  : FontWeight
                                                                        .w500,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              );
                                            },
                                          );
                                        },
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
                                                width:
                                                    5.0 + e.priority.index * 2,
                                                height: 5,
                                                margin:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 1,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: categoryOf(
                                                    cats,
                                                    e.categoryId,
                                                  ).color,
                                                  border: Border.all(
                                                    color: priorityColor(
                                                      scheme,
                                                      e.priority,
                                                      priorities,
                                                    ),
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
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
                                    leftChevronPadding: const EdgeInsets.all(
                                      10,
                                    ),
                                    rightChevronPadding: const EdgeInsets.all(
                                      10,
                                    ),
                                    headerPadding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    titleTextStyle: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: scheme.onSurface,
                                    ),
                                    titleTextFormatter: (date, loc) =>
                                        toBeginningOfSentenceCase(
                                          DateFormat(
                                            'LLLL yyyy',
                                            loc,
                                          ).format(date),
                                        )!,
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
                                      color: scheme.error.withValues(
                                        alpha: 0.85,
                                      ),
                                    ),
                                  ),
                                  calendarStyle: CalendarStyle(
                                    outsideDaysVisible: false,
                                    cellMargin: const EdgeInsets.all(4),
                                    markersMaxCount: 3,
                                    markerSize: 5,
                                    defaultTextStyle: TextStyle(
                                      color: scheme.onSurface,
                                    ),
                                    weekendTextStyle: TextStyle(
                                      color: scheme.error,
                                    ),
                                    todayTextStyle: TextStyle(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    selectedTextStyle: TextStyle(
                                      color: scheme.onPrimary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    todayDecoration: BoxDecoration(
                                      color: scheme.primary.withValues(
                                        alpha: 0.15,
                                      ),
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
                        );
                      },
                    ),
                  ),
                  TaskCreateHandle(
                    date: _selectedDay,
                    onOpen: (revealed) => context.push(
                      calendarTaskLocation(_selectedDay),
                      extra: revealed,
                    ),
                  ),
                  const NextDeadlineChip(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
