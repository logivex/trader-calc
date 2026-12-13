import 'package:flutter/widgets.dart';
import 'package:trader_core/trader_core.dart';

import 'messages_fa.dart';

/// Brand and product name: Latin script in every language, defined once here.
/// Widgets must read them from here (or from [S]) instead of typing them.
const brandName = 'Logivex';
const productName = 'Trader Calc';
const fullAppName = '$brandName $productName';

/// Upper-case wordmark shown next to the mark.
final brandWordmark = brandName.toUpperCase();

/// Minimal fa/en string table for the skeleton. Replace with ARB + gen-l10n
/// once the copy stabilises (Phase 5). The core's own result strings stay
/// English (they are the golden reference); the UI localises around them.
class S {
  const S(this.locale);

  final Locale locale;

  bool get isFa => locale.languageCode == 'fa';

  String _t(String fa, String en) => isFa ? fa : en;

  /// Text of a core message: Persian template in `fa`, the core's English
  /// reference text otherwise. Digits are not converted here.
  String msg(Msg m) => isFa ? renderMsgFa(m) : m.en;

  /// Text of a scientific calculator error (`CalcError.message` of the core).
  String calcError(String message) =>
      isFa ? renderCalcErrorFa(message) : message;

  /// Text of a result cell: word cells are translated, numbers stay as is.
  String cellText(Cell cell) {
    final m = cell.msg;
    return m == null ? cell.text : msg(m);
  }

  /// Label of row [i]: the dynamic label of [result] if it has one.
  String resultLabel(CalcCells result, int i, String fallback) {
    final m = i < result.labelMsgs.length ? result.labelMsgs[i] : null;
    return m == null ? fallback : msg(m);
  }

  String? verdictText(CalcCells result) {
    final m = result.verdictMsg;
    return m == null ? null : msg(m);
  }

  /// Notice for a validation message or a raised error; null for a result.
  String? noticeText(CalcOutcome outcome) {
    switch (outcome) {
      case final CalcMessage failed:
        final m = failed.msg;
        return m == null ? failed.message : msg(m);
      case CalcRaised():
        return msg(const Msg('page.raised'));
      case CalcCells():
        return null;
    }
  }

  String get appName => fullAppName;

  String groupTitle(String key) => switch (key) {
        'position' => _t('پوزیشن', 'Position'),
        'risk' => _t('ریسک', 'Risk'),
        'plan' => _t('برنامه‌ریزی', 'Planning'),
        'levels' => _t('سطوح قیمتی', 'Price levels'),
        _ => key,
      };

  String get navCalculators => _t('ماشین‌حساب‌ها', 'Calculators');
  String get navScientific => _t('علمی', 'Scientific');
  String get navSimulator => _t('شبیه‌ساز', 'Simulator');
  String get navJournal => _t('ژورنال', 'Journal');
  String get navSettings => _t('تنظیمات', 'Settings');

  // Short labels for the bottom navigation (docs/DESIGN.md section 6).
  String get navShortCalculators => _t('محاسبه', 'Calc');
  String get navShortScientific => _t('علمی', 'Scientific');
  String get navShortSimulator => _t('شبیه‌ساز', 'Simulator');
  String get navShortJournal => _t('ژورنال', 'Journal');
  String get navShortSettings => _t('تنظیمات', 'Settings');
  // Settings screen (docs/DESIGN.md section 6, SettingRow). The two language
  // names are the same in both languages: each shows in its own script.
  String get settingsSubtitle => _t(
      'زبان، ظاهر و مقادیر پیش‌فرض ماشین‌حساب‌ها. تغییرات خودکار ذخیره می‌شوند.',
      'Language, theme and calculator defaults. Changes are saved '
          'automatically.');
  String get settingsLanguage => _t('زبان', 'Language');
  String get settingsLanguageHint =>
      _t('زبان رابط برنامه', 'Language of the interface');
  String get settingsTheme => _t('پوسته', 'Theme');
  String get settingsThemeHint => _t('طرح رنگ برنامه', 'Colour scheme');
  String get themeDark => _t('تیره', 'Dark');
  String get themeLight => _t('روشن', 'Light');
  // Persian digits (docs/DESIGN.md section 4, rule 8): results only.
  String get settingsDigits => _t('ارقام فارسی', 'Persian digits');
  String get settingsDigitsHint => _t(
      'نتیجه‌ها با ارقام فارسی نمایش داده می‌شوند. ورودی‌ها و مقدار کپی‌شده '
          'تغییر نمی‌کنند.',
      'Results are shown with Persian digits. Inputs and copied values stay '
          'unchanged.');
  // Not روشن / خاموش: روشن is already the light theme on the same screen.
  String get digitsOff => _t('غیرفعال', 'Off');
  String get digitsOn => _t('فعال', 'On');
  // Calculator defaults (the Python Settings page, DEFAULTS). Units are
  // symbols (% and x), the same in both languages.
  String get settingsDefaults =>
      _t('مقادیر پیش‌فرض محاسبه‌های جدید', 'Defaults for new calculations');
  String get settingsDefaultsHint => _t(
      'نقطه‌ی شروع محاسبه‌های جدید. مقدار خالی، غیرعدد یا منفی، اهرم کمتر از '
          '1 و نرخ مارجین نگهداری 50 یا بیشتر نادیده گرفته می‌شود و آخرین '
          'مقدار معتبر می‌ماند.',
      'Starting values for new calculations. A blank, non-numeric or negative '
          'value, a leverage below 1 and a maintenance margin of 50 or more '
          'are ignored and the last valid value stays.');
  String get settingsDefaultInvalid => _t('عدد معتبر نیست. مقدار قبلی می‌ماند.',
      'Not a number. The previous value stays.');
  String get defaultFee => _t('کارمزد هر سمت', 'Fee per side');
  String get defaultLev => _t('اهرم', 'Leverage');
  String get defaultRisk => _t('ریسک هر معامله', 'Risk per trade');
  String get defaultMmr => _t('مارجین نگهداری', 'Maintenance margin');
  static const languageNameEn = 'English';
  static const languageNameFa = 'فارسی';

  // Saved inputs and Reset all (Python SettingsPage "Reset all inputs" and
  // App.reset_all, whose confirmation is an inline row here, not a dialog).
  String get settingsInputs =>
      _t('ورودی‌های ماشین‌حساب‌ها', 'Calculator inputs');
  String get settingsInputsHint => _t(
      'در این دستگاه ذخیره می‌شوند و در اجرای بعدی بازیابی می‌شوند.',
      'Saved on this device and restored on the next start.');
  String get resetInputs => _t('بازنشانی ورودی‌ها', 'Reset all inputs');
  String get resetInputsConfirm => _t(
      'ورودی‌های ذخیره‌شده‌ی همه‌ی ماشین‌حساب‌ها پاک شود؟ زبان، پوسته و '
          'مقادیر پیش‌فرض می‌مانند.',
      'Clear the saved inputs of every calculator? Language, theme and '
          'defaults stay.');
  String get resetConfirm => _t('بازنشانی', 'Reset');
  String get cancelLabel => _t('انصراف', 'Cancel');
  String get resetInputsDone =>
      _t('همه‌ی ورودی‌ها بازنشانی شدند', 'All inputs reset');

  // Calculator screen (docs/DESIGN.md sections 6 and 12).
  String get copyResults => _t('کپی نتایج', 'Copy results');
  String get clearInputs => _t('پاک کردن', 'Clear');
  String get copiedLabel => _t('کپی شد', 'Copied');
  String get optionalHint => _t('اختیاری', 'optional');

  /// Loading state of a heavy calculation (docs/DESIGN.md sections 8, 12).
  String get calculating => _t('در حال محاسبه…', 'Calculating…');

  // Charts (docs/DESIGN.md sections 6, 10 and 12; Python `placeholder`,
  // `draw_curve`). Numbers inside Persian text are isolated with LRI / PDI.
  String get chartEmpty => _t('با ورودی‌های معتبر، نمودار نمایش داده می‌شود',
      'Chart appears when inputs are valid');
  String get chartCompTitle => _t('موجودی در هر دوره', 'Balance by period');
  String get chartStart => _t('شروع', 'Start');
  String chartPeriod(int n) => _t('دوره‌ی \u2066$n\u2069', 'Period $n');
  String chartReadout(int n, String value) => _t(
      '${chartPeriod(n)}:  \u2066$value\u2069', '${chartPeriod(n)}:  $value');

  // Risk charts (Python `draw_rr`, `draw_dd`, `draw_liq`). Sentence case, not
  // the Python upper case (docs/DESIGN.md section 11). Glossary: Stop loss,
  // Entry, Target.
  String get chartRrTitle => _t('حد ضرر، ورود و هدف', 'Stop, entry and target');
  String get chartDdTitle =>
      _t('سود لازم بعد از هر دراودان', 'Gain needed after a drawdown');
  String get chartLiqTitle =>
      _t('فاصله‌ی لیکوئید در هر اهرم', 'Liquidation distance by leverage');
  String get chartStop => _t('حد ضرر', 'Stop');
  String get chartEntry => _t('ورود', 'Entry');
  String get chartTarget => _t('هدف', 'Target');
  String get chartYou => _t('شما', 'You');

  /// The `1R` mark inside the risk side of the risk / reward bar.
  String get chartOneR => '1R';

  /// Reward side of the bar: `2.50R` (the number is a core-style text).
  String chartRewardR(String value) => '${value}R';

  // Level charts (Python `draw_fib`, `draw_pivot`). The swing captions reuse
  // the input labels (`fib.in.high`, `fib.in.low`). OTE stays Latin and is
  // isolated in Persian text (docs/DESIGN.md section 10).
  String get chartFibTitle => _t('سطوح فیبوناچی', 'Fibonacci levels');
  String get chartPivotTitle =>
      _t('سطوح حمایت و مقاومت', 'Support and resistance levels');
  String get chartOteZone => _t('ناحیه‌ی \u2066OTE\u2069', 'OTE zone');
  String get chartNow => _t('اکنون', 'Now');

  // Monte Carlo fan chart (Python `draw_fan`). The percentile marks are Latin
  // in both languages; the readout isolates every number in Persian.
  String get chartFanTitle => _t('دامنه‌ی نتایج', 'Range of outcomes');
  String chartPercentile(int p) => 'p$p';
  String chartTrade(int n) => _t('معامله‌ی \u2066$n\u2069', 'Trade $n');
  String chartFanReadout(int n, String median, String low, String high) => _t(
      '${chartTrade(n)}:  میانه \u2066$median\u2069\n'
          '\u20665-95%\u2069:  \u2066$low\u2069 تا \u2066$high\u2069',
      '${chartTrade(n)}:  median $median\n5-95%:  $low  to  $high');

  // Journal stats and equity curve (Python `JournalPage.refresh`,
  // `draw_equity`). Numbers inside Persian text are isolated with LRI / PDI.
  String get journalTitle => _t('ژورنال معاملات', 'Trade journal');
  String get journalSubtitle => _t(
      'معامله‌های بسته‌شده را ثبت کنید. آمار و منحنی سرمایه خودکار ساخته می‌شوند.',
      'Log closed trades. Stats and the equity curve build themselves.');
  String get journalLoadFailed =>
      _t('خواندن ژورنال ممکن نشد.', 'Could not read the journal.');
  String get journalTrades => _t('معامله‌ها', 'Trades');

  /// `Trades - 3W 2L`: the wins and losses are part of the label.
  String journalTradesSplit(int wins, int losses) => _t(
      'معامله‌ها - \u2066$wins\u2069 برد، \u2066$losses\u2069 باخت',
      'Trades - ${wins}W ${losses}L');
  String get journalWinRate => _t('نرخ برد', 'Win rate');
  String get journalNet => _t('سود/زیان خالص', 'Net P&L');
  String get journalProfitFactor => _t('پروفیت فاکتور', 'Profit factor');
  String get journalExpectancy => _t('امید ریاضی', 'Expectancy');
  String get journalAvgR => _t('میانگین R در هر معامله', 'Avg R per trade');
  String get journalExpectancyPerTrade =>
      _t('امید ریاضی در هر معامله', 'Expectancy / trade');
  String get journalMaxDrawdown => _t('دراودان بیشینه', 'Max drawdown');

  /// Profit factor with wins and no losses (Python `inf`).
  String get journalInfinite => _t('بی‌نهایت', 'inf');
  String get chartEquityTitle => _t('منحنی سرمایه', 'Equity curve');
  String get chartEquityEmpty => _t(
      'با ثبت معامله‌ها، منحنی سرمایه نمایش داده می‌شود',
      'Log trades to see your equity curve');

  /// End label under the curve (Python `"{n} trades"`; one trade is singular).
  String chartTradeCount(int n) =>
      _t('\u2066$n\u2069 معامله', n == 1 ? '$n trade' : '$n trades');

  /// Readout of the point after trade [n]; point 0 is the start.
  String chartEquityReadout(int n, String value) => n == 0
      ? chartStart
      : _t(
          '${chartTrade(n)}:  \u2066$value\u2069', '${chartTrade(n)}:  $value');

  // Journal CSV export and import (Python `JournalPage.export`). Column names
  // are those of the file and stay Latin in both languages.
  String get journalExport => _t('خروجی \u2066CSV\u2069', 'Export CSV');
  String get journalImport => _t('ورود از \u2066CSV\u2069', 'Import CSV');
  String get journalNothingToExport =>
      _t('هنوز چیزی برای خروجی گرفتن نیست.', 'Nothing to export yet.');
  String journalExported(int n) => _t('\u2066$n\u2069 معامله ذخیره شد.',
      n == 1 ? 'Exported 1 trade' : 'Exported $n trades');

  /// [reason] is the operating system's own text, when it gave one.
  String journalWriteFailed(String? reason) {
    final base = _t('نوشتن فایل ممکن نشد', 'Could not write file');
    return reason == null ? '$base.' : '$base: \u2066$reason\u2069';
  }

  String get journalFileReadFailed =>
      _t('خواندن فایل ممکن نشد.', 'Could not read the file.');
  String get journalImportSaveFailed => _t(
      'ذخیره‌ی معامله‌ها ممکن نشد. چیزی وارد نشد.',
      'Could not save the trades. Nothing was imported.');
  String journalImported(int n) => n == 0
      ? _t('هیچ معامله‌ای وارد نشد.', 'Nothing was imported.')
      : _t('\u2066$n\u2069 معامله وارد شد.',
          n == 1 ? 'Imported 1 trade.' : 'Imported $n trades.');
  String journalRejected(int n) => _t('\u2066$n\u2069 ردیف رد شد:',
      n == 1 ? '1 row rejected:' : '$n rows rejected:');
  String journalRejectedMore(int n) =>
      _t('و \u2066$n\u2069 ردیف دیگر', 'and $n more');
  String journalRow(int line, String reason) =>
      _t('خط \u2066$line\u2069: $reason', 'Line $line: $reason');
  String get csvNotUtf8 => _t(
      'این فایل متن \u2066UTF-8\u2069 نیست. چیزی وارد نشد.',
      'The file is not UTF-8 text. Nothing was imported.');
  String csvBadHeader(String header) => _t(
      'خط اول باید این باشد: \u2066$header\u2069. چیزی وارد نشد.',
      'The first line must be: $header. Nothing was imported.');
  String get csvNoRows =>
      _t('در فایل معامله‌ای نیست.', 'The file has no trades.');
  String get csvQuoting => _t('علامت نقل‌قول نادرست است.', 'broken quotes.');
  String get csvUnclosed => _t(
      'علامت نقل‌قول بسته نشده است. ادامه‌ی فایل خوانده نشد.',
      'a quote is not closed; the rest of the file was not read.');
  String csvColumnCount(int n) =>
      _t('باید \u2066$n\u2069 ستون داشته باشد.', 'expected $n columns.');
  String get csvDate => _t(
      'تاریخ باید به شکل \u2066YYYY-MM-DD HH:MM\u2069 باشد.',
      'the date must be YYYY-MM-DD HH:MM.');
  String get csvSide => _t(
      'ستون \u2066side\u2069 باید \u2066Long\u2069 یا '
          '\u2066Short\u2069 باشد.',
      'side must be Long or Short.');
  String csvNumberError(String column) => _t(
      'ستون \u2066$column\u2069 عدد معتبر نیست.',
      '$column is not a valid number.');
  String csvNotPositive(String column) => _t(
      'ستون \u2066$column\u2069 باید بیشتر از صفر باشد.',
      '$column must be above zero.');
  String csvNegative(String column) => _t(
      'ستون \u2066$column\u2069 نباید منفی باشد.',
      '$column must not be negative.');
  String csvTooLong(String column) => _t(
      'ستون \u2066$column\u2069 بیش از حد طولانی است.', '$column is too long.');

  // Scientific calculator (Python `CalcPage`; docs/DESIGN.md sections 6, 9, 10
  // and 12). The keys, DEG / RAD / INV and the function names are notation
  // and stay Latin in both languages, so only the words around them are here.
  // Numbers and Latin examples inside Persian text are isolated with LRI / PDI.
  String get sciSubtitle => _t(
      'ماشین‌حساب علمی با پیش‌نمایش زنده، حافظه و تاریخچه. عبارت‌هایی مثل '
          '\u2066200 + 10%\u2069 یا \u20662pi\u2069 را امتحان کنید.',
      'Scientific calculator with live preview, memory and history. '
          'Try 200 + 10% or 2pi.');
  String get sciExpression => _t('عبارت', 'Expression');
  String get sciHistory => _t('تاریخچه', 'History');
  String get sciHistoryHint => _t(
      'روی یک عبارت بزنید تا دوباره بارگذاری شود و روی یک نتیجه بزنید تا '
          'دوباره استفاده شود. با کلیدهای بالا و پایین عبارت‌های قبلی را '
          'بازیابی کنید.',
      'Tap or click an expression to reload it, a result to reuse it. '
          'Up and Down recall earlier ones.');
  String get sciHistoryEmpty => _t(
      'هنوز محاسبه‌ای انجام نشده است. نتیجه‌ها اینجا نمایش داده می‌شوند.',
      'No calculations yet. Results appear here.');
  String get copyResult => _t('کپی نتیجه', 'Copy result');
  String get sciNothingToCopy => _t('چیزی برای کپی نیست', 'Nothing to copy');
  String get sciBackspace => _t('حذف', 'Backspace');
  String get sciEquals => _t('مساوی', 'Equals');

  // Command palette (Python `open_palette`) and the shortcut list.
  String get cmdPalette => _t('فهرست فرمان‌ها', 'Command palette');
  String get paletteHint => _t('پرش به', 'Jump to');
  String cmdGoTo(String name) => _t('رفتن به - $name', 'Go to - $name');
  String cmdTheme(String name) => _t('پوسته - $name', 'Theme - $name');
  String get cmdClear => _t('پاک کردن ابزار فعلی', 'Clear current tool');
  String get cmdCopy => _t('کپی نتیجه‌های فعلی', 'Copy current results');
  String get shortcutsTitle => _t('میانبرهای صفحه‌کلید', 'Keyboard shortcuts');
  String get shortcutCalculators =>
      _t('ده ماشین‌حساب اول فهرست', 'First ten calculators');
  String get shortcutNext => _t('ماشین‌حساب بعدی', 'Next calculator');
  String get shortcutPrevious => _t('ماشین‌حساب قبلی', 'Previous calculator');
  String get shortcutSettings => _t('باز کردن تنظیمات', 'Open Settings');
  String get shortcutTab =>
      _t('جابه‌جایی بین کنترل‌ها', 'Move between controls');
  String get shortcutEnter => _t(
      'ورودی بعدی؛ در بخش علمی: محاسبه', 'Next field; in Scientific: evaluate');
  String get shortcutEsc => _t(
      'بازگرداندن مقدار ورودی؛ بستن فهرست فرمان‌ها؛ در بخش علمی: پاک کردن',
      'Restore the field value; close the palette; in Scientific: clear');
  String get shortcutHistory =>
      _t('در بخش علمی: عبارت‌های قبلی', 'In Scientific: recall history');

  /// Separator of the label list in `page.enter`.
  String get listSeparator => _t('، ', ', ');

  String get notPorted => _t('هسته‌ی این ماشین‌حساب هنوز پورت نشده است.',
      'This calculator core is not ported yet.');

  String calcTitle(String id) => (isFa ? _calcFa : _calcEn)[id] ?? id;

  static const _calcFa = {
    'quick': 'سود و زیان سریع',
    'pnl': 'سود/زیان فیوچرز',
    'size': 'حجم پوزیشن',
    'rr': 'ریسک به ریوارد',
    'scale': 'خروج پله‌ای',
    'dca': 'میانگین‌گیری (DCA)',
    'liq': 'قیمت لیکوئید',
    'fund': 'هزینه‌ی فاندینگ',
    'comp': 'سود مرکب',
    'dd': 'ریکاوری دراودان',
    'kelly': 'کلی و لبه‌ی آماری',
    'fib': 'فیبوناچی',
    'pivot': 'پیوت پوینت',
    'mc': 'مونت‌کارلو',
  };

  static const _calcEn = {
    'quick': 'Quick P/L',
    'pnl': 'Futures PnL',
    'size': 'Position size',
    'rr': 'Risk / Reward',
    'scale': 'Scale-out plan',
    'dca': 'Average entry (DCA)',
    'liq': 'Liquidation price',
    'fund': 'Funding cost',
    'comp': 'Compounding',
    'dd': 'Drawdown recovery',
    'kelly': 'Kelly & edge',
    'fib': 'Fibonacci',
    'pivot': 'Pivot points',
    'mc': 'Monte Carlo',
  };
}
