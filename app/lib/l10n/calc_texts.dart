import 'strings.dart';

/// Texts of the calculator screens (sub-titles, input and output labels,
/// choice options), keyed by the text keys that `CalcSpec` carries. Every key
/// has English and Persian text; `test/calc_spec_test.dart` fails when a key
/// is missing in one language or when a spec refers to a key that is not here.
///
/// Persian follows the glossary of docs/DESIGN.md section 10 and needs the
/// same native review as `messages_fa.dart`.
extension CalcTexts on S {
  /// Text for [key] in the current language; the key itself when unknown
  /// (the tests keep that from happening).
  String calcText(String key) => (isFa ? calcTextsFa : calcTextsEn)[key] ?? key;

  /// One-sentence sub-title of calculator [id].
  String calcSubtitle(String id) => calcText('$id.sub');
}

const Map<String, String> calcTextsEn = {
  // ---- shared
  'choice.long': 'Long',
  'choice.short': 'Short',
  'field.side': 'Side',

  // ---- quick
  'quick.sub': 'Fill the profit % or the current value.',
  'quick.in.inv': 'Invested amount',
  'quick.in.pct': 'Profit',
  'quick.in.cur': 'Current value',
  'quick.out.profit': 'Profit / Loss',
  'quick.out.return': 'Return',
  'quick.out.total': 'Total value',

  // ---- pnl
  'pnl.sub': 'Net result of a trade including fees and leverage.',
  'pnl.in.margin': 'Margin (capital used)',
  'pnl.in.lev': 'Leverage',
  'pnl.in.entry': 'Entry price',
  'pnl.in.exit': 'Exit / current price',
  'pnl.in.fee': 'Fee per side',
  'pnl.out.move': 'Price move',
  'pnl.out.size': 'Position size',
  'pnl.out.value': 'Position value',
  'pnl.out.gross': 'Gross P&L',
  'pnl.out.fees': 'Fees',
  'pnl.out.net': 'Net P&L',
  'pnl.out.roe': 'ROE (on margin)',
  'pnl.out.after': 'Balance after',
  'pnl.out.be': 'Break-even price',
  'pnl.out.liq': 'Liquidation price',
};

const Map<String, String> calcTextsFa = {
  // ---- shared
  'choice.long': 'لانگ',
  'choice.short': 'شورت',
  'field.side': 'سمت',

  // ---- quick
  'quick.sub': 'درصد سود یا ارزش فعلی را وارد کنید.',
  'quick.in.inv': 'مبلغ سرمایه‌گذاری',
  'quick.in.pct': 'سود',
  'quick.in.cur': 'ارزش فعلی',
  'quick.out.profit': 'سود / زیان',
  'quick.out.return': 'بازده',
  'quick.out.total': 'ارزش کل',

  // ---- pnl
  'pnl.sub': 'نتیجه‌ی خالص یک معامله با احتساب کارمزد و اهرم.',
  'pnl.in.margin': 'مارجین (سرمایه‌ی استفاده‌شده)',
  'pnl.in.lev': 'اهرم',
  'pnl.in.entry': 'قیمت ورود',
  'pnl.in.exit': 'قیمت خروج / فعلی',
  'pnl.in.fee': 'کارمزد هر سمت',
  'pnl.out.move': 'حرکت قیمت',
  'pnl.out.size': 'حجم پوزیشن',
  'pnl.out.value': 'ارزش پوزیشن',
  'pnl.out.gross': 'سود/زیان ناخالص',
  'pnl.out.fees': 'کارمزدها',
  'pnl.out.net': 'سود/زیان خالص',
  'pnl.out.roe': 'بازده روی مارجین (ROE)',
  'pnl.out.after': 'موجودی پس از معامله',
  'pnl.out.be': 'قیمت سر به سر',
  'pnl.out.liq': 'قیمت لیکوئید',
};
