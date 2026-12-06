# Porting status

- [x] 00 reference
- [x] 01 extra golden A
- [ ] 02 extra golden calculators
- [ ] 03 format fixed
- [ ] 04 format g+helpers
- [ ] 05 numparse
- [ ] 06 expression A
- [ ] 07 expression B
- [ ] 08 mt19937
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
