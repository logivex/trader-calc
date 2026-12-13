import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trader_core/trader_core.dart';

import '../../app.dart';
import '../../l10n/calc_texts.dart';
import '../../l10n/strings.dart';
import '../../shell/workspace.dart';
import '../../theme/metrics.dart';
import '../../theme/tokens.dart';
import '../../widgets/widgets.dart';
import '../shortcuts/app_commands.dart';
import '../shortcuts/shortcut_tooltip.dart';
import 'calc_evaluation.dart';
import 'calc_layout.dart';
import 'calc_providers.dart';
import 'calc_spec.dart';
import 'compounding_chart.dart';
import 'fan_chart.dart';
import 'level_charts.dart';
import 'risk_charts.dart';

/// A calculator screen driven by a [CalcSpec]: the inputs, the live result
/// (hero, rows, verdict), the chart if it has one, and the Copy results and
/// Clear actions. A heavy calculation (`CalcSpec.slow`, the Monte Carlo
/// simulator) shows the loading state while its result is on the way.
///
/// Give it a key that contains the id: the text controllers belong to one
/// calculator. [onBack] shows the link back to the index (stacked layouts).
class CalculatorScreen extends ConsumerStatefulWidget {
  const CalculatorScreen({super.key, required this.id, this.onBack});

  static const heroKey = ValueKey<String>('result-hero');
  static const noticeKey = ValueKey<String>('result-notice');
  static const loadingKey = ValueKey<String>('result-loading');
  static const copyKey = ValueKey<String>('action-copy');
  static const clearKey = ValueKey<String>('action-clear');
  static Key inputKey(String input) => ValueKey('input-$input');
  static Key rowKey(int output) => ValueKey('result-row-$output');

  final String id;
  final VoidCallback? onBack;

  @override
  ConsumerState<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends ConsumerState<CalculatorScreen>
    implements CommandTarget {
  late final CommandTargets _targets;
  late final CalcSpec _spec = screenSpecs[widget.id]!;
  final Map<String, TextEditingController> _controllers = {};
  Timer? _copiedTimer;

  @override
  void initState() {
    super.initState();
    _targets = ref.read(commandTargetsProvider)..attach(this);
    final texts = ref.read(calcInputsProvider(widget.id));
    for (final f in _spec.inputs) {
      if (f is NumberInput) {
        _controllers[f.key] = TextEditingController(text: texts[f.key] ?? '');
      }
    }
  }

  @override
  void dispose() {
    _targets.detach(this);
    _copiedTimer?.cancel();
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  CalcInputsController get _inputs =>
      ref.read(calcInputsProvider(widget.id).notifier);

  @override
  void clearCommand() => _inputs.clear();

  @override
  void copyCommand() => _copyResults(ref.read(stringsProvider));

  /// Clear, or a default that changed in Settings: show the new texts.
  void _sync(Map<String, String> texts) {
    _controllers.forEach((key, controller) {
      final text = texts[key] ?? '';
      if (controller.text != text) {
        controller.value = TextEditingValue(text: text);
      }
    });
  }

  String _optionLabel(S s, ChoiceInput input, String value) {
    for (final o in input.options) {
      if (o.value == value) return s.calcText(o.labelKey);
    }
    return value;
  }

  /// Label of an input with its unit, as in the Python labels (`Leverage (x)`).
  String _inputName(S s, CalcInput input) {
    final label = s.calcText(input.labelKey);
    return input is NumberInput && input.unit.isNotEmpty
        ? '$label (${input.unit})'
        : label;
  }

  String _outputLabel(S s, CalcCells? result, int i) {
    final fallback = s.calcText(_spec.outputs[i]);
    return result == null ? fallback : s.resultLabel(result, i, fallback);
  }

  /// Copy results: the frame of Python `Page.copy` (the title, the filled
  /// inputs, `--`, then the results) with the line format of docs/DESIGN.md
  /// section 4.6: every label and value pair is `Label<TAB>Value`. Result
  /// values are the core text (Western digits, original separators); not
  /// applicable cells are skipped.
  String _copyText(S s, Map<String, String> texts, CalcCells? result) {
    final lines = <String>[s.calcTitle(widget.id)];
    for (final f in _spec.inputs) {
      final raw = (texts[f.key] ?? '').trim();
      if (raw.isEmpty) continue;
      final shown = f is ChoiceInput ? _optionLabel(s, f, raw) : raw;
      lines.add('${_inputName(s, f)}\t$shown');
    }
    lines.add('--');
    if (result != null) {
      for (var i = 0;
          i < _spec.outputs.length && i < result.cells.length;
          i++) {
        final text = result.cells[i].text;
        if (text != '-') lines.add('${_outputLabel(s, result, i)}\t$text');
      }
    }
    return lines.join('\n');
  }

  void _copyResults(S s) {
    final text = _copyText(
      s,
      ref.read(calcInputsProvider(widget.id)),
      ref.read(calcEvaluationProvider(widget.id)).cells,
    );
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    _copiedTimer?.cancel();
    setState(() {
      _copiedTimer = Timer(Metrics.copiedMark, () {
        if (mounted) setState(() => _copiedTimer = null);
      });
    });
  }

  /// The text of the Notice above the results, or null. An invalid number
  /// shows its caption under the field (`page.invalid`), not here.
  String? _notice(S s, CalcEvaluation e) {
    if (e.invalid.isNotEmpty) return null;
    if (e.missing.isNotEmpty) {
      final labels = [
        for (final k in e.missing)
          s.calcText(_spec.inputs.firstWhere((f) => f.key == k).labelKey),
      ];
      return s.msg(Msg('page.enter', [labels.join(s.listSeparator)]));
    }
    final outcome = e.outcome;
    return outcome == null ? null : s.noticeText(outcome);
  }

  Widget _inputRow(S s, CalcInput f, Map<String, String> texts, bool last) {
    if (f is ChoiceInput) {
      final c = context.colors;
      return Container(
        key: CalculatorScreen.inputKey(f.key),
        constraints: BoxConstraints(minHeight: Metrics.rowHeight(context)),
        alignment: AlignmentDirectional.centerStart,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: c.outline, width: Metrics.hairline),
          ),
        ),
        child: Semantics(
          label: s.calcText(f.labelKey),
          container: true,
          child: SegmentedChoice<String>(
            options: [
              for (final o in f.options)
                SegmentOption<String>(
                  value: o.value,
                  label: s.calcText(o.labelKey),
                ),
            ],
            value: texts[f.key] ?? f.defaultText,
            onChanged: (v) => _inputs.set(f.key, v),
          ),
        ),
      );
    }
    final field = f as NumberInput;
    return NumberField(
      key: CalculatorScreen.inputKey(field.key),
      label: s.calcText(field.labelKey),
      controller: _controllers[field.key],
      unit: field.unit.isEmpty ? null : field.unit,
      placeholder: field.optional ? s.optionalHint : null,
      invalidText: s.msg(const Msg('page.invalid')),
      isLast: last,
      onChanged: (t) => _inputs.set(field.key, t),
    );
  }

  Widget _inputsPane(S s, Map<String, String> texts) {
    final lastNumber = _spec.inputs.whereType<NumberInput>().last.key;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in _spec.inputs) ...[
          // Repeated rows (targets, entries) come in groups of rows with one
          // gap between them, so a long form reads as a few small tables.
          if (f.groupStart) const SizedBox(height: Gap.md),
          _inputRow(s, f, texts, f.key == lastNumber),
        ],
      ],
    );
  }

  Widget _resultsPane(
    S s,
    CalcEvaluation evaluation,
    bool compact,
  ) {
    final result = evaluation.cells;
    ResultValue? valueAt(int i) => result != null && i < result.cells.length
        ? ResultValue.of(s, result.cells[i])
        : null;
    final hero = _spec.hero;
    final rows = [
      for (var i = 0; i < _spec.outputs.length; i++)
        if (i != hero) i,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Notice(key: CalculatorScreen.noticeKey, text: _notice(s, evaluation)),
        // A heavy calculation is on its way: no numbers, only the caption
        // and the indeterminate line (docs/DESIGN.md section 8, Loading).
        if (evaluation.calculating)
          CalculatingNotice(
            key: CalculatorScreen.loadingKey,
            text: s.calculating,
          ),
        if (hero != null) ...[
          HeroFigure(
            key: CalculatorScreen.heroKey,
            label: _outputLabel(s, result, hero),
            value: valueAt(hero),
            compact: compact,
          ),
          const SizedBox(height: Gap.md),
        ],
        DecimalColumn(
          values: [
            for (final i in rows)
              if (valueAt(i) != null) valueAt(i)!,
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final i in rows)
                ResultRow(
                  key: CalculatorScreen.rowKey(i),
                  label: _outputLabel(s, result, i),
                  value: valueAt(i),
                  emphasized: _spec.emphasis.contains(i),
                ),
            ],
          ),
        ),
        if (result != null) VerdictLine.of(s, result),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final texts = ref.watch(calcInputsProvider(widget.id));
    final evaluation = ref.watch(calcEvaluationProvider(widget.id));
    ref.listen<Map<String, String>>(
      calcInputsProvider(widget.id),
      (_, next) => _sync(next),
    );
    final back = widget.onBack;
    return WorkspaceFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (back != null) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: BackToIndexLink(s: s, onBack: back),
            ),
            const SizedBox(height: Gap.md),
          ],
          CalcLayout(
            title: s.calcTitle(widget.id),
            subtitle: s.calcSubtitle(widget.id),
            actions: Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.xs,
              children: [
                ShortcutTooltip(
                  command: (CommandKind.copy, 0),
                  child: TraderTextButton(
                    key: CalculatorScreen.copyKey,
                    label: _copiedTimer == null ? s.copyResults : s.copiedLabel,
                    onPressed: () => _copyResults(s),
                  ),
                ),
                ShortcutTooltip(
                  command: (CommandKind.clear, 0),
                  child: TraderTextButton(
                    key: CalculatorScreen.clearKey,
                    label: s.clearInputs,
                    onPressed: () => _inputs.clear(),
                  ),
                ),
              ],
            ),
            inputs: _inputsPane(s, texts),
            results: (context, compact) => _resultsPane(s, evaluation, compact),
            chart: switch (_spec.chart) {
              CalcChart.curve =>
                CompoundingChart(s: s, result: evaluation.cells),
              CalcChart.rr => RiskRewardChart(s: s, result: evaluation.cells),
              CalcChart.liq => LiquidationChart(s: s, result: evaluation.cells),
              CalcChart.dd => DrawdownChart(s: s, result: evaluation.cells),
              CalcChart.fib => FibonacciChart(s: s, result: evaluation.cells),
              CalcChart.pivot => PivotChart(s: s, result: evaluation.cells),
              CalcChart.fan => FanChart(
                  s: s,
                  result: evaluation.cells,
                  calculating: evaluation.calculating,
                ),
              null => null,
            },
          ),
        ],
      ),
    );
  }
}
