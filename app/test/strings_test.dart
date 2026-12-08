import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/features/calculators/calculators_home.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_core/trader_core.dart';

const _en = S(Locale('en'));
const _fa = S(Locale('fa'));

final _persianLetters = RegExp(r'[\u0600-\u06FF]');

void main() {
  group('calculator titles', () {
    test('every calculator id has a real title in en and fa', () {
      for (final id in calculatorIds) {
        final en = _en.calcTitle(id);
        final fa = _fa.calcTitle(id);
        expect(en, isNot(id), reason: 'en title missing for $id');
        expect(fa, isNot(id), reason: 'fa title missing for $id');
        expect(en.trim(), isNotEmpty, reason: id);
        expect(fa.trim(), isNotEmpty, reason: id);
        expect(_persianLetters.hasMatch(en), isFalse, reason: 'en $id');
        expect(_persianLetters.hasMatch(fa), isTrue, reason: 'fa $id');
        expect(fa, isNot(en), reason: id);
      }
    });

    test('an unknown id falls back to the id itself', () {
      expect(_en.calcTitle('nope'), 'nope');
      expect(_fa.calcTitle('nope'), 'nope');
    });
  });

  group('group titles', () {
    test('every group key has a real title in en and fa', () {
      for (final g in calculatorGroups) {
        final en = _en.groupTitle(g.key);
        final fa = _fa.groupTitle(g.key);
        expect(en, isNot(g.key), reason: 'en title missing for ${g.key}');
        expect(fa, isNot(g.key), reason: 'fa title missing for ${g.key}');
        expect(_persianLetters.hasMatch(en), isFalse, reason: 'en ${g.key}');
        expect(_persianLetters.hasMatch(fa), isTrue, reason: 'fa ${g.key}');
      }
    });

    test('the groups list every calculator id exactly once', () {
      final ids = [for (final g in calculatorGroups) ...g.ids];
      expect(ids.toSet().length, ids.length, reason: 'duplicate id');
      expect(ids.toSet(), calculatorIds.toSet());
    });
  });

  group('shell strings', () {
    test('navigation labels differ per language and are non-empty', () {
      final pairs = <(String, String)>[
        (_en.navCalculators, _fa.navCalculators),
        (_en.navScientific, _fa.navScientific),
        (_en.navSimulator, _fa.navSimulator),
        (_en.navJournal, _fa.navJournal),
        (_en.navSettings, _fa.navSettings),
        (_en.notPorted, _fa.notPorted),
        (_en.ready, _fa.ready),
        (_en.readyCount(3, 13), _fa.readyCount(3, 13)),
      ];
      for (final (en, fa) in pairs) {
        expect(en.trim(), isNotEmpty);
        expect(fa.trim(), isNotEmpty);
        expect(fa, isNot(en), reason: en);
        expect(_persianLetters.hasMatch(en), isFalse, reason: en);
        expect(_persianLetters.hasMatch(fa), isTrue, reason: fa);
      }
    });

    test('readyCount interpolates both numbers', () {
      expect(_en.readyCount(3, 13), '3 of 13 ready');
      expect(_fa.readyCount(3, 13), contains('3'));
      expect(_fa.readyCount(3, 13), contains('13'));
    });

    test('the brand is Latin and identical in both languages', () {
      expect(_en.appName, fullAppName);
      expect(_fa.appName, fullAppName);
      expect(_en.brandHeader, _fa.brandHeader);
      expect(_persianLetters.hasMatch(_fa.appName), isFalse);
      expect(_persianLetters.hasMatch(_fa.brandHeader), isFalse);
      expect(brandWordmark, 'LOGIVEX');
      expect(_en.brandHeader, startsWith(brandWordmark));
      expect(_en.brandHeader, contains(productName.toUpperCase()));
    });
  });
}
