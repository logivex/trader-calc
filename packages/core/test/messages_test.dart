import 'package:test/test.dart';
import 'package:trader_core/trader_core.dart';

import 'golden/golden_util.dart';

/// Regex that matches the texts a template can render: literal text escaped,
/// every `{n}` a lazy capture group (group n+1 is placeholder `{n}`, which
/// holds because placeholders are numbered in order of appearance).
RegExp _pattern(String template) => RegExp(
      '^${template.splitMapJoin(
        RegExp(r'\{\d+\}'),
        onMatch: (_) => '(.+?)',
        onNonMatch: RegExp.escape,
      )}\$',
      dotAll: true,
    );

/// `(calculator id, cell index)` positions whose cell can be a word cell.
/// Other cells are plain numbers and never come from a [Msg].
const _wordCells = <String, List<int>>{
  'size': [8],
  'comp': [4],
  'kelly': [3, 5, 6, 7, 9],
  'liq': [3],
};

const _goldenFiles = [
  'calculators',
  'mc_full',
  'extra/calculators_extra',
  'extra/calculators_extra_2',
  'extra/calculators_extra_3',
];

/// Keys no golden text reaches: the page level texts live in the UI, the
/// other two are c_mc outcomes that `mc_full.json` (3 valid cases, 2 messages)
/// does not contain.
const _notInGolden = {
  'page.invalid',
  'page.enter',
  'page.raised',
  'mc.too_large',
  'mc.hit',
};

/// Every English text the goldens pin, as `(calculator id, kind, text)`.
/// kind: `msg` (validation message), `verdict`, `label`, `cell`.
List<(String, String, String)> _goldenTexts() {
  final texts = <(String, String, String)>[];
  void visit(String id, Map<String, dynamic> c) {
    final out = c['out'];
    if (out is String) texts.add((id, 'msg', out));
    final ctx = c['ctx'];
    if (ctx is Map) {
      final v = ctx['verdict'];
      if (v is List) texts.add((id, 'verdict', v[0] as String));
      final labels = ctx['labels'];
      if (labels is List) {
        for (final l in labels) {
          if (l is String) texts.add((id, 'label', l));
        }
      }
    }
    if (out is List) {
      for (final i in _wordCells[id] ?? const <int>[]) {
        if (i < out.length) {
          texts.add((id, 'cell', (out[i] as List)[0] as String));
        }
      }
    }
  }

  for (final name in _goldenFiles) {
    final doc = loadGolden(name);
    if (doc is List) {
      // mc_full.json: a flat list of c_mc cases.
      for (final c in doc.cast<Map<String, dynamic>>()) {
        visit('mc', c);
      }
      continue;
    }
    for (final e in (doc as Map<String, dynamic>).entries) {
      final v = e.value;
      if (e.key == 'alt' && v is Map) {
        for (final a in v.cast<String, dynamic>().entries) {
          for (final c in (a.value as List).cast<Map<String, dynamic>>()) {
            visit(a.key, c);
          }
        }
      } else if (v is List && calculatorIds.contains(e.key)) {
        for (final c in v.cast<Map<String, dynamic>>()) {
          visit(e.key, c);
        }
      }
    }
  }
  return texts;
}

void main() {
  group('message table', () {
    test('keys are <calculator>.<name> or page.<name>', () {
      final ok =
          RegExp(r'^(page|mc|' '${calculatorIds.join('|')}' r')\.[a-z0-9_]+$');
      for (final k in messageTemplates.keys) {
        expect(ok.hasMatch(k), isTrue, reason: k);
      }
    });

    test('placeholders are {0}..{n-1}, each used once', () {
      messageTemplates.forEach((k, t) {
        final idx = placeholderIndexes(t)..sort();
        expect(idx, [for (var i = 0; i < idx.length; i++) i], reason: k);
      });
    });

    test('English templates carry no localised (non-ASCII) text', () {
      messageTemplates.forEach((k, t) {
        expect(t.runes.every((r) => r < 128), isTrue, reason: k);
      });
    });
  });

  group('Msg', () {
    test('en substitutes arguments', () {
      expect(const Msg('pnl.profit', ['989.50', '1,000.00']).en,
          'Profit of 989.50 on 1,000.00 margin');
      expect(const Msg('quick.inv_zero').en, "Invested amount can't be zero.");
    });

    test('substitution is single pass', () {
      expect(const Msg('scale.over100', ['{0}']).en,
          "Close percentages add up to {0}% - they can't exceed 100%.");
    });

    test('missing argument and unknown key throw', () {
      expect(() => const Msg('pnl.profit', ['1']).en, throwsRangeError);
      expect(() => const Msg('nope').en, throwsArgumentError);
    });

    test('== and hashCode use key and args', () {
      expect(const Msg('a', ['1']), const Msg('a', ['1']));
      expect(const Msg('a', ['1']).hashCode, const Msg('a', ['1']).hashCode);
      expect(const Msg('a', ['1']) == const Msg('a', ['2']), isFalse);
      expect(const Msg('a', ['1']) == const Msg('b', ['1']), isFalse);
    });
  });

  group('outcome fields', () {
    test('Cell == and hashCode ignore msg', () {
      const m = Msg('size.cell_safe');
      final a = Cell.fromMsg(m, Tone.pos);
      const b = Cell('Safe', Tone.pos);
      expect(a.text, 'Safe');
      expect(a.msg, m);
      expect(b.msg, isNull);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('CalcMessage.fromMsg keeps the English text', () {
      final o = CalcMessage.fromMsg(const Msg('fib.high_low'));
      expect(o.message, 'High must be above Low.');
      expect(o.msg, const Msg('fib.high_low'));
    });

    test('CalcCells defaults: no verdict or label messages', () {
      const o = CalcCells([Cell('1', Tone.neu)]);
      expect(o.ctx, isEmpty);
      expect(o.verdictMsg, isNull);
      expect(o.labelMsgs, isEmpty);
    });
  });

  group('templates against the goldens', () {
    final byId = <String, List<String>>{};
    for (final k in messageTemplates.keys) {
      (byId[k.split('.').first] ??= []).add(k);
    }
    final texts = _goldenTexts();

    test('goldens were found', () {
      expect(texts, isNotEmpty);
    });

    // Message, verdict and label texts must be produced by exactly one
    // template of their calculator, and `Msg.en` must rebuild them.
    test('every golden message, verdict and label has exactly one template',
        () {
      for (final (id, kind, text) in texts) {
        if (kind == 'cell') continue;
        final hits = <String>[];
        for (final k in byId[id] ?? const <String>[]) {
          final m = _pattern(messageTemplates[k]!).firstMatch(text);
          if (m == null) continue;
          hits.add(k);
          final args = [for (var i = 1; i <= m.groupCount; i++) m.group(i)!];
          expect(Msg(k, args).en, text, reason: '$id/$kind: $k');
        }
        expect(hits.length, 1, reason: '$id/$kind "$text" -> $hits');
      }
    });

    // Word cells: when a cell text matches a template it must rebuild.
    test('word cells rebuild from their template', () {
      for (final (id, kind, text) in texts) {
        if (kind != 'cell') continue;
        for (final k in byId[id] ?? const <String>[]) {
          final m = _pattern(messageTemplates[k]!).firstMatch(text);
          if (m == null) continue;
          final args = [for (var i = 1; i <= m.groupCount; i++) m.group(i)!];
          expect(Msg(k, args).en, text, reason: '$id/cell: $k');
        }
      }
    });

    // A template no golden text ever matches is probably misspelt.
    test('every template is exercised by some golden text', () {
      final seen = <String>{};
      for (final (id, _, text) in texts) {
        for (final k in byId[id] ?? const <String>[]) {
          if (_pattern(messageTemplates[k]!).hasMatch(text)) seen.add(k);
        }
      }
      final missing = messageTemplates.keys
          .where((k) => !seen.contains(k) && !_notInGolden.contains(k))
          .toList();
      expect(missing, isEmpty);
    });
  });
}
