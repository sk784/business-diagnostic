import 'package:flutter_test/flutter_test.dart';
import 'package:business_diagnostic/domain/finance.dart';

void main() {
  final base = BusinessInput.demo();
  test('Goal 500000 independent alternatives', () {
    final g = ProfitGoal(base, 500000);
    expect(g.gap, 200000);
    expect(g.requiredRevenue, closeTo(2500000, 1e-6));
    expect(g.requiredSales, 1250);
    expect(g.requiredAverageCheck, closeTo(2500, 1e-6));
    expect(g.requiredVariablePercent, closeTo(50, 1e-6));
    expect(g.requiredFixedCosts, closeTo(300000, 1e-6));
  });
  test('Loss and negative contribution', () {
    final b = base.copyWith(variablePercent: 110);
    expect(FinancialResult(b).profit, closeTo(-700000, 1e-6));
    expect(FinancialResult(b).breakEvenRevenue, isNull);
    expect(FinancialResult(b.copyWith(fixedCosts: 0)).breakEvenRevenue, isNull);
    final g = ProfitGoal(b, 0);
    expect(g.requiredSales, isNull);
    expect(g.requiredAverageCheck, isNull);
    expect(g.requiredVariablePercent, closeTo(75, 1e-6));
    expect(g.requiredFixedCosts, isNull);
  });
  test('Zero sales and achieved goal', () {
    final g = ProfitGoal(base.copyWith(sales: 0), 0);
    expect(g.requiredSales, 625);
    expect(g.requiredAverageCheck, isNull);
    expect(g.requiredVariablePercent, isNull);
    expect(ProfitGoal(base, 200000).achieved, isTrue);
    expect(ProfitGoal(base, 200000).requiredSales, 1000);
  });
  test('Impossible cost reductions and invalid goals', () {
    final g = ProfitGoal(base, 2000000);
    expect(g.requiredFixedCosts, isNull);
    expect(g.requiredVariablePercent, isNull);
    expect(() => ProfitGoal(base, -1), throwsArgumentError);
    expect(() => ProfitGoal(base, double.nan), throwsArgumentError);
  });
}
