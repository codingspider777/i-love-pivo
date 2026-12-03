import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:salamanca/core/utils/platform_utils.dart';

Future<Directory> _folder(int taskId) async {
  final support = await getApplicationSupportDirectory();
  return Directory('${support.path}/task-attachments/$taskId');
}

Future<void> discardTaskAttachments(int taskId) async {
  try {
    final directory = await _folder(taskId);
    if (await directory.exists()) await directory.delete(recursive: true);
  } on MissingPluginException {
    // File storage is unavailable in widget tests.
  } on FileSystemException catch (error) {
    debugPrint('Task attachments: $error');
  }
}

final taskAttachmentsProvider = FutureProvider.autoDispose.family<List<File>, int>((ref, taskId) async {
  final root = await _folder(taskId);
  if (!await root.exists()) return [];
  final files = <File>[];
  await for (final entity in root.list(followLinks: false)) {
    if (entity is! Directory || !entity.uri.pathSegments.any((segment) => segment.startsWith('item-'))) continue;
    await for (final file in entity.list(followLinks: false)) {
      if (file is File) files.add(file);
    }
  }
  return files..sort((a, b) => a.uri.pathSegments.last.compareTo(b.uri.pathSegments.last));
});

class TaskAttachments extends ConsumerStatefulWidget {
  const TaskAttachments({super.key, required this.taskId});
  final int taskId;

  @override
  ConsumerState<TaskAttachments> createState() => _TaskAttachmentsState();
}

class _TaskAttachmentsState extends ConsumerState<TaskAttachments> {
  static const _previewChannel = MethodChannel('daydock/attachments');
  static const _imageExtensions = ['png', 'jpg', 'jpeg', 'gif', 'webp'];
  bool _busy = false;

  void _report(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _add() async {
    setState(() => _busy = true);
    try {
      final picked = await FilePicker.pickFiles(type: FileType.custom,
          allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'heic', 'gif', 'webp', 'doc', 'docx', 'txt', 'rtf', 'xls', 'xlsx', 'ppt', 'pptx']);
      if (picked.isEmpty) return;
      final root = await _folder(widget.taskId);
      await root.create(recursive: true);
      var failures = 0;
      for (final file in picked) {
        final name = file.name.replaceAll(RegExp(r'[/\\\x00-\x1F]'), '_');
        if (name.isEmpty || name == '.' || name == '..') {
          failures++;
          continue;
        }
        final pending = await root.createTemp('pending-');
        try {
          final sink = File('${pending.path}/$name').openWrite();
          try {
            await sink.addStream(file.readAsByteStream());
          } finally {
            await sink.close();
          }
          final suffix = pending.uri.pathSegments.where((segment) => segment.isNotEmpty).last.substring(8);
          await pending.rename('${root.path}/item-$suffix');
        } catch (_) {
          failures++;
          await pending.delete(recursive: true);
        }
      }
      if (failures != 0) _report('Не удалось прикрепить файлов: $failures');
    } catch (_) {
      _report('Не удалось выбрать вложение');
    } finally {
      if (mounted) {
        ref.invalidate(taskAttachmentsProvider(widget.taskId));
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _open(File file) async {
    try {
      // iPhone: системный предпросмотр QuickLook (нативный код в AppDelegate.swift).
      if (isIOS) {
        await _previewChannel.invokeMethod<void>('preview', file.path);
        return;
      }
      // Android и остальные платформы: картинки показываем во встроенном просмотрщике.
      final extension = file.path.split('.').last.toLowerCase();
      if (_imageExtensions.contains(extension) && mounted) {
        await showDialog<void>(
          context: context,
          builder: (_) => Dialog(
            child: InteractiveViewer(child: Image.file(file)),
          ),
        );
        return;
      }
      // Остальные файлы открываем во внешнем приложении (PDF, документы и т.д.).
      final result = await OpenFilex.open(file.path);
      if (result.type == ResultType.noAppToOpen) {
        _report('Нет приложения для открытия этого файла');
      } else if (result.type != ResultType.done) {
        _report('Не удалось открыть вложение');
      }
    } catch (_) {
      _report('Не удалось открыть вложение');
    }
  }

  Future<void> _remove(File file) async {
    try {
      await file.parent.delete(recursive: true);
      if (mounted) ref.invalidate(taskAttachmentsProvider(widget.taskId));
    } catch (_) {
      _report('Не удалось удалить вложение');
    }
  }

  @override
  Widget build(BuildContext context) {
    final files = ref.watch(taskAttachmentsProvider(widget.taskId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (files.isLoading) const Text('Загружаем вложения…'),
        if (files.hasError) const Text('Не удалось загрузить вложения'),
        for (final file in files.value ?? const <File>[])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.insert_drive_file_outlined),
            title: Text(file.uri.pathSegments.last),
            onTap: () => _open(file),
            trailing: IconButton(
              tooltip: 'Удалить вложение',
              icon: const Icon(Icons.close),
              onPressed: _busy ? null : () => _remove(file),
            ),
          ),
        OutlinedButton.icon(
          onPressed: _busy ? null : _add,
          icon: const Icon(Icons.attach_file),
          label: const Text('Прикрепить файлы'),
        ),
      ],
    );
  }
}
