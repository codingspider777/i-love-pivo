import 'package:salamanca/features/calendar/planner_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:salamanca/features/settings/category_settings_section.dart';
import 'package:salamanca/features/settings/settings.dart';
import 'package:salamanca/features/settings/providers/settings_providers.dart';
import 'package:salamanca/features/settings/notification_settings.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Scaffold(
        appBar: plannerAppBar(context, 'Настройки'),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const ListTile(title: Text('Внешний вид')),
            RadioGroup<ThemeMode>(
              groupValue: settings.theme,
              onChanged: (value) {
                if (value != null) settings.update(themeMode: value);
              },
              child: const Column(
                children: [
                  RadioListTile(
                    value: ThemeMode.system,
                    title: Text('Как на устройстве'),
                  ),
                  RadioListTile(
                    value: ThemeMode.light,
                    title: Text('Светлая тема'),
                  ),
                  RadioListTile(
                    value: ThemeMode.dark,
                    title: Text('Тёмная тема'),
                  ),
                ],
              ),
            ),
            SwitchListTile(
              title: const Text('Стекло'),
              value: settings.glass,
              onChanged: (value) => settings.update(glassStyle: value),
            ),
            ListTile(
              title: const Text('Прозрачность меню'),
              trailing: Text('${(settings.menuTransparency * 100).round()}%'),
              subtitle: Slider(
                value: settings.menuTransparency,
                divisions: 10,
                onChanged: (value) =>
                    settings.update(menuGlassTransparency: value),
              ),
            ),
            const Divider(),
            const ListTile(
              title: Text('Календари'),
              subtitle: Text('Показывать задачи выбранных календарей'),
            ),
            for (final category in ref.watch(categoriesProvider))
              CheckboxListTile(
                value: !settings.hiddenCalendars.contains(category.id),
                title: Text(category.name),
                secondary: Icon(category.icon, color: category.color),
                onChanged: (visible) {
                  final hidden = {...settings.hiddenCalendars};
                  if (visible == true) {
                    hidden.remove(category.id);
                  } else {
                    hidden.add(category.id);
                  }
                  settings.update(hiddenCalendarIds: hidden);
                },
              ),
            const Divider(),
            const NotificationSettings(),
            const Divider(),
            const CategorySettingsSection(),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
