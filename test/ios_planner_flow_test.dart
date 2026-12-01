import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salamanca/data/database.dart';
import 'package:salamanca/data/providers.dart';
import 'package:salamanca/features/settings/settings.dart';
import 'package:salamanca/main.dart';

void main() {
  testWidgets('From first launch, choose glass and open all calendar views', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final settings = AppSettings();
    addTearDown(db.close);
    addTearDown(settings.dispose);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        settingsProvider.overrideWithValue(settings),
      ],
      child: const MyApp(showLaunchFade: true),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Выбери оформление'), findsOneWidget);
    await tester.tap(find.text('Стекло'));
    await tester.tap(find.text('Продолжить'));
    await tester.pumpAndSettle();
    expect(settings.glass, isTrue);
    expect(settings.appearanceChosen, isTrue);
    expect(find.text('Выбери оформление'), findsNothing);

    await tester.tap(find.text('Год'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Следующий год'), findsOneWidget);
    await tester.tap(find.text('Неделя').last);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Следующая неделя'), findsOneWidget);
    await tester.tap(find.text('День'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Новая задача'), findsOneWidget);
    await tester.tap(find.text('Месяц'));
    await tester.pumpAndSettle();
    expect(find.text('Календарь'), findsOneWidget);
    await tester.tap(find.byType(DrawerButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Статистика'));
    await tester.pumpAndSettle();
    expect(find.text('Выполнено 0%'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });
}
