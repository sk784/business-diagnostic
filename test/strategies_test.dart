import 'package:flutter_test/flutter_test.dart';
import 'package:business_diagnostic/domain/strategies.dart';

void main() {
  test('three bounded strategies reach goal', () {
    const b = Strategy(1500000, 950000 / 1500000 * 100, 400000);
    final result = strategies(b, 250000, 20, 5, 10);
    expect(result.length, 3);
    for (final s in result) {
      expect(s.profit, greaterThanOrEqualTo(249999.99));
      expect(s.revenue, inInclusiveRange(b.revenue, 1800000.01));
      expect(s.rate, inInclusiveRange(b.rate - 5, b.rate));
      expect(s.fixed, inInclusiveRange(360000, 400000));
    }
  });
  test('unreachable target and maximum', () {
    const b = Strategy(2000000, 60, 500000);
    expect(strategies(b, 900000, 20, 5, 10), isEmpty);
    expect(maximumStrategy(b, 20, 5, 10).profit, closeTo(630000, 0.01));
  });
  test('negative margin does not encourage growth', () {
    const b = Strategy(100000, 120, 10000);
    expect(maximumStrategy(b, 20, 5, 10).revenue, 100000);
  });
}
