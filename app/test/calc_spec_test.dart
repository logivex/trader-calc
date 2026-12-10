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

/// The options of the choice each screen sends to the core, by calculator.
const Map<String, List<String>> _coreChoices = {
  'quick': ['Long', 'Short'],
  'pnl': ['Long', 'Short'],
  'size': ['Long', 'Short'],
  'rr': ['Long', 'Short'],
  'scale': ['Long', 'Short'],
  'dca': ['Long', 'Short'],
  'liq': ['Long', 'Short'],
  'fund': ['Long', 'Short'],
  'fib': ['Up move', 'Down move'],
  'pivot': ['Classic', 'Fibonacci', 'Camarilla', 'Woodie'],
};

void main() {
  group('specs', () {
    test('every spec is a calculator of the core and is registered by id', () {
      expect(calcSpecs.keys, [
        'quick',
        'pnl',
        'size',
        'rr',
        'scale',
        'dca',
        'liq',
        'fund',
        'comp',
        'dd',
        'kelly',
        'fib',
        'pivot',
      ]);
      // Every calculator of the index has a screen now.
      expect(calcSpecs.keys.toSet(), calculatorIds.toSet());
      for (final e in calcSpecs.entries) {
        expect(e.value.id, e.key);
        expect(calculatorIds, contains(e.key));
      }
    });

    test('hero indexes follow docs/DESIGN.md section 4', () {
      expect(quickSpec.hero, 0);
      expect(pnlSpec.hero, 5);
      expect(sizeSpec.hero, 2);
      expect(rrSpec.hero, 0);
      expect(scaleSpec.hero, 5);
      expect(dcaSpec.hero, 0);
      expect(liqSpec.hero, 0);
      expect(fundSpec.hero, 2);
      expect(compSpec.hero, 0);
      expect(ddSpec.hero, 1);
      expect(kellySpec.hero, 5);
      // fib has no hero: its levels are the main figure.
      expect(fibSpec.hero, isNull);
      expect(pivotSpec.hero, 6);
    });

    test('emphasis lists', () {
      expect(quickSpec.emphasis, [1]);
      expect(pnlSpec.emphasis, [3, 6]);
      // Liquidation check and Margin % of balance; Expectancy; Blended R;
      // Unrealized P&L and P&L %.
      expect(sizeSpec.emphasis, [5, 8]);
      expect(rrSpec.emphasis, [4]);
      expect(scaleSpec.emphasis, [6]);
      expect(dcaSpec.emphasis, [4, 5]);
      // None; % of margin; Total profit and Return on capital; none.
      expect(liqSpec.emphasis, isEmpty);
      expect(fundSpec.emphasis, [5]);
      expect(compSpec.emphasis, [1, 2]);
      expect(ddSpec.emphasis, isEmpty);
      // Expectancy (R) and Profit factor; none (constant tones per row); none.
      expect(kellySpec.emphasis, [2, 3]);
      expect(fibSpec.emphasis, isEmpty);
      expect(pivotSpec.emphasis, isEmpty);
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
        final hero = spec.hero;
        if (hero != null) {
          expect(hero, inInclusiveRange(0, spec.outputs.length - 1));
        }
        for (final i in spec.emphasis) {
          expect(i, inInclusiveRange(0, spec.outputs.length - 1));
          expect(i, isNot(hero), reason: 'the hero has its own rule');
        }
        expect(spec.emphasis.length, lessThanOrEqualTo(3), reason: spec.id);
        // Python order: the choice comes first, then the numbers.
        for (final f in spec.inputs.whereType<ChoiceInput>()) {
          expect(f.options, isNotEmpty, reason: spec.id);
          expect(f.defaultText, f.options.first.value);
          // The core reads the English strings.
          expect([for (final o in f.options) o.value], _coreChoices[spec.id]);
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

    test('inputs are the Python PAGES fields, in the golden `in` order', () {
      final g = _golden('calculators.json');
      for (final spec in calcSpecs.values) {
        final first = (g[spec.id] as List).first as Map<String, dynamic>;
        final keys = (first['in'] as Map<String, dynamic>).keys.toList();
        expect([for (final f in spec.inputs) f.key], keys, reason: spec.id);
      }
    });

    test('required keys, units, defaults and optional fields', () {
      expect(sizeSpec.requiredKeys, ['bal', 'risk', 'entry', 'sl', 'lev']);
      expect(rrSpec.requiredKeys, ['entry', 'sl', 'tp']);
      expect(scaleSpec.requiredKeys, ['entry', 'sl', 'qty']);
      expect(dcaSpec.requiredKeys, isEmpty);

      NumberInput number(CalcSpec spec, String key) =>
          spec.inputs.firstWhere((f) => f.key == key) as NumberInput;
      expect(number(sizeSpec, 'risk').defaultText, '@risk');
      expect(number(sizeSpec, 'lev').defaultText, '@lev');
      expect(number(sizeSpec, 'fee').defaultText, '@fee');
      expect(number(scaleSpec, 'fee').defaultText, '@fee');
      expect(number(sizeSpec, 'lev').unit, 'x');
      for (final k in ['risk', 'fee']) {
        expect(number(sizeSpec, k).unit, '%');
      }
      expect(number(rrSpec, 'wr').unit, '%');
      expect(number(rrSpec, 'risk').unit, isEmpty);
      for (final i in [1, 2, 3, 4]) {
        expect(number(scaleSpec, 't$i').unit, isEmpty);
        expect(number(scaleSpec, 'c$i').unit, '%');
      }
      expect(liqSpec.requiredKeys, ['entry', 'lev']);
      expect(fundSpec.requiredKeys, ['notional', 'rate', 'hours', 'days']);
      expect(compSpec.requiredKeys, ['start', 'g', 'n']);
      expect(ddSpec.requiredKeys, isEmpty);
      expect(number(liqSpec, 'lev').defaultText, '@lev');
      expect(number(liqSpec, 'mmr').defaultText, '@mmr');
      expect(number(fundSpec, 'rate').defaultText, '0.01');
      expect(number(fundSpec, 'hours').defaultText, '8');
      expect(number(fundSpec, 'days').defaultText, '7');
      expect(kellySpec.requiredKeys, ['wr', 'aw', 'al']);
      expect(fibSpec.requiredKeys, ['high', 'low']);
      expect(pivotSpec.requiredKeys, ['high', 'low', 'close']);
      expect(number(kellySpec, 'streak').defaultText, '5');
      expect(number(kellySpec, 'n').defaultText, '100');
      expect(number(kellySpec, 'wr').unit, '%');
      for (final k in ['aw', 'al', 'streak', 'n']) {
        expect(number(kellySpec, k).unit, isEmpty, reason: k);
      }
      expect(number(liqSpec, 'lev').unit, 'x');
      expect(number(liqSpec, 'mmr').unit, '%');
      expect(number(fundSpec, 'rate').unit, '%');
      expect(number(compSpec, 'g').unit, '%');
      expect(number(ddSpec, 'dd').unit, '%');
      // Python `req`: the fields that may stay blank say 'optional'.
      final optional = {
        for (final spec in calcSpecs.values)
          for (final f in spec.inputs)
            if (f is NumberInput && f.optional) '${spec.id}.${f.key}',
      };
      expect(optional, {
        'pnl.fee',
        'size.fee',
        'rr.wr',
        'rr.risk',
        'scale.fee',
        'dca.cur',
        'liq.mmr',
        'fund.margin',
        'comp.add',
        'comp.target',
        // Blank falls back to 5 and 100 in the core; blank current price.
        'kelly.streak',
        'kelly.n',
        'fib.cur',
      });
    });

    test('repeated rows: one group per pair, the gap comes before the first',
        () {
      List<String> starts(CalcSpec spec) => [
            for (final f in spec.inputs)
              if (f.groupStart) f.key,
          ];
      expect(starts(scaleSpec), ['t1', 't2', 't3', 't4']);
      expect(starts(dcaSpec), ['p1', 'p2', 'p3', 'p4', 'p5', 'cur']);
      for (final spec in [
        quickSpec,
        pnlSpec,
        sizeSpec,
        rrSpec,
        liqSpec,
        fundSpec,
        compSpec,
        ddSpec,
        kellySpec,
        fibSpec,
        pivotSpec,
      ]) {
        expect(starts(spec), isEmpty, reason: spec.id);
      }
      // The target and the close % of a row are neighbours in the list.
      final keys = [for (final f in scaleSpec.inputs) f.key];
      for (final i in [1, 2, 3, 4]) {
        expect(keys.indexOf('c$i'), keys.indexOf('t$i') + 1);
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

    test('initial texts: size, rr, scale and dca', () {
      const s = Settings(fee: 0.07, lev: 5, risk: 2);
      expect(sizeSpec.initialTexts(s), {
        'side': 'Long',
        'bal': '',
        'risk': '2',
        'entry': '',
        'sl': '',
        'lev': '5',
        'fee': '0.07',
      });
      expect(rrSpec.initialTexts(s), {
        'side': 'Long',
        'entry': '',
        'sl': '',
        'tp': '',
        'wr': '',
        'risk': '',
      });
      expect(scaleSpec.initialTexts(s), {
        'side': 'Long',
        'entry': '',
        'sl': '',
        'qty': '',
        'fee': '0.07',
        for (final i in [1, 2, 3, 4]) ...{'t$i': '', 'c$i': ''},
      });
      expect(dcaSpec.initialTexts(s), {
        'side': 'Long',
        for (final i in [1, 2, 3, 4, 5]) ...{'p$i': '', 'q$i': ''},
        'cur': '',
      });
    });
  });

  group('initial texts: liq, fund, comp, dd', () {
    test('literal and Settings defaults', () {
      const s = Settings(lev: 5, mmr: 1.25);
      expect(liqSpec.initialTexts(s),
          {'side': 'Long', 'entry': '', 'lev': '5', 'mmr': '1.25'});
      expect(fundSpec.initialTexts(s), {
        'side': 'Long',
        'notional': '',
        'rate': '0.01',
        'hours': '8',
        'days': '7',
        'margin': '',
      });
      expect(compSpec.initialTexts(s),
          {'start': '', 'g': '', 'n': '', 'add': '', 'target': ''});
      expect(ddSpec.initialTexts(s), {'dd': '', 'peak': '', 'cur': ''});
    });
  });

  group('initial texts: kelly, fib, pivot', () {
    test('literal defaults; the first option of each choice', () {
      const s = Settings(fee: 0.07, lev: 5, risk: 2, mmr: 1.25);
      expect(kellySpec.initialTexts(s), {
        'wr': '',
        'aw': '',
        'al': '',
        'streak': '5',
        'n': '100',
      });
      expect(fibSpec.initialTexts(s),
          {'side': 'Up move', 'high': '', 'low': '', 'cur': ''});
      expect(pivotSpec.initialTexts(s),
          {'method': 'Classic', 'high': '', 'low': '', 'close': ''});
    });
  });

  group('texts (en and fa)', () {
    test('both tables have the same keys, all non-empty', () {
      expect(calcTextsFa.keys.toSet(), calcTextsEn.keys.toSet());
      for (final k in calcTextsEn.keys) {
        expect(calcTextsEn[k]!.trim(), isNotEmpty, reason: k);
        expect(calcTextsFa[k]!.trim(), isNotEmpty, reason: k);
        expect(_persian.hasMatch(calcTextsEn[k]!), isFalse, reason: k);
        // A caption that is only Latin letters and numbers in English (the
        // fib ratios, R1, S1) stays the same in Persian, apart from the
        // LRI / PDI that keep its order; everything else has Persian text.
        final plain = calcTextsFa[k]!.replaceAll(RegExp('[\u2066\u2069]'), '');
        if (plain != calcTextsEn[k]) {
          expect(_persian.hasMatch(calcTextsFa[k]!), isTrue, reason: k);
        }
      }
    });

    test('fib row labels are the ratio captions of the core, in order', () {
      expect(fibSpec.outputs.length, fibLevels.length);
      for (var i = 0; i < fibLevels.length; i++) {
        expect(fibSpec.outputs[i], 'fib.out.$i');
        expect(calcTextsEn['fib.out.$i'], fibLevels[i].label, reason: '$i');
        // The ratio stays in the Persian caption, numbers are LTR-isolated
        // when a Persian word or Latin letters sit next to them.
        final fa = calcTextsFa['fib.out.$i']!;
        final ratio = fibLevels[i].label.split(' ').first;
        expect(fa, contains(ratio), reason: '$i');
        if (fibLevels[i].label.contains(' ')) {
          expect(fa, startsWith('\u2066'), reason: '$i');
          expect(fa, contains('\u2069'), reason: '$i');
        }
      }
      // The word that drives the tone in the core is still in the caption.
      for (final i in [4, 5, 6]) {
        expect(calcTextsFa['fib.out.$i'], contains('OTE'));
      }
    });

    test('kelly: the streak row has a fallback label and a dynamic one', () {
      expect(_en.calcText('kelly.out.streak'), 'Losing streak odds');
      expect(_fa.calcText('kelly.out.streak'), isNot('kelly.out.streak'));
      // The core's label (`kelly.streak_label`) has both languages.
      const label = Msg('kelly.streak_label', ['5', '100']);
      expect(_en.msg(label), '5 losses in a row (within 100 trades)');
      expect(_persian.hasMatch(_fa.msg(label)), isTrue);
      expect(_fa.msg(label), contains('5'));
      expect(_fa.msg(label), contains('100'));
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
    // calculators.json has every screen; the extra files hold them in
    // batches.
    for (final file in [
      'calculators.json',
      'extra/calculators_extra.json',
      'extra/calculators_extra_2.json',
      'extra/calculators_extra_3.json',
    ]) {
      test('all screens in $file', () {
        final g = _golden(file);
        final settings = _settings(g['settings'] as Map<String, dynamic>);
        var run = 0;
        for (final spec in calcSpecs.values) {
          for (final raw in (g[spec.id] as List?) ?? const []) {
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
