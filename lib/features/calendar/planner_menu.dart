import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:salamanca/features/settings/settings.dart';
import 'package:salamanca/shared/widgets/glass_panel.dart';

class PlannerMenu extends ConsumerWidget {
  const PlannerMenu({
    super.key,
    required this.onSelected,
    required this.currentLocation,
  });

  final void Function(String, Rect) onSelected;
  final String currentLocation;

  static void show(BuildContext context) {
    final router = GoRouter.of(context);
    final currentLocation = GoRouterState.of(context).uri.path;
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black26,
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 480),
      pageBuilder: (context, _, _) => SafeArea(
        minimum: const EdgeInsets.all(14),
        child: Padding(
          padding: const EdgeInsets.only(top: 58),
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: PlannerMenu(
              currentLocation: currentLocation,
              onSelected: (location, source) {
                final navigator = Navigator.of(context);
                if (location == currentLocation) {
                  navigator.pop();
                  return;
                }
                // Keep the menu beneath the section as the destination of
                // the reverse animation.
                router.push(location, extra: source);
              },
            ),
          ),
        ),
      ),
      transitionBuilder: (context, animation, _, child) {
        final progress = animation.drive(
          CurveTween(curve: Curves.easeOutCubic),
        );
        return FadeTransition(
          opacity: progress,
          child: SlideTransition(
            position: progress.drive(
              Tween(begin: const Offset(-.04, 0), end: Offset.zero),
            ),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => SizedBox(
        width: 272,
        child: GlassPanel(
          radius: 32,
          glassOpacity: lerpDouble(.98, .46, settings.menuTransparency),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(13, 9, 13, 12),
                  child: Text('DayDock', style: theme.textTheme.titleLarge),
                ),
                for (final (label, icon, location) in const [
                  ('Календарь', Icons.calendar_month_outlined, '/'),
                  ('Задачи', Icons.checklist, '/tasks'),
                  ('Статистика', Icons.bar_chart, '/statistics'),
                  ('Карта кампуса', Icons.map_outlined, '/map'),
                  ('Настройки', Icons.settings_outlined, '/settings'),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Builder(
                      builder: (itemContext) => Material(
                        color: location == currentLocation
                            ? colors.primary.withValues(alpha: .13)
                            : colors.surface.withValues(alpha: .34),
                        shape: const StadiumBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: Icon(icon, size: 22),
                          title: Text(label),
                          selected: location == currentLocation,
                          minTileHeight: 48,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                          ),
                          onTap: () {
                            final tile =
                                itemContext.findRenderObject()! as RenderBox;
                            final overlay =
                                Navigator.of(itemContext).overlay!.context
                                        .findRenderObject()!
                                    as RenderBox;
                            final origin = tile.localToGlobal(
                              Offset.zero,
                              ancestor: overlay,
                            );
                            onSelected(location, origin & tile.size);
                          },
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
