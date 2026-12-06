# Trader Calc — AI Porting Guide

> Handoff document for an AI coding agent. Read it **completely** before changing anything.
> Drop it in the repo root (e.g. as `AGENTS.md` / `CLAUDE.md`) or in `docs/`.

---

## 0. Mission

Finish **Trader Calc**: a cross-platform (Windows · macOS · Linux · Android) trader's calculator with
Persian (RTL) and English UI. This repository is a **skeleton**: every function in `packages/core` throws
`UnimplementedError`, and the Flutter shell shows the calculator list but the rows do nothing.

A complete, working **Python/Tkinter implementation already exists**: `reference/trader_calc.py`
(2,531 lines, single file). Your job is to **port it faithfully to Dart/Flutter**.

* The Python code is the **behavioural specification** (formulas, validation order, messages, UX rules).
* `golden/*.json` are **frozen test vectors** generated from it. A function is "done" only when its golden
  tests pass on Linux, Windows and macOS (CI matrix already exists).
* The Python **look** (3 colour themes, gradient headers, Tk widgets) is *not* a spec. Visual design is
  `docs/DESIGN.md` (Logivex: restrained, typographic, colour only where it means something).

What the finished product contains (all of it exists in the Python app):

| Area | Python source (line ≈) | Target in this repo |
|---|---|---|
| Number parsing, formatting | `parse` 158, `money…ax` 175–205 | `packages/core/src/numparse.dart`, `format.dart` |
| Scientific expression engine | 891–1109 | `packages/core/src/expression.dart` |
| MT19937 + Monte Carlo + stats | `mc_run` 239, `pctl` 217, `p_streak` 227, `journal_stats` 279 | `mt19937.dart`, `stats.dart` |
| 13 calculators + Monte Carlo calc | `c_quick` 309 … `c_pivot` 661, `c_mc` 596 | `packages/core/src/calculators/*.dart` |
| Calculator screens, 8 charts | `PAGES` 1137, `Page` 1393, `draw_*` 719–890 | `app/lib/features/calculators/` |
| Scientific calculator screen | `CalcPage` 1617 | `app/lib/features/scientific/` |
| Trade journal | `JournalPage` 1919 | `app/lib/features/journal/` |
| Settings & persistence | `SettingsPage` 2155, `Store` 120 | `app/lib/features/settings/` |

---

## 1. Source-of-truth order

When two sources disagree, the **lower number wins**:

1. `golden/*.json` — frozen, absolute authority. Never edit them (see §3).
2. `reference/trader_calc.py` — for everything golden does not exercise (≈5 % of the logic; see Appendix E).
3. `docs/ARCHITECTURE.md`, `docs/DESIGN.md`, `docs/ROADMAP.md`, `CONTRIBUTING.md` — architecture, visuals, workflow.
4. This guide.

If golden and Python disagree in a way not listed in §2, **stop and ask the human** — do not pick a side.

---

## 2. What has already been verified (facts, not assumptions)

The reference was imported headless (Tkinter stubbed, CPython 3.12.3) and run against every golden file:

| Golden file | Cases | Result |
|---|---|---|
| `calculators.json` (13 calculators, main + `alt` with `mmr = 1.25`) | 585 | **585 match**, byte-exact strings |
| `expression.json` (value + `fmt` + `raw`, or error text) | 90 | 90 match |
| `stats.json` (`pctl`, `p_streak`, `trade_result`, `journal_stats`) | 103 | 103 match |
| `mc.json` (`rng` stream, `mc_run`) / `mc_full.json` | 7 + 5 / 5 | all match — the RNG is Python's `random.Random(seed).random()` |
| `parse.json` | 38 | **35 match, 3 differ** (below) |

**The 3 `parse` differences.** The golden generator used a slightly newer `parse()` than the file you were given:

| golden # | input | golden says | reference says |
|---|---|---|---|
| 18 | `"−5"` (U+2212 minus) | `-5.0` | error |
| 19 | `"–5"` (U+2013 en dash) | `-5.0` | error |
| 21 | `"1\u00a0000"` (no-break space) | `1000.0` | error |

Fix = two lines at the top of `parse()` (already part of Step 0 below). With them the reference matches
**38/38**. Golden wins; the Dart port must implement the *patched* behaviour.

**Coverage.** The golden vectors execute 497 of 522 core-logic statements (95.2 %). The ~5 % they miss are
validation messages and error branches (Appendix E). Those branches are still part of the spec — you must port
them, and Step 0 gives you a way to test them (differential fuzzing against the reference).

---

## 3. Ground rules

1. **Never edit `golden/*.json`.** Extra vectors go in a *new* folder `golden/extra/` (Step 0).
2. **Core is pure**: `packages/core` has no Flutter, no I/O, no global state, **no runtime dependencies**.
   Python's global `SET` becomes the `Settings` argument.
3. **Do not use** `intl`, `toStringAsFixed`, `toStringAsPrecision`, `double.round()` anywhere in core output
   paths. Python formatting/rounding is reproduced with exact `BigInt` arithmetic (WP1).
4. **Port line by line.** Keep the Python branch order, the validation order and the exact message strings.
   Do not "simplify", "fix" or reorder — the goldens encode quirks (§7).
5. **One module per PR.** Before pushing: `cd packages/core && dart format . && dart analyze --fatal-infos && dart test`.
   PR titles follow Conventional Commits (`feat(core): port numparse`). Never push to `main`.
6. Un-ported modules are auto-skipped by the test harness (`isPorted`); registering a calculator in the
   `calculators` map switches its tests on. A PR is done when its tests are **green, not skipped**.
7. **Core outputs English reference strings.** Localisation happens in the app layer (WP7). Do not put Persian
   into `packages/core`.
8. Do not add features that are not in the Python app or the repo docs without asking the human.

---

## 4. Step 0 — reference + differential tooling (one PR: `chore: add python reference and differential tooling`)

**4.1 Add the reference.** Create `reference/trader_calc.py` (copy of the Python file) and apply this patch at the
top of `parse()`, directly after the docstring:

```python
    s = s.translate({0x2212: "-", 0x2013: "-"})  # PATCH: unicode minus / en dash (golden parse.json #18, #19)
    s = re.sub(r"\s+", "", s)  # PATCH: any whitespace incl. NBSP (golden parse.json #21)
```

Add `reference/README.md`: "read-only behavioural reference; not shipped; the only edit is the marked PATCH".
(If the human does not want the Python file committed, add `reference/` to `.gitignore` and keep it local — the
extra vectors you generate below are what get committed.)

**4.2 Add `tools/reference_harness.py`** — code in Appendix D (tested; prints 10 lines of `OK`). It imports the
Tk app headless and re-verifies all golden files. Optionally add a CI job on `ubuntu-latest` that runs
`python3 tools/reference_harness.py` so reference and golden can never drift apart.

**4.3 Write `tools/gen_extra_golden.py`** (uses `reference_harness.py`; run once; commit the output; it is then
frozen exactly like the originals). It must write to `golden/extra/`, using the *same JSON shapes* as the
originals so the existing test code can load them with a different file name:

| file | content |
|---|---|
| `calculators_extra.json` | per calculator ≥ 250 cases: every branch in Appendix E, random inputs, and boundary values (`0`, `-0.0`, `1e-9`, `0.5`, `1`, `99.99`, `1e6`, `1e12`, `1e300`, negatives, `null`). Record Python exceptions as `{"raised": "ZeroDivisionError"}`. Both `mmr = 0.5` and `1.25`. |
| `expression_extra.json` | hand-written nasty list (`0^-1`, `(-8)^(1/3)`, `sqrt(-1)`, `ln(0)`, `asin(2)`, `exp(1000)`, `7 mod -3`, `log(1000)`, `floor(log(1000))`, `tan(90)`, `1000!`, `sin 30 + 1`, `2(3)`, `5%`, `200+10%*2`, unbalanced parens, Persian digits, 200-deep nesting) plus a grammar-based random set. Same fields as `expression.json`. |
| `parse_extra.json` | random junk + valid shapes (Persian/Arabic digits, `k/m/b`, `%`, `$`, exponent, odd whitespace). |
| `format_extra.json` | ≥ 5 000 `{fn: "fixed"\|"g", x, decimals\|significant, grouping, plus, out}` rows: exact ties (`k/8`, `k/16`), `-0.0`, tiny, huge (`1e300`), `inf/nan` (tagged), every `decimals` 0–8 and `significant` 1–17. |
| `mc_extra.json` | seeds `0, 1, 2^31, 2^32−1, 2^32, 2^53, 1e15, 1e20`; `n` where `round(i*n/k)` hits exact `.5` ties (e.g. `n = 90`); `sims` small. |

Rules for the generator: deterministic (`random.Random(12345)`), keep each file < 1 MB, encode `NaN/Infinity/-Infinity`
as the JSON **strings** `"NaN"`, `"Infinity"`, `"-Infinity"` (Dart's `jsonDecode` cannot read bare `NaN`), convert tuples to lists and
int dict keys to strings (use `jn()` from the harness), and put the CPython version in a `_meta` entry.
Update `golden/README.md` with a short `extra/` paragraph. Then extend the Dart tests to load the extras
(reuse `goldenDiff` / `expectGolden` unchanged).

From here on, **"golden green" means originals + extras**.

---

## 5. Work packages — core (`packages/core`)

Order matters: each package depends on the previous ones. Suggested order of PRs is in §10.

### WP1 — `format.dart` (riskiest; do it first)

Implement the three stubs **and** the small helpers the calculators use everywhere (Python names in brackets):

| Dart | Python | Meaning |
|---|---|---|
| `fmtFixed(x, d, {grouping, showPlus})` | `f"{x:,.{d}f}"`, `:+,.{d}f`, `:.{d}f` | fixed, optional `,` grouping and `+` sign |
| `fmtG(x, {significant})` | `f"{x:g}"`, `:.12g`, `:.15g`, `:.3g` | general format |
| `pyRound(x)` | `round(x)` | banker's rounding |
| `fmtMoney` `[money]` | `{x:,.2f}` | |
| `fmtSMoney` `[smoney]` | `{x:+,.2f}` | |
| `fmtPct` `[pct]` | `{x:+,.2f}%` | |
| `fmtNum` `[num]` | see below | adaptive precision, trailing zeros stripped |
| `fmtAxis` `[ax]` | see below | compact chart-axis label |
| `fmtDefault` `[dflt]` | `{x:g}` | used for settings defaults |
| `toneOf` `[tone]` | `pos` if x>0, `neg` if x<0, else `neu` (NaN → `neu`; `-0.0` → `neu`) | |

`num(x)`: `a = abs(x)`; `s = "{x:,.2f}" if a >= 1000 else "{x:,.4f}" if a >= 1 else "{x:.8f}"`; **if `.` in `s`**:
`s.rstrip("0").rstrip(".")`. It is string surgery, not numeric rounding: `num(100.0) == "100"`,
`num(0.5) == "0.5"`, `num(1234.5) == "1,234.5"`, `num(-1e-9) == "-0"`.

`ax(x)`: `a>=1e9 → f"{x/1e9:.3g}B"`, `>=1e6 → M`, `>=1e4 → f"{x/1e3:.3g}K"`, else `num(x)`. (No golden covers `ax`/`dflt` — use `format_extra.json`.)

**Algorithm (exact, no `toStringAsFixed`).** Decompose the double into `m · 2^e` (`m` = 53-bit integer as `BigInt`).
* *Fixed*: `N = roundHalfEven(m · 2^e · 10^d)` using only `BigInt` (if `e < 0`: `q, r = divmod(m·10^d, 2^−e)`, round up when `2r > 2^−e`,
  to even when `2r == 2^−e`). Format `N` with the decimal point inserted `d` digits from the right; group the integer part by 3 with `,`.
  Sign comes from the sign **bit** — `-0.0` and `-0.001` at 2 decimals both print `-0.00`.
* *General (`g`)*: precision `P` (`0 → 1`); round to `P` significant digits the same way (rounding may bump the exponent:
  `9.9999995` at P=7 → `10.00000` → exponent 1); exponent `X`; use scientific if `X < -4 or X >= P`; else fixed with `P-1-X` decimals;
  strip trailing zeros and a trailing `.`; scientific form is `d.ddde±XX` with **at least two exponent digits** (`1e-07`, `1.23457e+08`, `1e+06`).
* Non-finite: `nan`, `inf`, `-inf` (with `showPlus`: `+inf`). They can appear if a user types huge numbers (`1e308 * 10`), and Python prints them.
* `pyRound`: ties to even (`2.5 → 2`, `3.5 → 4`, `-2.5 → -2`, `0.5 → 0`). Dart's `round()` is wrong.

DoD: `format_test.dart` + `format_extra.json` green on all 3 OSes.

### WP2 — `numparse.dart`

`double? parseNumber(String)` — blank → `null`; junk → `FormatException`. Exact algorithm of the (patched) Python `parse`:

1. `translate` U+2212 and U+2013 → `-`; remove **all** Unicode whitespace.
2. `strip()`; remove `,` and `٬`; `٫` → `.`; remove `%`, `٪`, `$`. (Commas are *always* thousands separators:
   `"0,5" → 5`, `"1.234,5" → 1.2345`, `"1,,2" → 12`. Golden cases #22–#34 enshrine this. Do not "fix".)
3. empty → `null` (so `"٪"` and `"$"` → `null`).
4. If `len > 1` and the last char (case-insensitive) is `k`/`m`/`b` → multiplier `1e3/1e6/1e9`, drop it. (`"k"` alone → error; `"12kk"` → error.)
5. `fullmatch` of `[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?` where **`\d` means any Unicode decimal digit** → else error.
6. `value = double(s) * mult`; non-finite (`1e999`) → error.

Dart trap: Python's `\d` and `float()` accept Persian/Arabic-Indic digits natively; Dart does not. Map U+06F0–06F9 and U+0660–0669
(and ideally every Unicode `Nd` via `RegExp(r'\p{Nd}', unicode: true)`) to ASCII *before* matching. Verify with a test that
`double.parse("5.")` and `double.parse(".5")` behave like Python's `float` (they should; assert it).

### WP3 — `expression.dart` (+ `fmtCalc`, `rawCalc`)

Port `tokenize`, `_Parser` (recursive descent) and `calc_eval` **structurally 1:1** (same method names, same precedence flow).
The stub's doc-comment lists 7 error messages; the full set is 10: `Empty`, `Syntax error`, `Undefined`,
`Cannot divide by zero`, `Result too large`, `Unknown name: <x>`, `Factorial needs a whole number >= 0`,
**`Invalid power`, `Invalid input`, `Expression too complex`**.

Tokenizer: normalise in this order — `**→^`, `×→*`, `÷→/`, `−`(U+2212)`→-`, `–`(U+2013)`→-`, `π→" pi "`, `√→" sqrt "`,
remove `,` and `٬`, `٫→.`, `٪→%`, `strip`. Then regex `\s*(?:(NUMBER)|([A-Za-z_]+)|(\S))` with NUMBER =
`\d+\.?\d*(?:[eE][+-]?\d+)?|\.\d+(?:[eE][+-]?\d+)?` (Unicode digits again). Names are lower-cased.
After tokenising, **auto-close** brackets: append `max(0, count("(") − count(")"))` closing tokens.

Parser semantics worth re-reading in the Python before coding:

* `expr` handles `+ -`; **percent rule**: after reading the right operand `r`, if the *previous token* is `%`, then `r = v * r`
  (`200+10%` → 220; `10%` alone → `0.1`). It is a token check, not a semantic one.
* `term` handles `* / mod` and **implicit multiplication** whenever the next token is a *name* or `(` (`2pi`, `3(4+5)`, `2sin(30)`).
* `unary` (`-`, `+`) → `power` (right-assoc, exponent parsed with `unary`) → `postfix` (`!`, `%`) → `primary`.
  So `-2^2 = -4`, `2^3^2 = 512`, `-1! = -1`.
* A function name without `(` takes `unary()` as its argument: `sin 30 + 1` = `sin(30) + 1`.
* Constants `pi e tau ans`; functions `sin cos tan asin acos atan ln log log2 sqrt cbrt abs exp floor ceil round`.

Python-vs-Dart numeric traps in this module:

| Python | Dart must reproduce |
|---|---|
| `a % b` on floats is **floored** (`7 % -3 == -2`, `-7 % 3 == 2`) | Dart `%` is Euclidean (`7 % -3 == 1`). Use `r = a.remainder(b); if (r != 0 && (r < 0) != (b < 0)) r += b;` |
| `a ** b` raises `ZeroDivisionError` for `0 ** -1`; returns a *complex* for `(-8) ** (1/3)`; raises `OverflowError` on overflow | map to `Cannot divide by zero`, `Invalid power`, `Result too large`. Dart `pow` returns `NaN`/`Infinity` silently. |
| `math.log/sqrt/asin/acos` raise `ValueError` outside the domain; `math.exp` raises `OverflowError` | → `Invalid input` / `Result too large`. Dart returns `NaN`/`Infinity`; check explicitly. |
| `math.log10`, `math.log2` are exact for powers (`log10(1000) == 3.0`) | `dart:math` has no `log10`/`log2`; `log(x)/ln10` gives `2.9999999999999996` for 1000, which breaks `floor(log(1000))`. Add a correction (if `pow(10, round(r)) == x` return `round(r)`; same for powers of 2). |
| `math.radians(a)` = `a * (pi/180.0)`, `math.degrees(r)` = `r * (180.0/pi)` | write them **exactly like that** — `a * pi / 180` rounds differently |
| `math.factorial(n)` is exact big-int; `float(...)` rounds once | compute with `BigInt`, then `toDouble()`; `n > 170 → Result too large`; `x != x.truncate()` or `x < 0` → `Factorial needs a whole number >= 0` |
| `round(x)` function here is `floor(x + 0.5)` (**not** banker's; `round(-2.5) == -2`) | same formula; `floor`/`ceil` return doubles |
| `cbrt(x)` = `copysign(abs(x) ** (1/3), x)` | same formula (not `Math.cbrt`) |
| `tan` in DEG: `m = (a − 90) % 180` (floored!), `min(m, 180−m) < 1e-9` → `Undefined`; sin/cos/tan results with `abs(r) < 1e-14` → `0.0` | replicate, with the floored `%` above |
| `calc_eval` ends with `float(f"{r:.15g}")`; non-finite → `Result too large` | `double.parse(fmtG(r, significant: 15))` using WP1 |
| `RecursionError` → `Expression too complex` | choose an explicit nesting limit (≈ 200–300) and throw `CalcError('Expression too complex')`; document the number |

`fmtCalc(x)`: `x == 0 → "0"`; integer-valued and `abs < 1e15` → grouped integer (`1,234`); else `fmtG(x, 12)`; if it contains `e`,
re-print as `mantissa + "e" + int(exponent)` (`7.25741561531e306`, `1e-5` — no `+`, no leading zeros); else regroup the integer part with commas
and keep the fraction. `rawCalc(x)`: `0 → "0"`; integer-valued and `< 1e15` → plain integer string; else `fmtG(x, 12)` ungrouped.

DoD: `expression_test.dart` (90) + `expression_extra.json` green.

### WP4 — `mt19937.dart`

Bit-exact `random.Random(seed).random()` of CPython (also equals NumPy legacy `RandomState`). `keyFromSeed(seed)`: **`abs(seed)`**
split into 32-bit words, least-significant first, `0 → [0]`, `2^32 → [0, 1]`, `123456789012 → [3197704724, 28]`.
Seed with `init_genrand(19650218)` then `init_by_array(key)`; tempering as standard MT19937; `nextDouble()` =
`(a >> 5) * 67108864 + (b >> 6)) / 9007199254740992` with two `genrand_int32` draws.

* The reference does `int(v["seed"] or 0)`: a blank seed → `0`; a negative seed behaves as its absolute value. Seeds come from a *double*; values ≥ 2^63
  do not fit Dart's `int` — route them through `BigInt.from(double)` so `1e20` still works (extras test it).
* Native targets only (32-bit products overflow 2^53 on web). Keep every product masked with `& 0xFFFFFFFF`.

DoD: `mc_test.dart` rng group + `mc_extra.json`.

### WP5 — `stats.dart`

Signatures to add (records/classes are fine; golden JSON shape is in `stats.json` / `mc.json`):

```dart
double pctl(List<double> sorted, double p);                       // linear interpolation, 0.0 if empty
double pStreak(double q, int k, int n);                           // P(at least one run of k losses in n trades)
({List<int> idxs, List<List<double>> cols, List<double> finals, List<double> mdds})
    mcRun(double start, double w, double rr, double risk, int n, int sims, int seed);
({double pnl, double? r}) tradeResult(String side, double en, double ex, double qty, double feePct, {double? risk});
JournalStats? journalStats(List<Trade> trades);                   // null when empty
```

Traps:

* `mcRun`: `k = min(n, 60)`; `idxs = sorted({round(i*n/k) for i in 0..k})` — Python `round` is **banker's** and `i*n/k` is a float division, so exact `.5`
  ties happen (e.g. `n = 90`, `k = 60`). Draw exactly `sims × n` random numbers in order (`rand() < w` → win). Update with **`b += b * gain` / `b -= b * loss`**
  (not `b * (1 + gain)` — different rounding). Drawdown `1 - b/peak`. `cols[0]` collects `start` for every sim.
* `journalStats`: `pf = inf` when there are no losses but some wins, `0.0` when neither; `avg_r` is `null` if no trade has `r`; `mdd` is **absolute**
  money (not %); `streak` is the signed length of the latest same-sign run, a zero-pnl trade ends it. Golden stores `inf` as the string `"Infinity"`.
* `tradeResult`: `pnl = (ex-en)*qty*d - fee/100*qty*(en+ex)`, `r = pnl/risk` or `null` if `risk` is null/0.
* **Summation:** CPython ≥ 3.12 `sum()` over floats uses compensated (Neumaier) summation. Tolerance 1e-12 hides it, but if a *formatted string*
  differs in its last digit, implement Neumaier for `sum` calls (`p_streak`, `journal_stats`, `c_mc`).

### WP6 — calculators (13 + Monte Carlo)

One file per calculator under `packages/core/lib/src/calculators/` (`c_quick.dart` … `c_pivot.dart`, `c_mc.dart`) exporting
`CalcOutcome cQuick(Map<String, Object?> v, Settings s)` etc.; register in `registry.dart`.

**Settings.** In Python, calculators read only `SET["mmr"]` (in `c_pnl`, `c_size`, and as the fallback in `c_liq` when the `mmr` input is blank).
`fee`, `lev`, `risk` are **UI default values** for input fields (`"@fee"` in `PAGES`) — they are applied by the app layer (WP8), **not** inside the
calculators. A blank `fee` input means **0**, never `Settings.fee` (`fee = (v["fee"] or 0) / 100`).

**Outcome shape.** `CalcCells(cells, ctx)` / `CalcMessage(text)` / `CalcRaised(kind)` as in `outcome.dart`.
`ctx` must be JSON-like and equal to golden: `verdict` is `List<String>` `[text, tone]` (not a record or `Tone`), dict keys are `String`
(`bands` keys `"5","25","50","75","95"`), booleans/doubles/`null` as in Appendix B. Expose typed convenience getters on `CalcCells`
(`.verdict`, `.labels`) for the UI instead of changing `ctx`.

**Raised errors.** Python may raise `ZeroDivisionError/ValueError/OverflowError` inside a calculator; the UI shows
*"Those numbers don't work together - check the inputs."* Dart does not throw on `x/0`. With the validations in place this is rare,
but the fuzz extras will tell you where it can happen — add a tiny `_div(a, b)` that throws a private exception, and have `runCalculator`
translate it into `CalcRaised(kind)`.

**Registry.** Keep `mc` **out** of the `calculators` map (or filter by `calculatorIds`): `CalculatorsHome` shows
`calculators.length` of 13 and would display "14 of 13". Export `cMc` / `runMonteCarlo` separately (it also needs `ctx.mc` and a seed).

Per-calculator notes (read the Python function next to each; Appendix A has labels/inputs):

* **quick** — `pct` input wins over `cur`; only `inv == 0` is rejected (negative allowed).
* **pnl** — validation message first; verdict order: *beyond liquidation* → profit → loss; liq uses `s.mmr`.
* **size** — `notional = risk_amt / (dist + 2*fee)`; cell 6 labelled "Min leverage needed" is really `notional/bal` formatted `{:.2f}x` (keep);
  cell 8 text is `"Safe"` or `"Liq. before stop!"`.
* **rr** — `ctx.rr` and `ctx.rrp = [sl, entry, tp]`; `gain` is `"-"` when `risk` is blank.
* **scale** — loops targets 1–4; a row with both blank is skipped; messages are position-dependent (`Target {i}: …`); `tot_pct > 100.0001` is the cap;
  verdict branches on `tot_pct < 99.999`, then `br >= 2`.
* **dca** — rows 1–5, blank rows ignored, `cur` blank → three `"-"` cells; no ctx.
* **liq** — validation order: `entry<=0`, `lev<1`, `not 0 <= mmr < 100/lev`; `ctx.liq = {d, en, lev, mmr}` (`d` is `1`/`-1`); verdict only when `lev >= 20`;
  the last cell is `f"{lev:.2f}% of margin"` (keep).
* **fund** — `n = days*24/hrs`; signs are inverted for display (`smoney(-pay)`); `-0.0` prints `-0.00` with tone `neu`.
* **comp** — `int(v["n"])` **truncates**; `add = v["add"] or 0`; the "periods to target" loop caps at 10000 and returns `"Never"`; `ctx.curve` has `n+1` doubles.
* **dd** — `dd` input wins over `peak/cur`; `d >= 100` → `A 100% loss can't be recovered.`; `ctx.dd`.
* **kelly** — `int(v["streak"] or 5)` and `int(v["n"] or 100)`: **`0` is treated as blank** (Python truthiness). `ctx.labels` has 8 `null` then
  `"{k} losses in a row (within {n} trades)"` (index 8). Kelly cells use the `ks` lambda (`"0% - no edge"`, tone `neg` when `kelly <= 0`).
* **mc** — `int(v["seed"] or 0)`; two validation messages; `ctx.mc = {idxs, start, bands}` (`bands[p] = [pctl(sorted(col), p) for col in cols]`);
  `ctx.labels[4] = "Chance of a -{dd:g}% drawdown"`; `hit` counts `mdd >= ddl`.
* **fib** — table `FIB` (12 ratios + labels); tone: label contains `OTE → warn`, `EXT → acc`, else `neu`; `fib_price` flips for Up/Down move and for ratios `> 1`;
  `ctx.fib = [hi, lo, up (bool), cur|null]`; verdict only if `cur` given.
* **pivot** — 4 methods; `ctx.piv = [[label, price, tone] × 7]` in order R3,R2,R1,PP,S1,S2,S3; cell order is R3,S3,R2,S2,R1,S1,PP,Range.

Every calculator PR must: (1) pass its golden group incl. `alt` (mmr 1.25), (2) pass its `calculators_extra.json` group, (3) register itself, (4) ship its app-layer spec (WP8) so the vertical slice stays releasable.

### WP7 — message keys (do this **before** WP6 grows beyond `quick`/`pnl`)

The golden requires English text such as `"Profit of 989.50 on 1,000.00 margin"`, but a Persian UI must not show English sentences.
`ARCHITECTURE.md` rule 3 says the UI never changes core output; this section keeps that rule and adds a *parallel* structured channel.

Design:

* Add `messages.dart` to core: a table `key → English template` with `{0}`, `{1}` placeholders, e.g. `'pnl.profit': 'Profit of {0} on {1} margin'`.
* Calculators build text through `Msg(key, args)`; `args` are **already-formatted strings** (Python formatting, western digits). `Msg.en` renders the exact
  golden text — so English output stays byte-identical.
* Add optional fields **outside `ctx`**: `CalcMessage.msg`, `CalcCells.verdictMsg`, `CalcCells.labelMsgs`, and `Cell.msg` (for word-bearing cells: `Safe`,
  `Liq. before stop!`, `Never`, `inf`, `0% - no edge`, `~ {0} trades`, `{0}% of margin`). `outcomeToJson` in the test only emits `cells[text,tone]` and `ctx`, and
  `Cell ==`/`hashCode` use text+tone only, so golden is unaffected.
* The app holds the Persian template for each key (`app/lib/l10n`), substitutes `args`, then converts digits to Persian if the user chose so.
* There are ≈ 50 keys: every f-string/literal returned by a `c_*` function (messages and verdicts), the dynamic labels, plus the three page-level texts in §8.1.
  Extract them mechanically (`grep -n 'return "\|ctx\["verdict"\]\|ctx\["labels"\]' reference/trader_calc.py`) and make sure each has fa + en.
* Add a test asserting that for every golden case `Msg.en == golden text`, and a lint-style test that every key has a Persian template.
