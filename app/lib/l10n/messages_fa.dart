import 'package:trader_core/trader_core.dart';

/// Persian templates for the core's message keys (`messageTemplates`).
///
/// Same keys and the same `{0}`, `{1}` placeholders as the English table: the
/// arguments are the core's already formatted strings (western digits), so
/// this layer only swaps the sentence. Converting digits to Persian is a
/// separate, later step (settings), applied to the finished text.
///
/// `app/test/messages_fa_test.dart` fails when a key is missing, extra, or
/// uses different placeholders. First draft of the copy: needs a native review.
const Map<String, String> faMessages = {
  // ---- page level
  'page.invalid': 'عدد واردشده در کادر مشخص‌شده معتبر نیست.',
  'page.enter': 'وارد کنید: {0}',
  'page.raised': 'این اعداد با هم جور نیستند - ورودی‌ها را بررسی کنید.',

  // ---- quick
  'quick.inv_zero': 'مبلغ سرمایه‌گذاری نمی‌تواند صفر باشد.',
  'quick.need_input': 'درصد سود یا ارزش فعلی را وارد کنید.',

  // ---- pnl
  'pnl.invalid': 'مارجین و قیمت‌ها باید مثبت باشند و اهرم دست‌کم 1x.',
  'pnl.beyond_liq':
      'قیمت خروج فراتر از قیمت لیکوئید است - مارجین از بین رفته است',
  'pnl.profit': 'سود {0} روی {1} مارجین',
  'pnl.loss': 'زیان {0} روی {1} مارجین',

  // ---- size
  'size.invalid': 'موجودی، ریسک و قیمت‌ها باید مثبت باشند و اهرم دست‌کم 1x.',
  'size.stop_side':
      'حد ضرر باید برای لانگ پایین‌تر از ورود باشد (برای شورت بالاتر از ورود).',
  'size.liq_first': 'لیکوئید شدن پیش از حد ضرر شما رخ می‌دهد - اهرم را کم کنید',
  'size.margin_over':
      'مارجین موردنیاز {0}% از موجودی شماست - اهرم را بالا ببرید یا ریسک را کم کنید',
  'size.stop_first': 'حد ضرر شما خیلی زودتر از لیکوئید شدن فعال می‌شود',
  'size.cell_safe': 'امن',
  'size.cell_liq_first': 'لیکوئید پیش از حد ضرر!',

  // ---- rr
  'rr.invalid': 'قیمت‌ها باید مثبت باشند.',
  'rr.order': 'لانگ: حد ضرر < ورود < هدف.  شورت: هدف < ورود < حد ضرر.',
  'rr.lt1': 'ریوارد کوچک‌تر از ریسک است - باید بیش از {0}% معاملات را ببرید',
  'rr.lt2':
      'قابل قبول است، اما فقط برای سربه‌سر شدن به نرخ برد {0}% نیاز دارید',
  'rr.good': 'نسبت سالم - برای سربه‌سر شدن فقط نرخ برد {0}% کافی است',

  // ---- scale
  'scale.invalid': 'ورود، حد ضرر و حجم باید مثبت باشند.',
  'scale.stop_side':
      'حد ضرر باید برای لانگ پایین‌تر از ورود باشد (برای شورت بالاتر از ورود).',
  'scale.target_invalid':
      'هدف {0}: قیمت و درصد بسته‌شدن (بین 0 تا 100) را وارد کنید.',
  'scale.target_above': 'هدف {0} باید بالاتر از ورود باشد.',
  'scale.target_below': 'هدف {0} باید پایین‌تر از ورود باشد.',
  'scale.none': 'دست‌کم یک هدف (قیمت + درصد بسته‌شدن) وارد کنید.',
  'scale.over100':
      'مجموع درصدهای بسته‌شدن {0}% است - نمی‌تواند از 100% بیشتر باشد.',
  'scale.open':
      '{0}% از پوزیشن باز می‌ماند - هدف نهایی تعیین کنید یا حد ضرر متحرک بگذارید',
  'scale.good': 'این برنامه {0}R روی کل ریسک بازده دارد',
  'scale.weak':
      'این برنامه فقط {0}R بازده دارد - اهداف را دورتر بگذارید یا حجم را کم کنید',

  // ---- dca
  'dca.entry_invalid':
      'ورود {0}: هم قیمت و هم مقدار را وارد کنید (اعداد مثبت).',
  'dca.none': 'دست‌کم یک ورود (قیمت + مقدار) وارد کنید.',

  // ---- liq
  'liq.entry': 'قیمت ورود باید مثبت باشد.',
  'liq.lev': 'اهرم باید دست‌کم 1x باشد.',
  'liq.mmr': 'حاشیه‌ی نگهداری برای این اهرم بیش از حد بالاست.',
  'liq.wipe': 'در اهرم {0}x یک حرکت {1}% خلاف جهت شما پوزیشن را نابود می‌کند',
  'liq.adverse':
      'یک حرکت {0}% خلاف جهت شما را لیکوئید می‌کند - حد ضرر نزدیک بگذارید',
  'liq.cell_of_margin': '{0}% از مارجین',

  // ---- fund
  'fund.invalid': 'ارزش پوزیشن، فاصله‌ی زمانی و مدت نگهداری باید مثبت باشند.',
  'fund.cost':
      'نگهداری پوزیشن {0} فاندینگ برایتان هزینه دارد - قیمت باید {1}% حرکت کند تا فقط همین جبران شود',
  'fund.pays': 'فاندینگ در این مدت نگهداری {0} به شما می‌پردازد',

  // ---- comp
  'comp.start': 'موجودی اولیه باید مثبت باشد.',
  'comp.gain': 'سود هر دوره باید بیشتر از -100% باشد.',
  'comp.periods': 'تعداد دوره‌ها باید بین 1 تا 1000 باشد.',
  'comp.too_large': 'نتیجه برای نمایش بیش از حد بزرگ است.',
  'comp.cell_never': 'هرگز',

  // ---- dd
  'dd.need_input':
      'درصد دراودان یا هر دو مقدار بالاترین موجودی و موجودی فعلی را وارد کنید.',
  'dd.none': 'دراودانی ندارید - در سقف (یا بالاتر از آن) هستید.',
  'dd.total': 'زیان 100% قابل جبران نیست.',
  'dd.small': 'افت {0}% برای جبران به {1}% سود نیاز دارد - کاملاً قابل مدیریت',
  'dd.mid': 'جبران به {0}% سود نیاز دارد - تا برگشت منحنی حجم را کم کنید',
  'dd.deep':
      'چاله‌ی عمیق: اکنون به +{0}% نیاز دارید - از آنچه مانده محافظت کنید',

  // ---- kelly
  'kelly.wr': 'نرخ برد باید بین 0 تا 100% باشد.',
  'kelly.avg': 'میانگین سود و میانگین زیان باید مثبت باشند.',
  'kelly.range': 'طول رشته باید 1 تا 50 و تعداد معاملات 1 تا 5000 باشد.',
  'kelly.streak_label': '{0} ضرر پیاپی (در {1} معامله)',
  'kelly.edge': 'لبه‌ی مثبت: انتظار {0}R در هر معامله',
  'kelly.no_edge_verdict':
      'بدون لبه: این سیستم به‌طور میانگین ضرر می‌دهد - حجم را بالا نبرید',
  'kelly.cell_inf': 'بی‌نهایت',
  'kelly.cell_no_edge': '0% - بدون لبه',
  'kelly.cell_longest': '~ {0} معامله',

  // ---- mc
  'mc.check':
      'بررسی کنید: موجودی > 0، نرخ برد 0 تا 100%، ریوارد:ریسک > 0، ریسک 0 تا 100%، دراودان 0 تا 100%.',
  'mc.range':
      'از 1 تا 1000 معامله، 10 تا 1000 شبیه‌سازی و ریوارد:ریسک تا 100 استفاده کنید.',
  'mc.too_large': 'نتیجه برای نمایش بیش از حد بزرگ است.',
  'mc.dd_label': 'احتمال دراودان -{0}%',
  'mc.negative': 'امید ریاضی منفی ({0}R) - بیشتر مسیرها رو به پایین می‌روند',
  'mc.hit': 'لبه مثبت است، اما دراودان -{0}% در {1}% اجراها رخ می‌دهد',
  'mc.positive':
      'لبه‌ی مثبت ({0}R در هر معامله) و {1}% اجراها با سود تمام می‌شوند',

  // ---- fib
  'fib.high_low': 'سقف باید بالاتر از کف باشد.',
  'fib.at': 'قیمت روی بازگشت {0} قرار دارد',
  'fib.at_ote': 'قیمت روی بازگشت {0} قرار دارد - داخل ناحیه‌ی OTE',
  'fib.outside': 'قیمت بیرون از محدوده‌ی نوسان است',

  // ---- pivot
  'pivot.high_low': 'سقف باید بالاتر از کف باشد.',
};

/// Persian texts of the scientific evaluator's `CalcError` messages. The core
/// throws these English sentences (they have no [Msg] key); `{0}` is the name
/// after `Unknown name: `.
const Map<String, String> faCalcErrors = {
  'Empty': 'عبارتی وارد نشده است',
  'Syntax error': 'عبارت درست نوشته نشده است',
  'Undefined': 'تعریف‌نشده',
  'Cannot divide by zero': 'تقسیم بر صفر ممکن نیست',
  'Result too large': 'نتیجه بیش از حد بزرگ است',
  'Unknown name: {0}': 'نام ناشناخته: {0}',
  'Factorial needs a whole number >= 0':
      'فاکتوریل فقط برای عدد صحیح نامنفی تعریف شده است',
  'Invalid power': 'توان نامعتبر است',
  'Invalid input': 'ورودی نامعتبر است',
  'Expression too complex': 'عبارت بیش از حد پیچیده است',
};

/// Persian text of a `CalcError` [message]; an unknown message is returned as
/// it is. The Latin name is wrapped in LRI/PDI.
String renderCalcErrorFa(String message) {
  const unknown = 'Unknown name: ';
  if (message.startsWith(unknown)) {
    final name = message.substring(unknown.length);
    return faCalcErrors['$unknown{0}']!.replaceFirst(
      '{0}',
      '\u2066$name\u2069',
    );
  }
  return faCalcErrors[message] ?? message;
}

final RegExp _rtlLetter = RegExp(
    r'[\u0621-\u064A\u066E-\u06D3\u06D5\u06FA-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFC]');

/// A placeholder with the sign and unit written around it in the template.
final RegExp _slot = RegExp(r'([+-]?)\{(\d+)\}([%xR]?)');

/// Persian text of [m]. Falls back to the English text when a key has no
/// Persian template (the test keeps that from happening).
///
/// A numeric or Latin argument is wrapped in LRI/PDI together with its sign
/// and unit, so `-{0}%` keeps its order in RTL. Persian arguments are not.
String renderMsgFa(Msg m) {
  final t = faMessages[m.key];
  if (t == null) return m.en;
  return t.replaceAllMapped(_slot, (match) {
    final arg = m.args[int.parse(match[2]!)];
    final token = '${match[1]}$arg${match[3]}';
    return _rtlLetter.hasMatch(arg) ? token : '\u2066$token\u2069';
  });
}
