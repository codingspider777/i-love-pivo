import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:salamanca/data/providers.dart';
import 'package:salamanca/features/schedule/ics_schedule.dart';
import 'package:salamanca/features/calendar/planner_app_bar.dart';
import 'package:salamanca/features/map/models/map_building.dart';
import 'package:salamanca/features/tasks/providers/tasks_provider.dart';
import 'package:salamanca/shared/widgets/glass_panel.dart';

class ScheduleImportScreen extends ConsumerStatefulWidget {
  const ScheduleImportScreen({super.key});

  @override
  ConsumerState<ScheduleImportScreen> createState() =>
      _ScheduleImportScreenState();
}

class _ScheduleImportScreenState extends ConsumerState<ScheduleImportScreen> {
  String? _message;
  var _busy = false;

  Future<void> _pick() async {
    final db = ref.read(databaseProvider);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['ics'],
      );
      if (file == null) return;
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in file.readAsByteStream()) {
        if (bytes.length + chunk.length > 5 * 1024 * 1024) {
          throw const FormatException('Размер файла превышает 5 МБ');
        }
        bytes.add(chunk);
      }
      final schedule = parseSchedule(utf8.decode(bytes.takeBytes()));
      if (schedule.tasks.isEmpty) {
        throw const FormatException('В файле нет занятий для импорта');
      }
      final added = await db.transaction(() async {
        final existing = {
          for (final row in await db.tasksDao.getAllTasks())
            if (row.fromSchedule) (row.title, row.dueTime, row.hasTime),
        };
        final inserts = [
          for (final task in schedule.tasks)
            if (existing.add((task.title, task.dueTime, task.time != null)))
              task.toCompanion(),
        ];
        await db.batch((batch) => batch.insertAll(db.tasks, inserts));
        return inserts.length;
      });
      if (!mounted) return;
      final duplicates = schedule.tasks.length - added;
      setState(() {
        _message =
            'Добавлено занятий: $added.'
            '${duplicates == 0 ? '' : ' Совпадений: $duplicates.'}'
            '${schedule.skipped == 0 ? '' : ' Пропущено: ${schedule.skipped}.'}';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error is FormatException
            ? error.message
            : 'Не удалось импортировать расписание';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDelete() async {
    final errors = Theme.of(context).colorScheme.error;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить расписание?'),
        content: const Text(
          'Все импортированные занятия будут удалены. Ваши задачи сохранятся.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: errors),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;

    final db = ref.read(databaseProvider);
    setState(() => _busy = true);
    try {
      await (db.delete(db.tasks)..where((row) => row.fromSchedule)).go();
      if (mounted) setState(() => _message = 'Расписание удалено');
    } catch (_) {
      if (mounted) setState(() => _message = 'Не удалось удалить расписание');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lessons =
        ref.watch(tasksProvider).where((task) => task.fromSchedule).toList()
          ..sort((a, b) => a.dueTime.compareTo(b.dueTime));
    final locale = Localizations.localeOf(context).toString();
    final dates = DateFormat('EEEE, d MMMM', locale);
    final theme = Theme.of(context);
    final buildings =
        ref.watch(buildingsProvider).value ?? const <MapBuilding>[];
    final buildingsById = {
      for (final building in buildings) building.id: building,
    };
    final buildingsByCorpus = {
      for (final building in buildings)
        if (building.corpusNumber != null) building.corpusNumber!: building,
    };
    return Scaffold(
      appBar: plannerAppBar(
        context,
        'Расписание',
        actions: [
          if (lessons.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: GlassPanel(
                radius: 26,
                child: IconButton(
                  tooltip: 'Удалить расписание',
                  onPressed: _busy ? null : _confirmDelete,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ),
            ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 1 + lessons.length,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Выберите файл .ics, чтобы загрузить расписание.'),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pick,
                  icon: const Icon(Icons.file_upload_outlined),
                  label: const Text('Выбрать файл .ics'),
                ),
                if (_message != null) Text(_message!),
                if (_busy) const LinearProgressIndicator(),
                if (!_busy && lessons.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Text('Пока нет занятий'),
                  ),
                const SizedBox(height: 12),
              ],
            );
          }
          final task = lessons[index - 1];
          final startsDay = index == 1 || task.date != lessons[index - 2].date;
          final prefixedRooms = [
            ..._roomWithPrefix.allMatches(task.description),
            ..._roomWithPrefix.allMatches(task.title),
          ];
          final roomMatches = prefixedRooms.isNotEmpty
              ? prefixedRooms
              : [
                  ?(_labeledRoom.firstMatch(task.description) ??
                      _roomLine.firstMatch(task.description)),
                  ?_labeledRoom.firstMatch(task.title),
                ];
          final locations = <String, MapBuilding>{};
          for (final room in roomMatches) {
            final building = buildingsByCorpus[int.parse(room.group(2)!)];
            if (building != null) {
              final label = room
                  .group(1)!
                  .replaceAll(RegExp(r'[\s\u200B\uFEFF]'), '');
              locations[label] = building;
            }
          }
          if (locations.isEmpty) {
            final explicit = _explicitCorpus.firstMatch(task.description);
            final number = int.tryParse(explicit?.group(1) ?? '');
            final building =
                buildingsByCorpus[number] ?? buildingsById[task.buildingId];
            if (building != null) {
              locations[explicit?.group(0) ?? building.name] = building;
            }
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (startsDay)
                Padding(
                  padding: EdgeInsets.only(
                    top: index == 1 ? 12 : 20,
                    bottom: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          toBeginningOfSentenceCase(dates.format(task.date))!,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(child: Divider()),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassPanel(
                  radius: 24,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          task.time?.format(context) ?? 'Весь день',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(task.title, style: theme.textTheme.titleMedium),
                        if (locations.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final location in locations.entries)
                                  ActionChip(
                                    avatar: Icon(
                                      Icons.place_outlined,
                                      size: 18,
                                      color: theme.colorScheme.primary,
                                    ),
                                    backgroundColor:
                                        theme.colorScheme.primaryContainer,
                                    side: BorderSide.none,
                                    shape: const StadiumBorder(),
                                    label: Text(location.key),
                                    labelStyle: TextStyle(
                                      color:
                                          theme.colorScheme.onPrimaryContainer,
                                    ),
                                    tooltip:
                                        'Показать ${location.value.name} на карте',
                                    onPressed: () => context.push(
                                      '/map?building=${Uri.encodeQueryComponent(location.value.id)}',
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        if (task.description.isNotEmpty)
                          Text(
                            task.description,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

final _explicitCorpus = RegExp(
  r'(?:корпус(?:е|а)?|корп\.)\s*№?\s*([0-9]+)(?![0-9])',
  caseSensitive: false,
);
const _locationSeparator = r'[_/‐‑‒–—−-]';
const _roomEnd = r'(?![0-9])(?![_/‐‑‒–—−-][0-9])';
final _roomWithPrefix = RegExp(
  r'(?<![0-9_/‐‑‒–—−-])'
  r'(([1-9][0-9]?)(?:[^\S\r\n]|[\u200B\uFEFF])*'
  '$_locationSeparator'
  r'(?:[^\S\r\n]|[\u200B\uFEFF])*[0-9]+(?:[а-яёa-z](?![а-яёa-z]))?'
  r'(?:[^\S\r\n]*/[^\S\r\n]*[0-9]+[а-яёa-z]?)*)'
  '$_roomEnd',
  caseSensitive: false,
);
const _compactRoom =
    r'(([1-9])[0-9]{2,}[а-яёa-z]?)'
    '$_roomEnd'
    r'(?=\s|$|[,;.)])';
final _roomLine = RegExp(
  r'^[^\S\r\n]*' + _compactRoom,
  caseSensitive: false,
  multiLine: true,
);
final _labeledRoom = RegExp(
  r'(?:^|[\s(,;])(?:ауд(?:итория)?\.?|кабинет)'
  r'[^\S\r\n]*[:№]?[^\S\r\n]*'
  '$_compactRoom',
  caseSensitive: false,
  multiLine: true,
);
