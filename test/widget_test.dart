import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:business_diagnostic/main.dart';

void main() {
  testWidgets('mobile navigation and recommendation applies scenario', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      BusinessApp(prefs: await SharedPreferences.getInstance()),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Точки роста').last);
    await tester.pumpAndSettle();
    final button = find.text('Проверить сценарий').first;
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Настройте сценарий'), findsOneWidget);
    expect(find.text('Количество продаж: +10%'), findsOneWidget);
    expect(find.text('380 000 ₽'), findsWidgets);
    await tester.ensureVisible(find.text('Сбросить сценарий'));
    await tester.tap(find.text('Сбросить сценарий'));
    await tester.pumpAndSettle();
    expect(find.text('Количество продаж: 0%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('desktop demo and save navigate visibly', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(BusinessApp(prefs: prefs));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Попробовать на примере'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNWidgets(4));
    await tester.enterText(find.byType(TextFormField).first, '1100');
    await tester.ensureVisible(find.text('Рассчитать и сохранить'));
    await tester.tap(find.text('Рассчитать и сохранить'));
    await tester.pumpAndSettle();
    expect(prefs.getInt('sales'), 1100);
    expect(find.text('Ваши данные · за месяц'), findsOneWidget);
    expect(find.text('380 000 ₽'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
