import 'package:flutter/material.dart';
import 'package:salamanca/core/utils/date_utils.dart';
import 'package:salamanca/data/models/task.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class SchedulePreview {
  const SchedulePreview(this.tasks, this.skipped);
  final List<Task> tasks;
  final int skipped;
}

SchedulePreview parseSchedule(String source) {
  final lines = source
      .replaceFirst('\uFEFF', '')
      .replaceAll(RegExp(r'\r?\n[ \t]'), '')
      .split(RegExp(r'\r\n|\n|\r'));
  if (!lines.any((line) => line.trim().toUpperCase() == 'BEGIN:VCALENDAR')) {
    throw const FormatException('Файл не содержит календарь VCALENDAR');
  }
  tz_data.initializeTimeZones();
  final tasks = <Task>[];
  var skipped = 0;
  Map<String, (String, String)>? fields;
  var nested = 0;
  for (final line in lines) {
    final marker = line.trim().toUpperCase();
    if (marker == 'BEGIN:VEVENT') {
      fields = {};
      nested = 0;
    } else if (fields != null && marker == 'END:VEVENT') {
      final event = _readEvent(fields);
      if (event.isEmpty) skipped++;
      tasks.addAll(event);
      fields = null;
    } else if (fields != null && marker.startsWith('BEGIN:')) {
      nested++;
    } else if (fields != null && marker.startsWith('END:')) {
      nested--;
    } else if (fields != null && nested == 0) {
      final colon = line.indexOf(':');
      if (colon < 1) continue;
      final property = line.substring(0, colon);
      final key = property.split(';').first.toUpperCase();
      final value = line.substring(colon + 1);
      final previous = fields[key];
      fields[key] = (property, key == 'EXDATE' && previous != null ? '${previous.$2},$value' : value);
    }
  }
  tasks.sort((a, b) => a.dueTime.compareTo(b.dueTime));
  return SchedulePreview(tasks, skipped);
}

List<Task> _readEvent(Map<String, (String, String)> fields) {
  final start = fields['DTSTART'];
  final summary = _unescape(fields['SUMMARY']?.$2 ?? '').trim();
  final title = String.fromCharCodes(summary.runes.take(100));

  if (start == null || title.isEmpty || fields['STATUS']?.$2.toUpperCase() == 'CANCELLED') {
    return [];
  }
  final timed = start.$2.contains('T');
  final parsed = _parseDate(start.$2, header: start.$1);
  if (parsed == null) return [];
  final description = [
    _unescape(fields['LOCATION']?.$2 ?? ''),
    _unescape(fields['DESCRIPTION']?.$2 ?? ''),
  ].where((part) => part.isNotEmpty).join('\n');
  final exclusions = (fields['EXDATE']?.$2 ?? '')
      .split(',')
      .map((value) => _parseDate(value, header: fields['EXDATE']?.$1))
      .whereType<DateTime>()
      .toSet();
  final ruleText = fields['RRULE']?.$2;
  final dates = ruleText == null
      ? [parsed]
      : _recurrences(parsed, ruleText);
  return [
    for (final date in dates)
      if (!dateOnly(date).isBefore(kFirstDay) &&
          !dateOnly(date).isAfter(kLastDay) &&
          !exclusions.contains(date))
        Task(
          id: 0,
          fromSchedule: true,
          title: title,
          description: description,
          date: dateOnly(date),
          time: timed ? TimeOfDay.fromDateTime(date) : null,
        ),
  ];
}

List<DateTime> _recurrences(DateTime start, String text) {
  final rule = <String, String>{};
  for (final item in text.toUpperCase().split(';')) {
    final parts = item.split('=');
    if (parts.length == 2) rule[parts.first] = parts.last;
  }
  final frequency = rule['FREQ'];
  if (frequency != 'DAILY' && frequency != 'WEEKLY') return [];
  if (rule.keys.any((key) => !{'FREQ', 'COUNT', 'UNTIL', 'INTERVAL', 'BYDAY', 'WKST'}.contains(key))) return [];
  if (rule['WKST'] != null && rule['WKST'] != 'MO') return [];
  final limit = (int.tryParse(rule['COUNT'] ?? '') ?? 366).clamp(0, 1000);
  final interval = int.tryParse(rule['INTERVAL'] ?? '') ?? 1;
  if (interval < 1) return [];
  final untilText = rule['UNTIL'] ?? '';
  final until = _parseDate(untilText);
  if (untilText.isNotEmpty && until == null) return [];
  const weekdays = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
  final byDay = rule['BYDAY']?.split(',');
  final dates = <DateTime>[];
  for (var offset = 0; offset < 3660 && dates.length < limit; offset++) {
    final date = DateTime(start.year, start.month, start.day + offset,
        start.hour, start.minute, start.second);
    if (until != null && (untilText.contains('T') ? date : dateOnly(date)).isAfter(until)) break;
    final period = frequency == 'DAILY' ? offset : (offset + start.weekday - 1) ~/ 7;
    if (period % interval != 0) continue;
    if (byDay != null && !byDay.contains(weekdays[date.weekday - 1])) continue;
    if (byDay == null && frequency == 'WEEKLY' && date.weekday != start.weekday) continue;
    dates.add(date);
  }
  return dates;
}

DateTime? _parseDate(String value, {String? header}) {
  final match = RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z)?)?$').firstMatch(value.trim());
  if (match == null) return null;
  final parts = [for (var index = 1; index <= 6; index++) int.parse(match[index] ?? '0')];
  final [year, month, day, hour, minute, second] = parts;
  final utc = DateTime.utc(year, month, day, hour, minute, second);
  if (utc.year != year || utc.month != month || utc.day != day ||
      utc.hour != hour || utc.minute != minute || utc.second != second) {
    return null;
  }
  if (match[7] != null) return utc.toLocal();
  final zone = RegExp(r'(?:^|;)TZID="?([^";]+)"?', caseSensitive: false)
      .firstMatch(header ?? '')?[1];
  if (zone != null) {
    try {
      return DateTime.fromMillisecondsSinceEpoch(
        tz.TZDateTime(tz.getLocation(zone), year, month, day, hour, minute, second)
            .millisecondsSinceEpoch,
      );
    } on tz.LocationNotFoundException {
      return null;
    }
  }
  return DateTime(year, month, day, hour, minute, second);
}

String _unescape(String text) =>
    text.replaceAllMapped(RegExp(r'\\([nN,;\\])'), (match) {
      final char = match[1]!;
      return char.toLowerCase() == 'n' ? '\n' : char;
    });
