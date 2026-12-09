import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/l10n/messages_fa.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_core/trader_core.dart';

void main() {
  test('every core message key has a Persian template, and no extra keys', () {
    expect(faMessages.keys.toSet(), messageTemplates.keys.toSet());
  });

  test('Persian templates use the same placeholders as the English ones', () {
    messageTemplates.forEach((k, en) {
      final a = placeholderIndexes(en).toList()..sort();
      final b = placeholderIndexes(faMessages[k]!).toList()..sort();
      expect(b, a, reason: k);
    });
  });

  test('Persian templates are not empty and contain Persian letters', () {
    final letters = RegExp(r'[\u0600-\u06FF]');
    faMessages.forEach((k, t) {
      expect(letters.hasMatch(t), isTrue, reason: k);
    });
  });

  test('S.msg picks the language and substitutes the arguments', () {
    const m = Msg('pnl.profit', ['989.50', '1,000.00']);
    expect(const S(Locale('en')).msg(m), 'Profit of 989.50 on 1,000.00 margin');
    expect(const S(Locale('fa')).msg(m),
        'سود \u2066989.50\u2069 روی \u20661,000.00\u2069 مارجین');
  });
}
