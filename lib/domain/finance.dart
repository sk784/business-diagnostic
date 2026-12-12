class BusinessInput {
  final int sales;
  final double? directRevenue;
  final double averageCheck, variablePercent, fixedCosts;
  BusinessInput({
    required this.sales,
    required this.averageCheck,
    required this.variablePercent,
    required this.fixedCosts,
    this.directRevenue,
  }) {
    if ((directRevenue != null &&
            (!directRevenue!.isFinite || directRevenue! < 0)) ||
        sales < 0 ||
        !averageCheck.isFinite ||
        averageCheck < 0 ||
        !variablePercent.isFinite ||
        variablePercent < 0 ||
        !fixedCosts.isFinite ||
        fixedCosts < 0 ||
        !(sales * averageCheck).isFinite) {
      throw ArgumentError('Некорректные финансовые показатели');
    }
  }
  BusinessInput copyWith({
    int? sales,
    double? averageCheck,
    double? variablePercent,
    double? fixedCosts,
    double? directRevenue,
  }) => BusinessInput(
    directRevenue: directRevenue ?? this.directRevenue,
    sales: sales ?? this.sales,
    averageCheck: averageCheck ?? this.averageCheck,
    variablePercent: variablePercent ?? this.variablePercent,
    fixedCosts: fixedCosts ?? this.fixedCosts,
  );
  static BusinessInput demo() => BusinessInput(
    sales: 1000,
    averageCheck: 2000,
    variablePercent: 60,
    fixedCosts: 500000,
  );
}

class FinancialResult {
  final BusinessInput input;
  FinancialResult(this.input);
  double get revenue => input.directRevenue ?? input.sales * input.averageCheck;
  double get variableCosts => revenue * (input.variablePercent / 100);
  double get contribution => revenue - variableCosts;
  double get profit => contribution - input.fixedCosts;
  double? get margin => revenue == 0 ? null : profit / revenue * 100;
  double? get breakEvenRevenue {
    if (input.variablePercent > 100) return null;
    if (input.fixedCosts == 0) return 0;
    if (input.variablePercent == 100) return null;
    final value = input.fixedCosts / (1 - input.variablePercent / 100);
    return value.isFinite ? value : null;
  }

  int? get breakEvenSales {
    if (input.directRevenue != null || input.variablePercent > 100) return null;
    if (input.fixedCosts == 0) return 0;
    final target = breakEvenRevenue;
    if (target == null || input.averageCheck == 0) return null;
    final value = target / input.averageCheck;
    return value.isFinite ? value.ceil() : null;
  }
}

class Recommendation {
  final String title, explanation;
  final BusinessInput scenario;
  final double effect;
  Recommendation(
    this.title,
    this.explanation,
    this.scenario,
    BusinessInput baseline,
  ) : effect =
          FinancialResult(scenario).profit - FinancialResult(baseline).profit;
}

List<Recommendation> recommendations(BusinessInput base) {
  final items = [
    Recommendation(
      'Повысить средний чек на 5%',
      'Проверьте комплекты и дополнительные товары. Расчёт предполагает неизменный объём продаж и долю переменных затрат.',
      base.copyWith(averageCheck: base.averageCheck * 1.05),
      base,
    ),
    Recommendation(
      'Увеличить продажи на 10%',
      'Проверьте конверсию и повторные покупки. Расчёт не учитывает дополнительные постоянные расходы.',
      base.copyWith(sales: (base.sales * 1.1).round()),
      base,
    ),
    Recommendation(
      'Снизить долю переменных затрат',
      'Проверьте закупочные цены и потери. Сценарий: снижение до 2 процентных пунктов, но не ниже нуля.',
      base.copyWith(
        variablePercent: (base.variablePercent - 2)
            .clamp(0.0, base.variablePercent)
            .toDouble(),
      ),
      base,
    ),
    Recommendation(
      'Сократить постоянные расходы на 5%',
      'Проверьте аренду, подписки и накладные расходы без ухудшения качества.',
      base.copyWith(fixedCosts: base.fixedCosts * .95),
      base,
    ),
  ];
  return items.where((r) => r.effect > 0).toList()
    ..sort((a, b) => b.effect.compareTo(a.effect));
}

/// Independent alternatives, not forecasts. Null means unavailable.
class ProfitGoal {
  final BusinessInput base;
  final double target;
  ProfitGoal(this.base, this.target) {
    if (!target.isFinite || target < 0) {
      throw ArgumentError('Некорректная цель');
    }
  }
  FinancialResult get current => FinancialResult(base);
  double get gap =>
      (target - current.profit).clamp(0.0, double.infinity).toDouble();
  bool get achieved => gap == 0;
  double get contributionRate => 1 - base.variablePercent / 100;
  double? get requiredRevenue {
    if (achieved) return current.revenue;
    if (contributionRate <= 0) return null;
    final value = (target + base.fixedCosts) / contributionRate;
    return value.isFinite ? value : null;
  }

  int? get requiredSales {
    if (base.directRevenue != null) return null;
    if (achieved) return base.sales;
    final r = requiredRevenue;
    if (r == null || base.averageCheck <= 0) return null;
    final value = r / base.averageCheck;
    return value.isFinite && value <= 9007199254740991 ? value.ceil() : null;
  }

  double? get requiredAverageCheck {
    if (base.directRevenue != null) return null;
    if (achieved) return base.averageCheck;
    final r = requiredRevenue;
    if (r == null || base.sales == 0) return null;
    final value = r / base.sales;
    return value.isFinite ? value : null;
  }

  double? get requiredVariablePercent {
    if (achieved) return base.variablePercent;
    if (current.revenue <= 0) return null;
    final value = 100 * (1 - (target + base.fixedCosts) / current.revenue);
    return value.isFinite && value >= 0 ? value : null;
  }

  double? get requiredFixedCosts {
    if (achieved) return base.fixedCosts;
    final value = current.contribution - target;
    return value.isFinite && value >= 0 ? value : null;
  }
}
