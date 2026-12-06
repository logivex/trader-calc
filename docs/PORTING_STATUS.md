# Porting status

- [x] 00 reference
- [ ] 01 extra golden A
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
