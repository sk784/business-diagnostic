import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'domain/finance.dart';
import 'domain/strategies.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(BusinessApp(prefs: await SharedPreferences.getInstance()));
}

String amount(double n) => n.round().toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ' ',
);

class RubleFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^\d*$').hasMatch(raw) || raw.length > 10) return oldValue;
    if (raw.isEmpty) return newValue;
    final formatted = amount(double.parse(raw));
    final right = newValue.text
        .substring(
          newValue.selection.extentOffset
              .clamp(0, newValue.text.length)
              .toInt(),
        )
        .replaceAll(RegExp(r'\s'), '')
        .length;
    var pos = formatted.length;
    var count = 0;
    while (pos > 0 && count < right) {
      pos--;
      if (formatted[pos] != ' ') count++;
    }
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: pos),
    );
  }
}

String money(double n) =>
    '${n.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} ₽';
String decimal(double n) => n.toStringAsFixed(1).replaceAll('.', ',');
String percent(double n) => '${decimal(n)}%';
const navy = Color(0xff14263d);
const teal = Color(0xff126862);

class BusinessApp extends StatelessWidget {
  final SharedPreferences prefs;
  const BusinessApp({super.key, required this.prefs});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Бизнес Диагност',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: teal),
      scaffoldBackgroundColor: const Color(0xffedf2f5),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xfff5f7f9),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          backgroundColor: teal,
        ),
      ),
    ),
    home: Workspace(prefs: prefs),
  );
}

class Workspace extends StatefulWidget {
  final SharedPreferences prefs;
  const Workspace({super.key, required this.prefs});
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  static const names = [
    'Мой бизнес',
    'Диагностика',
    'Финансовая цель',
    'Симулятор',
    'Мой план',
  ];
  static const subtitles = [
    'Введите показатели за месяц, чтобы узнать, сколько зарабатывает ваш бизнес.',
    'Оцените прибыль, структуру расходов и запас финансовой прочности.',
    'Узнайте, какие изменения помогут выйти на желаемую прибыль.',
    'Проверьте, как изменения выручки и расходов повлияют на прибыль.',
    'Используйте рассчитанные ориентиры для решений на следующий месяц.',
  ];
  static const icons = [
    Icons.storefront,
    Icons.dashboard_outlined,
    Icons.flag_outlined,
    Icons.tune,
    Icons.assignment_outlined,
  ];
  static const kinds = [
    'Розничная торговля',
    'Услуги',
    'Интернет-магазин',
    'Общепит',
    'Производство',
    'Другой бизнес',
  ];
  final form = GlobalKey<FormState>();
  final scroll = ScrollController(keepScrollOffset: false);
  final fields = List.generate(5, (_) => TextEditingController());
  final scenario = List.generate(3, (_) => TextEditingController());
  final goal = TextEditingController();

  final goalForm = GlobalKey<FormState>();
  double growthLimit = 20, rateLimit = 5, fixedLimit = 10;
  int page = 0;
  bool demo = false, detailed = false;
  String kind = kinds.first;
  List<double>? savedFields;
  bool savedDetailed = false;
  BusinessInput? base, plan, preview;
  double? target, planTarget;
  double? scenarioRate;
  String? planKind;
  final completedSteps = <String>{};
  double? number(String s) => double.tryParse(s.replaceAll(RegExp(r'\s'), ''));
  String? validate(String? s) {
    final n = number(s ?? '');
    return n == null || !n.isFinite
        ? 'Укажите сумму в рублях'
        : n < 0
        ? 'Сумма не может быть отрицательной'
        : n > 1e9
        ? 'Максимальная сумма — 1 млрд ₽'
        : null;
  }

  BusinessInput make(double r, double v, double f) => BusinessInput(
    sales: 0,
    averageCheck: 0,
    directRevenue: r,
    variablePercent: r == 0 ? 0 : v / r * 100,
    fixedCosts: f,
  );
  // With zero revenue, observed variable outlays cannot establish a rate. Treat them as current outlays only.
  Map<String, dynamic> encode(BusinessInput b) => {
    'r': FinancialResult(b).revenue,
    'v': FinancialResult(b).variableCosts,
    'f': b.fixedCosts,
  };
  BusinessInput decode(Map<String, dynamic> m) => make(
    (m['r'] as num).toDouble(),
    (m['v'] as num).toDouble(),
    (m['f'] as num).toDouble(),
  );
  @override
  void initState() {
    super.initState();
    try {
      final raw = widget.prefs.getString('diagnostic_v9');
      if (raw != null) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        kind = kinds.contains(m['kind']) ? m['kind'] as String : kinds.first;
        demo = m['demo'] == true;
        base = decode(m['base'] as Map<String, dynamic>);
        target = (m['target'] as num?)?.toDouble();
        if (m['plan'] != null) {
          plan = decode(m['plan'] as Map<String, dynamic>);
          planTarget = (m['planTarget'] as num?)?.toDouble();
          planKind = m['planKind'] as String?;
          final checks = m['completedSteps'];
          if (checks is List) {
            completedSteps.addAll(checks.whereType<String>());
          }
        }
        final stored = m['inputFields'];
        if (stored is List &&
            stored.length == 5 &&
            stored.every((v) => v is num)) {
          savedFields = stored.map((v) => (v as num).toDouble()).toList();
          savedDetailed = m['inputDetailed'] == true;
        }
        page = 1;
        loadFields();
        resetScenario();
        goal.text = target == null ? '' : amount(target!);
      }
    } catch (_) {
      base = null;
    }
  }

  Future<void> persist() async {
    if (base == null) {
      return;
    }
    await widget.prefs.setString(
      'diagnostic_v9',
      jsonEncode({
        'base': encode(base!),
        'inputFields': savedFields,
        'inputDetailed': savedDetailed,
        'kind': kind,
        'demo': demo,
        'target': target,
        'plan': plan == null ? null : encode(plan!),
        'planTarget': planTarget,
        'planKind': planKind,
        'completedSteps': completedSteps.toList(),
      }),
    );
  }

  void loadFields() {
    final r = FinancialResult(base!);
    final values =
        savedFields ?? [r.revenue, r.variableCosts, base!.fixedCosts, 0.0, 0.0];
    detailed = savedDetailed;
    for (var i = 0; i < fields.length; i++) {
      fields[i].text = amount(values[i]);
    }
  }

  void resetScenario() {
    if (base == null) {
      return;
    }
    preview = base;
    scenarioRate = base!.variablePercent;
    final r = FinancialResult(base!);
    scenario[0].text = amount(r.revenue);
    scenario[1].text = amount(r.variableCosts);
    scenario[2].text = amount(base!.fixedCosts);
  }

  void go(int i) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (scroll.hasClients) {
      scroll.jumpTo(0);
    }
    setState(() => page = i);
  }

  void start(bool example) {
    setState(() {
      demo = example;
      page = example ? 1 : 0;
      if (example) {
        target = null;
        goal.clear();
        plan = null;
        completedSteps.clear();
        planTarget = null;
        planKind = null;
        savedFields = null;
        savedDetailed = false;
        base = BusinessInput.demo();
        loadFields();
        resetScenario();
      }
    });
    if (example) {
      persist();
    }
  }

  @override
  void dispose() {
    for (final c in [...fields, ...scenario, goal]) {
      c.dispose();
    }
    scroll.dispose();
    super.dispose();
  }

  Widget field(TextEditingController c, String label, String help) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: c,
      keyboardType: TextInputType.number,
      inputFormatters: [RubleFormatter()],
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: validate,
      decoration: InputDecoration(
        labelText: label,
        helperText: help,
        helperMaxLines: 3,
        suffixText: '₽',
      ),
    ),
  );
  Widget panel(List<Widget> children) => Card(
    elevation: 0,
    color: Colors.white,
    margin: const EdgeInsets.only(bottom: 16),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
  Widget heading(String s) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      s,
      style: const TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.bold,
        color: navy,
      ),
    ),
  );
  Widget note(String s) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(s, style: const TextStyle(fontSize: 15, height: 1.45)),
  );
  Widget action(String s, VoidCallback f) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: FilledButton(onPressed: f, child: Text(s)),
  );
  Widget metric(String label, String value) => Container(
    decoration: BoxDecoration(
      color: const Color(0xfff1f6f7),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          Text(
            value,
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
              color: navy,
            ),
          ),
        ],
      ),
    ),
  );
  Widget metricGrid(List<Widget> items) => LayoutBuilder(
    builder: (context, c) {
      final columns = c.maxWidth >= 760
          ? items.length
          : c.maxWidth >= 420
          ? 2
          : 1;
      final width = (c.maxWidth - 12 * (columns - 1)) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final item in items) SizedBox(width: width, child: item),
        ],
      );
    },
  );
  String changeText(String label, double before, double after) {
    final delta = after - before;
    if (delta.abs() < 0.5) {
      return '$label: сохранить ${money(before)}.';
    }
    return '$label: ${delta > 0 ? 'увеличить' : 'сократить'} на ${money(delta.abs())}${before > 0 ? ' (${percent(delta.abs() / before * 100)})' : ''}, до ${money(after)}.';
  }

  String industryAdvice() => switch (kind) {
    'Розничная торговля' =>
      'Проверьте средний чек, закупочные цены и оборачиваемость запасов.',
    'Услуги' =>
      'Проверьте загрузку специалистов, повторные обращения и стоимость материалов.',
    'Интернет-магазин' =>
      'Проверьте комиссии, доставку, возвраты и стоимость привлечения заказа.',
    'Общепит' => 'Проверьте себестоимость блюд, списания и загрузку зала.',
    'Производство' => 'Проверьте расход сырья, брак и загрузку оборудования.',
    _ => 'Проверьте наиболее крупные статьи расходов и источники выручки.',
  };
  Widget missing() => panel([
    heading('Сначала расскажите о бизнесе'),
    note('Для расчётов нужны доходы и расходы за один месяц.'),
    action('Ввести данные', () => go(0)),
  ]);
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 850;
    final content = SingleChildScrollView(
      key: ValueKey(page),
      controller: scroll,
      primary: false,
      padding: const EdgeInsets.all(20),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1050),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                names[page],
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  color: navy,
                ),
              ),
              const SizedBox(height: 8),
              note('Шаг ${page + 1} из 5'),
              note(
                demo
                    ? 'Демонстрационный пример • данные за месяц'
                    : 'Данные за месяц • хранение на устройстве',
              ),
              if (page == 0) ...[
                intro(),
                business(),
              ] else ...[
                note(subtitles[page]),
                if (base == null)
                  missing()
                else if (page == 1)
                  diagnosis()
                else if (page == 2)
                  goalPage()
                else if (page == 3)
                  simulator()
                else
                  planPage(),
              ],
              note(
                'Управленческая модель, не бухгалтерский отчёт. Спрос, сезонность и неучтённые налоги не прогнозируются.',
              ),
            ],
          ),
        ),
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              Container(
                width: 230,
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
                        ),
                      ),
                    ),
                    for (int i = 0; i < names.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        child: Material(
                          color: page == i
                              ? const Color(0xff28516a)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            selected: page == i,
                            selectedTileColor: const Color(0xff28516a),
                            tileColor: page == i
                                ? const Color(0xff28516a)
                                : Colors.transparent,
                            leading: Icon(icons[i], color: Colors.white),
                            title: Text(
                              names[i],
                              style: const TextStyle(color: Colors.white),
                            ),
                            onTap: () => go(i),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: Align(alignment: Alignment.topCenter, child: content),
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: page,
              onDestinationSelected: go,
              labelBehavior:
                  NavigationDestinationLabelBehavior.onlyShowSelected,
              destinations: [
                for (int i = 0; i < names.length; i++)
                  NavigationDestination(icon: Icon(icons[i]), label: names[i]),
              ],
            ),
    );
  }

  Widget intro() => panel([
    const Text(
      'Узнайте, как увеличить прибыль вашего бизнеса',
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.bold,
        color: navy,
        height: 1.15,
      ),
    ),
    const SizedBox(height: 12),
    note(
      'Введите выручку и расходы за месяц. Получите финансовую диагностику, сравните способы роста прибыли и составьте план действий.',
    ),
    LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 650;
        final w = wide ? (c.maxWidth - 24) / 3 : c.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final item in const [
              (
                Icons.dashboard_outlined,
                '1. Оцените бизнес',
                'Узнайте прибыль и минимальную выручку без убытков.',
              ),
              (
                Icons.flag_outlined,
                '2. Поставьте цель',
                'Сравните варианты роста продаж и снижения расходов.',
              ),
              (
                Icons.assignment_outlined,
                '3. Получите план',
                'Проверьте сценарий и сохраните финансовые ориентиры.',
              ),
            ])
              SizedBox(
                width: w,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xfff1f6f7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(item.$1, color: teal),
                      const SizedBox(height: 6),
                      Text(
                        item.$2,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: navy,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(item.$3),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
    const SizedBox(height: 4),
    note(
      'Регистрация не требуется. Введённые данные сохраняются в вашем браузере.',
    ),
  ]);
  Widget business() => Form(
    key: form,
    child: panel([
      heading('Доходы и расходы'),
      note(
        'Нет данных под рукой? Откройте готовый пример и посмотрите, как работает сервис.',
      ),
      note(
        'Введите суммы за один и тот же месяц. Учитывайте себестоимость проданных товаров, а не все закупки на склад. Включите налоги и комиссии один раз: в расходы, зависящие от выручки, или в постоянные расходы.',
      ),
      OutlinedButton(
        onPressed: () => start(true),
        child: const Text('Попробовать на примере бизнеса'),
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        initialValue: kind,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Вид бизнеса'),
        items: [
          for (final k in kinds) DropdownMenuItem(value: k, child: Text(k)),
        ],
        onChanged: (v) => setState(() => kind = v ?? kind),
      ),
      const SizedBox(height: 16),
      field(
        fields[0],
        'Выручка за месяц',
        'Все продажи за месяц, до вычета расходов',
      ),
      field(
        fields[1],
        'Переменные расходы',
        'Себестоимость проданных товаров, материалы, комиссии и налоги с выручки',
      ),
      field(
        fields[2],
        'Постоянные расходы',
        'Аренда, оклады, подписки и прочие постоянные платежи',
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Другие расходы (если есть)'),
        value: detailed,
        onChanged: (v) => setState(() => detailed = v),
      ),
      if (detailed) ...[
        field(
          fields[3],
          'Дополнительные переменные расходы',
          'Не дублируйте суммы, уже введённые выше',
        ),
        field(
          fields[4],
          'Дополнительные постоянные расходы',
          'Например, фиксированные налоги и платежи',
        ),
      ],
      action('Получить диагностику', () {
        if (!form.currentState!.validate()) {
          return;
        }
        final r = number(fields[0].text)!;
        final v =
            number(fields[1].text)! + (detailed ? number(fields[3].text)! : 0);
        final f =
            number(fields[2].text)! + (detailed ? number(fields[4].text)! : 0);
        if (v > 1e9 || f > 1e9) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Сумма расходов по категории не должна превышать 1 млрд ₽',
              ),
            ),
          );
          return;
        }
        if (r == 0 && v > 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'При нулевой выручке внесите фактические расходы в обязательные платежи: долю затрат на продажи определить нельзя.',
              ),
            ),
          );
          return;
        }
        setState(() {
          base = make(r, v, f);
          demo = false;
          target = null;
          goal.clear();
          plan = null;
          completedSteps.clear();
          planTarget = null;
          planKind = null;
          savedDetailed = detailed;
          savedFields = [
            r,
            number(fields[1].text)!,
            number(fields[2].text)!,
            number(fields[3].text) ?? 0.0,
            number(fields[4].text) ?? 0.0,
          ];
          loadFields();
          resetScenario();
          page = 1;
        });
        persist();
      }),
    ]),
  );
  Widget diagnosis() {
    final r = FinancialResult(base!);
    final be = r.breakEvenRevenue;
    final status = r.profit > 0
        ? 'Бизнес приносит прибыль'
        : r.profit < 0
        ? 'Бизнес работает в убыток'
        : 'Доходы равны расходам';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        panel([
          heading(status),
          Text(
            money(r.profit),
            style: TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.bold,
              color: r.profit < 0 ? Colors.red.shade800 : teal,
            ),
          ),
          note('Результат после всех введённых расходов за месяц.'),
          metricGrid([
            metric('Выручка', money(r.revenue)),
            metric('Все расходы', money(r.variableCosts + base!.fixedCosts)),
            metric(
              'Рентабельность',
              r.margin == null ? 'Нет выручки' : percent(r.margin!),
            ),
            metric(
              'Выручка без убытков',
              be == null ? 'Недостижима при текущих затратах' : money(be),
            ),
          ]),
        ]),
        panel([
          heading('Куда уходят деньги'),
          distribution(r),
          heading('Что происходит с деньгами'),
          if (r.margin != null && r.margin! > 50)
            note(
              'Высокая расчётная рентабельность: проверьте, учтены ли налоги, зарплаты, комиссии и другие расходы. Это не отраслевой норматив.',
            ),
          if (r.revenue > 0)
            note(
              'Из каждых 100 ₽ выручки ${decimal(base!.variablePercent)} ₽ уходят на расходы, связанные с продажами.',
            ),
          note(
            'Переменные расходы: ${money(r.variableCosts)}. Постоянные расходы: ${money(base!.fixedCosts)}.',
          ),
          if (r.revenue > 0 && base!.variablePercent > 100)
            note(
              'Продажи не покрывают собственные затраты. При неизменной доле расходов рост выручки увеличит убыток.',
            )
          else if (r.revenue == 0)
            note(
              'Продаж пока нет. Для прогноза необходимо оценить будущую долю переменных расходов.',
            )
          else if (r.contribution > 0)
            note(
              'Каждые дополнительные 100 ₽ выручки дают ${decimal(100 - base!.variablePercent)} ₽ на покрытие постоянных расходов и прибыль.',
            ),
          if (be != null && r.revenue > 0 && r.profit > 0) ...[
            metric(
              'Запас финансовой прочности',
              percent((1 - be / r.revenue) * 100),
            ),
            note(
              'Выручка может снизиться на ${money(r.revenue - be)} до возникновения убытка при неизменной структуре затрат.',
            ),
          ],
          if (be != null && r.profit < 0 && r.revenue > 0)
            note(
              'Для выхода из убытка требуется ещё ${money(be - r.revenue)} выручки при текущей структуре затрат.',
            ),
          heading('Что стоит проверить'),
          note(industryAdvice()),
          action('Поставить финансовую цель', () => go(2)),
        ]),
      ],
    );
  }

  Widget goalPage() {
    final r = FinancialResult(base!);
    final g = target == null ? null : ProfitGoal(base!, target!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Form(
          key: goalForm,
          child: panel([
            heading('Сколько вы хотите зарабатывать?'),
            note(
              'Сейчас: ${money(r.profit)} в месяц. Для выхода из убытка можно указать цель 0 ₽.',
            ),
            field(goal, 'Желаемая прибыль', 'Сумма после учтённых расходов'),
            action('Рассчитать путь к цели', () {
              if (!goalForm.currentState!.validate()) {
                return;
              }
              setState(() => target = number(goal.text));
              persist();
            }),
          ]),
        ),
        if (g != null)
          panel([
            heading(
              g.achieved
                  ? 'Цель уже достигнута'
                  : 'Необходимо дополнительно ${money(g.gap)}',
            ),
            if (!g.achieved) ...[
              note(
                'Каждый вариант рассчитан отдельно. Это финансовые ориентиры, а не гарантии.',
              ),
              alternative(
                'Увеличить выручку',
                r.revenue,
                r.revenue == 0 ? null : g.requiredRevenue,
                'При неизменной доле переменных расходов',
                (n) =>
                    make(n, n * base!.variablePercent / 100, base!.fixedCosts),
              ),
              alternative(
                'Сократить переменные расходы',
                r.variableCosts,
                g.requiredVariablePercent == null
                    ? null
                    : r.revenue * g.requiredVariablePercent! / 100,
                'При неизменной выручке и постоянных расходах',
                (n) => make(r.revenue, n, base!.fixedCosts),
              ),
              alternative(
                'Сократить постоянные расходы',
                base!.fixedCosts,
                g.requiredFixedCosts,
                'При неизменной выручке и переменных расходах',
                (n) => make(r.revenue, r.variableCosts, n),
              ),
            ],
            action('Настроить сценарий вручную', () => go(3)),
          ]),
        if (g != null && !g.achieved) strategyPanel(),
      ],
    );
  }

  Widget strategyPanel() {
    final b = FinancialResult(base!);
    final initial = Strategy(
      b.revenue,
      base!.variablePercent,
      base!.fixedCosts,
    );
    final options = strategies(
      initial,
      target!,
      growthLimit,
      rateLimit,
      fixedLimit,
    );
    final maximum = maximumStrategy(
      initial,
      growthLimit,
      rateLimit,
      fixedLimit,
    );
    return panel([
      heading('Подбор стратегии в ваших пределах'),
      note(
        'Укажите, какие изменения вы готовы рассмотреть. Это допущения, а не прогноз рынка.',
      ),
      control(
        'Рост выручки, максимум',
        growthLimit,
        100,
        percent(growthLimit),
        (v) => setState(() => growthLimit = v.roundToDouble()),
        isPercent: true,
      ),
      control(
        'Снижение доли затрат, максимум',
        rateLimit,
        30,
        '${decimal(rateLimit)} п. п.',
        (v) => setState(() => rateLimit = v.roundToDouble()),
        isPercent: true,
      ),
      control(
        'Сокращение постоянных расходов, максимум',
        fixedLimit,
        100,
        percent(fixedLimit),
        (v) => setState(() => fixedLimit = v.roundToDouble()),
        isPercent: true,
      ),
      if (options.isEmpty) ...[
        heading('Цель недостижима в заданных пределах'),
        note(
          'Максимальная расчётная прибыль: ${money(maximum.profit)}. До цели не хватает ${money(target! - maximum.profit)}.',
        ),
        action('Проверить максимальный сценарий', () => openStrategy(maximum)),
      ] else ...[
        note(
          'Три варианта с разными приоритетами. При жёстких ограничениях они могут совпадать.',
        ),
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 780 ? 3 : 1;
            final w = (c.maxWidth - 12 * (cols - 1)) / cols;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (var i = 0; i < options.length; i++)
                  SizedBox(
                    width: w,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xfff1f6f7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heading(['Рост продаж', 'Экономия', 'Баланс'][i]),
                          metric('Расчётная прибыль', money(options[i].profit)),
                          const SizedBox(height: 12),
                          note(
                            changeText(
                              'Выручка',
                              b.revenue,
                              options[i].revenue,
                            ),
                          ),
                          note(
                            'Доля переменных расходов: ${percent(initial.rate)} → ${percent(options[i].rate)} (${decimal(options[i].rate - initial.rate)} п. п.).',
                          ),
                          note(
                            changeText(
                              'Постоянные расходы',
                              initial.fixed,
                              options[i].fixed,
                            ),
                          ),
                          OutlinedButton(
                            onPressed: () => openStrategy(options[i]),
                            child: const Text('Проверить стратегию'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ]);
  }

  void openStrategy(Strategy s) {
    updateScenario(s.revenue, s.rate, s.fixed);
    go(3);
  }

  Widget alternative(
    String title,
    double before,
    double? value,
    String explanation,
    BusinessInput Function(double) build,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xfff1f6f7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            if (value != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  before > 0
                      ? percent((value - before) / before * 100)
                      : money(value - before),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: navy,
                  ),
                ),
              ),
            note(
              value == null
                  ? 'Этот способ не позволяет рассчитать достижимую цель при текущих условиях.'
                  : 'Сейчас: ${money(before)} → Цель: ${money(value)}. Изменение: ${money(value - before)}${before > 0 ? " (${percent((value - before) / before * 100)})" : ""}. $explanation.',
            ),
            if (value != null)
              OutlinedButton(
                onPressed: () {
                  setState(() {
                    preview = build(value);
                    scenarioRate = preview!.variablePercent;
                    final r = FinancialResult(preview!);
                    scenario[0].text = amount(r.revenue);
                    scenario[1].text = amount(r.variableCosts);
                    scenario[2].text = amount(preview!.fixedCosts);
                  });
                  go(3);
                },
                child: const Text('Проверить вариант'),
              ),
          ],
        ),
      ),
    ),
  );
  Widget distribution(FinancialResult r) {
    final values = [
      r.variableCosts,
      r.input.fixedCosts,
      if (r.profit > 0) r.profit,
    ];
    final colors = [const Color(0xff64748b), const Color(0xffd49b52), teal];
    final labels = ['Переменные расходы', 'Постоянные расходы', 'Прибыль'];
    final total = values.fold<double>(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (total > 0)
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Row(
              children: [
                for (int i = 0; i < values.length; i++)
                  if (values[i] > 0)
                    Expanded(
                      flex: (values[i] / total * 1000)
                          .round()
                          .clamp(1, 1000)
                          .toInt(),
                      child: Container(height: 26, color: colors[i]),
                    ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        for (int i = 0; i < values.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Container(width: 12, height: 12, color: colors[i]),
                const SizedBox(width: 8),
                Expanded(child: Text(labels[i])),
                Text(money(values[i])),
              ],
            ),
          ),
        if (r.profit < 0)
          note('Расходы превышают выручку на ${money(-r.profit)}.'),
        const SizedBox(height: 12),
      ],
    );
  }

  void updateScenario(double revenue, double rate, double fixed) {
    setState(() {
      scenarioRate = rate;
      preview = make(revenue, revenue * rate / 100, fixed);
      scenario[0].text = amount(revenue);
      scenario[1].text = amount(revenue * rate / 100);
      scenario[2].text = amount(fixed);
    });
  }

  Future<void> editValue(
    String label,
    double value,
    double max,
    bool pct,
    ValueChanged<double> change,
  ) async {
    final c = TextEditingController(text: pct ? decimal(value) : amount(value));
    final key = GlobalKey<FormState>();
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: Form(
          key: key,
          child: TextFormField(
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.numberWithOptions(decimal: pct),
            inputFormatters: pct ? [] : [RubleFormatter()],
            decoration: InputDecoration(suffixText: pct ? '%' : '₽'),
            validator: (s) {
              final n = double.tryParse(
                (s ?? '').replaceAll(' ', '').replaceAll(',', '.'),
              );
              return n == null || !n.isFinite || n < 0 || n > max
                  ? 'Укажите значение от 0 до ${pct ? max.toStringAsFixed(0) : amount(max)}'
                  : null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) {
                Navigator.pop(
                  ctx,
                  double.parse(c.text.replaceAll(' ', '').replaceAll(',', '.')),
                );
              }
            },
            child: const Text('Применить'),
          ),
        ],
      ),
    );
    c.dispose();
    if (mounted && result != null) {
      change(result);
    }
  }

  Widget control(
    String label,
    double value,
    double max,
    String display,
    ValueChanged<double> change, {
    bool isPercent = false,
  }) {
    final pct = isPercent || label.startsWith('Доля');
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            Row(
              children: [
                Expanded(
                  child: Text(
                    display,
                    style: const TextStyle(
                      fontSize: 22,
                      color: teal,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => editValue(
                    label,
                    value,
                    pct ? max : 1000000000,
                    pct,
                    change,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Ввести'),
                ),
              ],
            ),
            Slider(
              value: value.clamp(0.0, max).toDouble(),
              max: max,
              onChanged: change,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(pct ? '0%' : '0 ₽'),
                Text(
                  label.startsWith('Снижение доли')
                      ? '30 п. п.'
                      : pct
                      ? percent(max)
                      : money(max),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget simulator() {
    final r = FinancialResult(preview ?? base!);
    final current = FinancialResult(base!);
    final rate = scenarioRate ?? r.input.variablePercent;
    final fixed = r.input.fixedCosts;
    final controls = panel([
      heading('Что изменится в следующем месяце?'),
      note(
        'Меняйте выручку и расходы. Переменные расходы пересчитываются автоматически по выбранной доле.',
      ),
      control(
        'Планируемая выручка',
        r.revenue,
        [
          current.revenue * 2,
          r.revenue,
          100000.0,
        ].reduce((a, b) => a > b ? a : b),
        money(r.revenue),
        (v) => updateScenario(v.roundToDouble(), rate, fixed),
      ),
      control(
        'Доля переменных расходов',
        rate,
        [100.0, rate, base!.variablePercent].reduce((a, b) => a > b ? a : b),
        percent(rate),
        (v) => updateScenario(r.revenue, v, fixed),
      ),
      control(
        'Постоянные расходы',
        fixed,
        [base!.fixedCosts * 2, fixed, 100000.0].reduce((a, b) => a > b ? a : b),
        money(fixed),
        (v) => updateScenario(r.revenue, rate, v.roundToDouble()),
      ),
      note('Переменные расходы по сценарию: ${money(r.variableCosts)}'),
      TextButton(
        onPressed: () => setState(resetScenario),
        child: const Text('Сбросить сценарий'),
      ),
    ]);
    final results = panel([
      heading('Результат сценария'),
      Text(
        money(r.profit),
        style: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.bold,
          color: r.profit < 0 ? Colors.red.shade800 : teal,
        ),
      ),
      note(
        'Сейчас: ${money(current.profit)}. Изменение: ${money(r.profit - current.profit)}.',
      ),
      if (current.profit > 0)
        note(
          'Изменение прибыли: ${percent((r.profit - current.profit) / current.profit * 100)}',
        ),
      note(
        'Рентабельность: ${r.margin == null ? 'нет выручки' : percent(r.margin!)}',
      ),
      const SizedBox(height: 16),
      distribution(r),
      if (target != null) goalStatus(r.profit, target!),
      action('Сохранить рассчитанный план', () {
        setState(() {
          completedSteps.clear();
          plan = preview ?? base;
          planTarget = target;
          planKind = kind;
        });
        go(4);
        persist();
      }),
    ]);
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 820) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: controls),
              const SizedBox(width: 16),
              Expanded(child: results),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            panel([
              heading('Прибыль по сценарию'),
              Text(
                money(r.profit),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: navy,
                ),
              ),
            ]),
            controls,
            results,
          ],
        );
      },
    );
  }

  Widget goalStatus(double profit, double desired) {
    final reached = profit + 0.000001 >= desired;
    final gap = profit - desired;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          reached
              ? 'Расчётная цель достигнута'
              : 'Расчётная цель пока не достигнута',
        ),
        note('Целевая прибыль: ${money(desired)}'),
        if (desired > 0) ...[
          LinearProgressIndicator(
            value: (profit / desired).clamp(0.0, 1.0).toDouble(),
            minHeight: 10,
            borderRadius: BorderRadius.circular(8),
          ),
          const SizedBox(height: 8),
          note(
            'Достижение цели по сценарию: ${percent((profit / desired * 100).clamp(0.0, double.infinity).toDouble())}',
          ),
        ],
        note(
          reached
              ? 'Превышение цели: ${money(gap.abs())}'
              : 'До цели осталось ${money(-gap)}',
        ),
      ],
    );
  }

  List<String> practicalSteps(FinancialResult current, FinancialResult next) {
    final steps = <String>[];
    if (next.revenue > current.revenue) {
      steps.add(switch (kind) {
        'Розничная торговля' =>
          'Проверьте, какие товары можно продавать комплектами, и оцените дополнительный поток покупателей.',
        'Услуги' =>
          'Оцените свободные часы специалистов и предложите повторную запись клиентам.',
        'Интернет-магазин' =>
          'Проверьте конверсию карточек и наличие ходовых товаров.',
        'Общепит' =>
          'Проверьте загрузку зала и возможность дополнительных заказов.',
        'Производство' => 'Проверьте свободную мощность и наличие заказов.',
        _ =>
          'Оцените доступный спрос и возможность выполнить дополнительные заказы.',
      });
    }
    if (next.revenue > 0 &&
        current.revenue > 0 &&
        next.input.variablePercent < current.input.variablePercent) {
      steps.add(
        'Сравните цены поставщиков, комиссии и потери. Проверьте, можно ли снизить долю затрат без ухудшения качества.',
      );
    }
    if (next.input.fixedCosts < current.input.fixedCosts) {
      steps.add(
        'Пересмотрите аренду, подписки и другие постоянные платежи. Не сокращайте критичные для работы расходы без оценки последствий.',
      );
    }
    steps.add(
      'Раз в неделю сравнивайте фактическую выручку и расходы с планом.',
    );
    steps.add('В конце месяца повторите диагностику.');
    return steps;
  }

  Widget planPage() {
    if (plan == null) {
      return panel([
        heading('План ещё не создан'),
        note(
          'Рассчитайте сценарий и сохраните его, чтобы получить конкретные финансовые ориентиры.',
        ),
        action('Перейти к симулятору', () => go(3)),
      ]);
    }
    final saved = plan!;
    final r = FinancialResult(saved);
    final current = FinancialResult(base!);
    final stale = target != planTarget;
    final rateText = r.revenue == 0
        ? 'Доля расходов по плану не определена: нет выручки.'
        : current.revenue == 0
        ? 'Целевая доля переменных расходов: ${percent(saved.variablePercent)}.'
        : 'Доля переменных расходов: ${percent(base!.variablePercent)} → ${percent(saved.variablePercent)}.';
    final marginText = r.margin == null
        ? 'Рентабельность по плану не определена.'
        : 'Рентабельность: ${current.margin == null ? 'нет выручки' : percent(current.margin!)} → ${percent(r.margin!)}.';
    final tasks = practicalSteps(current, r);
    final actions = [
      changeText('Выручка', current.revenue, r.revenue),
      rateText,
      'Бюджет переменных расходов: ${money(r.variableCosts)}.',
      'Лимит постоянных расходов: ${money(saved.fixedCosts)}.',
      marginText,
      ...practicalSteps(current, r),
    ];
    final text = [
      'Финансовый план • ${planKind ?? kind}',
      if (planTarget != null) 'Цель при сохранении: ${money(planTarget!)}',
      if (target != null) 'Текущая цель: ${money(target!)}',
      if (stale) 'Цель изменилась после сохранения плана.',
      'Прибыль сейчас: ${money(current.profit)}',
      'Расчётная прибыль: ${money(r.profit)}',
      if (target != null)
        (r.profit >= target!
            ? 'Цель достигнута по расчёту'
            : 'До цели осталось ${money(target! - r.profit)}'),
      ...actions,
    ].join('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        panel([
          heading('Ваш финансовый план'),
          metricGrid([
            metric('Прибыль сейчас', money(current.profit)),
            metric('Прибыль по плану', money(r.profit)),
            metric('Изменение прибыли', money(r.profit - current.profit)),
          ]),
          const SizedBox(height: 16),
          if (stale)
            note(
              'Цель изменилась после сохранения плана. Проверьте сценарий повторно.',
            ),
          if (stale && planTarget != null)
            note('Цель при сохранении: ${money(planTarget!)}'),
          if (target != null)
            goalStatus(r.profit, target!)
          else
            note('Финансовая цель не задана.'),
          note(marginText),
          if (target != null && r.profit + 0.000001 < target!) ...[
            note(
              'Этот сценарий не достигает цели. Попробуйте изменить параметры или выбрать другую стратегию.',
            ),
            action('Улучшить сценарий', () {
              updateScenario(
                r.revenue,
                saved.variablePercent,
                saved.fixedCosts,
              );
              go(3);
            }),
          ],
        ]),
        panel([
          heading('Действия на следующий месяц'),
          for (final item in actions.take(4)) note(item),
          heading('Что сделать на практике'),
          note(
            'Выполнено ${tasks.where(completedSteps.contains).length} из ${tasks.length} действий',
          ),
          LinearProgressIndicator(
            value: tasks.where(completedSteps.contains).length / tasks.length,
          ),
          for (final item in tasks)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(item),
              value: completedSteps.contains(item),
              onChanged: (v) {
                setState(() {
                  if (v == true) {
                    completedSteps.add(item);
                  } else {
                    completedSteps.remove(item);
                  }
                });
                persist();
              },
            ),
          note('Расчёт не гарантирует достижение цели.'),
          action('Скопировать план', () async {
            try {
              await Clipboard.setData(ClipboardData(text: text));
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('План скопирован')),
                );
              }
            } catch (_) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Не удалось скопировать план')),
                );
              }
            }
          }),
          TextButton(
            onPressed: () {
              updateScenario(
                r.revenue,
                saved.variablePercent,
                saved.fixedCosts,
              );
              go(3);
            },
            child: const Text('Изменить сценарий'),
          ),
        ]),
      ],
    );
  }
}
