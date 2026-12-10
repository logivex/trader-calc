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

  // ---- size
  'size.sub': 'How big can I trade for a fixed risk per trade?',
  'size.in.bal': 'Account balance',
  'size.in.risk': 'Risk per trade',
  'size.in.entry': 'Entry price',
  'size.in.sl': 'Stop loss',
  'size.in.lev': 'Leverage',
  'size.in.fee': 'Fee per side',
  'size.out.risk': 'Risk amount',
  'size.out.dist': 'Stop distance',
  'size.out.size': 'Position size',
  'size.out.value': 'Position value',
  'size.out.margin': 'Margin required',
  'size.out.mp': 'Margin % of balance',
  'size.out.minlev': 'Min leverage needed',
  'size.out.liq': 'Liquidation price',
  'size.out.check': 'Liquidation check',
  'size.out.tp2': 'Target at 2R',

  // ---- rr
  'rr.sub': 'R:R, break-even win rate and expectancy.',
  'rr.in.entry': 'Entry price',
  'rr.in.sl': 'Stop loss',
  'rr.in.tp': 'Take profit',
  'rr.in.wr': 'Win rate',
  'rr.in.risk': 'Risk amount',
  'rr.out.rr': 'Risk : Reward',
  'rr.out.risk': 'Risk',
  'rr.out.reward': 'Reward',
  'rr.out.be': 'Break-even win rate',
  'rr.out.ev': 'Expectancy',
  'rr.out.gain': 'Potential gain',

  // ---- scale
  'scale.sub': 'Take profit in steps. Blank target rows are ignored.',
  'scale.in.entry': 'Entry price',
  'scale.in.sl': 'Stop loss',
  'scale.in.qty': 'Position size (qty)',
  'scale.in.fee': 'Fee per side',
  'scale.in.t1': 'Target 1',
  'scale.in.c1': 'Close 1',
  'scale.in.t2': 'Target 2',
  'scale.in.c2': 'Close 2',
  'scale.in.t3': 'Target 3',
  'scale.in.c3': 'Close 3',
  'scale.in.t4': 'Target 4',
  'scale.in.c4': 'Close 4',
  'scale.out.risk': 'Risk at stop',
  'scale.out.avg': 'Average exit',
  'scale.out.closed': 'Position closed',
  'scale.out.gross': 'Gross profit',
  'scale.out.fees': 'Fees',
  'scale.out.net': 'Net profit',
  'scale.out.br': 'Blended R',
  'scale.out.left': 'Remaining size',

  // ---- dca
  'dca.sub': 'Up to 5 entries. Blank rows are ignored.',
  'dca.in.p1': 'Price 1',
  'dca.in.q1': 'Quantity 1',
  'dca.in.p2': 'Price 2',
  'dca.in.q2': 'Quantity 2',
  'dca.in.p3': 'Price 3',
  'dca.in.q3': 'Quantity 3',
  'dca.in.p4': 'Price 4',
  'dca.in.q4': 'Quantity 4',
  'dca.in.p5': 'Price 5',
  'dca.in.q5': 'Quantity 5',
  'dca.in.cur': 'Current price',
  'dca.out.avg': 'Average entry',
  'dca.out.qty': 'Total quantity',
  'dca.out.cost': 'Total cost',
  'dca.out.value': 'Current value',
  'dca.out.pnl': 'Unrealized P&L',
  'dca.out.pct': 'P&L %',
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

  // ---- size
  'size.sub': 'با ریسک ثابت در هر معامله، حجم پوزیشن چقدر می‌تواند باشد؟',
  'size.in.bal': 'موجودی حساب',
  'size.in.risk': 'ریسک هر معامله',
  'size.in.entry': 'قیمت ورود',
  'size.in.sl': 'حد ضرر',
  'size.in.lev': 'اهرم',
  'size.in.fee': 'کارمزد هر سمت',
  'size.out.risk': 'مقدار ریسک',
  'size.out.dist': 'فاصله‌ی حد ضرر',
  'size.out.size': 'حجم پوزیشن',
  'size.out.value': 'ارزش پوزیشن',
  'size.out.margin': 'مارجین موردنیاز',
  'size.out.mp': 'درصد مارجین از موجودی',
  'size.out.minlev': 'حداقل اهرم موردنیاز',
  'size.out.liq': 'قیمت لیکوئید',
  'size.out.check': 'بررسی لیکوئید',
  'size.out.tp2': 'هدف در 2R',

  // ---- rr
  'rr.sub': 'نسبت ریسک به ریوارد، نرخ برد سربه‌سر و امید ریاضی.',
  'rr.in.entry': 'قیمت ورود',
  'rr.in.sl': 'حد ضرر',
  'rr.in.tp': 'حد سود',
  'rr.in.wr': 'نرخ برد',
  'rr.in.risk': 'مقدار ریسک',
  'rr.out.rr': 'ریسک : ریوارد',
  'rr.out.risk': 'ریسک',
  'rr.out.reward': 'ریوارد',
  'rr.out.be': 'نرخ برد سربه‌سر',
  'rr.out.ev': 'امید ریاضی',
  'rr.out.gain': 'سود بالقوه',

  // ---- scale
  'scale.sub':
      'سود را پله‌پله برداشت کنید. ردیف‌های خالی هدف نادیده گرفته می‌شوند.',
  'scale.in.entry': 'قیمت ورود',
  'scale.in.sl': 'حد ضرر',
  'scale.in.qty': 'حجم پوزیشن (تعداد)',
  'scale.in.fee': 'کارمزد هر سمت',
  'scale.in.t1': 'هدف 1',
  'scale.in.c1': 'بستن 1',
  'scale.in.t2': 'هدف 2',
  'scale.in.c2': 'بستن 2',
  'scale.in.t3': 'هدف 3',
  'scale.in.c3': 'بستن 3',
  'scale.in.t4': 'هدف 4',
  'scale.in.c4': 'بستن 4',
  'scale.out.risk': 'ریسک در حد ضرر',
  'scale.out.avg': 'میانگین خروج',
  'scale.out.closed': 'بخش بسته‌شده',
  'scale.out.gross': 'سود ناخالص',
  'scale.out.fees': 'کارمزدها',
  'scale.out.net': 'سود خالص',
  'scale.out.br': 'R ترکیبی',
  'scale.out.left': 'حجم باقی‌مانده',

  // ---- dca
  'dca.sub': 'حداکثر 5 ورود. ردیف‌های خالی نادیده گرفته می‌شوند.',
  'dca.in.p1': 'قیمت 1',
  'dca.in.q1': 'مقدار 1',
  'dca.in.p2': 'قیمت 2',
  'dca.in.q2': 'مقدار 2',
  'dca.in.p3': 'قیمت 3',
  'dca.in.q3': 'مقدار 3',
  'dca.in.p4': 'قیمت 4',
  'dca.in.q4': 'مقدار 4',
  'dca.in.p5': 'قیمت 5',
  'dca.in.q5': 'مقدار 5',
  'dca.in.cur': 'قیمت فعلی',
  'dca.out.avg': 'میانگین ورود',
  'dca.out.qty': 'مقدار کل',
  'dca.out.cost': 'هزینه‌ی کل',
  'dca.out.value': 'ارزش فعلی',
  'dca.out.pnl': 'سود/زیان شناور',
  'dca.out.pct': 'درصد سود/زیان',
};
