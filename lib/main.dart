import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:salamanca/core/router/app_router.dart';
import 'package:salamanca/core/theme/app_theme.dart';
import 'package:salamanca/features/settings/settings.dart';
import 'package:salamanca/features/tasks/providers/tasks_provider.dart';
import 'package:salamanca/features/widget/widget_service.dart';
import 'package:salamanca/shared/widgets/launch_fade.dart';
import 'package:salamanca/shared/widgets/glass_panel.dart';
import 'package:salamanca/features/settings/appearance_choice.dart';

import 'core/services/notification_service.dart';

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService(),
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = AppSettings();
  try {
    await settings.load();
  } catch (error) {
    debugPrint('Settings: $error');
  }
  final service = NotificationService();
  // The planner remains usable if the OS notification service is unavailable.
  try {
    await service.init();
  } catch (error) {
    debugPrint('Notifications: $error');
  }
  try {
    await WidgetBackground.init();
  } catch (error) {
    debugPrint('Home screen widget: $error');
  }
  runApp(
    ProviderScope(
      overrides: [
        settingsProvider.overrideWithValue(settings),
        notificationServiceProvider.overrideWithValue(service),
      ],
      child: const MyApp(showLaunchFade: true),
    ),
  );
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key, this.showLaunchFade = false});

  final bool showLaunchFade;
  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  late final GoRouter _router = createAppRouter();
  late final AppSettings _settings;
  Timer? _remindersTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _settings = ref.read(settingsProvider)..addListener(_refreshReminders);
  }

  /// Серия быстрых изменений (импорт расписания, перетаскивание)
  /// пересоздаёт напоминания один раз, а не на каждое изменение.
  void _refreshReminders() {
    _remindersTimer?.cancel();
    _remindersTimer = Timer(const Duration(milliseconds: 500), _syncReminders);
  }

  void _syncReminders() {
    if (!mounted) return;
    final tasks = ref.read(tasksStreamProvider).value;
    if (tasks == null) return;
    ref
        .read(notificationServiceProvider)
        .synchronize(
          tasks,
          enabled: _settings.notifications,
          sound: _settings.sound,
          minutes: _settings.reminderMinutes,
        )
        .catchError((Object error) {
          debugPrint('Reminders: $error');
        });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshReminders();
  }

  @override
  void dispose() {
    _remindersTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _settings.removeListener(_refreshReminders);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Любое изменение задач/категорий перерисовывает виджет на рабочем столе.
    ref.watch(widgetSyncProvider);
    ref.listen(tasksStreamProvider, (_, next) {
      if (next.hasValue) _refreshReminders();
    });
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => MaterialApp.router(
        title: 'DayDock',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: _settings.theme,
        routerConfig: _router,
        builder: (context, child) {
          final content = GlassBackground(enabled: _settings.glass, child: child!);
          if (!widget.showLaunchFade) return content;
          return LaunchFade(child: AppearanceChoice(settings: _settings, child: content));
        },
        locale: const Locale('ru'),
        supportedLocales: const [Locale('ru'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
      ),
    );
  }
}
