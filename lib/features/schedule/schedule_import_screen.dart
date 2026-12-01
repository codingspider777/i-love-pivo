import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:salamanca/core/utils/date_utils.dart';
import 'package:salamanca/data/database.dart';
import 'package:salamanca/data/providers.dart';
import 'package:salamanca/features/schedule/ics_schedule.dart';

class ScheduleImportScreen extends ConsumerStatefulWidget {
  const ScheduleImportScreen({super.key});

  @override
  ConsumerState<ScheduleImportScreen> createState() => _ScheduleImportScreenState();
}

class _ScheduleImportScreenState extends ConsumerState<ScheduleImportScreen> {
  SchedulePreview? _preview;
  String? _fileName;
  String? _message;
  var _busy = false;

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['ics']);
      if (file == null || !mounted) return;
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in file.readAsByteStream()) {
        if (bytes.length + chunk.length > 5 * 1024 * 1024) {
          throw const FormatException('Размер файла превышает 5 МБ');
        }
        bytes.add(chunk);
      }
      final preview = parseSchedule(utf8.decode(bytes.takeBytes()));
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _fileName = file.name;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _preview = null;
        _fileName = null;
        _message = error is FormatException ? error.message : 'Не удалось прочитать файл .ics';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final preview = _preview;
    if (preview == null || preview.tasks.isEmpty) return;
    setState(() => _busy = true);
    try {
      final db = ref.read(databaseProvider);
      final added = await db.transaction(() async {
        final existing = {
          for (final row in await db.tasksDao.getAllTasks())
            (row.title, row.dueTime, row.hasTime),
        };
        final inserts = <TasksCompanion>[];
        for (final task in preview.tasks) {
          if (existing.add((task.title, task.dueTime, task.time != null))) {
            inserts.add(task.toCompanion());
          }
        }
        await db.batch((batch) => batch.insertAll(db.tasks, inserts));
        return inserts.length;
      });
      if (!mounted) return;
      setState(() {
        _preview = null;
        _fileName = null;
        _message = 'Добавлено: $added. Пропущено совпадений: ${preview.tasks.length - added}.';
      });
    } catch (_) {
      if (mounted) setState(() => _message = 'Не удалось сохранить расписание');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final locale = Localizations.localeOf(context).toString();
    return Scaffold(
      appBar: AppBar(title: const Text('Добавить расписание')),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 1 + (preview?.tasks.length ?? 0),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Экспортируйте расписание в файл .ics, выберите его и проверьте список занятий перед добавлением.'),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pick,
                  icon: const Icon(Icons.file_upload_outlined),
                  label: const Text('Выбрать файл .ics'),
                ),
                if (_fileName != null) Text(_fileName!),
                if (preview != null) Text('Событий: ${preview.tasks.length}. Пропущено: ${preview.skipped}.'),
                if (_message != null) Text(_message!),
                if (_busy) const LinearProgressIndicator(),
                if (preview != null && preview.tasks.isNotEmpty)
                  FilledButton(onPressed: _busy ? null : _import, child: const Text('Добавить в календарь')),
              ],
            );
          }
          final task = preview!.tasks[index - 1];
          return ListTile(
            title: Text(task.title),
            subtitle: Text('${formatLongDate(task.date, locale)} · ${task.time == null ? 'Весь день' : DateFormat.Hm(locale).format(task.dueTime)}'),
          );
        },
      ),
    );
  }
}
