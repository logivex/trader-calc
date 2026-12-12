/// The texts of the journal form (Python `JournalPage.vars`), saved under
/// `inputs_journal` like the calculator inputs.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trader_core/trader_core.dart';

import '../settings/app_settings.dart';
import 'journal_trade.dart';

const String journalInputsKey = 'inputs_journal';

/// Keys of the form texts, as in Python.
abstract final class JournalField {
  static const side = 'side';
  static const symbol = 'sym';
  static const quantity = 'qty';
  static const entry = 'entry';
  static const exit = 'exit';
  static const fee = 'fee';
  static const risk = 'risk';
  static const note = 'note';
}

/// Python `reset_form`: everything blank, Long, the fee from Settings.
Map<String, String> _blankForm(Settings defaults) => {
      JournalField.symbol: '',
      JournalField.side: TradeSide.long.code,
      JournalField.quantity: '',
      JournalField.entry: '',
      JournalField.exit: '',
      JournalField.fee: fmtDefault(defaults.fee),
      JournalField.risk: '',
      JournalField.note: '',
    };

class JournalFormController extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() {
    final texts = _blankForm(ref.read(calcDefaultsProvider));
    final saved = ref.read(keyValueStoreProvider).readString(journalInputsKey);
    if (saved == null) return texts;
    final Object? data;
    try {
      data = jsonDecode(saved);
    } on FormatException {
      return texts;
    }
    if (data is! Map<String, dynamic>) return texts;
    for (final key in texts.keys.toList()) {
      final value = data[key];
      if (value is! String) continue;
      if (key == JournalField.side && TradeSide.fromCode(value) == null) {
        continue;
      }
      texts[key] = value;
    }
    return texts;
  }

  void set(String key, String text) {
    if (state[key] == text) return;
    _commit({...state, key: text});
  }

  /// Python "Reset form".
  void reset() => _commit(_blankForm(ref.read(calcDefaultsProvider)));

  /// After a logged trade Python keeps the symbol, the side and the fee.
  void clearTrade() => _commit({
        ...state,
        JournalField.quantity: '',
        JournalField.entry: '',
        JournalField.exit: '',
        JournalField.risk: '',
        JournalField.note: '',
      });

  /// Python `retarget`: a fee still at the old default follows the new one.
  void retarget(Settings old, Settings next) {
    final was = fmtDefault(old.fee);
    final now = fmtDefault(next.fee);
    if (was != now && state[JournalField.fee] == was) {
      set(JournalField.fee, now);
    }
  }

  void _commit(Map<String, String> texts) {
    state = texts;
    unawaited(
      ref
          .read(keyValueStoreProvider)
          .writeString(journalInputsKey, jsonEncode(texts)),
    );
  }
}

final journalFormProvider =
    NotifierProvider<JournalFormController, Map<String, String>>(
        JournalFormController.new);
