import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:salamanca/features/settings/settings.dart';
import 'package:salamanca/main.dart';

class NotificationSettings extends ConsumerWidget {
  const NotificationSettings({super.key});

  Future<void> _permissions(BuildContext context, WidgetRef ref) async {
    try {
      final granted = await ref.read(notificationServiceProvider).requestPermissions();
      if (granted != false || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Разрешите уведомления DayDock в настройках устройства')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось запросить разрешение')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return Column(
      children: [
        const ListTile(
          title: Text('Напоминания о задачах'),
          subtitle: Text('Для задач с указанным временем'),
        ),
        ListTile(
          title: const Text('Разрешить уведомления на устройстве'),
          leading: const Icon(Icons.notifications_outlined),
          onTap: () => _permissions(context, ref),
        ),
        SwitchListTile(
          title: const Text('Уведомления'),
          value: settings.notifications,
          onChanged: (value) async {
            if (value) await _permissions(context, ref);
            await settings.update(enabled: value);
          },
        ),
        SwitchListTile(
          title: const Text('Звук'),
          value: settings.sound,
          onChanged: settings.notifications ? (value) => settings.update(playSound: value) : null,
        ),
        ListTile(
          title: const Text('Напомнить заранее'),
          trailing: DropdownButton<int>(
            value: settings.reminderMinutes,
            items: [
              for (final minutes in [0, 5, 15, 30, 60])
                DropdownMenuItem(
                  value: minutes,
                  child: Text(minutes == 0 ? 'В момент задачи' : 'За $minutes мин'),
                ),
            ],
            onChanged: settings.notifications
                ? (value) {
                    if (value != null) settings.update(minutes: value);
                  }
                : null,
          ),
        ),
      ],
    );
  }
}
