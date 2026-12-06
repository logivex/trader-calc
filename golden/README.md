# Golden vectors for the Trader Calc core

Language-neutral expected outputs. They were generated once from the original implementation (kept
outside this repository) and are **frozen**: they are the specification the Dart core must reproduce.
They are not regenerated in CI and are not edited by hand in normal changes.

| file | what it checks |
|---|---|
| `parse.json` | `parse(str)` -> number, or `{"error": true}` (Persian digits, `k/m/b`, `%`, junk) |
| `expression.json` | scientific-calculator evaluator: value + `fmt_calc` + `raw_calc`, or an error message; DEG and RAD |
| `calculators.json` | all 13 calculators: input -> list of `[text, tone]` cells, or a message string; plus `ctx` (verdict, labels, chart data). `settings` = defaults used (`mmr`); `alt` = same with `mmr=1.25` |
| `mc.json` | raw Mersenne-Twister stream (`rng`) and `mc_run` results. **Seeds must stay compatible**: MT19937 `init_by_array(key)` + 53-bit `genrand_res53`, same as NumPy's legacy `RandomState` |
| `mc_full.json` | `c_mc` end to end (percentile bands, labels, verdict) |
| `stats.json` | `pctl`, `p_streak`, `trade_result`, `journal_stats` |

Comparison rules
- Strings (`text` in cells, `fmt`, `raw`, verdicts, messages): **exact match**. Number formatting
  (`:,.2f`, `:+,.2f`, `:g`, `:.12g`, `:.3g` style) is the riskiest part of a port, and exactly what these files catch.
- Raw numbers: relative tolerance 1e-12 (the Monte Carlo random stream and everything derived from it
  should match to the last bit).
- `"Infinity"`, `"-Infinity"`, `"NaN"` are JSON strings standing for the float values.
- Tuples are JSON lists; integer dict keys (percentiles in `ctx.mc.bands`) are JSON strings.

## `extra/` - extra vectors (generated once, then frozen)

`golden/extra/` holds additional vectors that probe what the originals do not reach: validation and error branches,
boundary values, and random inputs. They come from `tools/gen_extra_golden.py`, which runs `reference/trader_calc.py`
(Tk stubbed) with `random.Random(12345)`; every file is below 1 MB. Like the originals they are **frozen**: they are not
regenerated in CI and are not edited by hand. A re-run must give byte-identical files, and `python3 tools/gen_extra_golden.py
--verify-only` re-checks every case against the reference. "Golden green" means the originals **and** these files.

The case shapes are those of the originals. Only the top level differs: `{"_meta": {...}, "cases": [...]}` (the originals
are bare arrays); `mc_extra.json` keeps the `rng` / `runs` sections of `mc.json` next to `_meta`. `calculators_extra*.json` keep the exact shape of
`calculators.json` (`settings`, `settings_alt`, one list per calculator, `alt`) with `_meta` added. `_meta` records the CPython
and Unicode versions. The same comparison rules as above apply.

| file | content |
|---|---|
| `extra/parse_extra.json` | `parse`: hand-picked traps (every Unicode whitespace, minus/dash look-alikes, Nd digits of several scripts, `k/m/b` incl. the Kelvin sign, double limits) plus random valid shapes and mutations |
| `extra/expression_extra.json` | `calc_eval` + `fmt_calc` + `raw_calc` (same fields as `expression.json`): every error message, python-vs-dart traps, deep nesting, a grammar-based random set. `fmt_raised` / `raw_raised` mark a result the reference itself cannot format (`inf`) |
| `extra/format_extra.json` | `{fn, x, ..., out}` rows. `fixed` (`decimals` 0-8, `grouping`, `plus`) and `g` (`significant` 1-17) cover exact ties, `-0.0`, tiny, huge and non-finite values; `num`, `ax`, `dflt`, `money`, `smoney`, `pct`, `tone` and `round` rows cover the helpers |
| `extra/mc_extra.json` | `rng`: seeds from 0 to 2^64 and negatives, `first` + two `windows` across the 312/624-draw state refills; `runs`: `mc_run` with `n` values that hit exact `.5` ties in `round(i*n/k)` |
| `extra/calculators_extra.json`, `calculators_extra_2.json`, `calculators_extra_3.json` | the 13 calculators, split over three files to stay below 1 MB (`quick, pnl, size, rr` / `scale, dca, liq, fund` / `comp, dd, kelly, fib, pivot`), 280-480 cases each, same case shape as `calculators.json`. Hand-written cases for every branch (validation messages, verdict thresholds, tone ternaries), one-field sweeps over `0, -0.0, 1e-9, 0.5, 1, 99.99, 1e6, 1e12, 1e300, -1, null`, and random scenarios, mutations and wide inputs. `pnl`, `size` and `liq` (the only ones that read `mmr`) also have an `alt` list with `mmr = 1.25`. A Python exception is recorded as `{"in": ..., "raised": "ZeroDivisionError"}`; only the classes the app catches can occur. Inputs follow the app: required fields are never `null`, optional ones may be, every number is a finite float. The generator checks that every executable line of each `c_*` function and every message, verdict and label string it can produce is hit |

Notes for readers of the JSON
- `x` is the JSON string `"NaN"`, `"Infinity"` or `"-Infinity"` for non-finite inputs, and so is any such output.
- Seeds >= 2^63 are plain floats in the file (Dart's `jsonDecode` returns a `double` for them): convert with `BigInt.from`.
- Expression cases that depend on Python's recursion limit stay far from its edge (about 164 nested brackets).

