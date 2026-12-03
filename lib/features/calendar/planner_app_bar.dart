import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:salamanca/shared/widgets/glass_panel.dart';

AppBar plannerAppBar(
  BuildContext context,
  String title, {
  List<Widget> actions = const [],
}) => AppBar(
  backgroundColor: Colors.transparent,
  surfaceTintColor: Colors.transparent,
  automaticallyImplyLeading: false,
  centerTitle: false,
  titleSpacing: 14,
  title: GlassPanel(
    radius: 26,
    child: TextButton.icon(
      onPressed: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/');
        }
      },
      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
      label: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        textStyle: Theme.of(context).textTheme.titleMedium,
      ),
    ),
  ),
  actions: actions,
);
