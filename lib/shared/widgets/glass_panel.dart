import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:salamanca/features/settings/settings.dart';

class GlassPanel extends ConsumerWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = 0,
    this.glassOpacity,
    this.blur = true,
  });

  final Widget child;
  final double radius;
  final double? glassOpacity;

  /// false — «стекло» без размытия (BackdropFilter). Нужно для длинных
  /// списков: размытие в каждом элементе сильно нагружает GPU.
  final bool blur;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final colors = Theme.of(context).colorScheme;
        final usesGlass = settings.glass || glassOpacity != null;
        final panel = DecoratedBox(
          decoration: BoxDecoration(
            color: usesGlass
                ? colors.surfaceContainer.withValues(alpha: glassOpacity ?? .68)
                : colors.surfaceContainer,
            borderRadius: BorderRadius.circular(radius),
            border: usesGlass ? Border.all(color: colors.outlineVariant) : null,
          ),
          child: Material(type: MaterialType.transparency, child: child),
        );
        if (!usesGlass || !blur) return RepaintBoundary(child: panel);
        return RepaintBoundary(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: panel,
            ),
          ),
        );
      },
    );
  }
}

class GlassBackground extends StatelessWidget {
  const GlassBackground({
    super.key,
    required this.enabled,
    required this.child,
  });

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: enabled
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: const [0, .56, 1],
                colors: [
                  Color.alphaBlend(
                    colors.primary.withValues(alpha: .19),
                    colors.surface,
                  ),
                  colors.surface,
                  Color.alphaBlend(
                    colors.tertiary.withValues(alpha: .22),
                    colors.surface,
                  ),
                ],
              )
            : null,
      ),
      child: Theme(
        data: enabled
            ? theme.copyWith(scaffoldBackgroundColor: Colors.transparent)
            : theme,
        child: child,
      ),
    );
  }
}
