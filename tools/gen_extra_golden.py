#!/usr/bin/env python3
"""Generate the extra golden vectors: part A (phase 01: parse, expression, format, mc) and part B (phase 02: calculators).

    python3 tools/gen_extra_golden.py              # write golden/extra/*.json, then re-verify them
    python3 tools/gen_extra_golden.py --verify-only
    python3 tools/gen_extra_golden.py --out DIR    # write somewhere else (determinism checks)

Source of truth for every expected value is `reference/trader_calc.py` (Tk stubbed, nothing else patched).
The output is deterministic (`random.Random(12345)`, one fresh generator per file). Run it once, commit the
files; from then on they are frozen exactly like the originals in golden/.

File layout (see golden/README.md, section "extra/"):
    {"_meta": {...},
     "cases": [ ... one case per line ... ]}           parse / expression / format
    {"_meta": {...}, "rng": [...], "runs": [...]}      mc (same sections as golden/mc.json)
    {"_meta": {...}, "settings": {...}, "settings_alt": {...}, "<calculator>": [...], "alt": {"<calculator>": [...]}}
                                                       calculators_extra*.json (same shape as golden/calculators.json,
                                                       split over several files to stay below 1 MB)

Non-finite floats are the JSON strings "NaN", "Infinity", "-Infinity" (Dart's jsonDecode cannot read bare NaN).
"""
import argparse
import ast
import hashlib
import importlib.util
import json
import math
import platform
import random
import re
import sys
import types
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SEED = 12345
MAX_BYTES = 1_000_000  # each file must stay below 1 MB
INF = math.inf

sys.setrecursionlimit(1000)  # CPython's default; "Expression too complex" cases depend on it


# ----------------------------------------------------------------------------- reference loader
class _Any:
    """Absorbs everything the Tk stubs are asked for (also usable as a base class)."""

    def __init__(self, *a, **k):
        pass

    def __getattr__(self, name):
        if name.startswith("__"):
            raise AttributeError(name)
        return _Any()

    def __call__(self, *a, **k):
        return _Any()


class _StubModule(types.ModuleType):
    def __getattr__(self, name):
        if name.startswith("__"):
            raise AttributeError(name)
        return _Any


def load_reference():
    """Imports reference/trader_calc.py headless: Tk stubbed, home dir faked so no user state is read."""
    for name in ("tkinter", "tkinter.filedialog", "tkinter.messagebox", "tkinter.font"):
        sys.modules[name] = _StubModule(name)
    tk = sys.modules["tkinter"]
    tk.filedialog, tk.messagebox, tk.font = (sys.modules["tkinter.filedialog"], sys.modules["tkinter.messagebox"],
                                             sys.modules["tkinter.font"])
    real_home = Path.home
    Path.home = classmethod(lambda cls: Path("/nonexistent-trader-calc-home"))
    try:
        spec = importlib.util.spec_from_file_location("trader_calc_ref", ROOT / "reference" / "trader_calc.py")
        mod = importlib.util.module_from_spec(spec)
        sys.modules["trader_calc_ref"] = mod
        spec.loader.exec_module(mod)
    finally:
        Path.home = real_home
    return mod


R = load_reference()


# ----------------------------------------------------------------------------- JSON helpers
def jn(o):
    """JSON-normalise: NaN/inf -> tagged strings, tuples -> lists, dict keys -> str."""
    if isinstance(o, float):
        if o != o:
            return "NaN"
        if o == INF:
            return "Infinity"
        if o == -INF:
            return "-Infinity"
        return o
    if isinstance(o, dict):
        return {str(k): jn(v) for k, v in o.items()}
    if isinstance(o, (list, tuple)):
        return [jn(v) for v in o]
    return o


def untag(o):
    """Inverse of jn() for the float tags (used when re-verifying a written file)."""
    if o == "NaN":
        return math.nan
    if o == "Infinity":
        return INF
    if o == "-Infinity":
        return -INF
    return o


def dumps(o):
    return json.dumps(o, allow_nan=False, ensure_ascii=True, separators=(",", ":"))


def write_doc(path, meta, sections):
    parts = ['{"_meta":' + dumps(meta)]
    for name, rows in sections.items():
        parts.append(f'"{name}":[\n' + ",\n".join(dumps(jn(r)) for r in rows) + "\n]")
    data = (",\n".join(parts) + "}\n").encode("utf-8")
    if len(data) >= MAX_BYTES:
        raise SystemExit(f"{path.name}: {len(data)} bytes, limit is {MAX_BYTES}")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    return len(data)


def meta(file, **extra):
    return dict(file=file, generator="tools/gen_extra_golden.py", phase="01 (part A)", rng_seed=SEED,
                python=platform.python_version(), implementation=platform.python_implementation(),
                unidata=unicodedata.unidata_version, reference="reference/trader_calc.py", **extra)


def same(a, b):
    """Strict equality for verification: floats bit-for-bit (incl. -0.0 and NaN), everything else ==."""
    if isinstance(a, float) or isinstance(b, float):
        if not (isinstance(a, float) and isinstance(b, float)):
            return False
        if a != a or b != b:
            return a != a and b != b
        return a == b and math.copysign(1.0, a) == math.copysign(1.0, b)
    if isinstance(a, (list, tuple)) and isinstance(b, (list, tuple)):
        return len(a) == len(b) and all(same(x, y) for x, y in zip(a, b))
    if isinstance(a, dict) and isinstance(b, dict):
        return a.keys() == b.keys() and all(same(a[k], b[k]) for k in a)
    return type(a) is type(b) and a == b


# ----------------------------------------------------------------------------- parse_extra
WS_CODEPOINTS = ([0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x1C, 0x1D, 0x1E, 0x1F, 0x20, 0x85, 0xA0, 0x1680]
                 + list(range(0x2000, 0x200B)) + [0x2028, 0x2029, 0x202F, 0x205F, 0x3000]
                 # NOT whitespace for Python's \s / str.strip(): must stay errors when alone
                 + [0x180E, 0x200B, 0x200C, 0x200D, 0x2060, 0xFEFF])
# Nd digit blocks that exist in every Unicode version since 4.0 (so Python and Dart agree on them).
DIGIT_BASES = [0x0660, 0x06F0, 0x0966, 0x09E6, 0x0E50, 0xFF10, 0x1D7CE, 0x1D7D8, 0x1D7E2, 0x1D7EC, 0x1D7F6]


def conv_digits(s, base):
    return "".join(chr(base + ord(c) - 48) if "0" <= c <= "9" else c for c in s)


def ref_parse(s):
    try:
        v = R.parse(s)
    except ValueError:
        return {"in": s, "error": True}
    return {"in": s, "out": v}


def parse_hand():
    out = []
    for cp in WS_CODEPOINTS:
        c = chr(cp)
        out += [c, "1" + c + "000", c + "5", "5" + c, "5" + c + "k", "5" + c + "%"]
    for ch in ["−", "–", "—", "‐", "‑", "‒", "―", "﹣", "－", "-", "+",
               "＋"]:
        out += [ch + "5", "5" + ch, ch + "5.5k", "1e" + ch + "2", "1e" + ch, ch + ch + "5", ch + "+5"]
    for base in DIGIT_BASES:
        out += [conv_digits("0123456789", base), conv_digits("12.5", base), conv_digits("-1,234.5", base),
                conv_digits("7", base) + "k", "1" + conv_digits("2", base), conv_digits("1e3", base),
                conv_digits("1.5e-2", base) + "%"]
    out += [
        "۱٬۲۳۴٫۵", "۱۲٫۵", "٣٫١٤",
        "۵٪", "٪", "٬", "٫", "٫5", "5٫", "٬٬٬", "$", "%", "$%",
        "%$", "۱۲۳k", "۱۲۳ک", "۱۲۳ك", "۵٫m",
        # sign / shape
        "5", "-5", "+5", "-0", "+0", "0", "00", "007", "0.0", "-0.0", ".5", "5.", ".", "-.", "+.", "-.5", "+.5", "5.e3",
        ".5e3", "-.5e-3", "1e", "1e+", "1e-", "e5", "E5", "1e5", "1E5", "1e+5", "1e-5", "1e05", "1e5.5", "1e5e5", "1.2.3",
        "1..2", "--5", "+-5", "-+5", "++5", "5-", "5+", "1 2", "1 2 3", "1,2,3.4,5", "1,,2", "0,5", "1.234,5",
        "1,000,000", "1,00,000", ",5", "5,", ",", ",,", "1_000", "1__0", "0x10", "0b1", "0o7", "1d3", "1f", "1j",
        "nan", "NaN", "inf", "-inf", "Infinity", "infinity", "None", "null", "true", "abc", "a1", "1a", "12abc",
        "(5)", "[5]", "5/2", "5*2", "5=5", "5;", "\"5\"", "'5'", "5²", "²", "½", "①", "⅕",
        "༡", "ᵽ9", "\U0001d7ce", "\U0001d7ceX",
        # suffixes
        "k", "K", "m", "M", "b", "B", "-k", "+k", "kk", "12kk", "5k", "5K", "5m", "5M", "5b", "5B", "5.5k", ".5k", "5.k",
        "-5k", "+5k", "1e3k", "1e3m", "1e3b", "1e-3k", "1k5", "k5", "5kb", "5 k", "5 k", "5k%", "5%k", "$5k", "5k$",
        "$$5", "5$$", "%%5", "5%%", "5 %", "% 5", "$ 5", "1,5k", "1,500k", "5K", "5KK", "K",
        "5Ｋ", "5ᴍ", "5ı", "5İ", "5ß", "5g", "5t", "5ĸ",
        # huge / tiny / boundaries of double
        "1e308", "1e309", "-1e309", "1e999", "1e-999", "-1e-999", "5e-324", "4e-324", "2e-324", "2.4703282292062327e-324",
        "2.4703282292062328e-324", "1.7976931348623157e308", "1.7976931348623158e308", "1.7976931348623159e308",
        "1.797693134862315807e308", "1.7976931348623157e308k", "1.7976931348623157e305k", "1e306m", "1e300b", "9e299b",
        "1e307b", "2e299b", "1" * 20, "1" * 309, "1" * 310, "9" * 400, "0." + "0" * 400 + "1", "0" * 400 + "1",
        "1" + "0" * 22, "9007199254740993", "9007199254740992.5", "0.1", "0.2", "0.30000000000000004",
        "0.1000000000000000055511151231257827", "0.10000000000000000555111512312578270211815834045410156250",
        "0.1000000000000000055511151231257827021181583404541015625000001", "123456789012345678901234567890",
        "4.35", "2.675", "1.005", "1e22", "1e23", "8.41e21", "5e-5", "1.5e300k", "1.5e305m", "1.5e300m",
        # whitespace + commas only
        "   ", "\t", "\n", ", ,", " $ ", " % ", " ٪ ", " $ ", "1 000 000", "1 000 000",
        "1 000", "1 000,5", "　۵　k　",
    ]
    return out


def rnd_digits(r, n, lead_zero_ok=False):
    s = "".join(r.choice("0123456789") for _ in range(n))
    if not lead_zero_ok and n > 1 and s[0] == "0" and r.random() < 0.8:
        s = r.choice("123456789") + s[1:]
    return s


def group3(ip, sep=","):
    out = []
    while len(ip) > 3:
        out.insert(0, ip[-3:])
        ip = ip[:-3]
    out.insert(0, ip)
    return sep.join(out)


WS_POOL = [" ", "\t", "\n", " ", " ", "　", " ", " ", "\u0085", "\x1c", "\x0b", "\x0c", "\r"]
JUNK_POOL = ["a", "x", "-", "+", ".", ",", "e", "E", "k", "_", "​", "﻿", "—", "(", ")", "/", "٪", "$",
             "%", "٫", "٬", "ک", "−", "–", "0", "9", "۵", "kk", "..", "--", "K"]


def rnd_parse_input(r):
    sign = r.choice(["", "", "", "-", "+", "−", "–"])
    ip = rnd_digits(r, r.choice([1, 1, 2, 3, 3, 4, 5, 6, 7, 9, 10, 15, 16, 17, 18, 20, 25, 30]))
    sep = r.random() < 0.35
    body = group3(ip) if sep and len(ip) > 3 else ip
    shape = r.random()
    if shape < 0.40:
        pass
    elif shape < 0.75:
        body += "." + rnd_digits(r, r.choice([1, 1, 2, 3, 4, 6, 10, 17, 20]), True)
    elif shape < 0.82:
        body = "." + rnd_digits(r, r.choice([1, 2, 3, 8]), True)
    elif shape < 0.88:
        body += "."
    if r.random() < 0.22:
        body += r.choice("eE") + r.choice(["", "+", "-", "−"]) + rnd_digits(r, r.choice([1, 1, 2, 2, 3]), True)
    if r.random() < 0.28:
        body += r.choice("kKmMbB")
    s = sign + body
    if r.random() < 0.15:
        s = "$" + s
    if r.random() < 0.15:
        s += r.choice(["%", "٪", "$"])
    if r.random() < 0.35:  # another digit script and Persian separators
        base = r.choice(DIGIT_BASES)
        s = conv_digits(s, base)
        if r.random() < 0.6:
            s = s.replace(",", "٬").replace(".", "٫")
    if r.random() < 0.20:
        for _ in range(r.randint(1, 2)):
            p = r.randint(0, len(s))
            s = s[:p] + r.choice(WS_POOL) + s[p:]
    if r.random() < 0.25:  # mutate: usually turns a valid shape into junk
        for _ in range(r.randint(1, 2)):
            if not s:
                break
            op, p = r.choice("idsdr"), r.randrange(len(s))
            if op == "i":
                s = s[:p] + r.choice(JUNK_POOL) + s[p:]
            elif op == "d":
                s = s[:p] + s[p + 1:]
            elif op == "s" and p + 1 < len(s):
                s = s[:p] + s[p + 1] + s[p] + s[p + 2:]
            elif op == "r":
                s = s[:p] + r.choice(JUNK_POOL) + s[p + 1:]
    return s


def gen_parse():
    r = random.Random(SEED)
    inputs = parse_hand() + [rnd_parse_input(r) for _ in range(1100)]
    return [ref_parse(s) for s in inputs]


# ----------------------------------------------------------------------------- expression_extra
def ref_expr(text, deg, ans):
    case = {"in": text, "deg": deg, "ans": ans}
    try:
        v = R.calc_eval(text, deg, ans)
    except R.CalcError as e:
        case["error"] = str(e)
    except Exception as e:  # must not happen: a crash of the reference is a finding, keep it visible
        case["raised"] = type(e).__name__
    else:
        case["out"] = v
        # Reference quirk: the final float(f"{r:.15g}") can round a finite result up to inf (e.g. 1.7976931348623157e308);
        # calc_eval then returns inf and fmt_calc / raw_calc crash with OverflowError. Recorded, not hidden.
        for key, fn in (("fmt", R.fmt_calc), ("raw", R.raw_calc)):
            try:
                case[key] = fn(v)
            except Exception as e:
                case[key + "_raised"] = type(e).__name__
    return case


EXPR_HAND = [
    # --- spec list (AGENTS.md 4.3)
    "0^-1", "(-8)^(1/3)", "sqrt(-1)", "ln(0)", "asin(2)", "exp(1000)", "7 mod -3", "-7 mod 3", "7 mod 3", "-7 mod -3",
    "7.5 mod 2", "-7.5 mod 2", "7 mod 2.5", "log(1000)", "floor(log(1000))", "tan(90)", "1000!", "sin 30 + 1", "2(3)",
    "5%", "200+10%*2", "(", "((", "))", ")", "()", "(1", "((2+3)", "2+3))", "((((((1)", "۱۲+۳",
    "۱۲٫۵*۲", "٣×٤", "۱٬۰۰۰+۱",
    # --- log/exp exactness (math.log10 / log2 are exact on powers)
    "log(1)", "log(10)", "log(100)", "log(1e15)", "log(1e-3)", "log(0.001)", "log(1e23)", "floor(log(1e15))",
    "ceil(log(1000))", "log(0)", "log(-1)", "log2(8)", "floor(log2(8))", "log2(1024)", "log2(2^50)", "log2(2^-3)",
    "log2(3)", "log2(0)", "log2(-1)", "ln(e)", "ln(1)", "ln(-1)", "ln(1e-300)", "ln(pi)", "ln e", "ln 0", "exp(1)",
    "exp(0)", "exp(709)", "exp(709.78)", "exp(710)", "exp(-745)", "exp(-746)", "exp(-1000)", "exp ln 5",
    # --- tan in degrees: the (a-90) % 180 floored-modulo rule
    "tan(90)", "tan(270)", "tan(-90)", "tan(-270)", "tan(450)", "tan(810)", "tan(90.0000000001)", "tan(89.9999999999)",
    "tan(90.000000001)", "tan(89.999999999)", "tan(45)", "tan(0)", "tan(180)", "tan(-180)", "tan(135)", "tan(89)",
    "tan(1e10)", "tan(pi/2)", "tan(pi/4)", "tan(-1e10)", "tan(1e300)",
    # --- sin/cos snap to 0 below 1e-14
    "sin(180)", "cos(90)", "sin(360)", "cos(180)", "cos(270)", "sin(1e10)", "sin(pi)", "cos(pi/2)", "sin(tau)",
    "sin(1e-20)", "sin(0.0000000000001)", "sin(1e-12)", "sin(1e-11)", "cos(89.9999999999999)", "sin(0)", "cos(0)",
    "sin(30)", "sin 30", "sin30", "cos 60", "sin(-30)", "sin -30", "sin 30^2", "-sin 30", "sin 30 * 2", "2 sin 30",
    "sin(30)(2)", "sin cos 30", "sin(1e300)", "asin(1)", "asin(-1)", "asin(0.5)", "asin(1.0000001)", "asin(-1.0000001)",
    "acos(1)", "acos(-1)", "acos(0.5)", "acos(2)", "acos(0)", "atan(1)", "atan(0)", "atan(-1)", "atan(1e300)",
    "atan(-1e300)", "atan(1e-300)", "atan 1", "asin acos 0.5",
    # --- factorial
    "0!", "1!", "5!", "10!", "20!", "25!", "100!", "170!", "171!", "170.0!", "-1!", "(-1)!", "2.5!", "(1.5+1.5)!",
    "3!!", "3!+1", "3 !", "!3", "(3)!", "-3!", "2^3!", "2!^3", "5%!", "5!%", "1e300!", "(-0)!", "0.0!", "(1e15)!",
    "170!*171", "170!/169!", "(10/2)!", "(0.1*30)!", "(0.1+0.2)*10!",
    # --- power / overflow / complex results
    "2^3^2", "-2^2", "(-2)^2", "2^-2", "2^+3", "2^(1/2)", "-2^0.5", "(-2)^0.5", "(-2)^-0.5", "(-8)^(1/3)", "(-8)^(2/3)",
    "0^0", "0^1", "0^-1", "0^-0.5", "(-0)^-1", "0^(1-1)", "0^(-1e999)", "10^308", "10^309", "10^400", "10^-400",
    "10^-323", "10^-324", "2^1023", "2^1024", "2^-1074", "2^-1075", "(-2)^1023", "(-2)^1024", "(-2)^1025", "(-2)^3",
    "(-2)^-3", "1e308*10", "1e308+1e308", "1e400", "1e999", "-1e999", "1e999-1e999", "1e999*0", "1e999/1e999",
    "1/1e999", "1e999^0", "1^1e999", "(-1)^1e999", "2^1e999", "2^-1e999", "(-2)^1e999", "(-2)^-1e999", "0^1e999",
    "1.7976931348623157e308", "1.7976931348623157e308*2", "1.7976931348623157e308+1e292", "5e-324", "5e-324/2",
    "1e-320*1e-10", "(1e308)^2", "1e155*1e155", "1e154*1e154", "2^0.5^2", "2^2^0.5", "e^710", "e^709", "e^-745",
    # --- non-finite intermediates through functions
    "1e999!", "(1e999-1e999)!", "sin(1e999)", "cos(1e999)", "tan(1e999)", "asin(1e999)", "atan(1e999)", "atan(-1e999)",
    "acos(1e999)", "ln(1e999)", "log(1e999)", "log2(1e999)", "sqrt(1e999)", "cbrt(1e999)", "cbrt(-1e999)",
    "abs(-1e999)", "exp(1e999)", "exp(-1e999)", "floor(1e999)", "ceil(1e999)", "round(1e999)", "floor(-1e999)",
    "floor(1e999-1e999)", "ceil(1e999*0)", "round(1e999*0)", "sin(1e999-1e999)", "sqrt(1e999-1e999)",
    "1e999 mod 3", "3 mod 1e999", "-3 mod 1e999", "3 mod -1e999", "-3 mod -1e999", "1e999 mod 1e999", "5 mod 1e999",
    "(1e999-1e999) mod 5", "5 mod (1e999-1e999)",
    # --- division / mod by zero
    "1/0", "0/0", "1/0.0", "1/(1-1)", "5 mod 0", "5 mod 0.0", "5/-0", "1/-0", "5 mod -0", "0 mod 5", "-0 mod 5",
    "5 mod (2-2)", "6/(3-3)", "1/(0.1+0.2-0.3)", "1/1e-320", "1/5e-324", "1e-320/1e320", "6÷0", "6÷2",
    # --- percent rule
    "50%", "200+10%", "200-10%", "200*10%", "10%+200", "10%%", "100/50%", "(200)+10%", "200+(10%)", "200+10%+10%",
    "200+10%-10%", "200 + 10 % ", "200+10%^2", "200+10%!", "200+5!%", "200+50%*2", "200+50%/2", "200+10%2", "200%",
    "%", "%5", "5 % 2", "5%%%", "-5%", "-5%+1", "1-5%", "1--5%", "100+-10%", "100+10%mod 3", "100*(1+10%)",
    "100+10%+", "1e308+10%", "1e308+200%", "0+10%", "100+0%", "100-100%", "50%*50%", "50%^2", "2^50%",
    "٪", "5٪", "200+10٪", "10٪٪", "۱۰٪",
    # --- functions
    "sqrt(16)", "sqrt 16", "√16", "√(16)", "√2", "√ 9", "2√9", "√-1", "√√16",
    "sqrt(0)", "sqrt(-0)", "sqrt(2)", "sqrt(1e300)", "sqrt sqrt 16", "cbrt(27)", "cbrt(-27)", "cbrt(0)", "cbrt(-8)",
    "cbrt(2)", "cbrt(1e300)", "cbrt(-1e-300)", "cbrt(1e308)", "cbrt(64)", "cbrt(125)", "cbrt(1000)", "abs(-5)",
    "abs -5", "abs(0)", "abs(-0)", "abs abs -3", "abs(-1e308)", "floor(2.5)", "floor(-2.5)", "floor(2)", "floor(-0.5)",
    "floor(1e300)", "floor(-1e300)", "ceil(2.1)", "ceil(-2.1)", "ceil(-0.5)", "ceil(1e300)", "ceil(0.0000001)",
    "round(2.5)", "round(-2.5)", "round(0.5)", "round(-0.5)", "round(1.5)", "round(-1.5)", "round(2.4999999999999996)",
    "round(0.49999999999999994)", "round(1e300)", "round(1e16+1)", "round(1e15+0.5)", "round(123.456)",
    "round(-123.456)", "round(2.5)+round(3.5)", "floor(0.1+0.2)", "ceil(0.1+0.2)", "floor(-0)", "ceil(-0)",
    "round(-0.4)", "round(-0.0)",
    # --- constants, names, case
    "pi", "e", "tau", "ans", "PI", "Pi", "E", "ANS", "Tau", "2pi", "2 pi", "pi2", "pi pi", "e e", "e^2", "2e", "2e3",
    "2e+3", "2e-3", "2e+", "2e-", "2E3", "e1", "e 1", "2ans", "ans(2)", "ans^2", "Sin(30)", "SQRT(4)", "LN(e)",
    "7 MOD 3", "7mod3", "7 Mod 3", "7 mod", "mod 3", "mod", "foo", "x+1", "2x", "1+foo", "sin(foo)", "hello world",
    "_", "a_b", "x1", "sin foo", "tan", "ln", "e_", "pi_", "ans2", "1e5x", "π", "2π", "ππ",
    "π*2", "π^2", "sin π", "α", "café", "سلام",
    # --- implicit multiplication / precedence
    "2 (3)", "(2)(3)", "3(4+5)", "2sin(30)", "2(3)(4)", "2 3", "2(3)4", "(2)3", "2(3)!", "2^(3)(2)", "-2(3)", "2(-3)",
    "2 -3", "2-3", "2--3", "2+-3", "2-+3", "2*-3", "2/-3", "2^-3", "2*+3", "2**3", "2**-3", "2***3", "2^^3",
    "2*/3", "-(-2)", "-(-(-2))", "+-+-2", "--2", "++2", "-+2", "+2", "-2", "- 2", "+ 2", "2 ^ 3", "2 * 3 ^ 2",
    "2 ^ 3 * 2", "2^3*2", "8/2/2", "8/(2/2)", "2^3^0", "100-10-10", "2*3+4", "2+3*4", "(2+3)*4", "10 mod 4 * 2",
    "10 * 4 mod 3", "10 mod 4 mod 3", "-10 mod 3", "2^-1^2", "3 mod 2^2", "2*pi", "2*pi*2", "1+1+1+1+1+1+1+1+1+1",
    # --- syntax
    "", " ", "   ", "\t", "\n", "+", "-", "*", "/", "^", "!", "2+", "+2", "2*", "*2", "2**", "2^", "^2", "2 3", "2..3",
    "2.3.4", ".", ".5", "5.", "5.+1", ".5+.5", "5.5.5", "1,000+1", "1,0,0", "1,5", "1,,5", "2,3+4,5", "1 000", "1_000",
    "$5", "5$", "5=", "2=2", "2!!!", "sin()", "sin", "sin(", "sin 30)", "sin +", "sin * 2", "sin (30)", "sin 30(2)",
    "1 + sin", "log log 100", "(sin)", "(sin 30)", "sin(sin(30))", "sin(cos(sin(30)))", "()()", "(-)", "(+)", ")(",
    "(1))((2", "( )", "(((1)))", "((1+2)*(3+4))", "((1+2)*(3+4", "(1+2)(3+4)", "(1+2)(3+4)(5+6)", "1+(2",
    "1+(2*(3", "1+2)", "((1)", "(((", ")))", "((()))", "(2)))", "[1]", "{1}", "1;2", "1:2", "1?2", "1,", ",1", ",",
    "1|2", "1&2", "1~2", "~1", "@", "#", "2#3", "2 @ 3", "\"1\"", "'1'", "1\\2", "1`2", "€5", "5€", "5 €",
    # --- unicode operators and whitespace
    "2×3", "6÷2", "2−3", "2–3", "2—3", "2−3−1", "−5", "–5", "−2^2",
    "2××3", "2÷÷2", "2×(3+4)", "(1+2)×(3+4)", "×3", "3×", "3÷", "÷3",
    "２+２", "２３", "٣+٤", "۱٬۲۳۴", "۱۲۳.۴",
    "۱۲۳٫۴", "۱e۳", "۱۰^۲", "१२+३", "๑๒",
    "\U0001d7cf+\U0001d7d0", "\U0001d7cf\U0001d7d0\U0001d7d1", "\t1 +\n2", "1 + 2", "　 5 　",
    "1​+1", "1﻿+1", "​1", "1 * 2", "2 pi", "1 000", "1 000+1", "1\x1c+1",
    "1\x85+1", "1᠎+1",
    # --- numbers
    "0.1+0.2", "0.1*3", "1/3", "2/3", "10/3", "1/3*3", "100/3", "1e15+0.5", "1e15", "1e14", "999999999999999",
    "999999999999999.5", "1000000000000000", "123456789012345", "123456789012345.6", "123456789012345678",
    "1234567890123456789012", "0.000001234", "0.0001", "0.00001", "1e-5", "1e-4", "1e-6", "1.5e-7", "123456.789",
    "-1234567.891", "1234567890123.45", "-0.5", "-0", "-0.0", "0", "0.0", "00", "007", "1e0", "1e1", "1e5", "1e+5",
    "1e-5", "1E5", "1e", "1e+", "1.e5", ".1e1", "1.5e3", "1.5e-3", "12345.6789e-3", "0.1+0.7", "4.35*100", "1.1*1.1",
    "3*1.1", "1e22", "1e23", "1e21+1", "1e-7", "1e-300*1e-300", "1e308", "1e-323", "1" * 18, "1" * 25, "1" * 40,
    "1" * 309, "1" * 400, "9" * 400, "0." + "0" * 400 + "1", "." + "0" * 20 + "5", "123456789.123456789",
    "9999999999999.99", "99999999999999.99", "999999999999999.9", "0.1+0.2-0.3", "1-0.9", "1e16+1", "2^53", "2^53+1",
    "2^63", "2^64", "2^100", "10^15", "10^14", "10^16", "10^22", "10^23", "10^-5", "5^20", "7^30", "3^100", "99^99",
    "123456789*987654321", "999999999999*999999999999", "0.5+0.5", "0.5-0.5", "-0.5+0.5", "1-1", "-1+1", "0*-1",
    "-0*5", "0/-5", "-0/5", "0^1", "-0^1", "(-0)^1", "(-0)^2", "-(0)", "-(0+0)", "0*-0",
]

EXPR_ANS = [
    ("ans", 0.0), ("ans", 5.5), ("ans", -0.0), ("ans", 1e300), ("ans*2", 1e300), ("ans*ans", 1e200), ("ans*ans", 1e154),
    ("ans+1", -0.0), ("1/ans", 0.0), ("1/ans", -0.0), ("2ans", 3.0), ("ans!", 5.0), ("ans!", 5.5), ("ans!", -1.0),
    ("ans!", 170.0), ("ans!", 171.0), ("sin ans", 30.0), ("sin ans", 90.0), ("tan ans", 90.0), ("ans%", 50.0),
    ("100+ans%", 10.0), ("ans^ans", 2.0), ("ans^ans", 10.0), ("ans^ans", 200.0), ("ans mod 3", 10.0),
    ("ans mod 3", -10.0), ("ans mod ans", 7.0), ("ans mod ans", 0.0), ("sqrt ans", 2.0), ("sqrt ans", -2.0),
    ("ln ans", 1e-300), ("log ans", 1000.0), ("ans+ans", 0.1), ("ans*3", 0.1), ("ans/3", 1.0), ("(ans)", 123.456),
    ("ans(2)", 4.0), ("ans ans", 4.0), ("-ans", 0.0), ("ans-ans", 1e300), ("round ans", 2.5), ("round ans", -2.5),
    ("floor ans", -0.5), ("ceil ans", -0.5), ("abs ans", -1e-10), ("exp ans", 710.0), ("exp ans", 1.0),
    ("ans", 1e-10), ("ans", 123456789012345678.0), ("ans", 0.1 + 0.2), ("ANS+1", 1.0), ("ans+10%", 200.0),
]


def nest(open_, close, n, core):
    return open_ * n + core + close * n


EXPR_DEEP = [
    # Python's recursion limit (1000) decides these. Counts stay far from the boundary (~165 brackets) on purpose.
    nest("(", ")", 20, "1"), nest("(", ")", 50, "1+1"), nest("(", ")", 100, "2*3"), nest("(", ")", 120, "7"),
    "(" * 120 + "7", nest("(", ")", 200, "1"), nest("(", ")", 300, "1"), nest("(", ")", 500, "1"),
    "(" * 200, "(" * 500 + "1", "((" * 100 + "1" + "))" * 100, "(1+" * 100 + "1" + ")" * 100, "(1+" * 250 + "1",
    "-" * 100 + "1", "-" * 101 + "1", "-" * 500 + "1", "-" * 2000 + "1", "+" * 500 + "1", "+-" * 250 + "1",
    "sin " * 50 + "30", "sin " * 100 + "30", "sqrt " * 40 + "16", "abs " * 100 + "-3", "sin " * 400 + "30",
    "abs " * 1000 + "1", "sin(" * 40 + "30" + ")" * 40, "sin(" * 300 + "30" + ")" * 300, "2^" * 40 + "1",
    "1+" * 500 + "1", "1*" * 1000 + "1", "1-" * 999 + "1", "1+(" * 100 + "1" + ")" * 100,
]

FUNCS = ["sin", "cos", "tan", "asin", "acos", "atan", "ln", "log", "log2", "sqrt", "cbrt", "abs", "exp", "floor", "ceil",
         "round", "√"]
BINOPS = ["+", "-", "*", "/", "^", " mod ", "×", "÷", "**", "+", "-", "*", "/", "^"]
ANS_POOL = [0.0, 1.0, -1.0, 2.5, -2.5, 123.456, 1e10, 1e-10, 1e300, -0.0, 170.0, 90.0, 30.0, 0.5]


def rnd_atom(r):
    c = r.random()
    if c < 0.40:
        return str(r.randint(0, 20))
    if c < 0.55:
        return str(r.randint(0, 1000))
    if c < 0.68:
        return f"{r.randint(0, 99)}.{r.randint(0, 999)}"
    if c < 0.72:
        return r.choice([".5", "5.", "0.1", "0.2", "1e3", "2.5e-3", "1E5", "1e308", "5e-324", "1e999"])
    if c < 0.78:
        return conv_digits(str(r.randint(0, 999)), r.choice(DIGIT_BASES[:5]))
    if c < 0.80:
        return r.choice(["123456789012345678", "99999999999999.99", "0.000001234", "1e15", "1e16"])
    return r.choice(["pi", "e", "tau", "ans", "π", "PI", "Ans", "pi", "e"])


def rnd_expr(r, d):
    sp = r.choice(["", "", " ", "  "])
    if d <= 0 or r.random() < 0.22:
        return rnd_atom(r)
    c = r.random()
    if c < 0.42:
        return rnd_expr(r, d - 1) + sp + r.choice(BINOPS) + sp + rnd_expr(r, d - 1)
    if c < 0.52:
        return "(" + sp + rnd_expr(r, d - 1) + sp + ")"
    if c < 0.62:
        return r.choice(["-", "+", "-", "−"]) + sp + rnd_expr(r, d - 1)
    if c < 0.78:
        f = r.choice(FUNCS)
        if r.random() < 0.7:
            return f + sp + "(" + rnd_expr(r, d - 1) + ")"
        return f + " " + rnd_expr(r, d - 1)
    if c < 0.84:
        return rnd_expr(r, d - 1) + r.choice(["!", "!", " !"])
    if c < 0.91:
        return rnd_expr(r, d - 1) + r.choice(["%", "%", "٪"])
    if c < 0.96:
        return rnd_atom(r) + r.choice(["", " "]) + r.choice(["(" + rnd_expr(r, d - 1) + ")", "pi", "sin(30)", "e"])
    return "(" + rnd_expr(r, d - 1)  # left open: auto-closed


EXPR_JUNK = list("()+-*/^!%.,e πx_$=×÷−") + ["mod", "sin", "**", "٪", "۵", " "]


def rnd_expr_input(r):
    s = rnd_expr(r, r.randint(1, 5))
    if r.random() < 0.28:
        for _ in range(r.randint(1, 2)):
            if not s:
                break
            op, p = r.choice("idsr"), r.randrange(len(s))
            if op == "i":
                s = s[:p] + r.choice(EXPR_JUNK) + s[p:]
            elif op == "d":
                s = s[:p] + s[p + 1:]
            elif op == "s" and p + 1 < len(s):
                s = s[:p] + s[p + 1] + s[p] + s[p + 2:]
            elif op == "r":
                s = s[:p] + r.choice(EXPR_JUNK) + s[p + 1:]
    return s


TRIG = re.compile(r"sin|cos|tan", re.I)


def gen_expression():
    r = random.Random(SEED)
    cases = []
    for t in EXPR_HAND + EXPR_DEEP:
        cases.append(ref_expr(t, True, 0.0))
        if TRIG.search(t):
            cases.append(ref_expr(t, False, 0.0))
    for t, a in EXPR_ANS:
        cases.append(ref_expr(t, True, a))
        if TRIG.search(t):
            cases.append(ref_expr(t, False, a))
    for _ in range(1800):
        s = rnd_expr_input(r)
        cases.append(ref_expr(s, r.random() < 0.6, r.choice(ANS_POOL)))
    return cases


# ----------------------------------------------------------------------------- format_extra
def py_fixed(x, d, grouping, plus):
    return format(x, ("+" if plus else "") + ("," if grouping else "") + f".{d}f")


def py_g(x, p):
    return format(x, f".{p}g")


FMT_SPECIAL = [
    0.0, 0.5, 1.0, 1.5, 2.5, 3.5, 0.125, 0.375, 0.625, 0.875, 2.675, 1.005, 1.115, 0.045, 0.0005, 0.00049999, 1e-9, 1e-7,
    1e-5, 1e-4, 0.0001234, 0.00009999995, 99.99, 99.995, 99.9999, 999.995, 999.9995, 9999.99999, 1e3, 1e4, 1e5, 123456.789,
    999999.5, 1e6, 1e7, 1234567.891, 99999999.5, 1e9, 999999999.9999, 1e12, 123456789012345678.0, 1e15, 1e16, 1e17, 1e21,
    1e22, 1e23, 1e100, 1e300, 1.7976931348623157e308, 5e-324, 2.2250738585072014e-308, 0.1, 0.2, 0.3, 0.1 + 0.2, 1 / 3,
    2 / 3, 9.9999995, 9.5, 99.5, 123456789.0, 0.000123456789, 12345.6789, 1234.5, 100.0, 10.0, 0.05, 0.0625,
    4503599627370496.5, 9007199254740993.0, 0.30000000000000004, 1.0000000000000002, 0.9999999999999999,
]
FMT_NEG0 = -0.0


def fixed_row(x, d, grouping, plus):
    return {"fn": "fixed", "x": x, "decimals": d, "grouping": grouping, "plus": plus,
            "out": py_fixed(x, d, grouping, plus)}


def g_row(x, p):
    return {"fn": "g", "x": x, "significant": p, "grouping": False, "plus": False, "out": py_g(x, p)}


def rnd_float(r):
    e = r.uniform(-12, 18)
    return r.choice([-1, 1]) * r.random() * 10 ** e


def gen_format():
    r = random.Random(SEED)
    rows = []
    specials = FMT_SPECIAL + [-v for v in FMT_SPECIAL if v != 0.0] + [FMT_NEG0]
    combos = [(False, False), (True, False), (False, True), (True, True)]
    # 1) every special value x every decimals 0..8 (grouping/plus drawn at random), plus all 4 combos at d=2
    for x in specials:
        for d in range(9):
            rows.append(fixed_row(x, d, r.random() < 0.5, r.random() < 0.3))
        for gp, pl in combos:
            rows.append(fixed_row(x, 2, gp, pl))
    # 2) exact ties: k/8 and odd k/16 (and k/32 at 4..5 decimals), half-integers
    for k in range(-64, 65):
        for d in range(4):
            rows.append(fixed_row(k / 8, d, r.random() < 0.5, r.random() < 0.3))
    for k in range(-33, 34, 2):
        for d in range(5):
            rows.append(fixed_row(k / 16, d, r.random() < 0.5, r.random() < 0.3))
    for k in range(-15, 16, 2):
        for d in (4, 5):
            rows.append(fixed_row(k / 32, d, r.random() < 0.5, False))
    # 3) random magnitudes
    for _ in range(1100):
        rows.append(fixed_row(rnd_float(r), r.randint(0, 8), r.random() < 0.5, r.random() < 0.3))
    # 4) short decimals (2.675 style) and integer-valued doubles
    for _ in range(900):
        rows.append(fixed_row(round(r.uniform(-1e6, 1e6), r.randint(0, 6)), r.randint(0, 8), r.random() < 0.5,
                              r.random() < 0.3))
    for _ in range(250):
        rows.append(fixed_row(float(r.randint(-10 ** 12, 10 ** 12)), r.randint(0, 8), r.random() < 0.5, False))
    # 5) 'g': every special x every significant 1..17 (specials subset keeps the file small), ties, random
    for x in FMT_SPECIAL[::2] + [-v for v in FMT_SPECIAL[1::4]] + [FMT_NEG0]:
        for p in range(1, 18):
            rows.append(g_row(x, p))
    for k in range(-64, 65, 3):
        for p in (1, 2, 3):
            rows.append(g_row(k / 8, p))
    for x in (1.5, 2.5, 12.5, 125.0, 1250.0, 0.375, 0.0125, 1e5 + 0.5, 9.5, 99.5, 999.5, 9.9999995, 0.00009999995):
        for p in range(1, 8):
            rows.append(g_row(x, p))
    for _ in range(800):
        rows.append(g_row(rnd_float(r), r.randint(1, 17)))
    for _ in range(350):
        rows.append(g_row(round(r.uniform(-1e6, 1e6), r.randint(0, 6)), r.randint(1, 17)))
    # 6) non-finite (x is the tagged string in the file)
    for x in (math.nan, INF, -INF):
        for d in (0, 2, 8):
            for gp, pl in combos:
                rows.append(fixed_row(x, d, gp, pl))
        for p in (1, 6, 12, 17):
            rows.append(g_row(x, p))
    n_fixed_g = len(rows)

    # 7) helpers used by the calculators (golden does not cover ax / dflt): {fn, x, out}
    def helper(fn, f, xs):
        for x in xs:
            rows.append({"fn": fn, "x": x, "out": f(x)})

    edge = [0.0, FMT_NEG0, 1e-9, -1e-9, 1e-8, 5e-9, 4.9999999e-9, 0.5, 0.99999999, 0.999995, 1.0, 1.00005, 1.5, 999.99995,
            999.995, 999.9949, 1000.0, 1000.005, 1234.5, 12345.678, 0.00000001, 0.000000005, 0.123456789, 100.0, 0.125,
            1.00004999, 1.00005, 2.00005, 9999.995, 99999.995, 1e6, 1e9, 1e15, 1e300, 123456789012.345, 0.0001, 0.05,
            -0.5, -1.0, -999.995, -1000.0, -1234.5, -0.99999999, math.nan, INF, -INF]
    rnd_mixed = [rnd_float(r) for _ in range(300)]
    helper("num", R.num, edge + [-v for v in edge if v != 0.0 and v == v and abs(v) != INF] + rnd_mixed)
    ax_edge = [0.0, 9999.0, 9999.9, 9999.99, 9999.999, 9999.9999, 10000.0, 10000.4, 10049.0, 10050.0, 12345.0, 99999.0, 99949.0,
               99950.0, 999949.0, 999950.0, 999999.0, 999999.5, 1e6, 1.0005e6, 1.0004e6, 9.995e6, 9.994e6, 99999999.0, 999499999.0,
               999500000.0, 999999999.0, 1e9, 1.5e9, 2.5e12, 1e15, 1e300, 5.0, 0.5, 123.456, 1234.5, 0.0001, 1e-9, math.nan,
               INF, -INF]
    helper("ax", R.ax, ax_edge + [-v for v in ax_edge if v == v and abs(v) != INF and v != 0.0]
           + [rnd_float(r) for _ in range(250)])
    helper("dflt", R.dflt, [0.0, FMT_NEG0, 0.05, 10.0, 1.0, 0.5, 100.0, 0.1, 0.25, 1e5, 123456.0, 1234567.0, 1e-5, 1e-4,
                            0.00012345678, 1e16, 1e22, 1.5, 2.5, 99.99, 0.3, 0.1 + 0.2, 1 / 3, 1e300, 5e-324, math.nan, INF, -INF]
           + [rnd_float(r) for _ in range(150)])
    for fn, f in (("money", R.money), ("smoney", R.smoney), ("pct", R.pct)):
        helper(fn, f, [0.0, FMT_NEG0, 0.005, 0.015, 0.025, 0.125, 0.994, 0.995, 1.005, 999.995, 1234.5, -0.004, -0.005, -0.006,
                       1e15, 1e300, math.nan, INF, -INF, -1234567.891] + [rnd_float(r) for _ in range(130)])
    helper("tone", R.tone, [0.0, FMT_NEG0, 1.0, -1.0, 5e-324, -5e-324, 1e300, -1e300, math.nan, INF, -INF, 0.001, -0.001])
    ties = [k / 2 for k in range(-41, 42)] + [2.5000000000000004, 2.4999999999999996, 0.49999999999999994, 0.5000000000000001,
                                              -0.49999999999999994, -0.5000000000000001, 4503599627370495.5, 4503599627370496.0,
                                              123456789012345.5, 999999999999999.5, 1e15, -1e15, 0.0, FMT_NEG0]
    for x in ties + [r.uniform(-1e6, 1e6) for _ in range(120)] + [float(r.randint(-10 ** 6, 10 ** 6)) / 4 for _ in range(60)]:
        rows.append({"fn": "round", "x": x, "out": round(x)})
    return rows, n_fixed_g


# ----------------------------------------------------------------------------- mc_extra
def key_from_seed(seed):
    n = abs(seed)
    key = []
    while True:
        key.append(n & 0xFFFFFFFF)
        n >>= 32
        if not n:
            return key


def seed_json(seed):
    """Seeds that fit Dart's int are JSON integers; larger ones are written as the (exact) float they come from,
    because Dart's jsonDecode returns a double for them (convert with BigInt.from)."""
    if abs(seed) < 2 ** 63:
        return seed
    f = float(seed)
    assert int(f) == seed, seed
    return f


MC_SEEDS = [0, 1, 2 ** 31, 2 ** 32 - 1, 2 ** 32, 2 ** 53, 10 ** 15, int(1e20), 2 ** 63 - 1, 2 ** 63, 2 ** 64, -1, -(2 ** 32)]
MC_WINDOWS = (308, 620)  # MT19937 regenerates its state every 312 doubles (624 words): straddle 312 and 624
MC_NS = [1, 2, 59, 60, 61, 62, 66, 70, 90, 100, 120, 150, 210, 250]  # n >= 61 -> k = 60 and exact .5 ties for some i
MC_PARAMS = [(10000.0, 0.45, 2.0, 0.01), (10000.0, 0.5, 1.0, 0.02), (500.0, 0.3, 4.0, 0.05), (1000.0, 0.6, 1.5, 0.5),
             (1.0, 0.55, 0.5, 0.1), (250000.0, 0.4, 3.0, 0.005)]


def gen_mc():
    rng_rows = []
    for seed in MC_SEEDS:
        rnd = random.Random(seed)
        draws = [rnd.random() for _ in range(max(MC_WINDOWS) + 16)]
        rng_rows.append({"seed": seed_json(seed), "key": key_from_seed(seed), "first": draws[:16],
                         "windows": [{"from": a, "vals": draws[a:a + 16]} for a in MC_WINDOWS]})

    def run(start, w, rr, risk, n, sims, seed):
        idxs, cols, finals, mdds = R.mc_run(start, w, rr, risk, n, sims, seed)
        return {"args": {"start": start, "w": w, "rr": rr, "risk": risk, "n": n, "sims": sims, "seed": seed_json(seed)},
                "mt_key": key_from_seed(seed), "idxs": idxs, "cols": cols, "finals": finals, "mdds": mdds}

    runs = []
    for i, n in enumerate(MC_NS):
        for j in range(3):  # three (seed, params) pairs per n, rotating through all seeds and parameter sets
            seed = MC_SEEDS[(i * 3 + j) % len(MC_SEEDS)]
            start, w, rr, risk = MC_PARAMS[(i + 2 * j) % len(MC_PARAMS)]
            runs.append(run(start, w, rr, risk, n, 3 + (i + j) % 4, seed))
    # edge parameters (all valid for the reference; every seed above is exercised in the rng section)
    runs += [
        run(10000.0, 0.0, 2.0, 0.01, 90, 3, 5),             # never wins
        run(10000.0, 1.0, 2.0, 0.01, 90, 3, 5),             # always wins
        run(10000.0, 0.5, 2.0, 1.0, 90, 3, 6),              # risk 100%: account goes to 0.0
        run(10000.0, 0.5, 0.0, 0.01, 90, 3, 7),             # rr 0: no gain
        run(10000.0, 0.5, 1.0, 0.0, 66, 3, 8),              # risk 0: flat
        run(1e300, 1.0, 100.0, 0.5, 200, 2, 9),             # overflows to inf, then nan (IEEE, no exception in Python)
        run(0.01, 0.5, 2.0, 0.01, 61, 3, 10),
    ]
    ties = [n for n in MC_NS if n >= 60 and any(round(i * n / 60 % 1, 12) == 0.5 for i in range(61))]
    return rng_rows, runs, ties


# ----------------------------------------------------------------------------- MT19937 mirror (independent check)
def mt_doubles(key, count):
    """Pure-Python MT19937 (init_by_array + genrand_res53), used to cross-check keys and the rng section."""
    N, M = 624, 397
    mt = [0] * N
    mt[0] = 19650218
    for i in range(1, N):
        mt[i] = (1812433253 * (mt[i - 1] ^ (mt[i - 1] >> 30)) + i) & 0xFFFFFFFF
    i, j = 1, 0
    for _ in range(max(N, len(key))):
        mt[i] = ((mt[i] ^ ((mt[i - 1] ^ (mt[i - 1] >> 30)) * 1664525)) + key[j] + j) & 0xFFFFFFFF
        i += 1
        j += 1
        if i >= N:
            mt[0] = mt[N - 1]
            i = 1
        if j >= len(key):
            j = 0
    for _ in range(N - 1):
        mt[i] = ((mt[i] ^ ((mt[i - 1] ^ (mt[i - 1] >> 30)) * 1566083941)) - i) & 0xFFFFFFFF
        i += 1
        if i >= N:
            mt[0] = mt[N - 1]
            i = 1
    mt[0] = 0x80000000
    pos = N

    def word():
        nonlocal pos
        if pos >= N:
            for k in range(N):
                y = (mt[k] & 0x80000000) | (mt[(k + 1) % N] & 0x7FFFFFFF)
                mt[k] = mt[(k + M) % N] ^ (y >> 1) ^ (0x9908B0DF if y & 1 else 0)
            pos = 0
        y = mt[pos]
        pos += 1
        y ^= y >> 11
        y ^= (y << 7) & 0x9D2C5680
        y ^= (y << 15) & 0xEFC60000
        y ^= y >> 18
        return y & 0xFFFFFFFF

    out = []
    for _ in range(count):
        a, b = word() >> 5, word() >> 6
        out.append((a * 67108864 + b) / 9007199254740992)
    return out


# ----------------------------------------------------------------------------- orchestration
FILES = ["parse_extra.json", "expression_extra.json", "format_extra.json", "mc_extra.json"]  # part A (phase 01)


def histogram(items):
    h = {}
    for k in items:
        h[k] = h.get(k, 0) + 1
    return dict(sorted(h.items()))


# ----------------------------------------------------------------------------- calculators_extra (phase 02)
# Shape = golden/calculators.json: {"_meta", "settings", "settings_alt", "<id>": [case...], "alt": {"<id>": [case...]}}
# case = {"in": {...}, "out": [[text, tone], ...] | "message", "ctx": {...}}  or  {"in": {...}, "raised": "<Exception>"}
# Inputs follow Page._compute(): required fields are never null (the page answers "Enter: ..." first), optional
# fields may be null, every number is a finite float (parse() cannot produce inf/nan), side/method are the UI options.
CALC_ORDER = ["quick", "pnl", "size", "rr", "scale", "dca", "liq", "fund", "comp", "dd", "kelly", "fib", "pivot"]
CALC_FN = {cid: getattr(R, "c_" + cid) for cid in CALC_ORDER}
CALC_SETTINGS = dict(R.SET)  # {"fee": 0.05, "lev": 10.0, "risk": 1.0, "mmr": 0.5}
MMR_MAIN, MMR_ALT = 0.5, 1.25
ALT_IDS = ["pnl", "size", "liq"]  # the only calculators that read SET["mmr"]
CALC_MIN = 250
# One entry per file; every file has the shape above and stays below 1 MB.
CALC_FILES = {
    "calculators_extra.json": ["quick", "pnl", "size", "rr"],
    "calculators_extra_2.json": ["scale", "dca", "liq", "fund"],
    "calculators_extra_3.json": ["comp", "dd", "kelly", "fib", "pivot"],
}
ALL_FILES = FILES + list(CALC_FILES)
SIDES = ["Long", "Short"]
SPEC = {  # keys in PAGES order; cat = (key, options); opt = optional (nullable) keys; base = valid default inputs
    "quick": dict(keys=["inv", "pct", "cur"], cat=None, opt=["pct", "cur"], base=dict(inv=1000.0, pct=10.0)),
    "pnl": dict(keys=["side", "margin", "lev", "entry", "exit", "fee"], cat=("side", SIDES), opt=["fee"],
                base=dict(margin=1000.0, lev=10.0, entry=100.0, exit=110.0, fee=0.05)),
    "size": dict(keys=["side", "bal", "risk", "entry", "sl", "lev", "fee"], cat=("side", SIDES), opt=["fee"],
                 base=dict(bal=10000.0, risk=1.0, entry=100.0, sl=95.0, lev=10.0, fee=0.05)),
    "rr": dict(keys=["side", "entry", "sl", "tp", "wr", "risk"], cat=("side", SIDES), opt=["wr", "risk"],
               base=dict(entry=100.0, sl=95.0, tp=110.0, wr=40.0, risk=100.0)),
    "scale": dict(keys=["side", "entry", "sl", "qty", "fee"] + [f"{k}{i}" for i in range(1, 5) for k in "tc"],
                  cat=("side", SIDES), opt=["fee"] + [f"{k}{i}" for i in range(1, 5) for k in "tc"],
                  base=dict(entry=100.0, sl=95.0, qty=10.0, fee=0.05, t1=105.0, c1=50.0, t2=110.0, c2=50.0)),
    "dca": dict(keys=["side"] + [f"{k}{i}" for i in range(1, 6) for k in "pq"] + ["cur"], cat=("side", SIDES),
                opt=[f"{k}{i}" for i in range(1, 6) for k in "pq"] + ["cur"],
                base=dict(p1=100.0, q1=1.0, p2=90.0, q2=2.0, cur=95.0)),
    "liq": dict(keys=["side", "entry", "lev", "mmr"], cat=("side", SIDES), opt=["mmr"],
                base=dict(entry=100.0, lev=10.0)),
    "fund": dict(keys=["side", "notional", "rate", "hours", "days", "margin"], cat=("side", SIDES), opt=["margin"],
                 base=dict(notional=10000.0, rate=0.01, hours=8.0, days=7.0, margin=1000.0)),
    "comp": dict(keys=["start", "g", "n", "add", "target"], cat=None, opt=["add", "target"],
                 base=dict(start=1000.0, g=5.0, n=12.0)),
    "dd": dict(keys=["dd", "peak", "cur"], cat=None, opt=["dd", "peak", "cur"], base=dict(dd=20.0)),
    "kelly": dict(keys=["wr", "aw", "al", "streak", "n"], cat=None, opt=["streak", "n"],
                  base=dict(wr=45.0, aw=2.0, al=1.0, streak=5.0, n=100.0)),
    "fib": dict(keys=["side", "high", "low", "cur"], cat=("side", ["Up move", "Down move"]), opt=["cur"],
                base=dict(high=100.0, low=50.0)),
    "pivot": dict(keys=["method", "high", "low", "close"],
                  cat=("method", ["Classic", "Fibonacci", "Camarilla", "Woodie"]), opt=[],
                  base=dict(high=110.0, low=90.0, close=100.0)),
}
INF_MAX = 1.7976931348623157e308
BOUND = [0.0, -0.0, 1e-9, 0.5, 1.0, 99.99, 1e6, 1e12, 1e300, -1.0, -0.5, -1e-9, -1e12]
EXTREME = [5e-324, 1e-300, INF_MAX, -INF_MAX]
SWEEP = [0.0, -0.0, 1e-9, 0.5, 1.0, 99.99, 1e6, 1e12, 1e300, -1.0]


def fl(x):
    return float(x) if isinstance(x, (int, float)) and not isinstance(x, bool) else x


def mk(cid, cat_val, ov):
    sp = SPEC[cid]
    v = {}
    for k in sp["keys"]:
        if sp["cat"] and k == sp["cat"][0]:
            v[k] = cat_val
        else:
            v[k] = fl(ov[k]) if k in ov else fl(sp["base"].get(k))
    return v


def sig(x, n=6):
    return float(f"{x:.{n}g}")


def rprice(r, lo=-3.0, hi=5.0):
    return sig(10 ** r.uniform(lo, hi), r.choice([3, 4, 6]))


def wide(r):
    x = 10 ** r.uniform(-12, 15) * r.choice([1, 1, -1])
    return sig(x, r.choice([3, 6, 17]))


def nxt(x, toward):
    return math.nextafter(x, toward)


# ----------------------------------------------------------------- hand-written branch cases
# HAND[cid](d, mmr) -> list of override dicts; d = +1 for Long/Up move, -1 for Short/Down move (pivot: d = method index).
def h_quick(d, mmr):
    o = [dict(inv=0.0), dict(inv=-0.0), dict(inv=0.0, pct=5.0), dict(inv=-0.0, cur=5.0), dict(inv=0.0, pct=None),
         dict(pct=None, cur=None), dict(inv=-1000.0, pct=None, cur=None), dict(inv=1e-9, pct=None, cur=None)]
    o += [dict(pct=p, cur=None) for p in [0.0, -0.0, 10.0, -10.0, -100.0, -100.0000001, 99.99, 0.5, 1e-9, 1e6, 1e12,
                                          1e300, -1e300, 12.345]]
    o += [dict(pct=None, cur=c) for c in [0.0, -0.0, 1000.0, 1100.0, 900.0, 1e-9, 99.99, 1e12, 1e300, -1e300, -1.0,
                                           1000.0000000000001, 999.9999999999999]]
    o += [dict(pct=0.0, cur=5.0), dict(pct=-0.0, cur=5000.0), dict(pct=10.0, cur=1.0)]
    o += [dict(inv=-1000.0, pct=10.0, cur=None), dict(inv=-1000.0, pct=None, cur=500.0),
          dict(inv=-1000.0, pct=None, cur=-1000.0), dict(inv=1e-9, pct=None, cur=1.0),
          dict(inv=1e300, pct=1e300, cur=None), dict(inv=1e300, pct=-1e300, cur=None),
          dict(inv=INF_MAX, pct=None, cur=-INF_MAX), dict(inv=-INF_MAX, pct=None, cur=INF_MAX),
          dict(inv=1e-300, pct=None, cur=INF_MAX), dict(inv=5e-324, pct=None, cur=1.0),
          dict(inv=1e12, pct=0.5, cur=None), dict(inv=99.99, pct=-99.99, cur=None)]
    return o


def _liq(en, lev, d, mmr):
    return en * (1 - d * (1 / lev - mmr / 100))


def h_pnl(d, mmr):
    en, lev = 100.0, 10.0
    liq = _liq(en, lev, d, mmr)
    win, loss = en * (1 + d * 0.1), en * (1 - d * 0.1)
    o = [dict(exit=win), dict(exit=loss), dict(exit=en), dict(exit=en, fee=None), dict(exit=en, fee=0.0),
         dict(exit=en, fee=-0.0), dict(exit=win, fee=None), dict(exit=loss, fee=None)]
    o += [dict(margin=m, exit=win) for m in [0.0, -0.0, -1.0, 1e-9, 1e6, 1e12, 1e300]]
    o += [dict(lev=x, exit=win) for x in [0.0, -1.0, 0.5, 0.999999, 1.0, 1.0000001, 100.0, 125.0, 199.99, 200.0, 250.0,
                                          1e6, 1e12, 1e300]]
    o += [dict(entry=x, exit=win) for x in [0.0, -0.0, -1.0, 1e-9, 1e6, 1e12, 1e300, 5e-324]]
    o += [dict(exit=x) for x in [0.0, -0.0, -1.0, 1e-9, 0.5, 99.99, 1e6, 1e12, 1e300, INF_MAX]]
    o += [dict(exit=win, fee=f) for f in [0.0, -0.0, 0.05, 0.5, 1.0, 99.99, 100.0, -100.0, 100.0000001, -99.99, 1e6,
                                          -1e6, 1e300, -1e300, 1e-9, -1e-9, 5.0, -0.05]]
    o += [dict(exit=loss, fee=f) for f in [100.0, -100.0, 50.0]]
    # exit exactly at / next to the liquidation price (verdict "beyond liquidation" uses d*(ex-liq) <= 0)
    o += [dict(exit=liq), dict(exit=nxt(liq, en)), dict(exit=nxt(liq, 0.0 if d > 0 else 1e9)),
          dict(exit=liq, fee=None), dict(exit=nxt(liq, en), fee=None)]
    for lv in [1.0, 2.0, 3.0, 50.0, 100.0, 125.0, 200.0, 250.0]:
        lq = _liq(en, lv, d, mmr)
        o += [dict(lev=lv, exit=lq), dict(lev=lv, exit=nxt(lq, en)), dict(lev=lv, exit=win), dict(lev=lv, exit=loss)]
    o += [dict(margin=1e300, lev=1e300, exit=win), dict(margin=1e300, lev=125.0, entry=1e-9, exit=1e300),
          dict(margin=1e-9, lev=1.0, entry=1e300, exit=1e-9), dict(margin=5e-324, lev=1.0, exit=win)]
    return o


def h_size(d, mmr):
    en = 100.0
    sl_ok = en * (1 - d * 0.05)
    o = [dict(sl=sl_ok), dict(sl=en * (1 - d * 0.5)), dict(sl=en * (1 - d * 0.99999)), dict(sl=en * (1 - d * 1e-6)),
         dict(sl=en), dict(sl=en * (1 + d * 0.05)), dict(sl=nxt(en, 0.0 if d > 0 else 1e9)),
         dict(sl=nxt(en, 1e9 if d > 0 else 0.0))]
    o += [dict(bal=x, sl=sl_ok) for x in [0.0, -0.0, -1.0, 1e-9, 99.99, 1e6, 1e12, 1e300]]
    o += [dict(risk=x, sl=sl_ok) for x in [0.0, -0.0, -1.0, 1e-9, 0.5, 5.0, 10.0, 100.0, 100.01, 1e6, 1e300]]
    o += [dict(entry=x, sl=sl_ok) for x in [0.0, -0.0, -1.0, 1e-9, 1e6, 1e12, 1e300]]
    o += [dict(sl=x) for x in [0.0, -0.0, -1.0, 1e-9, 0.5, 99.99, 1e6, 1e12, 1e300, INF_MAX]]
    o += [dict(sl=sl_ok, lev=x) for x in [0.0, -1.0, 0.5, 0.999999, 1.0, 2.0, 3.0, 50.0, 100.0, 200.0, 1e6, 1e300]]
    o += [dict(sl=sl_ok, fee=f) for f in [None, 0.0, -0.0, 1.0, -1.0, -2.5, -2.5000000000000004, -2.4999999999999996,
                                          100.0, -100.0, 1e6, -1e6, 1e300, -1e300, 1e-9]]
    # stop exactly at the liquidation price, next to it, and mp = 100 / > 100
    for lv in [1.0, 1.5, 2.0, 3.0, 5.0, 10.0, 20.0, 50.0, 100.0, 125.0, 200.0]:
        lq = _liq(en, lv, d, mmr)
        o += [dict(lev=lv, sl=lq), dict(lev=lv, sl=nxt(lq, en)), dict(lev=lv, sl=nxt(lq, 0.0 if d > 0 else 1e9))]
    o += [dict(risk=x, lev=1.0, sl=sl_ok) for x in [1.0, 5.0, 5.0000000000000001, 10.0, 2.5, 100.0, 20.0]]
    o += [dict(risk=x, lev=1.0, sl=sl_ok, fee=0.0) for x in [5.0, 2.5, 10.0]]
    o += [dict(bal=1e300, risk=1e300, sl=sl_ok), dict(bal=5e-324, sl=sl_ok), dict(entry=1e-9, sl=1e-9 * (1 - d * 0.5)),
          dict(entry=1e300, sl=1e300 * (1 - d * 0.05), bal=1e300)]
    return o


def h_rr(d, mmr):
    en = 100.0
    sl, tp = en * (1 - d * 0.05), en * (1 + d * 0.10)
    o = [dict(sl=sl, tp=tp)]
    o += [dict(sl=sl, tp=en * (1 + d * x)) for x in [0.01, 0.0499, 0.05, 0.0500001, 0.0999, 0.1, 0.1000001, 0.2, 1.0, 1e6]]
    o += [dict(sl=en * (1 - d * 0.1), tp=en * (1 + d * x)) for x in [0.05, 0.1, 0.1000000001, 0.2, 0.2000000001]]
    o += [dict(entry=x, sl=sl, tp=tp) for x in [0.0, -0.0, -1.0]]
    o += [dict(sl=x, tp=tp) for x in [0.0, -0.0, -1.0, en, en * (1 + d * 0.05), 1e300]]
    o += [dict(sl=sl, tp=x) for x in [0.0, -0.0, -1.0, en, en * (1 - d * 0.05), 1e300]]
    o += [dict(sl=sl, tp=tp, wr=x) for x in [None, 0.0, -0.0, 100.0, 50.0, 33.3333, -10.0, 150.0, 1e300, 1e-9, 99.99]]
    o += [dict(sl=sl, tp=tp, risk=x) for x in [None, 0.0, -0.0, -50.0, 1e-9, 1e12, 1e300, 99.99]]
    o += [dict(sl=sl, tp=tp, wr=None, risk=None)]
    o += [dict(entry=1.0, sl=0.5 if d > 0 else 1e300, tp=1e300 if d > 0 else 0.5, wr=x) for x in [0.0, 50.0, None]]
    o += [dict(entry=1e-9, sl=1e-300 if d < 0 else 5e-10, tp=1e300 if d > 0 else 1e-300)]
    o += [dict(entry=1e300, sl=nxt(1e300, 0.0 if d > 0 else INF_MAX), tp=nxt(1e300, INF_MAX if d > 0 else 0.0))]
    o += [dict(entry=INF_MAX, sl=1e300 if d > 0 else INF_MAX, tp=INF_MAX if d > 0 else 1e300)]
    return o


def h_scale(d, mmr):
    en = 100.0
    t = lambda x: en * (1 + d * x)
    o = [dict(t1=t(0.05), c1=100.0, t2=None, c2=None), dict(t1=t(0.05), c1=50.0, t2=t(0.1), c2=50.0),
         dict(t1=t(0.05), c1=30.0, t2=None, c2=None), dict(t1=t(0.01), c1=1.0, t2=None, c2=None),
         dict(t1=t(0.01), c1=100.0, t2=None, c2=None), dict(t1=t(0.5), c1=100.0, t2=None, c2=None),
         dict(t1=t(0.05), c1=25.0, t2=t(0.1), c2=25.0, t3=t(0.15), c3=25.0, t4=t(0.2), c4=25.0),
         dict(t1=t(0.05), c1=33.3, t2=t(0.1), c2=33.3, t3=t(0.15), c3=33.4),
         dict(t1=t(0.05), c1=33.33, t2=t(0.1), c2=33.33, t3=t(0.15), c3=33.33),
         dict(t1=t(0.05), c1=33.3333, t2=t(0.1), c2=33.3333, t3=t(0.15), c3=33.3334),
         dict(t1=None, c1=None, t2=t(0.05), c2=100.0), dict(t1=None, c1=None, t2=None, c2=None, t3=None, c3=None,
                                                          t4=t(0.05), c4=100.0),
         dict(t1=None, c1=None, t2=None, c2=None), dict(t1=None, c1=None, t2=None, c2=None, t3=t(0.1), c3=60.0),
         dict(t1=None, c1=None, t2=None, c2=None, t3=None, c3=None, t4=None, c4=None),
         dict(t1=t(0.05), c1=40.0, t2=t(0.1), c2=60.0), dict(t1=t(0.05), c1=40.0, t2=t(0.1), c2=60.0001),
         dict(t1=t(0.05), c1=40.0, t2=t(0.1), c2=60.00010000000001), dict(t1=t(0.05), c1=40.0, t2=t(0.1), c2=60.0000999),
         dict(t1=t(0.05), c1=50.0, t2=t(0.1), c2=50.0001), dict(t1=t(0.05), c1=50.0, t2=t(0.1), c2=50.00011),
         dict(t1=t(0.05), c1=99.999, t2=None, c2=None), dict(t1=t(0.05), c1=99.9989999, t2=None, c2=None),
         dict(t1=t(0.05), c1=99.99, t2=None, c2=None), dict(t1=t(0.05), c1=100.0, t2=t(0.1), c2=0.00005),
         dict(t1=t(0.05), c1=60.0, t2=t(0.1), c2=60.0), dict(t1=t(0.05), c1=100.0, t2=t(0.1), c2=100.0)]
    for i in range(1, 5):
        a = {f"t{j}": (t(0.05 * j) if j < i else None) for j in range(1, 5)}
        a.update({f"c{j}": (10.0 if j < i else None) for j in range(1, 5)})
        for tv, cv in [(None, 50.0), (t(0.05 * i), None), (0.0, 50.0), (-0.0, 50.0), (-1.0, 50.0), (t(0.05 * i), 0.0),
                       (t(0.05 * i), -0.0), (t(0.05 * i), -5.0), (t(0.05 * i), 100.0001), (t(0.05 * i), 100.0),
                       (en, 50.0), (t(-0.05 * i), 50.0), (t(0.05 * i) if i else 0.0, 1e300)]:
            b = dict(a)
            b[f"t{i}"], b[f"c{i}"] = tv, cv
            o.append(b)
    o += [dict(qty=x) for x in [0.0, -0.0, -1.0, 1e-9, 5e-324, 1e-300, 1e300]]
    o += [dict(entry=x) for x in [0.0, -0.0, -1.0, 1e-9]]
    o += [dict(sl=x) for x in [0.0, -0.0, -1.0, en, t(0.05)]]
    o += [dict(fee=f) for f in [None, 0.0, -0.0, 1.0, -1.0, 100.0, 1e300, -1e300]]
    # gross profit underflows to 0.0 (tone neu) while the risk does not
    o += [dict(entry=1e-100, sl=1e-100 * (1 - d * 0.5), qty=1e-209, fee=None, t1=nxt(1e-100, 1e9 if d > 0 else 0.0), c1=100.0),
          dict(entry=1e-100, sl=1e-100 * (1 - d * 0.5), qty=1e-209, fee=0.05, t1=nxt(1e-100, 1e9 if d > 0 else 0.0), c1=100.0),
          dict(entry=1e-100, sl=1e-100 * (1 - d * 0.5), qty=1e-209, fee=-0.05, t1=nxt(1e-100, 1e9 if d > 0 else 0.0), c1=100.0)]
    o += [dict(t1=1e300 if d > 0 else 1e-9, c1=100.0, t2=None, c2=None), dict(qty=1e300, t1=t(0.05), c1=50.0),
          dict(qty=5e-324, t1=t(0.05), c1=50.0), dict(qty=1e-300, t1=t(0.05), c1=100.0),
          dict(entry=1e300, sl=1e300 * (1 - d * 0.1), t1=1e300 * (1 + d * 0.1), c1=100.0, qty=1e300)]
    return o


def h_dca(d, mmr):
    o = [dict(), dict(cur=None), dict(cur=0.0), dict(cur=-0.0), dict(cur=-5.0), dict(cur=1e-9), dict(cur=1e300),
         dict(cur=-1e300)]
    o += [dict(p1=None, q1=None, p2=None, q2=None), dict(p1=None, q1=None, p2=None, q2=None, cur=50.0),
          dict(p1=None, q1=None, p2=90.0, q2=2.0), dict(p1=100.0, q1=None), dict(p1=None, q1=1.0)]
    for i in range(1, 6):
        a = {f"p{j}": (90.0 + j if j < i else None) for j in range(1, 6)}
        a.update({f"q{j}": (1.0 + j if j < i else None) for j in range(1, 6)})
        for pv, qv in [(None, 1.0), (100.0, None), (0.0, 1.0), (-0.0, 1.0), (-1.0, 1.0), (100.0, 0.0), (100.0, -0.0),
                       (100.0, -1.0), (0.0, 0.0), (1e-300, 1e-300), (1e300, 1e300), (100.0, 1e300), (1e-9, 1e-9),
                       (5e-324, 1.0), (INF_MAX, 2.0), (50.0, 5e-324), (99.99, 99.99)]:
            b = dict(a)
            b[f"p{i}"], b[f"q{i}"] = pv, qv
            if i == 1:
                b["p2"], b["q2"] = 90.0, 2.0
            o.append(b)
    full = {f"{k}{j}": v for j, (p, q) in enumerate([(100, 1), (95, 2), (90, 3), (85, 4), (80, 5)], 1)
            for k, v in (("p", float(p)), ("q", float(q)))}
    o += [dict(full), dict(full, cur=60.0), dict(full, cur=200.0), dict(full, cur=0.0), dict(full, cur=-3.0),
          dict(full, cur=90.0), dict(p1=100.0, q1=1.0, p2=None, q2=None, p3=50.0, q3=1.0, p4=None, q4=None, p5=150.0,
                                    q5=2.0, cur=100.0)]
    o += [dict(p1=100.0, q1=1.0, p2=None, q2=None, cur=100.0), dict(p1=100.0, q1=2.0, p2=100.0, q2=3.0, cur=100.0),
          dict(p1=1e-300, q1=1e-300, p2=None, q2=None, cur=1.0), dict(p1=1e-300, q1=1e-300, p2=None, q2=None),
          dict(p1=1e300, q1=1e300, p2=None, q2=None, cur=1e300), dict(p1=INF_MAX, q1=INF_MAX, cur=1.0),
          dict(p1=5e-324, q1=1.0, p2=None, q2=None, cur=1.0), dict(p1=1.0, q1=1e308, p2=1.0, q2=1e308, cur=2.0)]
    return o


def h_liq(d, mmr):
    o = [dict(), dict(mmr=0.0), dict(mmr=-0.0), dict(mmr=mmr), dict(mmr=-0.5), dict(mmr=-1e-9), dict(mmr=1e-9),
         dict(mmr=0.5), dict(mmr=1.25), dict(mmr=10.0), dict(mmr=99.99), dict(mmr=1e300)]
    o += [dict(entry=x) for x in [0.0, -0.0, -1.0, 1e-9, 99.99, 1e6, 1e12, 1e300, 5e-324, INF_MAX]]
    o += [dict(entry=-1.0, lev=0.5), dict(entry=0.0, lev=0.0), dict(entry=0.0, mmr=1e9)]
    o += [dict(lev=x) for x in [0.0, -0.0, -1.0, 0.5, 0.999999, 1.0, 1.0000001, 2.0, 10.0, 19.99, 19.999999, 20.0,
                                20.000001, 49.99, 49.999999, 50.0, 50.000001, 79.99, 80.0, 100.0, 199.99, 200.0, 1e6,
                                1e12, 1e300]]
    for lv in [1.0, 1.5, 2.0, 3.0, 10.0, 20.0, 50.0, 80.0, 99.0, 100.0, 125.0, 200.0, 1000.0, 1234567.0, 1e6, 1e15]:
        lim = 100 / lv
        for m in [None, 0.0, lim, nxt(lim, 0.0), nxt(lim, 1e9), lim / 2, lim * 2, 0.5 * lim]:
            o.append(dict(lev=lv, mmr=m))
    o += [dict(lev=100.5), dict(lev=33.333333), dict(lev=1e-9, mmr=0.0), dict(lev=0.5, mmr=0.0),
          dict(lev=1e300, mmr=0.0), dict(lev=1e300, mmr=1e-300), dict(lev=2.5, mmr=39.999), dict(lev=2.5, mmr=40.0),
          dict(entry=5e-324, lev=2.0), dict(entry=1e-300, lev=125.0), dict(entry=INF_MAX, lev=1.0, mmr=0.0)]
    return o


def h_fund(d, mmr):
    o = [dict(), dict(margin=None), dict(margin=0.0), dict(margin=-0.0), dict(margin=-5.0), dict(margin=1e-9),
         dict(margin=1e300), dict(margin=5e-324)]
    o += [dict(rate=x) for x in [0.0, -0.0, 0.01, -0.01, 0.03, -0.03, 1e-9, -1e-9, 99.99, -99.99, 1e6, -1e6, 1e300,
                                 -1e300, 100.0, 0.5]]
    o += [dict(rate=x, margin=None) for x in [0.0, -0.0, 0.01, -0.01]]
    o += [dict(notional=x) for x in [0.0, -0.0, -1.0, 1e-9, 99.99, 1e6, 1e12, 1e300, 5e-324, INF_MAX]]
    o += [dict(hours=x) for x in [0.0, -0.0, -1.0, 1e-9, 0.5, 1.0, 4.0, 24.0, 99.99, 1e6, 1e12, 1e300, 5e-324, 1e-320]]
    o += [dict(days=x) for x in [0.0, -0.0, -1.0, 1e-9, 0.5, 1.0, 30.0, 365.0, 1e6, 1e12, 1e300, 5e-324]]
    o += [dict(hours=1e-9, days=1e300), dict(hours=1e-300, days=1e300), dict(hours=5e-324, days=1.0),
          dict(hours=5e-324, days=INF_MAX), dict(notional=1e300, rate=1e300, days=1e300),
          dict(notional=1e300, rate=1e300, hours=1e-300, days=1e300, margin=1e300),
          dict(notional=1e300, rate=0.0, hours=1e-300, days=1e300),
          dict(rate=0.0, margin=None), dict(rate=0.0, hours=5e-324, days=1e300),
          dict(notional=5e-324, rate=1.0, days=1.0, margin=1.0), dict(notional=1e-300, rate=1e-300)]
    o += [dict(hours=1.0, days=1.0 / 24), dict(hours=8.0, days=8.0 / 24), dict(hours=3.0, days=1.0),
          dict(hours=7.0, days=1.0), dict(hours=0.3, days=0.1)]
    return o


def h_comp(d, mmr):
    o = [dict(), dict(add=None), dict(add=0.0), dict(add=-0.0), dict(add=100.0), dict(add=-100.0), dict(add=1e-9),
         dict(add=1e300), dict(add=-1e300), dict(add=-1000.0), dict(add=-1000.0, g=0.0), dict(add=-500.0, g=0.0)]
    o += [dict(start=x) for x in [0.0, -0.0, -1.0, 1e-9, 0.5, 99.99, 1e6, 1e12, 1e300, 5e-324, INF_MAX]]
    o += [dict(g=x) for x in [-101.0, -100.0, -100.0000000001, -99.999999, -99.99, -50.0, -1.0, -0.5, -1e-9, -0.0, 0.0,
                              1e-9, 1e-12, 1e-14, 1e-15, 1e-16, 1e-20, 1e-300, 5e-324, 0.5, 1.0, 99.99, 100.0, 1e6,
                              1e12, 1e300, INF_MAX, -INF_MAX]]
    o += [dict(g=x, add=0.0) for x in [1e-14, 1e-15, 1e-16, 1e-20, 2.2e-14, 2.3e-14, 1.1e-14]]
    o += [dict(n=x) for x in [0.0, -0.0, -1.0, 0.5, 0.999999, 1.0, 1.5, 1.999999, 12.9, 99.99, 1000.0, 1000.5, 1000.99,
                              1001.0, 1e6, 1e12, 1e300, INF_MAX, -INF_MAX, -0.5, -1e-9, 1e-9]]
    o += [dict(g=x, n=1000.0) for x in [0.0, 0.01, -0.01, 1.0]]
    o += [dict(g=1e6, n=60.0), dict(g=1e6, n=500.0), dict(g=1e12, n=40.0), dict(g=1e12, n=1000.0),
          dict(g=1e300, n=2.0), dict(g=1e300, n=1.0), dict(g=1e298, n=2.0), dict(g=99.99, n=1000.0),
          dict(g=100.0, n=1024.0), dict(g=100.0, n=1023.0), dict(start=1e300, g=100.0, n=2.0),
          dict(start=INF_MAX, g=0.0, n=3.0, add=INF_MAX), dict(start=1e300, g=-99.99, n=1000.0, add=-1e300)]
    o += [dict(target=x) for x in [None, 0.0, -0.0, -1.0, 1e-9, 500.0, 1000.0, 1000.0000000000001, 1050.0, 1795.856, 5000.0,
                                   1e6, 1e12, 1e300, INF_MAX]]
    o += [dict(target=x, g=g) for x in [500.0, 1000.0, 1001.0, 2000.0, 1e6] for g in [0.0, -5.0, 1e-9, 0.01]]
    o += [dict(target=x, g=g, add=a, n=1.0) for x, g, a in [(1e12, 1.0, 0.0), (2e6, 0.0, 200.0), (1e5, 0.0, 10.0),
                                                           (1e5, -1.0, 10.0), (5.0, 0.0, -1.0), (900.0, 0.0, -1.0),
                                                           (2e4, 0.001, 1.0), (1e4, 0.0, 1.0), (10000.0, 0.0, 1.0),
                                                           (10999.0, 0.0, 1.0), (11000.0, 0.0, 1.0)]]
    o += [dict(target=x, start=1000.0, g=100.0, add=0.0) for x in [1e300, INF_MAX, 1e100]]
    o += [dict(start=1.0, g=1e-9, n=1000.0, target=2.0), dict(g=-99.99, n=1000.0, target=1e-9),
          dict(add=-100.0, g=-5.0, n=12.0), dict(add=-100.0, g=5.0, n=12.0, start=10.0), dict(add=-1e6, g=0.5)]
    return o


def h_dd(d, mmr):
    o = [dict(), dict(dd=None), dict(dd=None, peak=None, cur=None), dict(dd=None, peak=100.0), dict(dd=None, cur=80.0),
         dict(dd=None, peak=100.0, cur=80.0), dict(dd=10.0, peak=100.0, cur=1.0), dict(dd=5.0, peak=-100.0)]
    o += [dict(dd=x) for x in [0.0, -0.0, -1.0, -1e-9, 1e-9, 0.5, 5.0, 9.99, 9.999999999999998, 10.0, 10.000000000000002,
                               29.99, 29.999999999999996, 30.0, 30.000000000000004, 50.0, 99.99, 99.99999999999999,
                               100.0, 100.0000000001, 1e6, 1e300, 5e-324, INF_MAX, -1e300]]
    o += [dict(dd=x, peak=p) for x in [5.0, 20.0, 50.0] for p in [0.0, -0.0, -100.0, 1e-9, 1000.0, 1e300, 5e-324]]
    o += [dict(dd=None, peak=p, cur=c) for p, c in [(100.0, 100.0), (100.0, 110.0), (100.0, 99.99), (100.0, 95.0),
                                                   (100.0, 90.0), (100.0, 70.0), (100.0, 50.0), (100.0, 1.0),
                                                   (100.0, 1e-9), (100.0, 0.0), (100.0, -0.0), (100.0, -50.0),
                                                   (0.0, 50.0), (-0.0, 50.0), (0.0, 0.0), (0.0, -50.0), (-100.0, -50.0),
                                                   (-100.0, -150.0), (-100.0, 50.0), (1e-9, 5e-10), (1e300, 1e299),
                                                   (1e300, -1e300), (1e300, 1e300), (1e-300, 5e-301),
                                                   (5e-324, 0.0), (5e-324, 5e-324), (INF_MAX, -INF_MAX),
                                                   (-INF_MAX, INF_MAX), (1e12, 1e6), (99.99, 89.99), (1000.0, 999.0),
                                                   (1000.0, 700.0), (1000.0, 300.0), (1000.0, 100.0)]]
    o += [dict(dd=None, peak=1000.0, cur=900.0), dict(dd=None, peak=1000.0, cur=900.0000000000001)]
    return o


def h_kelly(d, mmr):
    o = [dict(), dict(streak=None, n=None), dict(streak=0.0, n=0.0), dict(streak=-0.0, n=-0.0), dict(streak=0.5),
         dict(n=0.5), dict(streak=1.0), dict(streak=50.0), dict(streak=50.9), dict(streak=51.0), dict(streak=-1.0),
         dict(n=1.0), dict(n=5000.0), dict(n=5000.9), dict(n=5001.0), dict(n=-1.0), dict(streak=1e300),
         dict(n=1e300), dict(streak=1.9, n=1.9), dict(streak=3.0, n=3.0), dict(streak=50.0, n=1.0),
         dict(streak=2.0, n=1.0), dict(streak=1.0, n=1.0), dict(streak=50.0, n=300.0), dict(n=2000.0)]
    o += [dict(wr=x) for x in [0.0, -0.0, -1.0, 1e-9, 0.5, 1.0, 50.0, 99.99, 99.99999999999999, 100.0, 100.0000001, 1e6,
                               1e300, 1e-300, 5e-324, 0.01, 0.1, 1e-14, 1e-16]]
    o += [dict(wr=x, n=5000.0) for x in [0.01, 0.0001, 1e-9, 0.02]]
    o += [dict(aw=x) for x in [0.0, -0.0, -1.0, 1e-9, 0.5, 1.0, 99.99, 1e6, 1e300, 5e-324, INF_MAX]]
    o += [dict(al=x) for x in [0.0, -0.0, -1.0, 1e-9, 0.5, 1.0, 99.99, 1e6, 1e300, 5e-324, 1e-320, 1e-300, INF_MAX]]
    o += [dict(aw=0.0, al=0.0), dict(aw=-1.0, al=-1.0), dict(wr=0.0, aw=0.0), dict(wr=100.0, aw=-1.0)]
    # expectancy exactly 0, tiny positive/negative; profit factor 1; kelly sign changes
    o += [dict(wr=50.0, aw=1.0, al=1.0), dict(wr=50.0, aw=2.0, al=2.0), dict(wr=25.0, aw=3.0, al=1.0),
          dict(wr=25.0, aw=3.0000000000000004, al=1.0), dict(wr=25.0, aw=2.9999999999999996, al=1.0),
          dict(wr=20.0, aw=4.0, al=1.0), dict(wr=75.0, aw=1.0, al=3.0), dict(wr=33.3333, aw=2.0, al=1.0),
          dict(wr=10.0, aw=9.0, al=1.0), dict(wr=10.0, aw=9.5, al=1.0), dict(wr=60.0, aw=0.5, al=1.0),
          dict(wr=99.99, aw=1.0, al=1e6), dict(wr=0.01, aw=1e6, al=1.0), dict(wr=45.0, aw=1e-9, al=1e-9),
          dict(wr=45.0, aw=1e300, al=1e-300), dict(wr=45.0, aw=1e300, al=1e300), dict(wr=45.0, aw=1e-300, al=1e300),
          dict(wr=45.0, aw=5e-324, al=1e300), dict(wr=45.0, aw=1e308, al=5e-324), dict(wr=45.0, aw=1.0, al=5e-324),
          dict(wr=45.0, aw=5e-324, al=5e-324), dict(wr=45.0, aw=INF_MAX, al=INF_MAX),
          dict(wr=45.0, aw=INF_MAX, al=1.0), dict(wr=45.0, aw=1.0, al=INF_MAX),
          dict(wr=45.0, aw=1e-320, al=1.0), dict(wr=99.99, aw=1e300, al=1.0), dict(wr=1e-9, aw=1e300, al=1.0)]
    o += [dict(wr=w, streak=s, n=n) for w, s, n in [(45.0, 5.0, 100.0), (90.0, 2.0, 50.0), (10.0, 10.0, 1000.0),
                                                   (50.0, 7.0, 2000.0), (99.0, 1.0, 5000.0), (1.0, 50.0, 5000.0),
                                                   (50.0, 50.0, 5000.0), (30.0, 3.0, 5.0), (70.0, 50.0, 3.0)]]
    return o


def h_fib(d, mmr):
    hi, lo = 100.0, 50.0
    o = [dict(), dict(cur=None)]
    o += [dict(cur=x) for x in [hi, lo, 75.0, 99.99, 50.01, 120.0, 40.0, 0.0, -0.0, -10.0, 1e300, 1e-9, 5e-324,
                                nxt(hi, 1e9), nxt(lo, 0.0), nxt(hi, 0.0), nxt(lo, 1e9)]]
    for rt in [0.0, 0.1, 0.236, 0.382, 0.5, 0.6179, 0.618, 0.6181, 0.7, 0.705, 0.7859, 0.786, 0.7861, 0.9, 1.0, 1.0001,
               -0.0001, 1.272, 2.0]:
        px = hi - rt * (hi - lo) if d > 0 else lo + rt * (hi - lo)
        o += [dict(cur=px)]
    # ratio exactly on the OTE edges (for the straightforward formula used by the reference)
    for rt in [0.618, 0.786]:
        for (h, l) in [(100.0, 50.0), (200.0, 0.0), (1000.0, 1.0), (1.0, 0.0), (10.0, 5.0)]:
            c = h - rt * (h - l) if d > 0 else l + rt * (h - l)
            o += [dict(high=h, low=l, cur=c), dict(high=h, low=l, cur=nxt(c, 0.0)), dict(high=h, low=l, cur=nxt(c, 1e9))]
    o += [dict(high=x) for x in [50.0, 49.99, 0.0, -0.0, -1.0, 1e-9, 50.000000000000007, 1e300, INF_MAX, 5e-324]]
    o += [dict(low=x) for x in [100.0, 100.01, 0.0, -0.0, -1.0, -1e300, 1e-9, 1e300, -INF_MAX, 99.99999999999999]]
    o += [dict(high=100.0, low=100.0), dict(high=0.0, low=0.0), dict(high=-0.0, low=0.0), dict(high=0.0, low=-0.0),
          dict(high=-5.0, low=-10.0), dict(high=-10.0, low=-5.0), dict(high=5.0, low=-5.0, cur=0.0),
          dict(high=1e-9, low=0.0), dict(high=1e-9, low=5e-10, cur=7e-10), dict(high=1e300, low=-1e300),
          dict(high=INF_MAX, low=-INF_MAX, cur=0.0), dict(high=1e300, low=1e299, cur=5e299),
          dict(high=1e6, low=1e-9, cur=5e5), dict(high=99.99, low=0.5, cur=1.0), dict(high=1e12, low=1e6),
          dict(high=5e-324, low=0.0, cur=0.0), dict(high=1e-300, low=5e-301, cur=7e-301),
          dict(high=100.0, low=nxt(100.0, 0.0)), dict(high=nxt(100.0, 1e9), low=100.0, cur=100.0)]
    return o


def h_pivot(m, mmr):  # m = method index
    o = [dict(), dict(close=90.0), dict(close=110.0), dict(close=100.0), dict(close=0.0), dict(close=-0.0),
         dict(close=-5.0), dict(close=1e300), dict(close=-1e300), dict(close=1e-9), dict(close=5e-324),
         dict(close=INF_MAX), dict(close=-INF_MAX), dict(close=89.99), dict(close=110.01)]
    o += [dict(high=x) for x in [90.0, 89.99, 0.0, -0.0, -1.0, 1e-9, 1e300, INF_MAX, 5e-324, 90.00000000000001]]
    o += [dict(low=x) for x in [110.0, 110.01, 0.0, -0.0, -1.0, 1e-9, 1e300, -1e300, -INF_MAX, 109.99999999999999]]
    o += [dict(high=100.0, low=100.0, close=100.0), dict(high=0.0, low=0.0, close=0.0),
          dict(high=-0.0, low=0.0, close=0.0), dict(high=0.0, low=-0.0, close=-0.0),
          dict(high=-5.0, low=-10.0, close=-7.0), dict(high=-10.0, low=-5.0, close=-7.0),
          dict(high=1e-9, low=0.0, close=5e-10), dict(high=1e-9, low=-1e-9, close=0.0),
          dict(high=1e300, low=-1e300, close=0.0), dict(high=INF_MAX, low=-INF_MAX, close=0.0),
          dict(high=INF_MAX, low=0.0, close=INF_MAX), dict(high=1e300, low=1e299, close=5e299),
          dict(high=1e6, low=1e-9, close=5e5), dict(high=99.99, low=0.5, close=1.0), dict(high=1e12, low=1e6, close=1e9),
          dict(high=5e-324, low=0.0, close=0.0), dict(high=1e-300, low=5e-301, close=7e-301),
          dict(high=1.0, low=0.5, close=0.75), dict(high=1000.0, low=999.0, close=999.5),
          dict(high=100.0, low=nxt(100.0, 0.0), close=100.0), dict(high=1.0, low=0.0, close=1.0),
          dict(high=3.0, low=1.0, close=2.0), dict(high=1234.5678, low=1200.1234, close=1210.9999)]
    return o


HAND = dict(quick=h_quick, pnl=h_pnl, size=h_size, rr=h_rr, scale=h_scale, dca=h_dca, liq=h_liq, fund=h_fund,
            comp=h_comp, dd=h_dd, kelly=h_kelly, fib=h_fib, pivot=h_pivot)


# ----------------------------------------------------------------- scenario generators (coherent, mostly valid inputs)
def _d(side):
    return 1 if side in ("Long", "Up move") else -1


def sc_quick(r, mmr):
    inv = rprice(r, 0, 6) * r.choice([1, 1, 1, 1, -1])
    mode = r.randrange(4)
    ov = dict(inv=inv, pct=None, cur=None)
    if mode in (0, 2):
        ov["pct"] = sig(r.uniform(-100, 300), 4)
    if mode in (1, 2):
        ov["cur"] = sig(inv * r.uniform(0, 3), 6)
    return None, ov


def sc_pnl(r, mmr):
    side = r.choice(SIDES)
    d = _d(side)
    en, lev = rprice(r, -2, 5), r.choice([1, 2, 3, 5, 10, 20, 25, 50, 75, 100, 125, sig(r.uniform(1, 150), 3)])
    liq = _liq(en, lev, d, mmr)
    ex = r.choice([en * (1 + d * r.uniform(-0.3, 0.4)), liq * (1 + r.uniform(-0.02, 0.02)), en * (1 + r.uniform(-0.3, 0.4)), en])
    fee = r.choice([None, 0.0, 0.02, 0.05, 0.1, 0.5, 1.0, -0.02, sig(r.uniform(0, 2), 2)])
    return side, dict(margin=rprice(r, 0, 5), lev=lev, entry=en, exit=sig(ex), fee=fee)


def sc_size(r, mmr):
    side = r.choice(SIDES)
    d = _d(side)
    en, lev = rprice(r, -2, 5), r.choice([1, 2, 3, 5, 10, 20, 25, 50, 75, 100, 125, sig(r.uniform(1, 150), 3)])
    u = 10 ** r.uniform(-3, -0.5) * r.choice([1, 1, 1, 1, 1, 1, 1, 1, -1])
    fee = r.choice([None, 0.0, 0.02, 0.05, 0.1, 0.5, -0.02, sig(r.uniform(0, 2), 2)])
    return side, dict(bal=rprice(r, 1, 6), risk=r.choice([0.25, 0.5, 1.0, 2.0, 5.0, 10.0, 50.0, 100.0, sig(r.uniform(0, 12), 3)]),
                      entry=en, sl=sig(en * (1 - d * u)), lev=lev, fee=fee)


def sc_rr(r, mmr):
    side = r.choice(SIDES)
    d = _d(side)
    en = rprice(r, -2, 5)
    a, b = 10 ** r.uniform(-3, -0.4), 10 ** r.uniform(-3, 0)
    s = r.choice([1, 1, 1, 1, 1, 1, -1])
    return side, dict(entry=en, sl=sig(en * (1 - d * a)), tp=sig(en * (1 + d * b * s)),
                      wr=r.choice([None, 0.0, 25.0, 33.3, 40.0, 50.0, 60.0, 100.0, sig(r.uniform(0, 100), 3)]),
                      risk=r.choice([None, 0.0, 10.0, 100.0, 250.5, sig(rprice(r, 0, 4))]))


def sc_scale(r, mmr):
    side = r.choice(SIDES)
    d = _d(side)
    en = rprice(r, -2, 5)
    ov = dict(entry=en, sl=sig(en * (1 - d * 10 ** r.uniform(-2.5, -0.5))), qty=rprice(r, -2, 4),
              fee=r.choice([None, 0.0, 0.05, 0.1, 1.0]))
    k = r.randrange(1, 5)
    rows = sorted(r.sample(range(1, 5), k))
    tot = r.choice([100.0, 100.0, 100.0, 80.0, 50.0, 99.9995, 100.0001, 120.0, 30.0])
    w = [r.uniform(0.2, 1.0) for _ in rows]
    for j, i in enumerate(rows):
        ov[f"t{i}"] = sig(en * (1 + d * 0.02 * (j + 1) * r.uniform(0.5, 3)), 6)
        ov[f"c{i}"] = sig(tot * w[j] / sum(w), 5)
    for i in range(1, 5):
        ov.setdefault(f"t{i}", None)
        ov.setdefault(f"c{i}", None)
    return side, ov


def sc_dca(r, mmr):
    side = r.choice(SIDES)
    p0 = rprice(r, -1, 5)
    ov = {f"{k}{i}": None for i in range(1, 6) for k in "pq"}
    for i in r.sample(range(1, 6), r.randrange(1, 6)):
        ov[f"p{i}"] = sig(p0 * r.uniform(0.5, 1.5), 5)
        ov[f"q{i}"] = sig(10 ** r.uniform(-2, 3), 4)
    ov["cur"] = r.choice([None, sig(p0 * r.uniform(0.3, 1.8), 5)])
    return side, ov


def sc_liq(r, mmr):
    lev = r.choice([1.0, 2.0, 3.0, 5.0, 10.0, 20.0, 25.0, 50.0, 75.0, 100.0, 125.0, sig(r.uniform(1, 200), 3)])
    return r.choice(SIDES), dict(entry=rprice(r, -2, 5), lev=lev,
                                 mmr=r.choice([None, None, 0.0, 0.4, 0.5, 1.0, 1.25, sig(r.uniform(0, 100 / lev * 1.2), 3)]))


def sc_fund(r, mmr):
    return r.choice(SIDES), dict(notional=rprice(r, 1, 6), rate=r.choice([0.01, -0.01, 0.0, 0.03, 0.1, -0.05, 1.0, sig(r.uniform(-0.3, 0.3), 3)]),
                                 hours=r.choice([1.0, 4.0, 8.0, 8.0, 24.0, 0.5, sig(r.uniform(0.1, 48), 3)]),
                                 days=r.choice([1.0, 7.0, 30.0, 365.0, 0.5, sig(r.uniform(0.01, 400), 3)]),
                                 margin=r.choice([None, 0.0, -10.0, rprice(r, 1, 5)]))


def sc_comp(r, mmr):
    return None, dict(start=rprice(r, 0, 6), g=r.choice([-50.0, -5.0, -0.5, 0.0, 0.1, 1.0, 5.0, 10.0, 25.0, sig(r.uniform(-30, 60), 3)]),
                      n=r.choice([1.0, 5.0, 12.0, 24.0, 36.0, 60.0, sig(r.uniform(0.5, 80), 3)]),
                      add=r.choice([None, None, 0.0, 50.0, 500.0, -50.0, sig(r.uniform(-300, 300), 3)]),
                      target=r.choice([None, None, 1.0, 100.0, 5000.0, 1e6, 1e9, rprice(r, 1, 7)]))


def sc_dd(r, mmr):
    mode = r.randrange(5)
    peak = rprice(r, 1, 6)
    ov = dict(dd=None, peak=None, cur=None)
    if mode in (0, 2):
        ov["dd"] = r.choice([5.0, 9.99, 10.0, 20.0, 30.0, 50.0, 80.0, 99.0, sig(r.uniform(-5, 105), 4)])
    if mode in (1, 2, 3):
        ov["peak"] = peak
    if mode in (1, 2, 4):
        ov["cur"] = sig(peak * r.uniform(0, 1.2), 5)
    return None, ov


def sc_kelly(r, mmr):
    return None, dict(wr=r.choice([sig(r.uniform(1, 99), 3), 45.0, 50.0, 30.0, 60.0, 33.3]),
                      aw=r.choice([1.0, 2.0, 3.0, 0.5, sig(10 ** r.uniform(-1, 2), 3)]),
                      al=r.choice([1.0, 1.0, 2.0, 0.5, sig(10 ** r.uniform(-1, 2), 3)]),
                      streak=r.choice([None, None, 0.0, 3.0, 5.0, 8.0, 10.0, 20.0, 50.0, 51.0]),
                      n=r.choice([None, None, 0.0, 10.0, 50.0, 100.0, 250.0, 500.0, 1000.0]))


def sc_fib(r, mmr):
    side = r.choice(["Up move", "Down move"])
    lo = rprice(r, -1, 5) * r.choice([1, 1, 1, -1])
    hi = sig(lo + 10 ** r.uniform(-2, 3) * r.choice([1, 1, 1, 1, 1, -1]), 6)
    c = r.choice([None, None, sig(lo + (hi - lo) * r.uniform(-0.3, 1.3), 6), sig(lo + (hi - lo) * r.choice([0.236, 0.382, 0.5, 0.618, 0.7, 0.786]), 6)])
    return side, dict(high=hi, low=lo, cur=c)


def sc_pivot(r, mmr):
    lo = rprice(r, -1, 5)
    hi = sig(lo + 10 ** r.uniform(-2, 3) * r.choice([1, 1, 1, 1, 1, -0.3]), 6)
    return r.choice(SPEC["pivot"]["cat"][1]), dict(high=hi, low=lo, close=sig(lo + (hi - lo) * r.uniform(-0.2, 1.2), 6))


SC = dict(quick=sc_quick, pnl=sc_pnl, size=sc_size, rr=sc_rr, scale=sc_scale, dca=sc_dca, liq=sc_liq, fund=sc_fund,
          comp=sc_comp, dd=sc_dd, kelly=sc_kelly, fib=sc_fib, pivot=sc_pivot)


def mutate(r, cid, v):
    sp = SPEC[cid]
    nk = [k for k in sp["keys"] if not (sp["cat"] and k == sp["cat"][0])]
    k = r.choice(nk)
    s, cur = r.randrange(10), v[k]
    if s < 4:
        val = r.choice(BOUND + EXTREME + ([None, None, None] if k in sp["opt"] else []))
    elif s == 4:
        val = -cur if isinstance(cur, float) else cur
    elif s <= 6:
        val = cur * r.choice([1e-6, 1e-3, 0.5, 2.0, 1e3, 1e6]) if isinstance(cur, float) else cur
        if isinstance(val, float) and not math.isfinite(val):
            val = cur
    elif s == 7:
        others = [v[o] for o in nk if o != k and isinstance(v[o], float)]
        val = r.choice(others) if others else cur
    elif s == 8:
        val = wide(r)
    else:
        val = None if k in sp["opt"] else wide(r)
    if val is None and k not in sp["opt"]:
        val = wide(r)
    out = dict(v)
    out[k] = val
    return out


def wide_case(r, cid):
    sp = SPEC[cid]
    cats = sp["cat"][1] if sp["cat"] else [None]
    v = {}
    for k in sp["keys"]:
        if sp["cat"] and k == sp["cat"][0]:
            v[k] = r.choice(cats)
        elif k in sp["opt"] and r.random() < 0.3:
            v[k] = None
        else:
            v[k] = r.choice([wide(r), r.choice(BOUND + EXTREME), wide(r)])
    return v


def build_inputs(cid, r, mmr):
    """Hand-written branch cases (both sides) + one-field sweeps + random scenarios / mutations / wide inputs."""
    sp = SPEC[cid]
    cats = sp["cat"][1] if sp["cat"] else [None]
    numeric = [k for k in sp["keys"] if not (sp["cat"] and k == sp["cat"][0])]
    out, seen = [], set()

    def add(v):
        key = repr(tuple(v.items()))
        if key not in seen:
            seen.add(key)
            out.append(v)

    for ci, cv in enumerate(cats):
        hd = ci if cid == "pivot" else (1 if ci == 0 else -1)
        for ov in HAND[cid](hd, mmr):
            add(mk(cid, cv, ov))
    n_hand = len(out)
    n = 0
    for k in numeric:
        for val in SWEEP + ([None] if k in sp["opt"] else []):
            add(mk(cid, cats[n % len(cats)], {k: val}))
            n += 1
    n_sweep = len(out) - n_hand
    target = max(CALC_MIN + 30, len(out) + (160 if cid in ("scale", "dca") else 80))
    pattern = [0, 1, 1, 2, 1, 3, 2, 0, 1, 3]
    i = tries = 0
    while len(out) < target and tries < 20000:
        tries += 1
        kind = pattern[i % len(pattern)]
        i += 1
        if kind == 3:
            add(wide_case(r, cid))
            continue
        cv, ov = SC[cid](r, mmr)
        v = mk(cid, cv, ov)
        for _ in range(kind):
            v = mutate(r, cid, v)
        add(v)
    return out, dict(hand=n_hand, sweep=n_sweep, random=len(out) - n_hand - n_sweep)


# ----------------------------------------------------------------- running the reference
CALC_EXC = (ZeroDivisionError, ValueError, OverflowError)  # exactly what Page._compute() catches


def run_case(cid, v, mmr):
    keep = R.SET["mmr"]
    R.SET["mmr"] = mmr
    ctx = {}
    try:
        res = CALC_FN[cid](dict(v), ctx)
    except CALC_EXC as e:
        return {"in": v, "raised": type(e).__name__}
    finally:
        R.SET["mmr"] = keep
    if isinstance(res, str):
        if ctx:
            raise SystemExit(f"{cid}: message with a non-empty ctx for {v}")
        return {"in": v, "out": res, "ctx": ctx}
    return {"in": v, "out": [[t, tn] for t, tn in res], "ctx": ctx}


def outcome_kind(c):
    return "raised:" + c["raised"] if "raised" in c else "message" if isinstance(c["out"], str) else "cells"


# ----------------------------------------------------------------- coverage of the reference (line + every output string)
TONE_NAMES = {"pos", "neg", "neu", "warn", "acc"}
# tones every output cell must show at least once (derived from the ternaries / tone() calls in the reference)
T3 = {"pos", "neg", "neu"}
TONES_EXPECT = {
    "quick": {0: T3, 1: T3, 2: {"neu"}},
    "pnl": {0: T3, 3: T3, 4: {"warn", "neu"}, 5: T3, 6: T3, 7: T3, 8: {"warn"}, 9: {"neg"}},
    "size": {5: {"neg", "neu"}, 8: {"pos", "neg"}},
    "rr": {4: T3, 5: {"pos", "neu"}},
    "scale": {3: {"pos", "neu"}, 4: {"warn", "neu"}, 5: T3, 6: T3},
    "dca": {4: T3, 5: T3},
    "liq": {},
    "fund": {1: T3, 2: T3, 3: T3, 4: T3, 5: T3, 6: {"warn", "neu"}},
    "comp": {0: T3, 1: T3, 2: T3, 5: T3},
    "dd": {},
    "kelly": {1: T3, 2: T3, 3: {"pos", "neg"}, 5: {"acc", "neg"}, 6: {"acc", "neg"}, 7: {"acc", "neg"}},
    "fib": {0: {"neu"}, 4: {"warn"}, 8: {"acc"}},
    "pivot": {},
}


def _code_objects(fn):
    stack, out = [fn.__code__], []
    while stack:
        c = stack.pop()
        out.append(c)
        stack += [k for k in c.co_consts if hasattr(k, "co_code")]
    return out


def _executable_lines(fn):
    import dis
    lines = set()
    for c in _code_objects(fn):
        lines |= {ln for _, ln in dis.findlinestarts(c) if ln}
    lines.discard(fn.__code__.co_firstlineno)  # the `def` line is not a statement of the body
    return lines


def trace_lines(runs):
    """Executes runs = [(cid, v, mmr)] under sys.settrace; returns {cid: set(hit lines)} and the case results."""
    code2cid = {c: cid for cid in CALC_ORDER for c in _code_objects(CALC_FN[cid])}
    hits = {cid: set() for cid in CALC_ORDER}

    def tracer(frame, event, arg):
        cid = code2cid.get(frame.f_code)
        if cid is None:
            return None

        def local(frame, event, arg):
            if event == "line":
                hits[cid].add(frame.f_lineno)
            return local

        return local

    results = []
    sys.settrace(tracer)
    try:
        for cid, v, mmr in runs:
            results.append(run_case(cid, v, mmr))
    finally:
        sys.settrace(None)
    return hits, results


def line_coverage(hits):
    return {cid: [len(hits[cid] & _executable_lines(CALC_FN[cid])), len(_executable_lines(CALC_FN[cid]))]
            for cid in CALC_ORDER if cid in hits}


def _alts(node):
    if isinstance(node, ast.Constant) and isinstance(node.value, str):
        return [re.escape(node.value)]
    if isinstance(node, ast.IfExp):
        return _alts(node.body) + _alts(node.orelse)
    if isinstance(node, ast.JoinedStr):
        combos = [""]
        for part in node.values:
            if isinstance(part, ast.Constant):
                alts = [re.escape(part.value)]
            else:
                alts = _alts(part.value) if isinstance(part.value, ast.IfExp) else [".*"]
                alts = alts or [".*"]
            combos = [c + a for c in combos for a in alts]
        return combos
    return []


def string_patterns(cid):
    """Every user-visible string the reference function can produce (messages, verdicts, labels, word cells) as a
    list of full-match regexes (f-string fields become `.*`, `a if c else b` inside a field is expanded)."""
    tree = ast.parse((ROOT / "reference" / "trader_calc.py").read_text(encoding="utf-8"))
    fn = next(n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == "c_" + cid)
    pats = []

    def literal_text(node):
        if isinstance(node, ast.Constant):
            return node.value
        return "".join(p.value for p in node.values if isinstance(p, ast.Constant))

    def walk(node):
        if isinstance(node, ast.Constant) and isinstance(node.value, str):
            if re.search("[A-Za-z]", node.value) and node.value not in TONE_NAMES | {"verdict", "labels"}:
                # a fragment such as " - inside the OTE zone" is spliced into a longer f-string: substring match
                pats.extend((".*" + a + ".*") if node.value.startswith(" ") else a for a in _alts(node))
            return
        if isinstance(node, ast.JoinedStr):
            if re.search("[A-Za-z]", literal_text(node)):
                pats.extend(_alts(node))
            return
        if isinstance(node, ast.Subscript):
            walk(node.value)  # v["side"], ctx["verdict"]: the key is not an output
            return
        if isinstance(node, ast.Compare):
            return  # v["side"] == "Up move", "OTE" in lab: not outputs
        for ch in ast.iter_child_nodes(node):
            walk(ch)

    for st in fn.body:
        walk(st)
    return sorted(set(pats))


def _strings(o, acc):
    if isinstance(o, str):
        acc.add(o)
    elif isinstance(o, dict):
        for v in o.values():
            _strings(v, acc)
    elif isinstance(o, (list, tuple)):
        for v in o:
            _strings(v, acc)
    return acc


def pattern_coverage(cid, cases):
    texts = set()
    for c in cases:
        _strings(c.get("out"), texts)
        _strings(c.get("ctx"), texts)
    pats = string_patterns(cid)
    miss = [p for p in pats if not any(re.fullmatch(p, t, re.S) for t in texts)]
    return len(pats) - len(miss), len(pats), miss


def tone_gaps(cid, cases):
    seen = {}
    for c in cases:
        if isinstance(c.get("out"), list):
            for i, (_, tn) in enumerate(c["out"]):
                seen.setdefault(i, set()).add(tn)
    return {i: sorted(want - seen.get(i, set())) for i, want in TONES_EXPECT[cid].items() if want - seen.get(i, set())}


# ----------------------------------------------------------------- file writer / generator
def write_calc_doc(path, meta_, sections, alt):
    parts = ['{"_meta":' + dumps(meta_), '"settings":' + dumps(CALC_SETTINGS), '"settings_alt":' + dumps({"mmr": MMR_ALT})]
    for cid, rows in sections.items():
        parts.append(f'"{cid}":[\n' + ",\n".join(dumps(jn(c)) for c in rows) + "\n]")
    parts.append('"alt":{\n' + ",\n".join(f'"{cid}":[\n' + ",\n".join(dumps(jn(c)) for c in rows) + "\n]"
                                          for cid, rows in alt.items()) + "\n}")
    data = (",\n".join(parts) + "}\n").encode("utf-8")
    if len(data) >= MAX_BYTES:
        raise SystemExit(f"{path.name}: {len(data)} bytes, limit is {MAX_BYTES}")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    return len(data)


def calc_meta(name, ids, sections, alt, builds, cov, pat):
    return dict(file=name, generator="tools/gen_extra_golden.py", phase="02 (calculators)", rng_seed=SEED,
                python=platform.python_version(), implementation=platform.python_implementation(),
                reference="reference/trader_calc.py", calculators=ids, min_cases_per_calculator=CALC_MIN,
                settings=CALC_SETTINGS, settings_alt=dict(mmr=MMR_ALT),
                cases={cid: len(sections[cid]) for cid in ids}, alt_cases={cid: len(alt[cid]) for cid in alt},
                outcomes={cid: histogram(outcome_kind(c) for c in sections[cid]) for cid in ids},
                alt_outcomes={cid: histogram(outcome_kind(c) for c in alt[cid]) for cid in alt},
                build=builds, line_coverage=cov, string_coverage=pat,
                note="inputs: required fields never null, optional fields may be null, all numbers finite floats; "
                     "raised = exception class Page._compute() catches (ZeroDivisionError/ValueError/OverflowError)")


def gen_calculators():
    docs = {}
    for name, ids in CALC_FILES.items():
        r = random.Random(SEED)
        runs, builds = [], {}
        for cid in ids:
            ins, builds[cid] = build_inputs(cid, r, MMR_MAIN)
            runs += [(cid, False, v, MMR_MAIN) for v in ins]
            if cid in ALT_IDS:
                ins, builds[cid + "@alt"] = build_inputs(cid, r, MMR_ALT)
                runs += [(cid, True, v, MMR_ALT) for v in ins]
        hits, results = trace_lines([(cid, v, m) for cid, _, v, m in runs])
        sections, alt = {cid: [] for cid in ids}, {}
        for (cid, is_alt, _, _), res in zip(runs, results):
            (alt.setdefault(cid, []) if is_alt else sections[cid]).append(res)
        cov = line_coverage(hits)
        pat = {cid: pattern_coverage(cid, sections[cid] + alt.get(cid, []))[:2] for cid in ids}
        docs[name] = dict(ids=ids, sections=sections, alt=alt, builds=builds, cov={c: cov[c] for c in ids}, pat=pat)
    return docs


def untag_deep(o):
    if isinstance(o, dict):
        return {k: untag_deep(v) for k, v in o.items()}
    if isinstance(o, list):
        return [untag_deep(v) for v in o]
    return untag(o) if isinstance(o, str) else o


def verify_calculators(out_dir, check, counts):
    """Re-reads golden/calculators.json and every calculators_extra*.json and recomputes each case with the reference."""
    g = load_doc(ROOT / "golden" / "calculators.json")
    n = 0
    for cid in CALC_ORDER:
        for i, c in enumerate(g[cid]):
            n += 1
            check(same(jn(run_case(cid, c["in"], g["settings"]["mmr"])), c), f"golden/calculators.json {cid} #{i}")
        for i, c in enumerate(g["alt"].get(cid, [])):
            n += 1
            check(same(jn(run_case(cid, c["in"], g["settings_alt"]["mmr"])), c), f"golden/calculators.json alt {cid} #{i}")
    counts["originals"] = counts.get("originals", "") + f", calculators ({n} cases)"

    summary = {}
    for name, ids in CALC_FILES.items():
        d = load_doc(out_dir / name)
        check(d["settings"] == CALC_SETTINGS and d["settings_alt"] == {"mmr": MMR_ALT}, f"{name}: settings / settings_alt")
        check(list(d) == ["_meta", "settings", "settings_alt"] + ids + ["alt"], f"{name}: top-level keys {list(d)}")
        check(d["_meta"]["calculators"] == ids, f"{name}: _meta.calculators")
        alt_ids = [c for c in ids if c in ALT_IDS]
        check(list(d["alt"]) == alt_ids, f"{name}: alt keys {list(d['alt'])}")
        runs, flat = [], []
        for cid in ids:
            check(len(d[cid]) >= CALC_MIN, f"{name}: {cid} has {len(d[cid])} < {CALC_MIN} cases")
            for c in d[cid]:
                runs.append((cid, c["in"], MMR_MAIN))
                flat.append((cid, c))
            if cid in ALT_IDS:
                check(len(d["alt"][cid]) >= CALC_MIN, f"{name}: alt {cid} has {len(d['alt'][cid])} < {CALC_MIN} cases")
                for c in d["alt"][cid]:
                    runs.append((cid, c["in"], MMR_ALT))
                    flat.append((cid + "@alt", c))
        hits, results = trace_lines(runs)
        seen_in = set()
        for (tag, c), res in zip(flat, results):
            cid = tag.split("@")[0]
            check(same(jn(res), c), f"{name} {tag} {c['in']}")
            keys = SPEC[cid]["keys"]
            check(list(c["in"]) == keys, f"{name} {tag}: input keys {list(c['in'])}")
            check(set(c) in ({"in", "out", "ctx"}, {"in", "raised"}), f"{name} {tag}: case keys {sorted(c)}")
            check(c.get("raised", "ZeroDivisionError") in {e.__name__ for e in CALC_EXC}, f"{name} {tag}: raised {c.get('raised')}")
            key = (tag, repr(tuple(c["in"].items())))
            check(key not in seen_in, f"{name} {tag}: duplicate input {c['in']}")
            seen_in.add(key)
            for k, val in c["in"].items():
                if SPEC[cid]["cat"] and k == SPEC[cid]["cat"][0]:
                    check(val in SPEC[cid]["cat"][1], f"{name} {tag}: bad {k}={val!r}")
                elif val is None:
                    check(k in SPEC[cid]["opt"], f"{name} {tag}: required {k} is null")
                else:
                    check(type(val) is float and math.isfinite(val), f"{name} {tag}: {k}={val!r} is not a finite float")
        cov = line_coverage(hits)
        for cid in ids:
            check(cov[cid][0] == cov[cid][1], f"{name}: {cid} line coverage {cov[cid]} (lines not hit: "
                  f"{sorted(_executable_lines(CALC_FN[cid]) - hits[cid])})")
            allc = d[cid] + d["alt"].get(cid, [])
            hit, tot, miss = pattern_coverage(cid, allc)
            check(not miss, f"{name}: {cid} output strings never produced: {miss}")
            check(not tone_gaps(cid, allc), f"{name}: {cid} tones never shown: {tone_gaps(cid, allc)}")
            kinds = histogram(outcome_kind(c) for c in d[cid])
            check({"cells", "message"} <= set(kinds), f"{name}: {cid} outcomes {kinds}")
            check(d["_meta"]["line_coverage"][cid] == cov[cid], f"{name}: _meta.line_coverage[{cid}]")
            check(d["_meta"]["string_coverage"][cid] == [hit, tot], f"{name}: _meta.string_coverage[{cid}]")
            summary[cid] = f"{len(d[cid])}" + (f"+{len(d['alt'][cid])}alt" if cid in d["alt"] else "")
    counts["calculators_extra"] = summary


def generate(out_dir):
    sizes = {}
    cases = gen_parse()
    sizes["parse_extra.json"] = write_doc(out_dir / "parse_extra.json", meta(
        "parse_extra.json", cases=len(cases), errors=sum("error" in c for c in cases),
        blanks=sum("out" in c and c["out"] is None for c in cases)), {"cases": cases})

    cases = gen_expression()
    outcomes = histogram(
        ("Unknown name: <x>" if c.get("error", "").startswith("Unknown name: ") else c.get("error"))
        or ("ok" if "out" in c else "raised:" + c.get("raised", "?")) for c in cases)
    sizes["expression_extra.json"] = write_doc(out_dir / "expression_extra.json", meta(
        "expression_extra.json", cases=len(cases), outcomes=outcomes, recursion_limit=sys.getrecursionlimit()),
        {"cases": cases})

    rows, n_fixed_g = gen_format()
    sizes["format_extra.json"] = write_doc(out_dir / "format_extra.json", meta(
        "format_extra.json", cases=len(rows), fixed_and_g_rows=n_fixed_g, by_fn=histogram(c["fn"] for c in rows)),
        {"cases": rows})

    rng_rows, runs, ties = gen_mc()
    sizes["mc_extra.json"] = write_doc(out_dir / "mc_extra.json", meta(
        "mc_extra.json", rng=len(rng_rows), runs=len(runs), tie_ns=ties,
        note="seeds >= 2^63 are written as floats (Dart decodes them as double -> BigInt.from)"),
        {"rng": rng_rows, "runs": runs})
    for name, d in gen_calculators().items():
        sizes[name] = write_calc_doc(out_dir / name, calc_meta(name, d["ids"], d["sections"], d["alt"], d["builds"],
                                                              d["cov"], d["pat"]), d["sections"], d["alt"])
    return sizes


def load_doc(path):
    return json.loads(path.read_text(encoding="utf-8"))


def verify(out_dir):
    """Re-reads every written file and recomputes each case against the reference. Raises on the first mismatch."""
    problems = []

    def check(ok, msg):
        if not ok and len(problems) < 25:
            problems.append(msg)

    counts = {}
    for name in ALL_FILES:
        p = out_dir / name
        check(p.exists() and p.stat().st_size < MAX_BYTES, f"{name}: missing or >= 1 MB")
    # --- originals: sanity check that this loader + Python reproduce the frozen goldens (catches version drift)
    g = ROOT / "golden"
    for i, c in enumerate(load_doc(g / "parse.json")):
        check(same(ref_parse(c["in"]), {k: untag(v) for k, v in c.items()}), f"golden/parse.json #{i}")
    for i, c in enumerate(load_doc(g / "expression.json")):
        check(same(ref_expr(c["in"], c["deg"], c["ans"]), {k: untag(v) for k, v in c.items()}), f"golden/expression.json #{i}")
    mc = load_doc(g / "mc.json")
    for c in mc["runs"]:
        a = c["args"]
        got = R.mc_run(a["start"], a["w"], a["rr"], a["risk"], a["n"], a["sims"], a["seed"])
        exp = (c["idxs"], c["cols"], c["finals"], c["mdds"])
        check(same(jn(list(got)), exp), f"golden/mc.json run {a}")
    for c in mc["rng"]:
        rnd = random.Random(c["seed"])
        check(same([rnd.random() for _ in c["first"]], c["first"]), f"golden/mc.json rng {c['seed']}")
    counts["originals"] = "parse, expression, mc re-verified"

    # --- parse_extra
    d = load_doc(out_dir / "parse_extra.json")
    for i, c in enumerate(d["cases"]):
        check(same(jn(ref_parse(c["in"])), c), f"parse_extra #{i} {c['in']!r}")
    counts["parse_extra"] = len(d["cases"])

    # --- expression_extra
    d = load_doc(out_dir / "expression_extra.json")
    seen = set()
    for i, c in enumerate(d["cases"]):
        check(same(jn(ref_expr(c["in"], c["deg"], untag(c["ans"]))), c), f"expression_extra #{i} {c['in'][:60]!r}")
        seen.add(c.get("error", "ok" if "out" in c else "raised"))
        check("raised" not in c, f"expression_extra #{i}: reference crashed with {c.get('raised')}")
    wanted = {"ok", "Empty", "Syntax error", "Undefined", "Cannot divide by zero", "Result too large",
              "Factorial needs a whole number >= 0", "Invalid power", "Invalid input", "Expression too complex"}
    check(wanted <= seen, f"expression_extra: outcomes never hit: {sorted(wanted - seen)}")
    check(any(s.startswith("Unknown name: ") for s in seen), "expression_extra: no 'Unknown name: x' case")
    counts["expression_extra"] = len(d["cases"])

    # --- format_extra
    d = load_doc(out_dir / "format_extra.json")
    fns = {"num": R.num, "ax": R.ax, "dflt": R.dflt, "money": R.money, "smoney": R.smoney, "pct": R.pct, "tone": R.tone}
    for i, c in enumerate(d["cases"]):
        x = untag(c["x"])
        if c["fn"] == "fixed":
            got = py_fixed(x, c["decimals"], c["grouping"], c["plus"])
        elif c["fn"] == "g":
            got = py_g(x, c["significant"])
        elif c["fn"] == "round":
            got = round(x)
        else:
            got = fns[c["fn"]](x)
        check(got == c["out"] and type(got) is type(c["out"]), f"format_extra #{i} {c}")
    check(sum(c["fn"] in ("fixed", "g") for c in d["cases"]) >= 5000, "format_extra: fewer than 5000 fixed/g rows")
    check({c["decimals"] for c in d["cases"] if c["fn"] == "fixed"} >= set(range(9)), "format_extra: decimals 0..8 missing")
    check({c["significant"] for c in d["cases"] if c["fn"] == "g"} >= set(range(1, 18)), "format_extra: significant 1..17 missing")
    counts["format_extra"] = len(d["cases"])

    # --- mc_extra (+ independent MT19937 mirror for keys and the stream)
    d = load_doc(out_dir / "mc_extra.json")
    for c in d["rng"]:
        seed = int(c["seed"])
        check(c["key"] == key_from_seed(seed), f"mc_extra rng key {seed}")
        rnd = random.Random(seed)
        draws = [rnd.random() for _ in range(max(MC_WINDOWS) + 16)]
        check(same(draws[:16], c["first"]), f"mc_extra rng first {seed}")
        for w in c["windows"]:
            check(same(draws[w["from"]:w["from"] + 16], w["vals"]), f"mc_extra rng window {seed}@{w['from']}")
        check(same(mt_doubles(c["key"], len(draws)), draws), f"mc_extra: MT19937 mirror differs for seed {seed}")
    for c in d["runs"]:
        a = c["args"]
        seed = int(a["seed"])
        got = R.mc_run(a["start"], a["w"], a["rr"], a["risk"], a["n"], a["sims"], seed)
        check(same(jn(list(got)), [c["idxs"], c["cols"], c["finals"], c["mdds"]]), f"mc_extra run {a}")
        check(c["mt_key"] == key_from_seed(seed), f"mc_extra run key {a}")
    counts["mc_extra"] = f"{len(d['rng'])} rng + {len(d['runs'])} runs"
    verify_calculators(out_dir, check, counts)
    if problems:
        raise SystemExit("VERIFY FAILED:\n  " + "\n  ".join(problems))
    return counts


def digest(out_dir):
    return {n: hashlib.sha256((out_dir / n).read_bytes()).hexdigest()[:16] for n in ALL_FILES}


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--out", type=Path, default=ROOT / "golden" / "extra")
    ap.add_argument("--verify-only", action="store_true")
    a = ap.parse_args()
    if not a.verify_only:
        sizes = generate(a.out)
        print("wrote", {k: f"{v / 1024:.0f} KiB" for k, v in sizes.items()}, "->", a.out)
    counts = verify(a.out)
    print("OK verified against reference:", counts)
    print("sha256:", digest(a.out))


if __name__ == "__main__":
    main()
