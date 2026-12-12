/// How a journal date is shown. Dates are stored and exported as Gregorian
/// `yyyy-MM-dd HH:mm` ([journalTimestamp]) and never change; only the text a
/// screen draws does: in Persian the day is Jalali (docs/DESIGN.md section 10).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../l10n/persian_digits.dart';
import '../settings/app_settings.dart';

final RegExp _timestamp = RegExp(r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$');

/// The Jalali calendar day of a Gregorian one, or `null` when that day does
/// not exist or the calendar library cannot convert it.
({int year, int month, int day})? jalaliDay(int year, int month, int day) {
  // A day that does not exist rolls over in UTC and then reads differently.
  final check = DateTime.utc(year, month, day);
  if (check.year != year || check.month != month || check.day != day) {
    return null;
  }
  try {
    final j = Gregorian(year, month, day).toJalali();
    return (year: j.year, month: j.month, day: j.day);
  } catch (_) {
    // DateException for a year the library cannot convert.
    return null;
  }
}

String _two(int value) => value.toString().padLeft(2, '0');

/// [ts] (`yyyy-MM-dd HH:mm`, as stored) for display, with Western digits.
///
/// Gregorian: [ts] itself, or with [short] only month and day as the Python
/// journal row shows them (`ts[5:10]`, `MM-dd`). Jalali: the same time of day
/// with the Jalali date, `yyyy/MM/dd HH:mm` or `MM/dd`. Text that is not a
/// stored timestamp, or a day the calendar cannot convert, is returned as it
/// is, so a date is never lost.
String journalDateText(String ts, {required bool jalali, bool short = false}) {
  final m = _timestamp.firstMatch(ts);
  if (m == null) return ts;
  final gy = int.parse(m[1]!);
  final gm = int.parse(m[2]!);
  final gd = int.parse(m[3]!);
  if (!jalali) return short ? '${m[2]}-${m[3]}' : ts;
  final j = jalaliDay(gy, gm, gd);
  if (j == null) return ts;
  final day = '${_two(j.month)}/${_two(j.day)}';
  if (short) return day;
  return '${j.year.toString().padLeft(4, '0')}/$day ${m[4]}:${m[5]}';
}

/// Draws a stored journal timestamp for the current settings: Jalali in
/// Persian, Gregorian in English, and Persian digits when that setting is on.
/// Call it for every date a screen shows; do not use it for anything that is
/// stored or exported.
typedef JournalDateText = String Function(String ts, {bool short});

final journalDateTextProvider = Provider<JournalDateText>((ref) {
  final jalali =
      ref.watch(settingsProvider.select((s) => s.language == AppLanguage.fa));
  final digits = ref.watch(persianDigitsProvider);
  return (String ts, {bool short = false}) {
    final text = journalDateText(ts, jalali: jalali, short: short);
    return digits ? persianNumber(text) : text;
  };
});
