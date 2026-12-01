import 'package:flutter/material.dart';
import 'package:salamanca/features/settings/settings.dart';

class AppearanceChoice extends StatefulWidget {
  const AppearanceChoice({super.key, required this.settings, required this.child});

  final AppSettings settings;
  final Widget child;

  @override
  State<AppearanceChoice> createState() => _AppearanceChoiceState();
}

class _AppearanceChoiceState extends State<AppearanceChoice> {
  late bool _glass = widget.settings.glass;

  @override
  Widget build(BuildContext context) {
    final choosing = !widget.settings.appearanceChosen;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: choosing,
          child: ExcludeSemantics(excluding: choosing, child: widget.child),
        ),
        if (choosing) const ModalBarrier(dismissible: false, color: Colors.black54),
        if (choosing) SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: AlertDialog(
                title: const Text('Выбери оформление'),
                content: RadioGroup<bool>(
                  groupValue: _glass,
                  onChanged: (value) {
                    if (value != null) setState(() => _glass = value);
                  },
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RadioListTile(value: false, title: Text('Обычный'), secondary: Icon(Icons.layers_outlined)),
                      RadioListTile(value: true, title: Text('Стекло'), secondary: Icon(Icons.blur_on)),
                    ],
                  ),
                ),
                actions: [
                  FilledButton(
                    onPressed: () async {
                      try {
                        await widget.settings.update(glassStyle: _glass);
                      } catch (error) {
                        debugPrint('Appearance setting: $error');
                      }
                    },
                    child: const Text('Продолжить'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
