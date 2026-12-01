import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:salamanca/shared/widgets/glass_panel.dart';

class PlannerMenu extends StatelessWidget {
  const PlannerMenu({super.key});

  @override
  Widget build(BuildContext context) => Drawer(
        backgroundColor: Colors.transparent,
        child: GlassPanel(
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: [
                ListTile(title: Text('DayDock', style: Theme.of(context).textTheme.headlineSmall)),
                for (final item in const [
                  ('Календарь', Icons.calendar_month_outlined, '/'),
                  ('Задачи', Icons.checklist, '/tasks'),
                  ('Статистика', Icons.bar_chart, '/statistics'),
                  ('Расписание', Icons.file_upload_outlined, '/schedule/import'),
                  ('Карта кампуса', Icons.map_outlined, '/map'),
                  ('Настройки', Icons.settings_outlined, '/settings'),
                ])
                  ListTile(
                    leading: Icon(item.$2),
                    title: Text(item.$1),
                    onTap: () {
                      Navigator.of(context).pop();
                      if (item.$3 != '/') context.push(item.$3);
                    },
                  ),
              ],
            ),
          ),
        ),
      );
}
