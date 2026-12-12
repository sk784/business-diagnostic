import 'package:flutter_test/flutter_test.dart';
import 'package:business_diagnostic/domain/finance.dart';

void main() {
  final base = BusinessInput.demo();
  test('Independent reference calculation', () {
    final r = FinancialResult(base);
    expect(r.revenue, 2000000);
    expect(r.variableCosts, 1200000);
    expect(r.contribution, 800000);
    expect(r.profit, 300000);
    expect(r.margin, closeTo(15, 1e-9));
    expect(r.breakEvenRevenue, closeTo(1250000, 1e-6));
    expect(r.breakEvenSales, 625);
  });
  test('Price and fixed cost scenarios', () {
    expect(
      FinancialResult(base.copyWith(averageCheck: 2200)).profit,
      closeTo(380000, 1e-6),
    );
    expect(FinancialResult(base.copyWith(fixedCosts: 450000)).profit, 350000);
    expect(
      FinancialResult(
        base.copyWith(averageCheck: 2200, fixedCosts: 450000),
      ).profit,
      closeTo(430000, 1e-6),
    );
  });
  test('Zero revenue', () {
    for (final input in [
      base.copyWith(sales: 0),
      base.copyWith(averageCheck: 0),
    ]) {
      final r = FinancialResult(input);
      expect(r.profit, -500000);
      expect(r.margin, isNull);
    }
    expect(
      FinancialResult(base.copyWith(averageCheck: 0)).breakEvenSales,
      isNull,
    );
  });
  test('Variable cost boundaries', () {
    expect(FinancialResult(base.copyWith(variablePercent: 0)).profit, 1500000);
    final r = FinancialResult(base.copyWith(variablePercent: 100));
    expect(r.profit, -500000);
    expect(r.breakEvenRevenue, isNull);
    expect(r.breakEvenSales, isNull);
    expect(
      FinancialResult(
        base.copyWith(variablePercent: 100, fixedCosts: 0),
      ).breakEvenRevenue,
      0,
    );
  });
  test('Loss and rounding', () {
    expect(
      FinancialResult(base.copyWith(fixedCosts: 900000)).margin,
      closeTo(-5, 1e-9),
    );
    expect(
      FinancialResult(base.copyWith(fixedCosts: 500001)).breakEvenSales,
      626,
    );
  });
  test('Invalid inputs', () {
    for (final f in <BusinessInput Function()>[
      () => base.copyWith(sales: -1),
      () => base.copyWith(averageCheck: -1),
      () => base.copyWith(variablePercent: 101),
      () => base.copyWith(variablePercent: -1),
      () => base.copyWith(fixedCosts: -1),
      () => base.copyWith(averageCheck: double.nan),
      () => base.copyWith(fixedCosts: double.infinity),
    ]) {
      expect(f, throwsArgumentError);
    }
  });
  test('Independent recommendation effects and ordering', () {
    final items = recommendations(base);
    expect(
      items.map((r) => r.effect),
      orderedEquals([
        closeTo(80000, 1e-6),
        closeTo(40000, 1e-6),
        closeTo(40000, 1e-6),
        closeTo(25000, 1e-6),
      ]),
    );
    for (final item in items) {
      expect(
        item.effect,
        closeTo(FinancialResult(item.scenario).profit - 300000, 1e-6),
      );
    }
    expect(recommendations(base.copyWith(sales: 0, fixedCosts: 0)), isEmpty);
  });
}
