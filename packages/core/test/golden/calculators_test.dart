import 'package:test/test.dart';
import 'package:trader_core/trader_core.dart';

import 'golden_util.dart';

/// Converts an outcome to the same JSON shape the golden files use.
Map<String, Object?> outcomeToJson(CalcOutcome o) => switch (o) {
      CalcCells(:final cells, :final ctx) => {
          'out': [
            for (final c in cells) [c.text, c.tone.name],
          ],
          'ctx': ctx,
        },
      CalcMessage(:final message) => {
          'out': message,
          'ctx': <String, Object?>{}
        },
      CalcRaised(:final kind) => {'raised': kind},
    };

Settings _settings(Map<String, dynamic> m) => Settings(
      fee: (m['fee'] as num).toDouble(),
      lev: (m['lev'] as num).toDouble(),
      risk: (m['risk'] as num).toDouble(),
      mmr: (m['mmr'] as num).toDouble(),
    );

/// WP7: the structured messages must exist and render the golden English text.
/// Every validation message, verdict and non-null label needs a [Msg]; a
/// [Cell.msg], when present, must equal the cell text.
void _checkMsgs(CalcOutcome o) {
  switch (o) {
    case CalcMessage(:final message, :final msg):
      expect(msg, isNotNull, reason: 'message without Msg: $message');
      expect(msg!.en, message);
    case CalcCells(
        :final cells,
        :final ctx,
        :final verdictMsg,
        :final labelMsgs
      ):
      for (final c in cells) {
        if (c.msg != null) expect(c.msg!.en, c.text);
      }
      final verdict = ctx['verdict'];
      if (verdict is List) {
        expect(verdictMsg, isNotNull, reason: 'verdict without Msg: $verdict');
        expect(verdictMsg!.en, verdict[0]);
      } else {
        expect(verdictMsg, isNull);
      }
      final labels = ctx['labels'];
      if (labels is List) {
        expect(labelMsgs.length, labels.length);
        for (var i = 0; i < labels.length; i++) {
          if (labels[i] == null) {
            expect(labelMsgs[i], isNull);
          } else {
            expect(labelMsgs[i], isNotNull, reason: 'label $i without Msg');
            expect(labelMsgs[i]!.en, labels[i]);
          }
        }
      } else {
        expect(labelMsgs, isEmpty);
      }
    case CalcRaised():
      break;
  }
}

void _check(String id, Map<String, dynamic> c, Settings s) {
  final input = normalizeInput(c['in'] as Map<String, dynamic>);
  final expected = <String, Object?>{
    for (final e in c.entries)
      if (e.key != 'in') e.key: e.value,
  };
  final outcome = runCalculator(id, input, s);
  expectGolden(outcomeToJson(outcome), expected);
  _checkMsgs(outcome);
}

/// `golden/extra/calculators_extra*.json` use the shape of `calculators.json`
/// (`settings`, `settings_alt`, one list per calculator, `alt`) but are split
/// over several files to stay below 1 MB; each file holds a subset of the
/// calculators.
const _extraFiles = [
  'extra/calculators_extra',
  'extra/calculators_extra_2',
  'extra/calculators_extra_3',
];

void _registerGroups(
  Map<String, dynamic> doc, {
  String label = '',
  bool subset = false,
}) {
  final defaults = _settings(doc['settings'] as Map<String, dynamic>);
  final alt = defaults.copyWith(
    mmr: ((doc['settings_alt'] as Map<String, dynamic>)['mmr'] as num)
        .toDouble(),
  );
  final altCases = doc['alt'] as Map<String, dynamic>;

  for (final id in calculatorIds) {
    final raw = doc[id] as List<dynamic>?;
    if (raw == null && subset) continue;
    final cases = raw!.cast<Map<String, dynamic>>();
    final ported = calculators.containsKey(id);
    group('calculator "$id"$label', () {
      for (var i = 0; i < cases.length; i++) {
        test('case $i', () => _check(id, cases[i], defaults));
      }
      final extra =
          (altCases[id] as List<dynamic>?)?.cast<Map<String, dynamic>>() ??
              const [];
      for (var i = 0; i < extra.length; i++) {
        test(
            'alt settings (mmr=1.25) case $i', () => _check(id, extra[i], alt));
      }
    }, skip: ported ? false : 'not ported yet');
  }
}

void main() {
  test('registry holds exactly the 13 calculators of calculatorIds', () {
    expect(calculatorIds.length, 13);
    expect(calculators.length, 13);
    expect(calculators.keys.toSet(), calculatorIds.toSet());
    expect(calculators.containsKey('mc'), isFalse);
  });

  _registerGroups(loadGolden('calculators') as Map<String, dynamic>);
  for (final name in _extraFiles) {
    _registerGroups(
      loadGolden(name) as Map<String, dynamic>,
      label: ' (golden/extra)',
      subset: true,
    );
  }
}
