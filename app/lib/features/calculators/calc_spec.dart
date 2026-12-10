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
  const CalcInput(this.key, this.labelKey);

  /// Name in the map passed to the core (same as the golden `in` objects).
  final String key;

  /// Text key of the label (also its name in `Enter: ...` and in the copy).
  final String labelKey;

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

/// One calculator screen.
class CalcSpec {
  const CalcSpec({
    required this.id,
    required this.inputs,
    required this.requiredKeys,
    required this.outputs,
    required this.hero,
    this.emphasis = const [],
  });

  /// Core id (`calculators` map key) and prefix of the text keys.
  final String id;
  final List<CalcInput> inputs;

  /// Input keys that must have a value (Python `req`), in the order they are
  /// listed in `Enter: ...`.
  final List<String> requiredKeys;

  /// Text key of the label of each core cell, in core order.
  final List<String> outputs;

  /// Index of the cell shown as the hero figure (docs/DESIGN.md section 4.5).
  final int hero;

  /// Indexes of the rows that may use their tone colour (docs/DESIGN.md C2).
  /// The hero has its own rule and is not in the list.
  final List<int> emphasis;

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

/// Calculators that have a screen, by core id. Add each spec here as its
/// phase lands; ids without a spec keep the placeholder.
const Map<String, CalcSpec> calcSpecs = {
  'quick': quickSpec,
  'pnl': pnlSpec,
};
