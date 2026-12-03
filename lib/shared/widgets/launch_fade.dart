import 'package:flutter/material.dart';
import 'package:salamanca/shared/widgets/glass_panel.dart';

class LaunchFade extends StatefulWidget {
  const LaunchFade({super.key, required this.child});

  final Widget child;

  @override
  State<LaunchFade> createState() => _LaunchFadeState();
}

class _LaunchFadeState extends State<LaunchFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _transition;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _transition =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 540),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            setState(() => _finished = true);
          }
        });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        setState(() => _finished = true);
      } else {
        _transition.forward();
      }
    });
  }

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (!_finished)
        IgnorePointer(
          child: FadeTransition(
            opacity: _transition.drive(
              Tween(begin: 1.0, end: 0.0).chain(
                CurveTween(
                  curve: const Interval(.20, 1, curve: Curves.easeInOut),
                ),
              ),
            ),
            child: _LaunchScreen(animation: _transition),
          ),
        ),
    ],
  );
}

class _LaunchScreen extends StatelessWidget {
  const _LaunchScreen({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surface,
      child: GlassBackground(
        enabled: true,
        child: Stack(
          alignment: Alignment.center,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    colors.primary.withValues(alpha: .18),
                    colors.primary.withValues(alpha: 0),
                  ],
                ),
              ),
              child: const SizedBox.square(dimension: 280),
            ),
            ScaleTransition(
              scale: animation.drive(
                Tween(
                  begin: 1.0,
                  end: 1.055,
                ).chain(CurveTween(curve: Curves.easeOutCubic)),
              ),
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  GlassPanel(
                    radius: 32,
                    glassOpacity: .58,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Image.asset(
                          'assets/icon/daydock_d2_combined.png',
                          width: 104,
                          height: 104,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 142,
                    child: Text(
                      'DayDock',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: colors.onSurface,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
