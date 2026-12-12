import 'package:trader_core/trader_core.dart';

/// Declarative description of a calculator screen (the Python `PAGES` entry):
/// pure data, no widgets. `CalculatorScreen` is driven by it, `evaluateCalc`
/// runs it. Text is never stored here, only keys of `calc_texts.dart`.

/// One option of a [ChoiceInput]. [value] is passed to the core unchanged (the
/// English string, `Long` / `Short`); [labelKey] is what the user reads.
class ChoiceOption {
  const ChoiceOption(this.value, this.labelKey);

  final String value;
  final String labelKey;
}

/// An input of the calculator, in screen order.
sealed class CalcInput {
  const CalcInput(this.key, this.labelKey, {this.groupStart = false});

  /// Name in the map passed to the core (same as the golden `in` objects).
  final String key;

  /// Text key of the label (also its name in `Enter: ...` and in the copy).
  final String labelKey;

  /// The row starts a new group of rows (scale-out targets, DCA entries): the
  /// screen leaves one gap above it. Repeated rows keep their full label
  /// (`Target 2`), so the copy and the Enter notice name them exactly.
  final bool groupStart;

  /// Text the field starts with: Python `resolve(default)` for a number, the
  /// first option for a choice.
  String get defaultText;
}

/// A numeric field. [defaultText] is a literal (`'1'`, `''`) or `'@fee'` style:
/// the value of that core [Settings] field, formatted like Python `dflt`
/// (see [resolveDefault]).
final class NumberInput extends CalcInput {
  const NumberInput(
    super.key,
    super.labelKey, {
    this.unit = '',
    this.defaultText = '',
    this.optional = false,
    super.groupStart,
  });

  /// Symbol for the unit slot (`%`, `x`); empty for none. Symbols are the same
  /// in every language.
  final String unit;

  @override
  final String defaultText;

  /// Blank is fine (shows the 'optional' placeholder).
  final bool optional;
}

/// A choice between a few options (Python `S(key, options)`); the first
/// option is the default.
final class ChoiceInput extends CalcInput {
  const ChoiceInput(super.key, super.labelKey, this.options);

  final List<ChoiceOption> options;

  @override
  String get defaultText => options.first.value;

  bool accepts(String value) => options.any((o) => o.value == value);
}

/// The chart of a calculator screen: `curve` is Python `draw_curve`, `rr`
/// `draw_rr`, `liq` `draw_liq`, `dd` `draw_dd`, `fib` `draw_fib`, `pivot`
/// `draw_pivot` and `fan` `draw_fan`.
enum CalcChart { curve, rr, liq, dd, fib, pivot, fan }

/// One calculator screen.
class CalcSpec {
  const CalcSpec({
    required this.id,
    required this.inputs,
    required this.requiredKeys,
    required this.outputs,
    this.hero,
    this.emphasis = const [],
    this.chart,
    this.slow = false,
  });

  /// Core id (`calculators` map key) and prefix of the text keys.
  final String id;
  final List<CalcInput> inputs;

  /// Input keys that must have a value (Python `req`), in the order they are
  /// listed in `Enter: ...`.
  final List<String> requiredKeys;

  /// Text key of the label of each core cell, in core order.
  final List<String> outputs;

  /// Index of the cell shown as the hero figure (docs/DESIGN.md section 4.5);
  /// null when the screen has none (fib: its levels are the main figure).
  final int? hero;

  /// Indexes of the rows that may use their tone colour (docs/DESIGN.md C2).
  /// The hero has its own rule and is not in the list.
  final List<int> emphasis;

  /// Chart pane; null when the screen has none.
  final CalcChart? chart;

  /// Python `slow=True`: a heavy calculation. It runs off the UI thread, waits
  /// until typing pauses (`slowDebounce`) and shows the loading state
  /// (docs/DESIGN.md section 8) instead of a result that is out of date.
  final bool slow;

  /// Texts the inputs start with, by key.
  Map<String, String> initialTexts(Settings s) => {
        for (final f in inputs)
          f.key: f is NumberInput
              ? resolveDefault(f.defaultText, s)
              : f.defaultText,
      };
}

/// Python `resolve(default)`: `'@fee'` style defaults follow [s] and are
/// formatted like Python `dflt` (`:g`), anything else is used as it is.
String resolveDefault(String text, Settings s) {
  if (!text.startsWith('@')) return text;
  final name = text.substring(1);
  return fmtDefault(switch (name) {
    'fee' => s.fee,
    'lev' => s.lev,
    'risk' => s.risk,
    'mmr' => s.mmr,
    _ => throw ArgumentError.value(text, 'text', 'unknown settings key'),
  });
}

const List<ChoiceOption> _sideOptions = [
  ChoiceOption('Long', 'choice.long'),
  ChoiceOption('Short', 'choice.short'),
];

/// Quick profit %. Emphasis: Return (1). Profit / Loss is the hero; Total
/// value never has a tone.
const CalcSpec quickSpec = CalcSpec(
  id: 'quick',
  inputs: [
    NumberInput('inv', 'quick.in.inv'),
    NumberInput('pct', 'quick.in.pct', unit: '%'),
    NumberInput('cur', 'quick.in.cur'),
  ],
  requiredKeys: ['inv'],
  outputs: [
    'quick.out.profit',
    'quick.out.return',
    'quick.out.total',
  ],
  hero: 0,
  emphasis: [1],
);

/// Futures PnL. Emphasis: Gross P&L (3) and ROE (6). Net P&L is the hero.
/// Left neutral: Price move (it only restates the two prices), Balance after
/// (same tone as the hero), Fees, Break-even and Liquidation price (their
/// tone is constant in the core).
const CalcSpec pnlSpec = CalcSpec(
  id: 'pnl',
  inputs: [
    ChoiceInput('side', 'field.side', _sideOptions),
    NumberInput('margin', 'pnl.in.margin'),
    NumberInput('lev', 'pnl.in.lev', unit: 'x', defaultText: '1'),
    NumberInput('entry', 'pnl.in.entry'),
    NumberInput('exit', 'pnl.in.exit'),
    NumberInput(
      'fee',
      'pnl.in.fee',
      unit: '%',
      defaultText: '@fee',
      optional: true,
    ),
  ],
  requiredKeys: ['margin', 'lev', 'entry', 'exit'],
  outputs: [
    'pnl.out.move',
    'pnl.out.size',
    'pnl.out.value',
    'pnl.out.gross',
    'pnl.out.fees',
    'pnl.out.net',
    'pnl.out.roe',
    'pnl.out.after',
    'pnl.out.be',
    'pnl.out.liq',
  ],
  hero: 5,
  emphasis: [3, 6],
);

/// Position size. Emphasis: Margin % of balance (5, neg only above 100%) and
/// Liquidation check (8, the Safe / Liq. before stop! word). Position size is
/// the hero. Left neutral: Risk amount (always warn), Liquidation price
/// (always neg) and Target at 2R (always pos) - the core tones them by
/// constant.
const CalcSpec sizeSpec = CalcSpec(
  id: 'size',
  inputs: [
    ChoiceInput('side', 'field.side', _sideOptions),
    NumberInput('bal', 'size.in.bal'),
    NumberInput('risk', 'size.in.risk', unit: '%', defaultText: '@risk'),
    NumberInput('entry', 'size.in.entry'),
    NumberInput('sl', 'size.in.sl'),
    NumberInput('lev', 'size.in.lev', unit: 'x', defaultText: '@lev'),
    NumberInput(
      'fee',
      'size.in.fee',
      unit: '%',
      defaultText: '@fee',
      optional: true,
    ),
  ],
  requiredKeys: ['bal', 'risk', 'entry', 'sl', 'lev'],
  outputs: [
    'size.out.risk',
    'size.out.dist',
    'size.out.size',
    'size.out.value',
    'size.out.margin',
    'size.out.mp',
    'size.out.minlev',
    'size.out.liq',
    'size.out.check',
    'size.out.tp2',
  ],
  hero: 2,
  emphasis: [5, 8],
);

/// Risk / Reward. Emphasis: Expectancy (4, its tone follows the win rate).
/// Risk : Reward is the hero. Left neutral: Risk, Reward and Break-even win
/// rate (constant tones) and Potential gain (pos whenever it has a value).
const CalcSpec rrSpec = CalcSpec(
  id: 'rr',
  inputs: [
    ChoiceInput('side', 'field.side', _sideOptions),
    NumberInput('entry', 'rr.in.entry'),
    NumberInput('sl', 'rr.in.sl'),
    NumberInput('tp', 'rr.in.tp'),
    NumberInput('wr', 'rr.in.wr', unit: '%', optional: true),
    NumberInput('risk', 'rr.in.risk', optional: true),
  ],
  requiredKeys: ['entry', 'sl', 'tp'],
  outputs: [
    'rr.out.rr',
    'rr.out.risk',
    'rr.out.reward',
    'rr.out.be',
    'rr.out.ev',
    'rr.out.gain',
  ],
  hero: 0,
  emphasis: [4],
  chart: CalcChart.rr,
);

/// Scale out. Emphasis: Blended R (6): its tone turns neg when fees eat the
/// plan, and the verdict speaks in R. Net profit is the hero (it has the same
/// tone). Left neutral: Risk at stop and Fees (constant tones) and Gross
/// profit (every valid target is beyond the entry, so it is never negative).
/// The four target / close % pairs are separate groups (see
/// [CalcInput.groupStart]); a pair is left blank to skip it, so only the
/// fee is marked optional.
const CalcSpec scaleSpec = CalcSpec(
  id: 'scale',
  inputs: [
    ChoiceInput('side', 'field.side', _sideOptions),
    NumberInput('entry', 'scale.in.entry'),
    NumberInput('sl', 'scale.in.sl'),
    NumberInput('qty', 'scale.in.qty'),
    NumberInput(
      'fee',
      'scale.in.fee',
      unit: '%',
      defaultText: '@fee',
      optional: true,
    ),
    NumberInput('t1', 'scale.in.t1', groupStart: true),
    NumberInput('c1', 'scale.in.c1', unit: '%'),
    NumberInput('t2', 'scale.in.t2', groupStart: true),
    NumberInput('c2', 'scale.in.c2', unit: '%'),
    NumberInput('t3', 'scale.in.t3', groupStart: true),
    NumberInput('c3', 'scale.in.c3', unit: '%'),
    NumberInput('t4', 'scale.in.t4', groupStart: true),
    NumberInput('c4', 'scale.in.c4', unit: '%'),
  ],
  requiredKeys: ['entry', 'sl', 'qty'],
  outputs: [
    'scale.out.risk',
    'scale.out.avg',
    'scale.out.closed',
    'scale.out.gross',
    'scale.out.fees',
    'scale.out.net',
    'scale.out.br',
    'scale.out.left',
  ],
  hero: 5,
  emphasis: [6],
);

/// Average entry (DCA). Emphasis: Unrealized P&L (4) and P&L % (5); both stay
/// a dash until a current price is given. Average entry is the hero. Nothing
/// is required: the core asks for at least one entry. The five price /
/// quantity pairs and the current price are separate groups; the current
/// price is the only field marked optional.
const CalcSpec dcaSpec = CalcSpec(
  id: 'dca',
  inputs: [
    ChoiceInput('side', 'field.side', _sideOptions),
    NumberInput('p1', 'dca.in.p1', groupStart: true),
    NumberInput('q1', 'dca.in.q1'),
    NumberInput('p2', 'dca.in.p2', groupStart: true),
    NumberInput('q2', 'dca.in.q2'),
    NumberInput('p3', 'dca.in.p3', groupStart: true),
    NumberInput('q3', 'dca.in.q3'),
    NumberInput('p4', 'dca.in.p4', groupStart: true),
    NumberInput('q4', 'dca.in.q4'),
    NumberInput('p5', 'dca.in.p5', groupStart: true),
    NumberInput('q5', 'dca.in.q5'),
    NumberInput('cur', 'dca.in.cur', groupStart: true, optional: true),
  ],
  requiredKeys: [],
  outputs: [
    'dca.out.avg',
    'dca.out.qty',
    'dca.out.cost',
    'dca.out.value',
    'dca.out.pnl',
    'dca.out.pct',
  ],
  hero: 0,
  emphasis: [4, 5],
);

/// Liquidation price. No emphasis: the core tones every row by constant
/// (Distance from entry neg, Initial margin neu, Loss per 1% move warn); the
/// verdict (from 20x) states the danger. Liquidation price is the hero. A
/// blank maintenance margin uses the Settings value, so it is optional.
const CalcSpec liqSpec = CalcSpec(
  id: 'liq',
  inputs: [
    ChoiceInput('side', 'field.side', _sideOptions),
    NumberInput('entry', 'liq.in.entry'),
    NumberInput('lev', 'liq.in.lev', unit: 'x', defaultText: '@lev'),
    NumberInput(
      'mmr',
      'liq.in.mmr',
      unit: '%',
      defaultText: '@mmr',
      optional: true,
    ),
  ],
  requiredKeys: ['entry', 'lev'],
  outputs: [
    'liq.out.price',
    'liq.out.dist',
    'liq.out.im',
    'liq.out.loss',
  ],
  hero: 0,
  chart: CalcChart.liq,
);

/// Funding cost. Emphasis: % of margin (5), what the funding does to the
/// money put in; a dash until a margin is given. Total funding is the hero.
/// Left neutral: Per payment, Annualized rate and % of position value (always
/// the hero's tone) and Move to cover it (warn whenever it has a value).
const CalcSpec fundSpec = CalcSpec(
  id: 'fund',
  inputs: [
    ChoiceInput('side', 'field.side', _sideOptions),
    NumberInput('notional', 'fund.in.notional'),
    NumberInput('rate', 'fund.in.rate', unit: '%', defaultText: '0.01'),
    NumberInput('hours', 'fund.in.hours', defaultText: '8'),
    NumberInput('days', 'fund.in.days', defaultText: '7'),
    NumberInput('margin', 'fund.in.margin', optional: true),
  ],
  requiredKeys: ['notional', 'rate', 'hours', 'days'],
  outputs: [
    'fund.out.n',
    'fund.out.per',
    'fund.out.total',
    'fund.out.apr',
    'fund.out.pv',
    'fund.out.pm',
    'fund.out.cover',
  ],
  hero: 2,
  emphasis: [5],
);

/// Compounding planner. Emphasis: Total profit (1) and Return on capital (2).
/// Final balance is the hero. Left neutral: Growth multiple and Periods to
/// target (constant tones; Never is a word), Last period profit and Doubling
/// time.
const CalcSpec compSpec = CalcSpec(
  id: 'comp',
  inputs: [
    NumberInput('start', 'comp.in.start'),
    NumberInput('g', 'comp.in.g', unit: '%'),
    NumberInput('n', 'comp.in.n'),
    NumberInput('add', 'comp.in.add', optional: true),
    NumberInput('target', 'comp.in.target', optional: true),
  ],
  requiredKeys: ['start', 'g', 'n'],
  outputs: [
    'comp.out.final',
    'comp.out.profit',
    'comp.out.return',
    'comp.out.multiple',
    'comp.out.reach',
    'comp.out.last',
    'comp.out.double',
  ],
  hero: 0,
  emphasis: [1, 2],
  chart: CalcChart.curve,
);

/// Drawdown recovery. No emphasis: the core tones every cell by constant; the
/// verdict carries the judgement. Gain needed is the hero. Nothing is
/// required: the core asks for a drawdown %, or both balances.
const CalcSpec ddSpec = CalcSpec(
  id: 'dd',
  inputs: [
    NumberInput('dd', 'dd.in.dd', unit: '%'),
    NumberInput('peak', 'dd.in.peak'),
    NumberInput('cur', 'dd.in.cur'),
  ],
  requiredKeys: [],
  outputs: [
    'dd.out.dd',
    'dd.out.gain',
    'dd.out.amount',
    'dd.out.multiple',
  ],
  hero: 1,
  chart: CalcChart.dd,
);

/// Edge and Kelly. Emphasis: Expectancy (R) (2, its tone follows the sign of
/// the edge) and Profit factor (3, pos above 1, else neg). Kelly stake is the
/// hero. Left neutral: Expectancy / trade (same tone as Expectancy (R)),
/// Reward : Risk and Break-even win rate and Losing streak odds (constant
/// tones), Half and Quarter Kelly (same state as the hero). The label of the
/// streak row (8) comes from the core once there is a result. Losing streak
/// length and Number of trades fall back to 5 and 100 when blank, so both are
/// marked optional.
const CalcSpec kellySpec = CalcSpec(
  id: 'kelly',
  inputs: [
    NumberInput('wr', 'kelly.in.wr', unit: '%'),
    NumberInput('aw', 'kelly.in.aw'),
    NumberInput('al', 'kelly.in.al'),
    NumberInput('streak', 'kelly.in.streak', defaultText: '5', optional: true),
    NumberInput('n', 'kelly.in.n', defaultText: '100', optional: true),
  ],
  requiredKeys: ['wr', 'aw', 'al'],
  outputs: [
    'kelly.out.rr',
    'kelly.out.exp',
    'kelly.out.expr',
    'kelly.out.pf',
    'kelly.out.be',
    'kelly.out.kelly',
    'kelly.out.half',
    'kelly.out.quarter',
    'kelly.out.streak',
    'kelly.out.longest',
  ],
  hero: 5,
  emphasis: [2, 3],
);

const List<ChoiceOption> _moveOptions = [
  ChoiceOption('Up move', 'choice.up'),
  ChoiceOption('Down move', 'choice.down'),
];

/// Fibonacci levels. No hero and no emphasis: the twelve rows are the main
/// figure, in the core's order, and the core tones each row by its label
/// (OTE warn, EXT acc), a constant per row; the verdict (price at a level, in
/// or out of the OTE zone) carries the judgement. The row labels are the
/// ratio captions of the core's `fibLevels` (`fib.out.0` to `fib.out.11`).
/// Current price is optional.
const CalcSpec fibSpec = CalcSpec(
  id: 'fib',
  inputs: [
    ChoiceInput('side', 'field.side', _moveOptions),
    NumberInput('high', 'fib.in.high'),
    NumberInput('low', 'fib.in.low'),
    NumberInput('cur', 'fib.in.cur', optional: true),
  ],
  requiredKeys: ['high', 'low'],
  outputs: [
    'fib.out.0',
    'fib.out.1',
    'fib.out.2',
    'fib.out.3',
    'fib.out.4',
    'fib.out.5',
    'fib.out.6',
    'fib.out.7',
    'fib.out.8',
    'fib.out.9',
    'fib.out.10',
    'fib.out.11',
  ],
  chart: CalcChart.fib,
);

/// Pivot points. Pivot (PP) is the hero (6). No emphasis: R1 to R3 are always
/// pos, S1 to S3 always neg and Range neu in the core (constants), so the
/// rows stay neutral. The method goes to the core as its English name; any
/// other value would be Camarilla there, so the screen only offers the four.
const CalcSpec pivotSpec = CalcSpec(
  id: 'pivot',
  inputs: [
    ChoiceInput('method', 'pivot.in.method', [
      ChoiceOption('Classic', 'pivot.method.classic'),
      ChoiceOption('Fibonacci', 'pivot.method.fibonacci'),
      ChoiceOption('Camarilla', 'pivot.method.camarilla'),
      ChoiceOption('Woodie', 'pivot.method.woodie'),
    ]),
    NumberInput('high', 'pivot.in.high'),
    NumberInput('low', 'pivot.in.low'),
    NumberInput('close', 'pivot.in.close'),
  ],
  requiredKeys: ['high', 'low', 'close'],
  outputs: [
    'pivot.out.r3',
    'pivot.out.s3',
    'pivot.out.r2',
    'pivot.out.s2',
    'pivot.out.r1',
    'pivot.out.s1',
    'pivot.out.pp',
    'pivot.out.range',
  ],
  hero: 6,
  chart: CalcChart.pivot,
);

/// Core id of the Monte Carlo simulator (`runMonteCarlo`; it is not one of
/// the 13 calculators of the `calculators` map).
const String monteCarloId = 'mc';

/// Monte Carlo (Python `c_mc`, `slow=True`), the screen of the Simulator
/// section. Median final balance is the hero (0). Emphasis: Bad luck (1, its
/// tone says whether the 5th percentile ends below the start), Chance of
/// drawdown (4, warn above 10%) and Expectancy (7, signed). The hero and
/// these three are the colour budget with the verdict; left neutral: Good luck
/// (mostly pos), Chance of profit (always acc) and the two drawdown depths
/// (always neg) - constant tones in the core. Seed is optional (blank is 0 in
/// the core); the other defaults are the Python ones (risk follows Settings).
const CalcSpec mcSpec = CalcSpec(
  id: monteCarloId,
  inputs: [
    NumberInput('start', 'mc.in.start', defaultText: '10000'),
    NumberInput('wr', 'mc.in.wr', unit: '%', defaultText: '45'),
    NumberInput('rr', 'mc.in.rr', defaultText: '2'),
    NumberInput('risk', 'mc.in.risk', unit: '%', defaultText: '@risk'),
    NumberInput('n', 'mc.in.n', defaultText: '100'),
    NumberInput('sims', 'mc.in.sims', defaultText: '300'),
    NumberInput('dd', 'mc.in.dd', unit: '%', defaultText: '20'),
    NumberInput('seed', 'mc.in.seed', defaultText: '7', optional: true),
  ],
  requiredKeys: ['start', 'wr', 'rr', 'risk', 'n', 'sims', 'dd'],
  outputs: [
    'mc.out.median',
    'mc.out.bad',
    'mc.out.good',
    'mc.out.profit',
    'mc.out.dd',
    'mc.out.typical',
    'mc.out.worst',
    'mc.out.exp',
  ],
  hero: 0,
  emphasis: [1, 4, 7],
  chart: CalcChart.fan,
  slow: true,
);

/// Calculators that have a screen, by core id. Add each spec here as its
/// phase lands; ids without a spec keep the placeholder.
const Map<String, CalcSpec> calcSpecs = {
  'quick': quickSpec,
  'pnl': pnlSpec,
  'size': sizeSpec,
  'rr': rrSpec,
  'scale': scaleSpec,
  'dca': dcaSpec,
  'liq': liqSpec,
  'fund': fundSpec,
  'comp': compSpec,
  'dd': ddSpec,
  'kelly': kellySpec,
  'fib': fibSpec,
  'pivot': pivotSpec,
};

/// Screens of the Simulator section, by core id (not in the index of 13).
const Map<String, CalcSpec> simulatorSpecs = {
  monteCarloId: mcSpec,
};

/// Every spec with inputs that are saved, retargeted when a default changes
/// and cleared by Reset all: the calculators and the simulator.
const Map<String, CalcSpec> screenSpecs = {
  ...calcSpecs,
  ...simulatorSpecs,
};
