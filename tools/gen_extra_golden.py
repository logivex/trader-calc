#!/usr/bin/env python3
"""Generate the extra golden vectors, part A (phase 01): parse, expression, format, mc.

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

Non-finite floats are the JSON strings "NaN", "Infinity", "-Infinity" (Dart's jsonDecode cannot read bare NaN).
Not generated here: calculators_extra.json (phase 02).
"""
import argparse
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
FILES = ["parse_extra.json", "expression_extra.json", "format_extra.json", "mc_extra.json"]


def histogram(items):
    h = {}
    for k in items:
        h[k] = h.get(k, 0) + 1
    return dict(sorted(h.items()))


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
    for name in FILES:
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
    if problems:
        raise SystemExit("VERIFY FAILED:\n  " + "\n  ".join(problems))
    return counts


def digest(out_dir):
    return {n: hashlib.sha256((out_dir / n).read_bytes()).hexdigest()[:16] for n in FILES}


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
