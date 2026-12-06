# reference/

`trader_calc.py` is the original Python/Tkinter app. It is a **read-only behavioural reference**; it is not shipped.

The only edit to the original file is the two lines marked `# PATCH` at the top of `parse()`
(unicode minus / en dash and any-whitespace handling, needed to match `golden/parse.json` #18, #19, #21).
