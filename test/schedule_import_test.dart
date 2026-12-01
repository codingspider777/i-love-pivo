import 'package:flutter_test/flutter_test.dart';
import 'package:salamanca/features/schedule/ics_schedule.dart';

void main() {
  test('Imports folded and escaped descriptions, timed and whole-day events', () {
    final preview = parseSchedule(r'''
BEGIN:VCALENDAR
BEGIN:VEVENT
SUMMARY:Лабораторная
DTSTART:20261202T090000
LOCATION:Аудитория 1\, корпус 2
DESCRIPTION:Первая строка\nВторая
  строка
END:VEVENT
BEGIN:VEVENT
SUMMARY:Экзамен
DTSTART;VALUE=DATE:20261203
END:VEVENT
END:VCALENDAR
''');
    expect(preview.skipped, 0);
    expect(preview.tasks.first.time?.hour, 9);
    expect(preview.tasks.first.description, 'Аудитория 1, корпус 2\nПервая строка\nВторая строка');
    expect(preview.tasks.last.date, DateTime(2026, 12, 3));
    expect(preview.tasks.last.time, isNull);
  });

  test('Expands a weekly class and excludes a cancelled occurrence', () {
    final preview = parseSchedule('''
BEGIN:VCALENDAR
BEGIN:VEVENT
SUMMARY:Семинар
DTSTART:20261201T090000
RRULE:FREQ=WEEKLY;COUNT=3;BYDAY=TU
EXDATE:20261208T090000
END:VEVENT
END:VCALENDAR
''');
    expect(preview.tasks.map((task) => task.date), [DateTime(2026, 12, 1), DateTime(2026, 12, 15)]);
  });

  test('Rejects an unrelated file and skips malformed dates', () {
    expect(() => parseSchedule('title,date'), throwsFormatException);
    final preview = parseSchedule('''
BEGIN:VCALENDAR
BEGIN:VEVENT
SUMMARY:Некорректная запись
DTSTART:20260231T090000
END:VEVENT
END:VCALENDAR
''');
    expect(preview.tasks, isEmpty);
    expect(preview.skipped, 1);
  });
}
