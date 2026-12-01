import 'package:flutter/material.dart';

class LaunchFade extends StatefulWidget {
  const LaunchFade({super.key, required this.child});

  final Widget child;

  @override
  State<LaunchFade> createState() => _LaunchFadeState();
}

class _LaunchFadeState extends State<LaunchFade> with SingleTickerProviderStateMixin {
  late final AnimationController _fade;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(vsync: this, value: 1, duration: const Duration(milliseconds: 450))
      ..addStatusListener((status) {
        if (status == AnimationStatus.dismissed && mounted) {
          setState(() => _finished = true);
        }
      });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        setState(() => _finished = true);
      } else {
        _fade.reverse(from: 1);
      }
    });
  }

  @override
  void dispose() {
    _fade.dispose();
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
                opacity: _fade,
                child: ColoredBox(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.black
                      : Colors.white,
                  child: Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: Image.asset('assets/icon/daydock_d2_combined.png',
                          width: 128, height: 128),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
}
