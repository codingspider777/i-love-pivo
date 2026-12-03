import 'package:flutter/material.dart';
import 'package:salamanca/shared/widgets/glass_panel.dart';
import 'package:go_router/go_router.dart';
import 'package:salamanca/core/utils/date_utils.dart';
import 'package:salamanca/features/calendar/day_screen.dart';
import 'package:salamanca/features/calendar/calendar_task_sheet.dart';
import 'package:salamanca/features/calendar/month_screen.dart';
import 'package:salamanca/features/calendar/week_screen.dart';
import 'package:salamanca/features/calendar/year_screen.dart';
import 'package:salamanca/features/tasks/tasks_screen.dart';
import 'package:salamanca/features/tasks/statistics_screen.dart';
import 'package:salamanca/features/map/map_screen.dart';
import 'package:salamanca/features/settings/settings_screen.dart';
import 'package:salamanca/features/schedule/schedule_import_screen.dart';
import 'package:salamanca/features/tasks/task_details_screen.dart';
import 'package:salamanca/features/tasks/task_editor_screen.dart';

/// Мягкий переход: fade + лёгкий подъём.
CustomTransitionPage<void> _page(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 280),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    transitionsBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

Page<void> _sectionPage(
  BuildContext context,
  GoRouterState state,
  Widget child,
) {
  final origin = state.extra;
  if (origin is! Rect || MediaQuery.disableAnimationsOf(context)) {
    return NoTransitionPage<void>(key: state.pageKey, child: child);
  }

  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 720),
    reverseTransitionDuration: const Duration(milliseconds: 600),
    transitionsBuilder: (context, animation, _, child) {
      final progress = Curves.easeInOutCubicEmphasized.transform(
        animation.value,
      );
      final theme = Theme.of(context);
      return ClipRRect(
        clipper: _SectionReveal(
          origin,
          progress,
          isFullScreen: animation.isCompleted,
        ),
        clipBehavior: Clip.antiAlias,
        child: ColoredBox(
          color: theme.colorScheme.surface,
          child: GlassBackground(
            enabled: theme.scaffoldBackgroundColor == Colors.transparent,
            child: child,
          ),
        ),
      );
    },
  );
}

class _SectionReveal extends CustomClipper<RRect> {
  const _SectionReveal(
    this.origin,
    this.progress, {
    required this.isFullScreen,
  });

  final Rect origin;
  final double progress;
  final bool isFullScreen;

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(
    Rect.lerp(origin, Offset.zero & size, progress)!,
    Radius.circular(isFullScreen ? 0 : 28),
  );

  @override
  bool shouldReclip(_SectionReveal oldClipper) =>
      origin != oldClipper.origin ||
      progress != oldClipper.progress ||
      isFullScreen != oldClipper.isFullScreen;
}

GoRouter createAppRouter({List<RouteBase> extraRoutes = const []}) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (context, state) => _sectionPage(
          context,
          state,
          MonthScreen(
            initialDate: dateFromParam(state.uri.queryParameters['date']),
          ),
        ),
      ),
      GoRoute(
        path: '/year',
        pageBuilder: (context, state) => _sectionPage(
          context,
          state,
          YearScreen(
            date:
                dateFromParam(state.uri.queryParameters['date']) ??
                dateOnly(DateTime.now()),
          ),
        ),
      ),
      GoRoute(
        path: '/tasks',
        pageBuilder: (context, state) =>
            _sectionPage(context, state, const TasksScreen()),
      ),
      GoRoute(
        path: '/schedule/import',
        pageBuilder: (context, state) =>
            _sectionPage(context, state, const ScheduleImportScreen()),
      ),
      GoRoute(
        path: '/statistics',
        pageBuilder: (context, state) =>
            _sectionPage(context, state, const StatisticsScreen()),
      ),
      GoRoute(
        path: '/week',
        pageBuilder: (context, state) => _sectionPage(
          context,
          state,
          WeekScreen(
            initialDate: dateFromParam(state.uri.queryParameters['date']),
          ),
        ),
      ),
      GoRoute(
        path: '/day/:date',
        pageBuilder: (context, state) {
          final date =
              dateFromParam(state.pathParameters['date']) ??
              dateOnly(DateTime.now());
          return _sectionPage(context, state, DayScreen(date: date));
        },
      ),
      // '/task/new' должен идти раньше '/task/:id'.
      GoRoute(
        path: '/task/new',
        pageBuilder: (context, state) {
          final query = state.uri.queryParameters;
          final inSheet = query['sheet'] == '1';
          final extra = state.extra;
          final editor = TaskEditorScreen(
            initialDate: dateFromParam(query['date']),
            initialTitle: query['title'],
            initialBuildingId: query['building'],
            inSheet: inSheet,
          );
          return inSheet
              ? calendarTaskPage(
                  context,
                  state.pageKey,
                  editor,
                  revealed: extra is double ? extra : 0,
                )
              : _page(state, editor);
        },
      ),
      GoRoute(
        path: '/task/:id/edit',
        pageBuilder: (context, state) =>
            _page(state, TaskEditorScreen(taskId: state.pathParameters['id'])),
      ),
      GoRoute(
        path: '/map',
        pageBuilder: (context, state) {
          final selectionMode = state.uri.queryParameters['select'] == '1';
          final screen = MapScreen(
            focusBuildingId: state.uri.queryParameters['building'],
            selectionMode: selectionMode,
          );
          return selectionMode
              ? _page(state, screen)
              : _sectionPage(context, state, screen);
        },
      ),
      GoRoute(
        path: '/task/:id',
        pageBuilder: (context, state) => _page(
          state,
          TaskDetailsScreen(taskId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/settings',
        pageBuilder: (context, state) =>
            _sectionPage(context, state, const SettingsScreen()),
      ),
      ...extraRoutes,
    ],
  );
}
