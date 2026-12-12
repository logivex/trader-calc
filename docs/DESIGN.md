# Logivex Trader Calc — Design direction v1

Spec language is English (it feeds coding sessions).

## 1. Direction

**Ledger at terminal density.** A typographic instrument: one column of inputs, one column of results, ruled by hairlines, no boxes. One hero figure per result. Colour is text colour only and only where it means something. Density comes from small rows (28 px), 13 px text and a third column (price ladder or chart) on wide windows, not from decoration.

Why: the user plans a trade calmly and checks exact numbers (precision over friendliness); Persian must be as good as English (rules out a monospace terminal look); coding sessions cannot see the screen (rules out custom-painted gauges everywhere); and it keeps the restrained, typographic character of the Logivex design.

## 2. Core principles

1. Exactness first: units visible, signs explicit, numbers never truncated, never stale.
2. Nothing is decorative: no icons, no fills, no shadows, no chips.
3. Colour is a budget: text colour only, max 4 toned cells plus the verdict per screen.
4. Same rules in English/LTR and Persian/RTL; one token set for dark (default) and light.
5. Every value comes from tokens; no literal colours, sizes or strings inside widgets.

## 3. Tokens

### 3.1 Colour (`app/lib/theme/tokens.dart`, `TraderColors`)

| token | dark | light | use |
| --- | --- | --- | --- |
| bg | #0F1114 | #F4F2EC | app background |
| surface | #15181C | #FBFAF7 | rail, index column |
| surfaceHigh | #1C2025 | #EAE7DF | focused row, palette, menus |
| outline | #2A2F36 | #D8D4C8 | all hairlines |
| text | #E8E6E1 | #17181A | figures and labels |
| textDim | #8B9099 | #65686F | captions, units, labels |
| accent | #E8E4D8 | #17181A | hero figure, selection, focus |
| pos | #4FBF8F | #0B7752 | profit, safe |
| neg | #E5667A | #C12F44 | loss, danger |
| warn | #D9A441 | #8E5E15 | caution, input problems |

Hover on any row: text at 4% alpha. Contrast: textDim, pos, neg, warn are at least 4.5:1 on bg and surfaceHigh in both themes (checked by `app/test/theme_test.dart`; light pos on surfaceHigh is the tightest at 4.50). No pure #000 or #FFF anywhere. Red and green are never the only carrier of meaning.

### 3.2 Type

- Latin: **Inter**. Persian: **Vazirmatn**. Fallback chain: Inter, Vazirmatn, system.
- Figures are always set in **Inter** with tabular figures and slashed zero (FontFeature.tabularFigures + FontFeature.slashedZero), also inside the Persian UI. `numberStyle` names Inter explicitly (not as a fallback), so figures never inherit Vazirmatn.
- Two weights in the UI: 400 and 500. The wordmark uses Inter 600, not Bold (saves one font file).

| style | size / weight | use |
| --- | --- | --- |
| display | 28 / 500 (24 on touch or workspace under 640) | the hero figure |
| title | 18 / 500 | screen title |
| body | 13 / 400 | labels, values, nav |
| caption | 12 / 400, textDim | sub-titles, units, notices, group labels |
| wordmark | Inter 13 / 600, +2.6 spacing, upper case | LOGIVEX only |

Minimum size 12 px. No upper case and no letter-spacing anywhere except the wordmark. Persian text runs 1 px larger than the table (14 body, 13 caption) \[Likely; verify in screenshots\]. Line height 1.4 Latin, 1.7 for wrapping Persian body and caption text; rows have fixed height. The styles live in `TraderType` (`app/lib/theme/typography.dart`) and depend on the locale.

### 3.3 Space, density, shape, motion

- 4 px grid. Keep Gap.xs 4, sm 8, md 16, lg 24, xl 40; add Gap.xxs 2 and Gap.mid 12.
- Row height: 28 (pointer devices), 40 (touch devices, Android). Rail item 32, bottom nav 48.
- Radius: Radii.sm = 2 for buttons, segmented text, palette, menus. Everything else 0. There is no Radii.card or Radii.field.
- Border: 1 px outline hairlines only. A panel never has a border plus bordered rows; panes are separated by one inline-end hairline.
- Elevation: none. Palette and menus use surfaceHigh plus a 1 px outline, no shadow.
- Motion: hover and focus colour 120 ms ease-out; screen changes 150 to 250 ms fade only (no slide, scale or bounce). **Numbers never animate.** Respect reduced-motion.

### 3.4 Brand

- **Logivex** wordmark: Inter SemiBold (600), 13 px, +2.6 letter-spacing, upper case, next to the mark (an "L" with a rising price line, `shell/brand.dart`). The lockup stays left-to-right in RTL. Replace the painted mark with your own logo file when you have one.
- Window / app title: "Logivex Trader Calc".
- The brand name is Latin in both languages and is defined once in `app/lib/l10n/strings.dart`.

## 4. Number display

1. The core text is never altered. For layout only, the UI splits it into sign, integer part (digits and commas), optional decimal part, and suffix (for example %, x, R). Anything that does not fit (words, a bare -, nan, inf, exponent forms like 1e+06) renders as plain right-aligned text.
2. Alignment: the value column is right-aligned; the integer part ends on the decimal point; the fraction slot is as wide as the longest fraction among numeric cells in the same pane (cap 8); the suffix slot is 2 characters wide, textDim. Core strips trailing zeros, so plain right-alignment would misalign the points.
3. Minus: a leading - before a digit is displayed as the true minus U+2212. A + from the core is kept. Zero has no sign.
4. Never truncate or ellipsize a number. If a row is tight, the label wraps (max 2 lines, then ellipsis); the hero scales down to a minimum of 20 px.
5. Hero: exactly one per calculator (none for fib), the core cell at a fixed 0-based index, shown above the rows with its label as a caption: quick 0, pnl 5, size 2, rr 0, scale 5, dca 0, liq 0, fund 2, comp 0, dd 1, kelly 5, pivot 6, mc 0. fib has no hero; its price ladder is the main figure.
6. Copy: click a value to copy the core text (Western digits, original separators, hyphen-minus). A 1 px accent underline appears under that value for 600 ms; no toast. Copy results puts Label, tab, Value on each line.
7. Input echo: a field shows exactly what was typed; no formatting while typing. If the text is not a plain number (k/m/b suffix, %, thousands separators, Persian digits), show the parsed value, via core parseNumber, dim at the value's inline-start as = 10,000.
8. Persian digits (Settings, off by default): render-only mapping of 0-9, comma, point and % to the Persian forms, applied to results only; the text inside input fields is never changed (a field shows exactly what was typed). The parser already accepts both; copying always gives Western digits. Forms: ٬ U+066C, ٫ U+066B, ٪ U+066A. In a sentence (verdict, word cell, label) a comma or point is mapped only between two digits and a percent sign only after a digit. The setting does not depend on the language. Journal dates: in Persian the day is Jalali (`yyyy/MM/dd HH:mm`, `MM/dd` in a list row, like Python's `ts[5:10]`), in English Gregorian; stored and exported dates are always Gregorian `yyyy-MM-dd HH:mm`.

## 5. Colour meaning

- **C1.** Colour appears only as text colour in: the verdict line; the hero when its tone is not neu; cells on the calculator's emphasis list; chart marks that mean profit, loss or danger.
- **C2.** Each calculator gets an emphasis list (cell indexes), decided in the calculator-screens phase. Default: empty, all neutral. Include only cells whose tone changes with the inputs or that state a verdict (Net P&L, ROE, Liquidation check, expectancy, Unrealized P&L). Exclude cells whose tone is constant in the core: Risk amount is always warn, Liquidation price always neg, Target at 2R always pos. Painting them 1:1 would make the screen permanently amber, red and green. The core's output is not changed.
- **C3.** Colour is never alone: signed numbers carry + or −; states carry words (Safe, Liq. before stop!).
- **C4.** pos = profit or safe; neg = loss or danger; warn = caution and **all input problems**; acc = emphasis and selection. Long and Short are neutral.
- **C5.** Light theme follows the same rules with the light tokens.

## 6. Components

| component | anatomy and rules |
| --- | --- |
| NumberField | A ruled row, not a box. Label at inline-start (body, textDim), value at inline-end (body), unit in the 2-character dim suffix slot. Optional fields show a dim placeholder 'optional'. Defaults from Settings are pre-filled as real values. Hover: row hover tint. Focus: row fill surfaceHigh and the hairline becomes a 1 px accent line; the text is selected. Invalid (after blur or Enter): 1 px warn line plus a caption under the row. The whole row is the tap target. No required asterisks. |
| SegmentedChoice | Text options separated by a dim slash (Long / Short; Classic / Fibonacci / Camarilla / Woodie). Selected: accent text plus a 1 px accent underline; others textDim. Arrow keys move, Space or Enter selects. No fill, no pill. |
| ResultRow | Label (textDim, wraps to 2 lines) at inline-start, value at inline-end, bottom hairline, row height. Click copies the value. |
| HeroFigure | Caption label above, display-size figure below, tone colour per C1. Keeps its height when empty so the layout does not jump. |
| VerdictLine | One text line under the results, tone colour, no icon, no background. Always localised from verdictMsg. |
| Notice | One caption line (warn) above the results for validation messages, missing inputs and raised errors. No box, no icon. |
| CalcLayout | Header: title (18/500) and the one-sentence sub-title as caption; Copy results and Clear as text buttons at inline-end. Panes: inputs, results, chart. See section 7. |
| IndexColumn / IndexRow | The numbered calculator list: index caption (01, 02 ...) plus title, grouped by question with a caption group label, hairlines between rows. Selected: accent text plus a 2 px accent rule at inline-start. No status dots. |
| NavRail | 176 px wide from 840 px. Brand lockup on top, then five text items (Calculators, Scientific, Simulator, Journal, Settings; Settings pinned to the bottom). Selected: accent text plus a 2 px accent rule at inline-start. No icons. |
| BottomNav | Below 840 px. Text only, 12 px, 48 px high, selected: accent text plus a 2 px top rule. Short labels (en: Calc, Scientific, Simulator, Journal, Settings; fa: محاسبه، علمی، شبیه‌ساز، ژورنال، تنظیمات). Android is secondary, so this is provisional. |
| DataTable | Caption header with a hairline below, rows at row height, numeric columns aligned by the section 4 rules, click a header to sort (functional glyph only), no zebra, no row boxes, hover tint. |
| ChartFrame | No box. Caption title; plot with outline hairline axes and 50% outline gridlines; tick labels 12 px tabular; primary series accent 1.5 px; pos and neg only where a mark means profit or loss; direct labels, no legend boxes; crosshair readout on hover. Empty: the frame stays, caption says the chart appears with valid inputs. |
| SettingRow | Label and caption description at inline-start, control at inline-end, hairline between rows. Controls: SegmentedChoice or NumberField. Changes apply immediately and are saved; no Save button. The language row shows both names in their own script. |
| TextButton | Body text, 1 px outline, radius 2, row height, 12 px side padding; hover surfaceHigh. At most one filled (accent fill) button per screen. Never disabled: it stays enabled and explains on use. |
| CommandPalette | 480 px overlay, text field plus list rows at row height, surfaceHigh with 1 px outline, shortcut hints dim at inline-end. |

## 7. Layout and wide screens

- Window width at least 1100: rail (176) plus IndexColumn (232) plus workspace. 840 to 1099: rail plus workspace; the index is a page reached by the text link ‹ Calculators or by the palette. Below 840: BottomNav and one stacked screen.
- Workspace width at least 1000: three columns (inputs 320, results 380, chart or price ladder 300 and up). 640 to 999: two columns with the chart under the results. Below 640: one column in the order inputs, results, chart.
- The workspace is left-aligned at inline-start with a maximum width of 1120; spare width stays empty background. Nothing stretches. Gutter 32, outer padding 24, vertical rhythm in multiples of 4.
- Pane headers share one height so baselines line up across panes.
- Mirrors fully in RTL (section 10).

## 8. States

| state | trigger | rendering |
| --- | --- | --- |
| Empty | required fields blank | values show an em dash, the hero shows an em dash in textDim, Notice from page.enter lists the missing labels. No error styling. |
| Typing | a value fails to parse while its field is focused | no error styling yet; results show an em dash. |
| Invalid number | parse fails after blur or Enter | warn line under the field plus a caption (page.invalid); results show an em dash. |
| Validation message | core returns CalcMessage | Notice with the localised message (warn); results show an em dash. |
| Raised | core returns CalcRaised | Notice from page.raised; results show an em dash. |
| Result | core returns CalcCells | hero, rows, verdict. |
| Not applicable | a cell whose core text is a bare - | an en dash in textDim. |
| Loading | Monte Carlo or any run over 150 ms | results and chart show em dashes; a 1 px indeterminate accent line under the pane header; caption 'Calculating…'. Compute off the UI thread. |
| Copied | a value or Copy results is clicked | see section 4 point 6 |

Rules: **stale numbers are never shown** (a changed input that makes the result invalid blanks it); there are no disabled controls; an empty journal shows one line and one text button, no illustration. The UI never shows a verified or ready badge.

## 9. Keyboard

Mod means Cmd on macOS and Ctrl elsewhere. Behaviour is ported from the Python reference unless noted.

| key | action |
| --- | --- |
| Tab, Shift+Tab | inputs, then segmented choices, then results actions; reading order mirrors in RTL |
| Enter | next field; on the last field stay and select all |
| focus | selects all text in the field |
| Esc | in a field: restore the value it had on focus; in the palette: close |
| Mod+P (alias Mod+K) | command palette: every calculator, section and action |
| Mod+1 to Mod+9, Mod+0 | first ten calculators in index order |
| Ctrl+Tab, Ctrl+Shift+Tab, Mod+\], Mod+\[ | next and previous calculator |
| Mod+L | clear the current calculator |
| Mod+Shift+C | copy results |
| Mod+, | Settings |
| Up, Down | scientific calculator only: history recall; Enter evaluates there (it has no live result) |

Shortcuts are shown in tooltips and palette rows, and listed in Settings. Focus is always visible: fields get the accent line; other controls a 1 px accent outline with 2 px offset. On Android, number fields use the decimal and signed keyboard with a Next action.

## 10. RTL and Persian rules

1. English LTR is the default. Persian switches the whole Directionality. Use start and end (EdgeInsetsDirectional, AlignmentDirectional), never left and right.
2. Mirrors: rail, pane order, segmented order, back chevrons, selection rules. Does **not** mirror: chart time and price axes (always left to right), the brand mark, the inside of a number, suffix order (the % and x stay after the number), + and −.
3. Every numeric or Latin argument inserted into Persian text is wrapped in LRI and PDI (U+2066 and U+2069), including such {0} arguments of messages\_fa. Persian text arguments (for example the label list of page.enter) are not wrapped.
4. No letter-spacing, upper case or italics on Persian.
5. Labels and figures in one row align on the alphabetic baseline, not by centring, because Vazirmatn has tall metrics.
6. Correct ZWNJ (می‌شود، ماشین‌حساب‌ها) and Persian punctuation (، ؛ ؟ and «»).
7. One digit style for all results (the setting is global); input fields show exactly what was typed.
8. Language switch is immediate, needs no restart, and is persisted. **English is the default on first run, regardless of the system language.**
9. Every user-visible string is in the l10n layer in both languages. Tests: no missing keys, and layout tests with long Persian strings at 360, 840 and 1280 px.
10. Glossary (one source of truth): Long لانگ، Short شورت، Leverage اهرم، Margin مارجین، Liquidation لیکوئید، Stop loss حد ضرر، Entry ورود، Target هدف، Position size حجم پوزیشن، Funding فاندینگ، Drawdown دراودان.

## 11. Banned list

- Gradients, glow, shadows (except the palette and menu outline), blur, radii above 4, boxes inside boxes, filled chips and badges, status dots.
- Any icon, emoji or illustration. Allowed functional glyphs only: ‹ › ↑ ↓ × + −.
- Material defaults visible on screen: Card, ElevatedButton, FilledButton, Chip, ListTile, FloatingActionButton, SnackBar, AlertDialog, the default NavigationRail and NavigationBar indicators, the default TextField decoration, Switch and Checkbox. No ColorScheme.fromSeed, no Colors.\* and no Icons.\* in widgets.
- A Calculate button; any disabled control; any animation of numbers.
- Colour on cells outside the emphasis list; colour as the only signal; pos or neg used for input problems.
- Stale numbers; any verified, ready or tested badge; the 'LOGIVEX · TRADER CALC' eyebrow and the 'X of 13 ready' line on the home screen.
- Hard-coded text, colours, sizes or font families inside widgets.
- Chatty copy: please, oops, successfully, welcome, great, exclamation marks, marketing sub-titles.
- Centred hero layouts, stretched phone layouts on desktop, upper case labels, letter-spacing on Persian.

## 12. Tone of voice

**English.** Sentence case. Labels are noun phrases without final punctuation (Account balance). Messages say what is wrong and what to do, in one line. Units always visible, signs explicit. Plain present tense. Sub-titles are one factual sentence (the reference already has them).

**Persian.** Neutral-formal and brief: the imperative form (وارد کنید), no «لطفاً», no exclamation, no colloquial contractions. Loanwords follow the glossary. messages\_fa.dart is a first draft and needs native review by the owner before release.

| purpose | English | Persian |
| --- | --- | --- |
| label | Account balance | موجودی حساب |
| missing inputs | Enter: Account balance, Entry price | وارد کنید: موجودی حساب، قیمت ورود |
| optional placeholder | optional | اختیاری |
| copied | Copied | کپی شد |
| loading | Calculating… | در حال محاسبه… |
| clear | Clear | پاک کردن |
| copy results | Copy results | کپی نتایج |
| chart empty | Chart appears when inputs are valid | با ورودی‌های معتبر، نمودار نمایش داده می‌شود |
| language row | Language | زبان |

Core messages keep their existing keys (page.invalid, page.enter, page.raised and the per-calculator ones).

## 13. References, risks and checks

Reference anchors, to look at and not to copy \[Likely, from memory; the owner should open them\]: Linear (hairline lists, keyboard-first density); Stripe Dashboard tables (right-aligned tabular figures); hledger and ledger-cli reports (decimal-aligned columns as pure typography); Bloomberg Terminal (a density ceiling only, not a style); the Vazirmatn specimen page (check digits and weights). The owner collects 3 to 5 screenshots of what they like in these before the first screenshot review.

| where it can go wrong | how we check |
| --- | --- |
| Looks plain or unfinished; all the quality sits in details | review checklist D on real screenshots, side by side with the anchors |
| Fonts silently missing, system font shows | pubspec declares them; a test asserts the font assets exist; screenshot shows the slashed zero |
| Persian label and Latin figure misaligned or mis-sized in one row | fa screenshots at 3 widths with long labels |
| Emphasis lists wrong for a calculator | review each calculator's cells with the owner |
| Result flickers while typing | type 1, 10, 10k and compare to the Typing state |
| Decimal alignment breaks on exotic strings | widget tests on golden cell strings (nan, inf, 1e+06, -, words) |
| Rows too tight on touch | touch density 40 px on Android; test on a device |
| Dim text too faint | verify contrast with a tool, not by eye |
| Overflow in Persian at small widths | layout tests at 360 and 840 px |

## 14. Font files

The five font files and both OFL texts are committed in `app/assets/fonts` and declared in `app/pubspec.yaml` (Inter 400, 500, 600; Vazirmatn 400, 500); see `app/assets/fonts/README.md`. Checked on the committed files with fontTools (phase 43): Vazirmatn's Persian digits U+06F0-06F9 are proportional by default (advances 591 to 1349 of 2048 units, Regular), but its `tnum` feature maps all ten to one advance (1349 Regular, 1371 Medium). `numberStyle` already requests `FontFeature.tabularFigures`, which reaches the Vazirmatn fallback, so Persian digits line up in columns. The separators U+066B, U+066C and U+066A have no tabular form (one advance each) and the suffix slot is sized for them. Not yet seen on a screen: owner to confirm in screenshots.
