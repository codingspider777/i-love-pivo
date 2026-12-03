import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:salamanca/core/utils/date_utils.dart';
import 'package:salamanca/features/calendar/calendar_task_sheet.dart';
import 'package:salamanca/features/tasks/widgets/day_task_list.dart';
import 'package:salamanca/shared/widgets/glass_panel.dart';

void showCalendarDateCard(BuildContext context, DateTime date, Rect source) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black38,
      transitionDuration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 680),
      reverseTransitionDuration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 240),
      pageBuilder: (context, animation, _) => LayoutBuilder(
        builder: (context, constraints) {
          final available = MediaQuery.paddingOf(context)
              .deflateRect(Offset.zero & constraints.biggest)
              .deflate(12);
          final target = Rect.fromCenter(
            center: available.center.translate(0, available.height * .08),
            width: math.min(available.width, 440.0),
            height: available.height * .84,
          );
          return Stack(
            children: [
              AnimatedBuilder(
                animation: animation,
                child: SizedBox.fromSize(
                  size: target.size,
                  child: _DateCard(date: date),
                ),
                builder: (context, child) {
                  final progress = reduceMotion
                      ? 1.0
                      : Curves.easeOutCubic.transform(animation.value);
                  final turn =
                      (1 - progress) *
                      .52 *
                      (source.center.dx <= target.center.dx ? 1 : -1);
                  return Positioned.fromRect(
                    rect: Rect.lerp(source, target, progress)!,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, .001)
                        ..rotateY(turn),
                      child: Opacity(
                        opacity: const Interval(.03, .48).transform(progress),
                        child: FittedBox(fit: BoxFit.fill, child: child),
                      ),
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _DateCard extends StatefulWidget {
  const _DateCard({required this.date});

  final DateTime date;

  @override
  State<_DateCard> createState() => _DateCardState();
}

class _DateCardState extends State<_DateCard>
    with SingleTickerProviderStateMixin {
  final _lift = ValueNotifier<double>(0);

  late final _dismiss = AnimationController(vsync: this);
  double _startY = 0;
  bool _closing = false;

  Future<void> _finishDismiss(DragEndDetails? details) async {
    final velocity = details?.primaryVelocity ?? 0;
    final close =
        details != null &&
        (velocity > 650 || (_dismiss.value > .16 && velocity > -350));
    if (close) setState(() => _closing = true);
    await _dismiss.animateTo(
      close ? 1 : 0,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : Duration(milliseconds: close && velocity > 650 ? 120 : 230),
      curve: Curves.easeOutCubic,
    );
    if (close && mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    }
  }

  void _openTask(double revealed) {
    showCalendarTaskSheet(
      context,
      date: widget.date,
      revealed: revealed,
      onReveal: (progress) {
        if (mounted) _lift.value = progress;
      },
    );
  }

  @override
  void dispose() {
    _lift.dispose();
    _dismiss.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final date = widget.date;
    final travel = MediaQuery.sizeOf(context).height * .9;
    return AnimatedBuilder(
      animation: Listenable.merge([_lift, _dismiss]),
      builder: (context, child) => Transform.translate(
        offset: Offset(
          0,
          MediaQuery.sizeOf(context).height * _dismiss.value -
              travel * _lift.value,
        ),
        child: Transform.scale(scale: 1 - _lift.value * .025, child: child),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: GlassPanel(
          radius: 30,
          child: Column(
            children: [
              GestureDetector(
                key: const ValueKey('day-card-header'),
                behavior: HitTestBehavior.opaque,
                dragStartBehavior: DragStartBehavior.down,
                onVerticalDragStart: _closing
                    ? null
                    : (details) {
                        _dismiss.stop();
                        _startY =
                            details.globalPosition.dy -
                            _dismiss.value * MediaQuery.sizeOf(context).height;
                      },
                onVerticalDragUpdate: _closing
                    ? null
                    : (details) {
                        _dismiss.value =
                            ((details.globalPosition.dy - _startY) /
                                    MediaQuery.sizeOf(context).height)
                                .clamp(0, 1);
                      },
                onVerticalDragEnd: _closing ? null : _finishDismiss,
                onVerticalDragCancel: _closing
                    ? null
                    : () => _finishDismiss(null),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          formatDayTitle(
                            date,
                            Localizations.localeOf(context).toString(),
                          ),
                          style: Theme.of(context).textTheme.titleLarge,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .closeButtonTooltip,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Expanded(child: DayTaskList(day: date, showEmptyState: false)),
              TaskCreateHandle(
                date: date,
                onOpen: _openTask,
                onReveal: (value) => _lift.value = value,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
