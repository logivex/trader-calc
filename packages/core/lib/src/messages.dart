/// Message keys for every sentence the calculators can return (WP7).
///
/// The core still outputs the English reference text (that is what the golden
/// files pin). In parallel, a calculator builds each sentence from a [Msg]:
/// a key plus **already formatted** arguments (Python formatting, western
/// digits). `Msg.en` renders the exact golden text; the app looks the key up in
/// its own (Persian) template table and substitutes the same arguments.
///
/// Templates use positional placeholders `{0}`, `{1}`, ... . Keys are
/// `<calculator id>.<name>` (plus `page.*` for the page-level texts). One
/// template per distinct sentence shape: words that vary (`above`/`below`,
/// the `- inside the OTE zone` suffix) get their own key instead of an
/// argument, so a translation never has to translate an argument.
library;

/// key -> English template.
const Map<String, String> messageTemplates = {
  // ---- page level (calculator page, not a c_* function)
  'page.invalid': 'Invalid number in the highlighted field.',
  'page.enter': 'Enter: {0}',
  'page.raised': "Those numbers don't work together - check the inputs.",

  // ---- quick
  'quick.inv_zero': "Invested amount can't be zero.",
  'quick.need_input': 'Enter a profit % or the current value.',

  // ---- pnl
  'pnl.invalid': 'Margin and prices must be positive, leverage at least 1x.',
  'pnl.beyond_liq': 'Exit is beyond the liquidation price - the margin is gone',
  'pnl.profit': 'Profit of {0} on {1} margin',
  'pnl.loss': 'Loss of {0} on {1} margin',

  // ---- size
  'size.invalid':
      'Balance, risk and prices must be positive, leverage at least 1x.',
  'size.stop_side':
      'Stop loss must be below entry for Long (above entry for Short).',
  'size.liq_first': 'Liquidation comes before your stop - lower the leverage',
  'size.margin_over':
      'Margin needed is {0}% of your balance - raise leverage or cut risk',
  'size.stop_first': 'Your stop is hit well before liquidation',
  'size.cell_safe': 'Safe',
  'size.cell_liq_first': 'Liq. before stop!',

  // ---- rr
  'rr.invalid': 'Prices must be positive.',
  'rr.order': 'Long: stop < entry < target.  Short: target < entry < stop.',
  'rr.lt1':
      'Reward is smaller than risk - you must win more than {0}% of trades',
  'rr.lt2': 'Acceptable, but you need a {0}% win rate just to break even',
  'rr.good': 'Healthy ratio - only a {0}% win rate is needed to break even',

  // ---- scale
  'scale.invalid': 'Entry, stop and size must be positive.',
  'scale.stop_side':
      'Stop loss must be below entry for Long (above entry for Short).',
  'scale.target_invalid':
      'Target {0}: enter a price and a close % between 0 and 100.',
  'scale.target_above': 'Target {0} must be above the entry.',
  'scale.target_below': 'Target {0} must be below the entry.',
  'scale.none': 'Enter at least one target (price + close %).',
  'scale.over100': "Close percentages add up to {0}% - they can't exceed 100%.",
  'scale.open':
      '{0}% of the position stays open - set a final target or trail it',
  'scale.good': 'Plan returns {0}R on the full risk',
  'scale.weak': 'Plan returns only {0}R - push targets further or size down',

  // ---- dca
  'dca.entry_invalid':
      'Entry {0}: enter both a price and a quantity (positive numbers).',
  'dca.none': 'Enter at least one entry (price + quantity).',

  // ---- liq
  'liq.entry': 'Entry price must be positive.',
  'liq.lev': 'Leverage must be at least 1x.',
  'liq.mmr': 'Maintenance margin is too high for this leverage.',
  'liq.wipe': 'At {0}x a {1}% move against you wipes out the position',
  'liq.adverse': 'A {0}% adverse move liquidates you - keep a tight stop',
  'liq.cell_of_margin': '{0}% of margin',

  // ---- fund
  'fund.invalid': 'Position value, interval and holding time must be positive.',
  'fund.cost':
      'Holding costs you {0} in funding - price must move {1}% just to cover it',
  'fund.pays': 'Funding pays you {0} over this holding period',

  // ---- comp
  'comp.start': 'Starting balance must be positive.',
  'comp.gain': 'Gain per period must be above -100%.',
  'comp.periods': 'Periods must be between 1 and 1000.',
  'comp.too_large': 'Result is too large to display.',
  'comp.cell_never': 'Never',

  // ---- dd
  'dd.need_input': 'Enter a drawdown %, or both peak and current balance.',
  'dd.none': "No drawdown - you're at (or above) the peak.",
  'dd.total': "A 100% loss can't be recovered.",
  'dd.small': 'A {0}% dip needs {1}% to recover - very manageable',
  'dd.mid': 'Recovery needs {0}% - cut size until the curve turns',
  'dd.deep': 'Deep hole: you now need +{0}% - protect what is left',

  // ---- kelly
  'kelly.wr': 'Win rate must be between 0 and 100%.',
  'kelly.avg': 'Average win and average loss must be positive.',
  'kelly.range': 'Streak length must be 1-50 and trades 1-5000.',
  'kelly.streak_label': '{0} losses in a row (within {1} trades)',
  'kelly.edge': 'Positive edge: {0}R expected per trade',
  'kelly.no_edge_verdict':
      "No edge: this system loses money on average - don't size up",
  'kelly.cell_inf': 'inf',
  'kelly.cell_no_edge': '0% - no edge',
  'kelly.cell_longest': '~ {0} trades',

  // ---- mc
  'mc.check':
      'Check: balance > 0, win rate 0-100%, reward:risk > 0, risk 0-100%, drawdown 0-100%.',
  'mc.range':
      'Use 1-1000 trades, 10-1000 simulations and reward:risk up to 100.',
  'mc.too_large': 'Result is too large to display.',
  'mc.dd_label': 'Chance of a -{0}% drawdown',
  'mc.negative': 'Negative expectancy ({0}R) - most paths drift down',
  'mc.hit': 'Edge is positive, but a -{0}% drawdown hits {1}% of runs',
  'mc.positive':
      'Positive edge ({0}R per trade) and {1}% of runs end in profit',

  // ---- fib
  'fib.high_low': 'High must be above Low.',
  'fib.at': 'Price sits at the {0} retracement',
  'fib.at_ote': 'Price sits at the {0} retracement - inside the OTE zone',
  'fib.outside': 'Price is outside the swing range',

  // ---- pivot
  'pivot.high_low': 'High must be above Low.',
};

final RegExp _placeholder = RegExp(r'\{(\d+)\}');

/// The placeholder numbers used by [template], in order of appearance
/// (`'{1} of {0}'` -> `[1, 0]`).
List<int> placeholderIndexes(String template) => [
      for (final m in _placeholder.allMatches(template)) int.parse(m.group(1)!),
    ];

/// Substitutes `{n}` in [template] with `args[n]`, in one pass (an argument
/// that itself contains `{0}` is never substituted again). Throws
/// [RangeError] when an argument is missing.
String renderTemplate(String template, List<String> args) =>
    template.replaceAllMapped(_placeholder, (m) {
      final i = int.parse(m.group(1)!);
      if (i >= args.length) {
        throw RangeError.index(i, args, 'args', null, args.length);
      }
      return args[i];
    });

/// A message key plus its already formatted arguments.
class Msg {
  const Msg(this.key, [this.args = const <String>[]]);

  final String key;

  /// Python-formatted strings, western digits (never localised here).
  final List<String> args;

  /// The English reference text, byte-identical to the golden files.
  /// Throws [ArgumentError] for an unknown key.
  String get en {
    final t = messageTemplates[key];
    if (t == null) throw ArgumentError.value(key, 'key', 'unknown message key');
    return renderTemplate(t, args);
  }

  @override
  String toString() => 'Msg($key, $args)';

  @override
  bool operator ==(Object other) =>
      other is Msg &&
      other.key == key &&
      other.args.length == args.length &&
      [for (var i = 0; i < args.length; i++) args[i] == other.args[i]]
          .every((e) => e);

  @override
  int get hashCode => Object.hash(key, Object.hashAll(args));
}
