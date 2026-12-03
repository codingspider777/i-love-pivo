import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

class AppSettings extends ChangeNotifier {
  ThemeMode theme = ThemeMode.system;
  bool notifications = true;
  bool sound = true;
  bool glass = false;
  double menuTransparency = .4;
  bool appearanceChosen = false;
  Set<int> hiddenCalendars = {};
  int reminderMinutes = 15;
  File? _file;
  Future<void> _pending = Future.value();

  Future<void> load() async {
    _file = File(
      '${(await getApplicationSupportDirectory()).path}/preferences.json',
    );
    if (!await _file!.exists()) return;
    try {
      final data =
          jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
      theme = ThemeMode.values.firstWhere(
        (v) => v.name == data['theme'],
        orElse: () => ThemeMode.system,
      );
      notifications = data['notifications'] != false;
      sound = data['sound'] != false;
      glass = data['glass'] == true;
      final transparency = data['menuTransparency'];
      if (transparency is num && transparency.isFinite) {
        menuTransparency = transparency.clamp(0, 1).toDouble();
      }
      appearanceChosen = data['appearanceChosen'] == true;
      final hidden = data['hiddenCalendars'];
      if (hidden is List) hiddenCalendars = hidden.whereType<int>().toSet();
      final minutes = data['minutes'];
      if ([0, 5, 15, 30, 60].contains(minutes)) {
        reminderMinutes = minutes as int;
      }
    } on FormatException {
      /* A damaged preferences file uses safe defaults. */
    }
  }

  Future<void> update({
    ThemeMode? themeMode,
    bool? enabled,
    bool? playSound,
    int? minutes,
    bool? glassStyle,
    double? menuGlassTransparency,
    Set<int>? hiddenCalendarIds,
  }) async {
    if (themeMode != null) theme = themeMode;
    if (enabled != null) notifications = enabled;
    if (playSound != null) sound = playSound;
    if (minutes != null) reminderMinutes = minutes;
    if (glassStyle != null) {
      glass = glassStyle;
      appearanceChosen = true;
    }
    if (hiddenCalendarIds != null) hiddenCalendars = Set.of(hiddenCalendarIds);
    if (menuGlassTransparency != null && menuGlassTransparency.isFinite) {
      menuTransparency = menuGlassTransparency.clamp(0, 1).toDouble();
    }
    notifyListeners();
    final content = jsonEncode({
      'theme': theme.name,
      'notifications': notifications,
      'sound': sound,
      'minutes': reminderMinutes,
      'glass': glass,
      'menuTransparency': menuTransparency,
      'appearanceChosen': appearanceChosen,
      'hiddenCalendars': hiddenCalendars.toList(),
    });
    _pending = _pending.catchError((Object _) {}).then((_) async {
      if (_file != null) {
        await _file!.parent.create(recursive: true);
        final temp = File('${_file!.path}.tmp');
        await temp.writeAsString(content, flush: true);
        await temp.rename(_file!.path);
      }
    });
    await _pending;
  }
}

final settingsProvider = Provider<AppSettings>((ref) {
  final settings = AppSettings();
  ref.onDispose(settings.dispose);
  return settings;
});

final hiddenCalendarsProvider = StreamProvider<Set<int>>((ref) {
  final settings = ref.watch(settingsProvider);
  late final StreamController<Set<int>> controller;
  void publish() => controller.add(Set.unmodifiable(settings.hiddenCalendars));
  controller = StreamController<Set<int>>(
    onListen: () {
      settings.addListener(publish);
      publish();
    },
    onCancel: () => settings.removeListener(publish),
  );
  ref.onDispose(controller.close);
  return controller.stream;
});
