import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fl_chart/fl_chart.dart';
import 'domain/finance.dart';

const navy = Color(0xff14263d);
const teal = Color(0xff007f78);
const muted = Color(0xff526478);
String money(double n) =>
    '${n.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} ₽';

class DashboardState {
  final BusinessInput base;
  final double sales, check, variable, fixed;
  DashboardState(
    this.base, {
    this.sales = 0,
    this.check = 0,
    this.variable = 0,
    this.fixed = 0,
  });
  BusinessInput get scenario => base.copyWith(
    sales: (base.sales * (1 + sales / 100)).round(),
    averageCheck: base.averageCheck * (1 + check / 100),
    variablePercent: (base.variablePercent + variable).clamp(0, 100).toDouble(),
    fixedCosts: base.fixedCosts * (1 + fixed / 100),
  );
}

class DashboardCubit extends Cubit<DashboardState> {
  final SharedPreferences prefs;
  bool get isDemo => prefs.getBool('demo') ?? !prefs.containsKey('sales');
  DashboardCubit(this.prefs) : super(DashboardState(BusinessInput.demo())) {
    try {
      if (prefs.containsKey('sales')) {
        emit(
          DashboardState(
            BusinessInput(
              sales: prefs.getInt('sales')!,
              averageCheck: prefs.getDouble('check')!,
              variablePercent: prefs.getDouble('variable')!,
              fixedCosts: prefs.getDouble('fixed')!,
            ),
          ),
        );
      }
    } catch (_) {
      /* recover from invalid stored data */
    }
  }
  Future<void> update(BusinessInput b, {bool demo = false}) async {
    await prefs.setBool('demo', demo);
    emit(DashboardState(b));
    await Future.wait([
      prefs.setInt('sales', b.sales),
      prefs.setDouble('check', b.averageCheck),
      prefs.setDouble('variable', b.variablePercent),
      prefs.setDouble('fixed', b.fixedCosts),
    ]);
  }

  void scenario({
    double? sales,
    double? check,
    double? variable,
    double? fixed,
  }) => emit(
    DashboardState(
      state.base,
      sales: sales ?? state.sales,
      check: check ?? state.check,
      variable: variable ?? state.variable,
      fixed: fixed ?? state.fixed,
    ),
  );
  void applyRecommendation(Recommendation r) {
    final b = state.base, t = r.scenario;
    emit(
      DashboardState(
        b,
        sales: t.sales != b.sales ? 10 : 0,
        check: b.averageCheck == 0
            ? 0
            : (t.averageCheck / b.averageCheck - 1) * 100,
        variable: t.variablePercent - b.variablePercent,
        fixed: b.fixedCosts == 0 ? 0 : (t.fixedCosts / b.fixedCosts - 1) * 100,
      ),
    );
  }

  void resetScenario() => emit(DashboardState(state.base));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(BusinessApp(prefs: prefs));
}

class BusinessApp extends StatelessWidget {
  final SharedPreferences prefs;
  const BusinessApp({super.key, required this.prefs});
  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => DashboardCubit(prefs),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Бизнес-диагност',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: teal),
        scaffoldBackgroundColor: const Color(0xfff0f4f7),
        fontFamily: 'Arial',
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
        ),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
            borderSide: BorderSide(color: Color(0xffdce5ea)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
            borderSide: BorderSide(color: Color(0xffdce5ea)),
          ),
          filled: true,
          fillColor: Color(0xfff7f9fb),
        ),
      ),
      home: const Dashboard(),
    ),
  );
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  int page = 0;
  static const names = ['Обзор', 'Мой бизнес', 'Симулятор', 'Точки роста'];
  static const icons = [
    Icons.dashboard_outlined,
    Icons.storefront_outlined,
    Icons.tune,
    Icons.lightbulb_outline,
  ];
  void navigate(int index) {
    setState(() => page = index);
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<DashboardCubit, DashboardState>(
    builder: (context, s) {
      final b = FinancialResult(s.base),
          p = FinancialResult(s.scenario),
          c = context.read<DashboardCubit>();
      final wide = MediaQuery.sizeOf(context).width >= 900;
      final pages = <List<Widget>>[
        [
          hero(
            b,
            c,
            onStart: () => navigate(1),
            onDemo: () async {
              await c.update(BusinessInput.demo(), demo: true);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Демонстрационные данные загружены'),
                ),
              );
              navigate(1);
            },
          ),
          LayoutBuilder(
            builder: (context, box) {
              final count = box.maxWidth > 650 ? 4 : 2;
              final width = (box.maxWidth - 12 * (count - 1)) / count;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  metric('Выручка', money(b.revenue), width),
                  metric(
                    'Прибыль',
                    money(b.profit),
                    width,
                    color: b.profit < 0 ? Colors.red.shade800 : teal,
                  ),
                  metric(
                    'Рентабельность',
                    b.margin == null ? '—' : '${b.margin!.toStringAsFixed(1)}%',
                    width,
                  ),
                  metric(
                    'Безубыточность',
                    b.breakEvenRevenue == null
                        ? 'Недостижима'
                        : money(b.breakEvenRevenue!),
                    width,
                  ),
                ],
              );
            },
          ),
          health(b),
          costStructure(b),
          FilledButton.icon(
            onPressed: () => navigate(3),
            icon: const Icon(Icons.lightbulb_outline),
            label: const Text('Найти точки роста'),
          ),
          OutlinedButton(
            onPressed: () => navigate(1),
            child: const Text('Ввести свои показатели'),
          ),
        ],
        [
          const Text(
            'Введите показатели за один месяц. Переменные затраты — доля выручки, постоянные — сумма расходов независимо от продаж.',
            style: TextStyle(color: muted),
          ),
          InputPanel(
            key: ValueKey(s.base),
            base: s.base,
            onSaved: () => navigate(0),
          ),
          health(b),
        ],
        [
          const Text(
            'Меняйте параметры независимо или вместе. Результат пересчитывается относительно сохранённых данных.',
            style: TextStyle(color: muted),
          ),
          panel('Настройте сценарий', [
            const Text(
              'Измените параметры и сравните прибыль. Это сценарий, не обещание результата.',
              style: TextStyle(color: muted),
            ),
            slider(
              'Количество продаж',
              s.sales,
              -50,
              50,
              '%',
              (v) => c.scenario(sales: v),
            ),
            slider(
              'Средний чек',
              s.check,
              -50,
              50,
              '%',
              (v) => c.scenario(check: v),
            ),
            slider(
              'Доля переменных затрат',
              s.variable,
              -20,
              20,
              ' п.п.',
              (v) => c.scenario(variable: v),
            ),
            slider(
              'Постоянные расходы',
              s.fixed,
              -50,
              50,
              '%',
              (v) => c.scenario(fixed: v),
            ),
            Text(
              'Доля затрат в сценарии: ${s.scenario.variablePercent.toStringAsFixed(0)}%',
            ),
            TextButton(
              onPressed: c.resetScenario,
              child: const Text('Сбросить сценарий'),
            ),
            const Divider(),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: p.profit < 0
                    ? const Color(0xffffeeee)
                    : const Color(0xffedf7f5),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Сценарная прибыль',
                    style: TextStyle(color: muted),
                  ),
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: p.profit),
                    duration: const Duration(milliseconds: 250),
                    builder: (_, v, _) => Text(
                      money(v),
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                        color: v < 0 ? Colors.red.shade800 : teal,
                      ),
                    ),
                  ),
                  Text(
                    'Изменение: ${p.profit - b.profit >= 0 ? '+' : ''}${money(p.profit - b.profit)}',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: p.profit < b.profit ? Colors.red.shade800 : teal,
                    ),
                  ),
                ],
              ),
            ),
          ]),
          panel('Сравнение сценариев', [
            const Text(
              'Исходный результат / сценарий',
              style: TextStyle(color: muted),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 220,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  barGroups: [
                    bars(0, b.revenue, p.revenue),
                    bars(
                      1,
                      b.variableCosts + s.base.fixedCosts,
                      p.variableCosts + s.scenario.fixedCosts,
                    ),
                    bars(2, b.profit, p.profit),
                  ],
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 58,
                        getTitlesWidget: (v, m) => Text(
                          shortMoney(v),
                          style: const TextStyle(fontSize: 10, color: muted),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        getTitlesWidget: (v, m) => Text(
                          ['Выручка', 'Затраты', 'Прибыль'][v
                              .toInt()
                              .clamp(0, 2)
                              .toInt()],
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  gridData: const FlGridData(drawVerticalLine: false),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                LegendDot(navy, 'Исходный'),
                LegendDot(teal, 'Сценарий'),
              ],
            ),
            Text('Прибыль: ${money(b.profit)} → ${money(p.profit)}'),
          ]),
          OutlinedButton(
            onPressed: () => navigate(3),
            child: const Text('К рекомендациям'),
          ),
        ],
        [
          health(b),
          panel('Приоритетные действия', [
            Text(
              b.profit < 0
                  ? 'Бизнес убыточен. Проверьте структуру затрат и объём продаж.'
                  : b.revenue == 0
                  ? 'Нет выручки: оцените спрос и каналы продаж.'
                  : 'Маржинальный доход: ${money(b.contribution)}. Постоянные расходы: ${money(s.base.fixedCosts)}.',
              style: const TextStyle(fontSize: 16),
            ),
            Text(
              'Продаж для безубыточности: ${b.breakEvenSales ?? 'недостижимо'}',
            ),
            const SizedBox(height: 12),
            const Text(
              'Независимые сценарии, по потенциальному эффекту. Эффекты не складываются.',
              style: TextStyle(color: muted),
            ),
            if (recommendations(s.base).isEmpty)
              const Text('Нет положительного эффекта в стандартных сценариях.'),
            LayoutBuilder(
              builder: (context, box) {
                final items = recommendations(s.base);
                final w = box.maxWidth > 720
                    ? (box.maxWidth - 12) / 2
                    : box.maxWidth;
                return Wrap(
                  spacing: 12,
                  runSpacing: 0,
                  children: [
                    for (final r in items)
                      SizedBox(
                        width: w,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xffedf7f5),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                Text(
                                  '+${money(r.effect)} / мес.',
                                  style: const TextStyle(
                                    color: teal,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 20,
                                  ),
                                ),
                                Text(r.explanation),
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                  onPressed: () {
                                    c.applyRecommendation(r);
                                    navigate(2);
                                  },
                                  icon: const Icon(Icons.tune, size: 18),
                                  label: const Text('Проверить сценарий'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ]),
        ],
      ];
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              names[page],
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                color: navy,
              ),
            ),
          ),
          Row(
            children: [
              Icon(
                c.isDemo ? Icons.science_outlined : Icons.check_circle_outline,
                size: 16,
                color: teal,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  c.isDemo
                      ? 'Демонстрационный режим · данные за месяц'
                      : 'Ваши данные · за месяц',
                  style: const TextStyle(color: muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          for (final item in pages[page])
            Padding(padding: const EdgeInsets.only(bottom: 16), child: item),
          const Text(
            'Сценарная модель: не прогнозирует спрос, налоги и сезонность. Данные хранятся в браузере.',
            style: TextStyle(color: muted),
          ),
        ],
      );
      final body = SingleChildScrollView(
        key: ValueKey(page),
        padding: EdgeInsets.all(wide ? 28 : 16),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1150),
            child: content,
          ),
        ),
      );
      return Scaffold(
        body: SafeArea(
          child: wide
              ? Row(
                  children: [
                    Container(
                      width: 224,
                      color: navy,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Padding(
                            padding: EdgeInsets.all(22),
                            child: Text(
                              'БИЗНЕС\nДИАГНОСТ',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 23,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                          for (int i = 0; i < names.length; i++)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              child: ListTile(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                selected: page == i,
                                selectedTileColor: const Color(0xff28566a),
                                selectedColor: Colors.white,
                                textColor: Colors.white70,
                                iconColor: Colors.white70,
                                leading: Icon(icons[i]),
                                title: Text(names[i]),
                                onTap: () => navigate(i),
                              ),
                            ),
                          const Spacer(),
                          const Padding(
                            padding: EdgeInsets.all(20),
                            child: Text(
                              'Финансы • Решения',
                              style: TextStyle(color: Colors.white54),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(child: body),
                  ],
                )
              : body,
        ),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: page,
                onDestinationSelected: navigate,
                destinations: [
                  for (int i = 0; i < names.length; i++)
                    NavigationDestination(
                      icon: Icon(icons[i]),
                      label: names[i],
                    ),
                ],
              ),
      );
    },
  );
}

Widget metric(String title, String value, double width, {Color color = navy}) =>
    Container(
      width: width,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                title == 'Прибыль'
                    ? Icons.account_balance_wallet_outlined
                    : title == 'Выручка'
                    ? Icons.trending_up
                    : title == 'Рентабельность'
                    ? Icons.percent
                    : Icons.flag_outlined,
                color: teal,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 30,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
Widget panel(String title, List<Widget> children) => Container(
  padding: const EdgeInsets.all(20),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: navy,
        ),
      ),
      const SizedBox(height: 16),
      ...children,
    ],
  ),
);
Widget slider(
  String label,
  double value,
  double min,
  double max,
  String suffix,
  ValueChanged<double> change,
) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    const SizedBox(height: 12),
    Text('$label: ${value > 0 ? '+' : ''}${value.toStringAsFixed(0)}$suffix'),
    Slider(
      value: value,
      min: min,
      max: max,
      divisions: (max - min).round(),
      onChanged: change,
    ),
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          '${min.toStringAsFixed(0)}$suffix',
          style: const TextStyle(color: muted, fontSize: 12),
        ),
        Text(
          '+${max.toStringAsFixed(0)}$suffix',
          style: const TextStyle(color: muted, fontSize: 12),
        ),
      ],
    ),
  ],
);
BarChartGroupData bars(int x, double a, double b) => BarChartGroupData(
  x: x,
  barRods: [
    BarChartRodData(
      toY: a,
      color: navy,
      width: 26,
      borderRadius: BorderRadius.circular(5),
    ),
    BarChartRodData(
      toY: b,
      color: teal,
      width: 26,
      borderRadius: BorderRadius.circular(5),
    ),
  ],
);

class InputPanel extends StatefulWidget {
  final BusinessInput base;
  final VoidCallback onSaved;
  const InputPanel({super.key, required this.base, required this.onSaved});
  @override
  State<InputPanel> createState() => _InputPanelState();
}

class _InputPanelState extends State<InputPanel> {
  final form = GlobalKey<FormState>();
  late final List<TextEditingController> fields;
  @override
  void initState() {
    super.initState();
    final b = widget.base;
    fields = [
      b.sales,
      b.averageCheck,
      b.variablePercent,
      b.fixedCosts,
    ].map((v) => TextEditingController(text: v.toString())).toList();
  }

  @override
  void dispose() {
    for (final f in fields) {
      f.dispose();
    }
    super.dispose();
  }

  double? parse(String? s) => double.tryParse(
    (s ?? '').replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'),
  );
  @override
  Widget build(BuildContext context) => panel('Ваши показатели', [
    Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final width = box.maxWidth >= 650
                  ? (box.maxWidth - 16) / 2
                  : box.maxWidth;
              return Wrap(
                spacing: 16,
                children: [
                  for (int i = 0; i < 4; i++)
                    SizedBox(
                      width: width,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: TextFormField(
                          controller: fields[i],
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: [
                              'Продажи / месяц',
                              'Средний чек, ₽',
                              'Переменные затраты, %',
                              'Постоянные расходы, ₽',
                            ][i],
                          ),
                          validator: (s) {
                            final v = parse(s);
                            if (v == null || !v.isFinite || v < 0 || v > 1e12) {
                              return 'Введите число от 0 до 1 трлн';
                            }
                            if (i == 0 && v != v.roundToDouble()) {
                              return 'Введите целое число';
                            }
                            if (i == 2 && v > 100) return 'Допустимо 0–100%';
                            return null;
                          },
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          FilledButton(
            onPressed: () async {
              if (form.currentState!.validate()) {
                await context.read<DashboardCubit>().update(
                  BusinessInput(
                    sales: parse(fields[0].text)!.toInt(),
                    averageCheck: parse(fields[1].text)!,
                    variablePercent: parse(fields[2].text)!,
                    fixedCosts: parse(fields[3].text)!,
                  ),
                );
                if (!context.mounted) return;
                FocusScope.of(context).unfocus();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Показатели сохранены')),
                );
                widget.onSaved();
              }
            },
            child: const Text('Рассчитать и сохранить'),
          ),
        ],
      ),
    ),
  ]);
}

String shortMoney(double v) => v.abs() >= 1000000
    ? '${(v / 1000000).toStringAsFixed(1)} млн'
    : v.abs() >= 1000
    ? '${(v / 1000).toStringAsFixed(0)} тыс'
    : v.toStringAsFixed(0);

class LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const LegendDot(this.color, this.label, {super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 6),
      Flexible(child: Text(label, softWrap: true)),
    ],
  );
}

Widget hero(
  FinancialResult b,
  DashboardCubit c, {
  required VoidCallback onDemo,
  required VoidCallback onStart,
}) {
  final items = recommendations(b.input);
  final left = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Row(
        children: [
          Icon(Icons.insights, color: Color(0xff83e5d5)),
          SizedBox(width: 8),
          Text(
            'БИЗНЕС-ДИАГНОСТ',
            style: TextStyle(
              color: Color(0xff83e5d5),
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
      const SizedBox(height: 22),
      const Text(
        'Где ваш бизнес теряет прибыль?',
        style: TextStyle(
          color: Colors.white,
          fontSize: 38,
          fontWeight: FontWeight.bold,
          height: 1.08,
        ),
      ),
      const SizedBox(height: 12),
      const Text(
        'От цифр к решениям. Оцените бизнес за 60 секунд и проверьте идеи до принятия решений.',
        style: TextStyle(color: Colors.white70, fontSize: 16),
      ),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: onStart,
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xff83e5d5),
          foregroundColor: navy,
        ),
        icon: const Icon(Icons.arrow_forward),
        label: const Text('Диагностировать свой бизнес'),
      ),
      const SizedBox(height: 8),
      FilledButton.tonalIcon(
        onPressed: onDemo,
        icon: const Icon(Icons.auto_awesome),
        label: const Text('Попробовать на примере'),
      ),
    ],
  );
  final right = Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.trending_up, color: Color(0xff83e5d5), size: 32),
        const SizedBox(height: 12),
        const Text(
          'Потенциал лучшего сценария',
          style: TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            items.isEmpty ? '—' : '+${money(items.first.effect)}',
            style: const TextStyle(
              color: Color(0xff83e5d5),
              fontSize: 36,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const Text(
          'в месяц • расчёт, не гарантия',
          style: TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 16),
        Text(
          items.isEmpty ? 'Измените исходные показатели' : items.first.title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
  return Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(colors: [navy, Color(0xff20546a)]),
    ),
    child: LayoutBuilder(
      builder: (context, box) => box.maxWidth > 650
          ? Row(
              children: [
                Expanded(flex: 3, child: left),
                const SizedBox(width: 28),
                Expanded(flex: 2, child: right),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [left, const SizedBox(height: 20), right],
            ),
    ),
  );
}

Widget health(FinancialResult b) {
  final target = b.breakEvenRevenue;
  final reserve = b.revenue > 0 && target != null
      ? (b.revenue - target) / b.revenue * 100
      : null;
  return panel('Финансовая устойчивость', [
    Row(
      children: [
        Icon(
          b.profit > 0 ? Icons.check_circle_outline : Icons.info_outline,
          color: b.profit > 0 ? teal : Colors.orange.shade800,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            b.profit > 0
                ? 'Бизнес приносит прибыль'
                : b.profit < 0
                ? 'Расходы превышают доходы'
                : 'Прибыль отсутствует',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
    const SizedBox(height: 12),
    Text(
      'Запас финансовой прочности: ${reserve == null ? '—' : '${reserve.toStringAsFixed(1)}%'}',
    ),
    const SizedBox(height: 8),
    if (reserve != null)
      LinearProgressIndicator(
        value: (reserve / 100).clamp(0, 1).toDouble(),
        minHeight: 8,
        borderRadius: BorderRadius.circular(8),
      ),
    const SizedBox(height: 8),
    Text(
      reserve == null
          ? 'Недостаточно данных для оценки.'
          : reserve > 0
          ? 'На столько может снизиться выручка до безубыточности при неизменной структуре затрат.'
          : 'Текущая выручка не превышает порог безубыточности.',
      style: const TextStyle(color: muted),
    ),
    const SizedBox(height: 8),
    Text('Маржинальный доход: ${money(b.contribution)}'),
  ]);
}

Widget costStructure(FinancialResult b) {
  final total = b.variableCosts + b.input.fixedCosts;
  final share = total > 0 ? b.variableCosts / total : 0.0;
  return panel('Структура расходов', [
    Text(
      'Всего за месяц: ${money(total)}',
      style: const TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.bold,
        color: navy,
      ),
    ),
    const SizedBox(height: 12),
    if (total > 0)
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 24,
          child: Row(
            children: [
              if (share > 0)
                Expanded(
                  flex: (share * 10000).round().clamp(1, 10000).toInt(),
                  child: Container(color: teal),
                ),
              if (share < 1)
                Expanded(
                  flex: ((1 - share) * 10000).round().clamp(1, 10000).toInt(),
                  child: Container(color: navy),
                ),
            ],
          ),
        ),
      ),
    const SizedBox(height: 12),
    LegendDot(teal, 'Переменные: ${money(b.variableCosts)}'),
    const SizedBox(height: 8),
    LegendDot(navy, 'Постоянные: ${money(b.input.fixedCosts)}'),
  ]);
}
