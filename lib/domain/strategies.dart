import 'dart:math' as math;

class Strategy {
  final double revenue, rate, fixed;
  const Strategy(this.revenue, this.rate, this.fixed);
  double get profit => revenue * (1 - rate / 100) - fixed;
}

// Search a bounded grid of cost changes; solve revenue analytically.
List<Strategy> strategies(
  Strategy base,
  double target,
  double growth,
  double rateCut,
  double fixedCut,
) {
  final dr = base.revenue * growth / 100;
  final dc = math.min(base.rate, rateCut);
  final df = base.fixed * fixedCut / 100;
  final candidates = <Strategy>[];
  for (var i = 0; i <= 40; i++) {
    for (var j = 0; j <= 40; j++) {
      final rate = base.rate - dc * i / 40;
      final fixed = base.fixed - df * j / 40;
      final margin = 1 - rate / 100;
      var revenue = base.revenue;
      if (revenue * margin - fixed < target - 1e-7) {
        if (margin <= 0) {
          continue;
        }
        revenue = math.max(revenue, (target + fixed) / margin);
      }
      if (revenue <= base.revenue + dr + 1e-7) {
        candidates.add(Strategy(revenue, rate, fixed));
      }
    }
  }
  if (candidates.isEmpty) {
    return [];
  }
  double score(Strategy s, List<double> w) {
    final a = dr == 0 ? 0.0 : (s.revenue - base.revenue) / dr;
    final b = dc == 0 ? 0.0 : (base.rate - s.rate) / dc;
    final c = df == 0 ? 0.0 : (base.fixed - s.fixed) / df;
    return w[0] * a * a + w[1] * b * b + w[2] * c * c;
  }

  return [
    for (final w in [
      [0.15, 1.0, 1.0],
      [1.0, 0.15, 0.15],
      [1.0, 1.0, 1.0],
    ])
      candidates.reduce((a, b) => score(a, w) <= score(b, w) ? a : b),
  ];
}

Strategy maximumStrategy(
  Strategy base,
  double growth,
  double rateCut,
  double fixedCut,
) {
  final rate = math.max(0.0, base.rate - rateCut);
  return Strategy(
    base.revenue * (rate < 100 ? 1 + growth / 100 : 1),
    rate,
    base.fixed * (1 - fixedCut / 100),
  );
}
