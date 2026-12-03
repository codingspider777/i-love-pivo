import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salamanca/data/database.dart';
import 'package:salamanca/data/providers.dart';
import 'package:salamanca/features/calendar/calendar_navigation.dart';
import 'package:salamanca/features/calendar/calendar_task_sheet.dart';
import 'package:salamanca/features/map/map_screen.dart';
import 'package:salamanca/features/map/models/map_building.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:salamanca/features/calendar/planner_menu.dart';
import 'package:salamanca/features/settings/settings.dart';
import 'package:salamanca/main.dart';

void main() {
  testWidgets('From first launch, choose glass and open all calendar views', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final settings = AppSettings();
    addTearDown(db.close);
    addTearDown(settings.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          settingsProvider.overrideWithValue(settings),
        ],
        child: const MyApp(showLaunchFade: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Выбери оформление'), findsOneWidget);
    await tester.tap(find.text('Стекло'));
    await tester.tap(find.text('Продолжить'));
    await tester.pumpAndSettle();
    expect(settings.glass, isTrue);
    expect(settings.appearanceChosen, isTrue);
    expect(find.text('Выбери оформление'), findsNothing);

    await tester.tap(find.text('Год'));
    await tester.pump();
    expect(find.byType(CalendarNavigation), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Следующий год'), findsOneWidget);
    await tester.tap(find.text('Неделя').last);
    await tester.pump();
    expect(find.byType(CalendarNavigation), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Следующая неделя'), findsOneWidget);
    await tester.tap(find.text('День'));
    await tester.pump();
    expect(find.byType(CalendarNavigation), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Новая задача'), findsOneWidget);
    await tester.tap(find.text('Месяц'));
    await tester.pump();
    expect(find.byType(CalendarNavigation), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Сегодня'), findsOneWidget);
    final calendar = find.byWidgetPredicate(
      (widget) => widget is TableCalendar,
    );
    final handle = find.byType(TaskCreateHandle);
    final space =
        tester.getTopLeft(handle).dy - tester.getBottomLeft(calendar).dy;
    expect(space, inInclusiveRange(0, 24));
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    expect(find.text('На этот день задач нет'), findsNothing);
    expect(find.text('Быстрая задача'), findsNothing);
    final dayHeader = find.byKey(const ValueKey('day-card-header'));
    final cardBottom = tester.getBottomLeft(handle.last).dy;
    expect(cardBottom, closeTo(832, 1));
    expect(tester.getTopLeft(dayHeader).dy, closeTo(143.2, 1));

    await tester.tap(handle.last);
    await tester.pumpAndSettle();
    expect(find.text('Новая задача'), findsNothing);
    final originalBottom = tester.getBottomLeft(handle.last).dy;
    final opening = await tester.startGesture(tester.getCenter(handle.last));
    await opening.moveBy(const Offset(0, -170));
    await tester.pump();
    final editorTitle = find.text('Новая задача');
    expect(editorTitle, findsOneWidget);
    final firstPosition = tester.getCenter(editorTitle).dy;
    await opening.moveBy(const Offset(0, -45));
    await tester.pump();
    expect(tester.getCenter(editorTitle).dy, closeTo(firstPosition - 45, 1));
    expect(tester.getBottomLeft(handle.last).dy, lessThan(originalBottom));
    final lastPosition = tester.getCenter(editorTitle).dy;
    await opening.up();
    await tester.pump();
    expect(tester.getCenter(editorTitle).dy, closeTo(lastPosition, 1));
    await tester.pumpAndSettle();
    expect(find.text('Новая задача'), findsOneWidget);
    final titleField = find.byType(EditableText).first;
    await tester.enterText(titleField, 'Черновик задачи');
    final titleEditor = tester.widget<EditableText>(titleField);
    expect(titleEditor.focusNode.hasFocus, isTrue);
    final editorScroll = find.byType(SingleChildScrollView).first;
    await tester.dragFrom(
      tester.getTopRight(editorScroll) + const Offset(-7, 85),
      const Offset(0, -55),
    );
    await tester.pumpAndSettle();
    expect(titleEditor.focusNode.hasFocus, isFalse);
    expect(titleEditor.controller.text, 'Черновик задачи');
    expect(editorTitle, findsOneWidget);
    final dismissHandle = find.byKey(const ValueKey('new-task-drag-handle'));
    final initialHeader = tester.getCenter(dismissHandle);
    final gesture = await tester.startGesture(initialHeader);
    await gesture.moveBy(const Offset(0, 62));
    await tester.pump();
    expect(tester.getBottomLeft(handle.last).dy, greaterThan(100));
    expect(
      tester.getCenter(dismissHandle).dy,
      closeTo(initialHeader.dy + 62, 1),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getCenter(dismissHandle), initialHeader);
    await tester.fling(dismissHandle, const Offset(0, 75), 1600);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 130));
    if (dismissHandle.evaluate().isNotEmpty) {
      expect(tester.getTopLeft(dismissHandle).dy, greaterThanOrEqualTo(844));
    }
    await tester.pumpAndSettle();
    expect(find.text('Новая задача'), findsNothing);
    expect(handle, findsNWidgets(2));
    final reopen = await tester.startGesture(tester.getCenter(handle.last));
    await reopen.moveBy(const Offset(0, -180));
    await tester.pump();
    await reopen.up();
    await tester.pumpAndSettle();
    final liftedBottom = tester.getBottomLeft(handle.last).dy;
    await tester.tap(find.byTooltip('Назад'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final returningBottom = tester.getBottomLeft(handle.last).dy;
    expect(returningBottom, greaterThan(liftedBottom));
    expect(returningBottom, lessThan(originalBottom));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(handle.last).dy, closeTo(originalBottom, 1));

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DrawerButton));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(PlannerMenu),
        matching: find.text('Расписание'),
      ),
      findsNothing,
    );
    final sectionClip = find.ancestor(
      of: find.text('Выполнено 0%'),
      matching: find.byWidgetPredicate(
        (widget) => widget is ClipRRect && widget.clipper != null,
      ),
    );
    double sectionRadius() {
      final clip = tester.widget<ClipRRect>(sectionClip);
      return clip.clipper!.getClip(tester.getSize(sectionClip)).tlRadiusX;
    }

    await tester.tap(find.text('Статистика'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 620));
    expect(sectionRadius(), greaterThanOrEqualTo(24));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarNavigation), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, 'Статистика'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(sectionRadius(), greaterThanOrEqualTo(24));
    await tester.pumpAndSettle();
    expect(find.text('Выполнено 0%'), findsNothing);
    expect(find.byType(PlannerMenu), findsOneWidget);
    await tester.tap(find.text('Настройки').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Прозрачность меню'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Настройки'));
    await tester.pumpAndSettle();
    expect(find.byType(PlannerMenu), findsOneWidget);
    await tester.tap(find.text('Календарь').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(CalendarNavigation), findsOneWidget);

    await tester.tap(find.byType(DrawerButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Задачи'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Новая задача'));
    await tester.pumpAndSettle();
    await tester.drag(dismissHandle, const Offset(0, 170));
    await tester.pumpAndSettle();
    expect(find.text('Новая задача'), findsNothing);

    await tester.tap(find.byTooltip('Быстрая задача'));
    await tester.pumpAndSettle();
    await tester.dragFrom(
      tester.getRect(find.byType(BottomSheet)).topCenter + const Offset(0, 16),
      const Offset(0, 150),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.widgetWithText(TextButton, 'Задачи'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Календарь').hitTestable());
    await tester.pumpAndSettle();

    const rooms = {
      '3_3': 'corpus_3',
      '3-418': 'corpus_3',
      '3-424': 'corpus_3',
      '3-424/4': 'corpus_3',
      '10-204': 'iatu',
      '6-516': 'main_building',
      '2–417А': 'corpus_2',
      '5417': 'corpus_5',
    };
    final now = DateTime.now();
    final selectedDay = DateTime(now.year, now.month, 15);
    final originalPicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _SchedulePicker(
      [
        'BEGIN:VCALENDAR',
        for (final (index, room) in rooms.keys.indexed) ...[
          'BEGIN:VEVENT',
          'SUMMARY:${index == 0 ? 'Тестовое занятие' : 'Пара ${index + 1}'}${room == '3-424' ? ' ($room)' : ''}',
          'DTSTART;VALUE=DATE:${DateFormat('yyyyMMdd').format(selectedDay)}',
          if (room != '3-424' && room != '3-424/4')
            'LOCATION:${room == '3-418' ? 'УлГТУ ($room)' : 'Аудитория: $room'}',
          if (room == '3-424/4')
            r'DESCRIPTION:3-424/4\nГруппа: ПИБд-12'
          else
            'DESCRIPTION:Группа: ПИБд-12',
          'END:VEVENT',
        ],
        'END:VCALENDAR',
      ].join('\r\n'),
    );
    addTearDown(() => FilePickerPlatform.instance = originalPicker);
    await tester.runAsync(() async {
      await db
          .into(db.tasks)
          .insert(
            TasksCompanion.insert(title: 'Личная задача', dueTime: selectedDay),
          );
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Расписание'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выбрать файл .ics'));
    await tester.pumpAndSettle();
    expect(find.text('Добавлено занятий: ${rooms.length}.'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Расписание'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    expect(find.text('Тестовое занятие'), findsNothing);
    final cardTop = tester.getTopLeft(dayHeader).dy;
    final closing = await tester.startGesture(tester.getCenter(dayHeader));
    await closing.moveBy(const Offset(0, 68));
    await tester.pump();
    expect(tester.getTopLeft(dayHeader).dy, closeTo(cardTop + 68, 1));
    await closing.moveBy(const Offset(0, 105));
    await closing.up();
    await tester.pumpAndSettle();
    expect(dayHeader, findsNothing);
    await tester.tap(find.text('Расписание'));
    await tester.pumpAndSettle();
    expect(find.text('Выбрать файл .ics'), findsOneWidget);
    expect(find.text('Тестовое занятие'), findsOneWidget);
    final scheduleContext = tester.element(find.text('Тестовое занятие'));
    final providers = ProviderScope.containerOf(scheduleContext);
    await tester.runAsync(() => providers.read(buildingsProvider.future));
    await tester.pumpAndSettle();
    for (final entry in rooms.entries) {
      final room = find.widgetWithText(ActionChip, entry.key);
      await tester.scrollUntilVisible(
        room,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(room);
      await tester.pump();
      expect(
        tester.widget<MapScreen>(find.byType(MapScreen)).focusBuildingId,
        entry.value,
      );
      await tester.tap(find.widgetWithText(TextButton, 'Карта кампуса'));
      await tester.pumpAndSettle();
    }
    final trash = find.byTooltip('Удалить расписание');
    await tester.tap(trash);
    await tester.pumpAndSettle();
    expect(find.text('Удалить расписание?'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(trash, findsOneWidget);

    await tester.tap(trash);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(find.text('Пока нет занятий'), findsOneWidget);
    expect(trash, findsNothing);

    await tester.tap(find.widgetWithText(TextButton, 'Расписание'));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarNavigation), findsOneWidget);

    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    expect(find.text('Личная задача'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });
}

class _SchedulePicker extends FilePickerPlatform {
  _SchedulePicker(this.content);

  final String content;

  @override
  Future<PlatformFile> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => _ScheduleFile(content);
}

final class _ScheduleFile extends PlatformFile {
  _ScheduleFile(this.content);

  final String content;

  @override
  Stream<Uint8List> readAsByteStream() =>
      Stream.value(Uint8List.fromList(utf8.encode(content)));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
