import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/features/calculators/calc_evaluation.dart';
import 'package:trader_calc_app/features/calculators/calc_spec.dart';
import 'package:trader_calc_app/l10n/calc_texts.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_core/trader_core.dart';

const _en = S(Locale('en'));
const _fa = S(Locale('fa'));
final _persian = RegExp(r'[\u0600-\u06FF]');

/// `<repo>/golden`, found by walking up from the test directory.
Directory _goldenDir() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    final g = Directory('${dir.path}${Platform.pathSeparator}golden');
    if (File('${g.path}${Platform.pathSeparator}calculators.json')
        .existsSync()) {
      return g;
    }
    dir = dir.parent;
  }
  throw StateError('golden/ not found from ${Directory.current.path}');
}

Map<String, dynamic> _golden(String relative) =>
    jsonDecode(File('${_goldenDir().path}${Platform.pathSeparator}$relative')
        .readAsStringSync()) as Map<String, dynamic>;

Settings _settings(Map<String, dynamic> m) => Settings(
      fee: (m['fee'] as num).toDouble(),
      lev: (m['lev'] as num).toDouble(),
      risk: (m['risk'] as num).toDouble(),
      mmr: (m['mmr'] as num).toDouble(),
    );

/// The text a field would hold for a golden input, or null when the plain
/// Dart text of the number is not a form the parser reads (exponents).
String? _textOf(Object? v) {
  if (v == null) return '';
  if (v is String) return v;
  final text = (v as num).toDouble().toString();
  return RegExp(r'^-?\d+(\.\d+)?$').hasMatch(text) ? text : null;
}

void main() {
  group('specs', () {
    test('every spec is a calculator of the core and is registered by id', () {
      expect(calcSpecs.keys, ['quick', 'pnl']);
      for (final e in calcSpecs.entries) {
        expect(e.value.id, e.key);
        expect(calculatorIds, contains(e.key));
      }
    });

    test('hero indexes follow docs/DESIGN.md section 4', () {
      expect(quickSpec.hero, 0);
      expect(pnlSpec.hero, 5);
    });

    test('emphasis lists', () {
      expect(quickSpec.emphasis, [1]);
      expect(pnlSpec.emphasis, [3, 6]);
    });

    test('keys are unique, required keys are numbers, indexes are in range',
        () {
      for (final spec in calcSpecs.values) {
        final keys = [for (final f in spec.inputs) f.key];
        expect(keys.toSet().length, keys.length, reason: spec.id);
        final numbers = {
          for (final f in spec.inputs)
            if (f is NumberInput) f.key,
        };
        for (final k in spec.requiredKeys) {
          expect(numbers, contains(k), reason: '${spec.id}.$k');
        }
        expect(spec.hero, inInclusiveRange(0, spec.outputs.length - 1));
        for (final i in spec.emphasis) {
          expect(i, inInclusiveRange(0, spec.outputs.length - 1));
          expect(i, isNot(spec.hero), reason: 'the hero has its own rule');
        }
        expect(spec.emphasis.length, lessThanOrEqualTo(3), reason: spec.id);
        // Python order: the choice comes first, then the numbers.
        for (final f in spec.inputs.whereType<ChoiceInput>()) {
          expect(f.options, isNotEmpty, reason: spec.id);
          expect(f.defaultText, f.options.first.value);
          // The core reads the English strings.
          expect([for (final o in f.options) o.value], ['Long', 'Short']);
        }
      }
    });

    test('the core returns one cell per output label (golden)', () {
      final g = _golden('calculators.json');
      for (final spec in calcSpecs.values) {
        for (final c in g[spec.id] as List) {
          final out = (c as Map<String, dynamic>)['out'];
          if (out is List) {
            expect(out.length, spec.outputs.length, reason: spec.id);
          }
        }
      }
    });

    test('defaults: literal, blank, and @key like Python dflt', () {
      const s = Settings(fee: 0.05, lev: 10, risk: 1, mmr: 0.5);
      expect(resolveDefault('1', s), '1');
      expect(resolveDefault('', s), '');
      expect(resolveDefault('@fee', s), '0.05');
      expect(resolveDefault('@lev', s), '10');
      expect(resolveDefault('@risk', s), '1');
      expect(resolveDefault('@mmr', s), '0.5');
      expect(resolveDefault('@fee', const Settings(fee: 0.025)), '0.025');
      expect(() => resolveDefault('@nope', s), throwsArgumentError);
    });

    test('initial texts: pnl starts Long, leverage 1, fee from settings', () {
      final t = pnlSpec.initialTexts(const Settings(fee: 0.07));
      expect(t, {
        'side': 'Long',
        'margin': '',
        'lev': '1',
        'entry': '',
        'exit': '',
        'fee': '0.07',
      });
      expect(quickSpec.initialTexts(const Settings()),
          {'inv': '', 'pct': '', 'cur': ''});
    });
  });

  group('texts (en and fa)', () {
    test('both tables have the same keys, all non-empty', () {
      expect(calcTextsFa.keys.toSet(), calcTextsEn.keys.toSet());
      for (final k in calcTextsEn.keys) {
        expect(calcTextsEn[k]!.trim(), isNotEmpty, reason: k);
        expect(calcTextsFa[k]!.trim(), isNotEmpty, reason: k);
        expect(_persian.hasMatch(calcTextsEn[k]!), isFalse, reason: k);
        expect(_persian.hasMatch(calcTextsFa[k]!), isTrue, reason: k);
      }
    });

    test('every text key a spec uses exists, and every sub-title', () {
      for (final spec in calcSpecs.values) {
        final keys = <String>[
          '${spec.id}.sub',
          ...spec.outputs,
          for (final f in spec.inputs) f.labelKey,
          for (final f in spec.inputs.whereType<ChoiceInput>())
            for (final o in f.options) o.labelKey,
        ];
        for (final k in keys) {
          expect(calcTextsEn, contains(k), reason: k);
        }
        expect(_en.calcSubtitle(spec.id), isNot('${spec.id}.sub'));
        expect(_fa.calcSubtitle(spec.id), isNot('${spec.id}.sub'));
      }
    });

    test('no chatty copy and no letter case tricks in English', () {
      for (final v in calcTextsEn.values) {
        expect(v, isNot(contains('!')), reason: v);
        expect(v.toLowerCase(), isNot(contains('please')), reason: v);
      }
    });

    test('screen strings exist in both languages', () {
      final pairs = [
        (_en.copyResults, _fa.copyResults),
        (_en.clearInputs, _fa.clearInputs),
        (_en.copiedLabel, _fa.copiedLabel),
        (_en.optionalHint, _fa.optionalHint),
        (_en.listSeparator, _fa.listSeparator),
      ];
      for (final (en, fa) in pairs) {
        expect(en.trim(), isNotEmpty);
        expect(fa.trim(), isNotEmpty);
        expect(fa, isNot(en));
      }
    });
  });

  group('evaluateCalc (same order as Python _compute)', () {
    const s = Settings();

    test('invalid number wins over missing inputs; nothing runs', () {
      final e =
          evaluateCalc(quickSpec, {'inv': 'abc', 'pct': '', 'cur': ''}, s);
      expect(e.invalid, {'inv'});
      expect(e.missing, isEmpty);
      expect(e.outcome, isNull);
      expect(e.cells, isNull);
      // Every input is parsed: all bad keys are reported.
      final two =
          evaluateCalc(quickSpec, {'inv': '1x2', 'pct': 'abc', 'cur': ''}, s);
      expect(two.invalid, {'inv', 'pct'});
    });

    test('missing labels come in the order of the required list', () {
      final e = evaluateCalc(
        pnlSpec,
        {'side': 'Long', 'margin': '', 'lev': '', 'entry': '', 'exit': ''},
        s,
      );
      expect(e.invalid, isEmpty);
      expect(e.missing, ['margin', 'lev', 'entry', 'exit']);
      expect(e.outcome, isNull);
      final some = evaluateCalc(
        pnlSpec,
        {'side': 'Long', 'margin': '1000', 'lev': '', 'entry': '100'},
        s,
      );
      expect(some.missing, ['lev', 'exit']);
    });

    test('quick: the core validation message comes through', () {
      final e = evaluateCalc(quickSpec, {'inv': '100'}, s);
      expect(e.outcome, isA<CalcMessage>());
      expect((e.outcome! as CalcMessage).msg!.key, 'quick.need_input');
      final zero = evaluateCalc(quickSpec, {'inv': '0', 'pct': '5'}, s);
      expect((zero.outcome! as CalcMessage).msg!.key, 'quick.inv_zero');
    });

    test('quick: result cells', () {
      final e = evaluateCalc(quickSpec, {'inv': '1,000', 'pct': '10%'}, s);
      expect([for (final c in e.cells!.cells) c.text],
          ['+100.00', '+10.00%', '1,100.00']);
    });

    test('pnl: blank fee is zero, not the Settings default', () {
      final withFee = evaluateCalc(
        pnlSpec,
        {
          'side': 'Long',
          'margin': '1000',
          'lev': '10',
          'entry': '100',
          'exit': '110',
          'fee': '0.05',
        },
        s,
      );
      expect(withFee.cells!.cells[5].text, '+989.50');
      final blank = evaluateCalc(
        pnlSpec,
        {
          'side': 'Long',
          'margin': '1000',
          'lev': '10',
          'entry': '100',
          'exit': '110',
          'fee': '',
        },
        s,
      );
      expect(blank.cells!.cells[5].text, '+1,000.00');
    });

    test('pnl: the side goes to the core as its English string', () {
      final base = {
        'margin': '1000',
        'lev': '10',
        'entry': '100',
        'exit': '110',
        'fee': '0.05',
      };
      final shortRun = evaluateCalc(pnlSpec, {...base, 'side': 'Short'}, s);
      expect(shortRun.cells!.cells[0].text, '-10.00%');
      expect(shortRun.cells!.cells[5].text, '-1,010.50');
      // An unknown value falls back to the first option, like a fresh page.
      final odd = evaluateCalc(pnlSpec, {...base, 'side': 'لانگ'}, s);
      expect(odd.cells!.cells[0].text, '+10.00%');
    });

    test('a core raise is reported as CalcRaised (page.raised)', () {
      final e = evaluateCalc(
        pnlSpec,
        {
          'side': 'Long',
          'margin': '1000',
          'lev': '10',
          'entry': '100',
          'exit': '110',
          'fee': '100',
        },
        s,
      );
      expect(e.outcome, isA<CalcRaised>());
      expect(e.cells, isNull);
    });
  });

  group('golden through the spec path', () {
    for (final file in [
      'calculators.json',
      'extra/calculators_extra.json',
    ]) {
      test('quick and pnl in $file', () {
        final g = _golden(file);
        final settings = _settings(g['settings'] as Map<String, dynamic>);
        var run = 0;
        for (final spec in calcSpecs.values) {
          for (final raw in g[spec.id] as List) {
            final c = raw as Map<String, dynamic>;
            final input = c['in'] as Map<String, dynamic>;
            final texts = <String, String>{};
            var usable = true;
            for (final f in spec.inputs) {
              final v = input[f.key];
              // A tagged NaN / Infinity string stands for a float.
              final text = f is NumberInput && v is String ? null : _textOf(v);
              if (text == null) usable = false;
              texts[f.key] = text ?? '';
            }
            // The page itself answers for blank required inputs.
            final blank = spec.requiredKeys.any((k) => input[k] == null);
            if (!usable || blank) continue;
            run++;
            final e = evaluateCalc(spec, texts, settings);
            final reason = '${spec.id} $input';
            final out = c['out'];
            if (c.containsKey('raised')) {
              expect(e.outcome, isA<CalcRaised>(), reason: reason);
            } else if (out is String) {
              expect((e.outcome! as CalcMessage).message, out, reason: reason);
            } else {
              final cells = e.cells!.cells;
              final want = out as List;
              expect(cells.length, want.length, reason: reason);
              for (var i = 0; i < cells.length; i++) {
                expect(cells[i].text, (want[i] as List)[0], reason: reason);
                expect(cells[i].tone.name, (want[i] as List)[1],
                    reason: reason);
              }
            }
          }
        }
        expect(run, greaterThan(40), reason: file);
      });
    }
  });
}
