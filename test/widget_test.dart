import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:business_diagnostic/main.dart';

void main() {
  testWidgets('navigation works before data entry', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      BusinessApp(prefs: await SharedPreferences.getInstance()),
    );
    expect(find.text('Доходы и расходы'), findsOneWidget);
    expect(
      find.text('Узнайте, как увеличить прибыль вашего бизнеса'),
      findsOneWidget,
    );
    for (final name in [
      'Диагностика',
      'Финансовая цель',
      'Симулятор',
      'Мой план',
    ]) {
      await tester.tap(find.text(name).first);
      await tester.pumpAndSettle();
      expect(find.text('Сначала расскажите о бизнесе'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets('demo goal and plan flow', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(BusinessApp(prefs: prefs));
    await tester.ensureVisible(find.text('Попробовать на примере бизнеса'));
    await tester.tap(find.text('Попробовать на примере бизнеса'));
    await tester.pumpAndSettle();
    expect(find.text('300 000 ₽'), findsWidgets);
    await tester.tap(find.text('Финансовая цель').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '500000');
    await tester.tap(find.text('Рассчитать путь к цели'));
    await tester.pumpAndSettle();
    expect(find.text('Необходимо дополнительно 200 000 ₽'), findsOneWidget);
    await tester.ensureVisible(find.text('Проверить вариант').first);
    await tester.tap(find.text('Проверить вариант').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Сохранить рассчитанный план'));
    await tester.tap(find.text('Сохранить рассчитанный план'));
    await tester.pumpAndSettle();
    expect(find.text('Ваш финансовый план'), findsOneWidget);
    expect(prefs.getString('diagnostic_v9'), contains('plan'));
    expect(find.text('Расчётная цель достигнута'), findsOneWidget);
    expect(find.text('Достижение цели по сценарию: 100,0%'), findsOneWidget);
    await tester.ensureVisible(find.byType(CheckboxListTile).first);
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CheckboxListTile>(find.byType(CheckboxListTile).first)
          .value,
      isTrue,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.pumpWidget(BusinessApp(prefs: prefs));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Мой план').first);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CheckboxListTile>(find.byType(CheckboxListTile).first)
          .value,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('additional expenses survive navigation and restart', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1280, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(BusinessApp(prefs: prefs));
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    final values = ['2000000', '1200000', '500000', '100000', '50000'];
    final formatted = [
      '2 000 000',
      '1 200 000',
      '500 000',
      '100 000',
      '50 000',
    ];
    for (var i = 0; i < 5; i++) {
      await tester.ensureVisible(find.byType(TextFormField).at(i));
      await tester.enterText(find.byType(TextFormField).at(i), values[i]);
    }
    await tester.ensureVisible(find.text('Получить диагностику'));
    await tester.tap(find.text('Получить диагностику'));
    await tester.pumpAndSettle();
    expect(find.text('150 000 ₽'), findsWidgets);
    await tester.tap(find.text('Мой бизнес').first);
    await tester.pumpAndSettle();
    void checkFields() {
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      for (var i = 0; i < 5; i++) {
        expect(
          tester
              .widget<TextFormField>(find.byType(TextFormField).at(i))
              .controller!
              .text,
          formatted[i],
        );
      }
    }

    checkFields();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.pumpWidget(BusinessApp(prefs: prefs));
    await tester.pumpAndSettle();
    expect(find.text('150 000 ₽'), findsWidgets);
    await tester.tap(find.text('Мой бизнес').first);
    await tester.pumpAndSettle();
    checkFields();
    expect(tester.takeException(), isNull);
  });
}
