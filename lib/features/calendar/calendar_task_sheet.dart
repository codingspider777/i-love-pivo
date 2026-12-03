import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:salamanca/core/utils/date_utils.dart';
import 'package:salamanca/features/tasks/task_editor_screen.dart';

String calendarTaskLocation(DateTime date) =>
    '/task/new?date=${dateToParam(date)}&sheet=1';

const taskSheetOpenDuration = Duration(milliseconds: 540);
const taskSheetCloseDuration = Duration(milliseconds: 360);

CustomTransitionPage<void> calendarTaskPage(
  BuildContext context,
  LocalKey key,
  Widget editor, {
  double revealed = 0,
}) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return CustomTransitionPage<void>(
    key: key,
    opaque: false,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black38,
    transitionDuration: reduceMotion ? Duration.zero : taskSheetOpenDuration,
    reverseTransitionDuration: reduceMotion
        ? Duration.zero
        : taskSheetCloseDuration,
    child: _taskSheetLayout(editor),
    transitionsBuilder: (context, animation, _, child) =>
        _slideTaskSheet(animation, child, revealed),
  );
}

void showCalendarTaskSheet(
  BuildContext context, {
  required DateTime date,
  required double revealed,
  required ValueChanged<double> onReveal,
}) {
  Navigator.of(context, rootNavigator: true).push<void>(
    _CalendarTaskSheetRoute(
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      revealed: revealed,
      date: date,
      onReveal: onReveal,
    ),
  );
}

class _CalendarTaskSheetRoute extends PopupRoute<void> {
  _CalendarTaskSheetRoute({
    required this.barrierLabel,
    required this.reduceMotion,
    required this.revealed,
    required this.date,
    required this.onReveal,
  });

  @override
  final String barrierLabel;
  final bool reduceMotion;
  final double revealed;
  final DateTime date;
  final ValueChanged<double> onReveal;

  double _drag = 0;
  double? _closingFrom;
  double _closingAnimationValue = 1;

  double get _revealed {
    final value = animation!.value;
    final start = _closingFrom;
    if (start != null) {
      final progress = (1 - value / _closingAnimationValue).clamp(0.0, 1.0);
      return start * (1 - const Cubic(.2, .85, .3, 1.035).transform(progress));
    }

    return revealed + (1 - revealed) * Curves.easeOutCubic.transform(value);
  }

  void _reportReveal() => onReveal(_revealed * (1 - _drag));

  @override
  void install() {
    super.install();
    animation!.addListener(_reportReveal);
  }

  @override
  bool didPop(void result) {
    _closingFrom = _revealed;
    _closingAnimationValue = animation!.value == 0 ? 1 : animation!.value;
    return super.didPop(result);
  }

  @override
  void dispose() {
    animation!.removeListener(_reportReveal);
    super.dispose();
  }

  @override
  bool get barrierDismissible => true;

  @override
  Color get barrierColor => Colors.black38;

  @override
  Duration get transitionDuration =>
      reduceMotion ? Duration.zero : taskSheetOpenDuration;

  @override
  Duration get reverseTransitionDuration =>
      reduceMotion ? Duration.zero : taskSheetCloseDuration;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => _taskSheetLayout(
    TaskEditorScreen(
      initialDate: date,
      inSheet: true,
      onDismissProgress: (progress) {
        _drag = progress;
        _reportReveal();
      },
    ),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) => FractionalTranslation(
      translation: Offset(0, 1 - _revealed),
      child: child,
    ),
  );
}

Widget _slideTaskSheet(
  Animation<double> animation,
  Widget child,
  double revealed,
) => SlideTransition(
  position: animation.drive(
    Tween(
      begin: Offset(
        0,
        animation.status == AnimationStatus.reverse ? 1 : 1 - revealed,
      ),
      end: Offset.zero,
    ).chain(CurveTween(curve: Curves.easeOutCubic)),
  ),
  child: child,
);

Widget _taskSheetLayout(Widget editor) => SafeArea(
  bottom: false,
  child: Align(
    alignment: Alignment.bottomCenter,
    child: FractionallySizedBox(
      widthFactor: 1,
      heightFactor: .9,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: editor,
        ),
      ),
    ),
  ),
);

class TaskCreateHandle extends StatefulWidget {
  const TaskCreateHandle({
    super.key,
    required this.date,
    required this.onOpen,
    this.onReveal,
  });

  final DateTime date;
  final ValueChanged<double> onOpen;
  final ValueChanged<double>? onReveal;

  @override
  State<TaskCreateHandle> createState() => _TaskCreateHandleState();
}

class _TaskCreateHandleState extends State<TaskCreateHandle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(vsync: this)
    ..addListener(() {
      if (!_handingOff) widget.onReveal?.call(_reveal.value);
    });
  bool _handingOff = false;
  OverlayEntry? _preview;
  double _startY = 0;

  void _updateDrag(DragUpdateDetails details) {
    final distance = _startY - details.globalPosition.dy;
    _reveal.value = (distance / MediaQuery.sizeOf(context).height).clamp(0, 1);
    if (_preview != null || _reveal.value == 0) return;

    _preview = OverlayEntry(
      builder: (context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _reveal,
          child: _taskSheetLayout(
            TaskEditorScreen(initialDate: widget.date, inSheet: true),
          ),
          builder: (context, child) => Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: Colors.black38.withValues(alpha: .38 * _reveal.value),
              ),
              FractionalTranslation(
                translation: Offset(0, 1 - _reveal.value),
                child: child,
              ),
            ],
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_preview!);
  }

  void _removePreview() {
    _preview?.remove();
    _preview?.dispose();
    _preview = null;
  }

  Future<void> _endDrag(DragEndDetails? details) async {
    if (_preview == null) return;
    final velocity = details?.primaryVelocity ?? 0;
    if (details != null &&
        (velocity < -350 || (_reveal.value >= .16 && velocity < 250))) {
      final revealed = _reveal.value;
      _removePreview();
      widget.onOpen(revealed);
      _handingOff = true;
      _reveal.reset();
      _handingOff = false;
      return;
    }
    await _reveal.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
    );
    _removePreview();
  }

  @override
  void dispose() {
    _removePreview();
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Свайп вверх, чтобы создать задачу',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onVerticalDragStart: (details) {
          _reveal.stop();
          _startY =
              details.globalPosition.dy +
              _reveal.value * MediaQuery.sizeOf(context).height;
        },
        onVerticalDragUpdate: _updateDrag,
        onVerticalDragEnd: (details) => _endDrag(details),
        onVerticalDragCancel: () => _endDrag(null),
        child: SizedBox(
          width: double.infinity,
          height: 48,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.keyboard_arrow_up_rounded, color: colors.primary),
              Container(
                height: 4,
                width: 40,
                decoration: BoxDecoration(
                  color: colors.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
