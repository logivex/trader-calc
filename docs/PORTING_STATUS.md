# Porting status

- [x] 00 reference
- [x] 01 extra golden A
- [x] 02 extra golden calculators
- [x] 03 format fixed
- [x] 04 format g+helpers
- [x] 05 numparse
- [x] 06 expression A
- [x] 07 expression B
- [x] 08 mt19937
- [ ] 09 stats
- [ ] 10 mcRun
- [ ] 11 messages scaffold
- [ ] 12 quick+pnl
- [ ] 13 size+rr
- [ ] 14 scale+dca
- [ ] 15 liq+fund
- [ ] 16 comp+dd
- [ ] 17 kelly
- [ ] 18 mc calc
- [ ] 19 fib+pivot
- [ ] 20+ app layer

## Notes for next phase

- tools/reference_harness.py NOT added: guide Appendix D (and A-C, E) is missing from the uploaded AI_PORTING_GUIDE.md (file ends at WP7). Paste Appendix D to finish it.
- .gitignore no longer ignores /reference/ and *.py (needed to commit the reference).
- Patched reference parse() verified 38/38 against golden/parse.json (throwaway script, Tk stubbed).
- Phase 01: reference_harness.py is still absent (no Appendix D/E in AGENTS.md); gen_extra_golden.py has its own Tk-stub loader and jn(), reuse or paste Appendix D.
- Reference quirk: calc_eval can return inf (final float(f"{r:.15g}") overflows, e.g. 1.7976931348623157e308), then fmt_calc/raw_calc raise OverflowError; recorded as fmt_raised/raw_raised, Dart tests skip those two checks. Decide in phase 06/07.
- Recursion is frame-based in Python (about 164 nested "(", 246 chained "sin ", 987 unary "-"); extras pin 120 ok/200 error, 100/400, 500/2000: Dart's limit must fit that (WP3's 200-300 is too high for brackets).
- Pinned traps: parse whitespace is Python's \s (U+001C-1F, U+0085 yes; U+FEFF, U+200B, U+180E no); U+212A (Kelvin) lowercases to "k"; astral Nd digits (U+1D7CE..) are valid; ax(999999999) is "1e+03M".
- Dart side: seeds >= 2^63 in mc_extra decode as double (BigInt.from); format_extra helper rows (num/ax/dflt/money/smoney/pct/tone) get wired in phase 04; extras were made with CPython 3.13.18 (goldens: 3.12.3), originals re-verified under it.
- Phase 02: Appendix A-E are absent from AGENTS.md, so "every branch" was derived from the reference itself: gen_extra_golden.py --verify-only fails unless every executable line of c_quick..c_pivot, every message/verdict/label string (AST scan) and the expected tone sets are hit. c_mc is not in calculators_extra (calculators.json has no mc either); mc stays with mc_extra/mc_full.
- calculators_extra*.json (3 files, < 1 MB each): only ZeroDivisionError occurs (pnl fee=+-100; size dist+2*fee==0; dca avg==0 after underflow; comp 1+g==1; dd peak==0; kelly rr==0). Dart needs the `_div` helper there and must still return inf/nan like Python elsewhere: about 130 cases print "inf"/"-inf"/"nan" cells (num(nan) is "nan"), so the format phases must match.
- Pinned quirks: kelly streak/n 0 means blank but 0.5 truncates to 0 and fails; comp int(n) truncates and add=-0.0 is blank; liq verdict uses {lev:g} ("1.23457e+06x"); scale gross can underflow to 0.0 (tone neu); fund -0.0 prints "-0.00"/neu; fib OTE edges are float-exact.
- Extras here were made with CPython 3.12.3 (part A: 3.13.18, other unidata): do NOT re-run the full generator over golden/extra on another Python, it would rewrite part A's _meta; run with --out DIR and copy only calculators_extra*.json.
- Dart calculators test now loads the three extra files (main + alt groups, skipped until a calculator is registered); dart format/analyze/test were NOT run (no Dart here).
- Phase 05: parseNumber ported; non-ASCII Nd digits go through a generated table of 67 digit-zero code points (Unicode 15.0/15.1); whitespace is Python's `\s` set spelled out; suffix check lists U+212A explicitly (no toLowerCase).
- Phases 03/04 are ticked here (merged as PR #10 and #11); their notes: fmtG/fmtFixed print `+nan`/`+inf` only via fmtFixed showPlus, pyRound throws on NaN/inf, toneOf returns String.
- Dart `double.parse` is only reached after the ASCII regex gate, so its own grammar (hex, Infinity, whitespace) never matters; precision of very long digit strings is checked only by the extras in CI.
- Phases 06 and 07 were merged into ONE PR (one module per PR): expression.dart is complete (tokenizer, parser, all functions, BigInt factorial, fmtCalc/rawCalc). Nesting limit `_maxDepth = 980` parser frames (about 163 brackets / 245 chained functions / 975 unary signs, like CPython's 1000-frame limit).
- Traps: names never contain digits, so `log2(8)` is `log(2)*8` (golden pins it) and the `log2` branch is unreachable but ported; `_power` follows CPython float_pow special cases; `_pyMod` gives zero the divisor's sign; `_m1` turns Dart NaN/Infinity into Python's ValueError/OverflowError messages.
- `log` = `log(x)/ln10` plus exact-power correction via `double.parse('1e$n')`; it differs from libm log10 by at most 1 ulp on 7 extras (log2/log inputs), invisible at 12 digits and inside the 1e-12 tolerance.
- Decision/open question: fmtCalc/rawCalc throw ArgumentError for non-finite input (the reference raises OverflowError/ValueError); calcEval can return Infinity for ~1.7976931348623157e308, so the UI layer must guard before formatting.
- Dart NOT run by the author (not installed): Python mirror of the Dart code matched all 2835 golden+extra cases incl. fmt/raw; untested: BigInt.toDouble rounding for n! and double.parse on absurd exponents. The Nd digit table is copied from numparse (private there); dedupe in a later chore PR.
- Phase 08: `MersenneTwister.keyFromSeed` takes `num`: ints (|seed| < 2^63, `int.minValue` via BigInt) and doubles (truncated toward zero like `int(x)`; |x| >= 2^63 via `BigInt.from`); non-finite throws ArgumentError. The mc_test TODO about checking keys of seeds >= 2^63 can now call `keyFromSeed(seed)` directly (test file left untouched).
- Python mirror of the Dart algorithm matched all 20 rng cases (golden/mc.json + mc_extra.json incl. the 312/624 windows) and CPython's own `random.Random(seed).random()`; Dart NOT run by the author.
