#!/usr/bin/env python3
"""Trader Calc - a desktop calculator suite for traders.

Run:        python3 trader_calc.py
Needs:      sudo apt install python3-tk
Shortcuts:  Ctrl+P  jump to any tool or action      Ctrl+1..9, Ctrl+0  first ten tools
            Ctrl+Tab / Ctrl+PgDn  next tool          Ctrl+L  clear the current tool
Data:       ~/.config/trader_calc/  (inputs, calculator history, journal, settings)
"""
import csv
import json
import math
import random
import re
import time
from pathlib import Path
import tkinter as tk
from tkinter import filedialog, messagebox
from tkinter import font as tkfont

CONF = Path.home() / ".config" / "trader_calc"

# ----------------------------------------------------------------- themes
THEMES = {
    "Nebula": dict(bg="#0a0e1a", side="#0e1324", card="#151b30", card2="#1c2440", line="#2a3458",
                   text="#eef1ff", mute="#8c97bd", acc="#7c5cff", acc2="#22d3ee",
                   pos="#00e58f", neg="#ff4d6d", warn="#ffb020", dark="#0a0e1a", navon="#151b30",
                   fnbg="#171e38", fnfg="#b9c3ec", opbg="#2a2f66", clrbg="#3b1d30", mode="dark"),
    "Carbon": dict(bg="#0b0c0f", side="#101216", card="#16191f", card2="#1e222a", line="#2c313b",
                   text="#f1f3f7", mute="#8b93a4", acc="#3b82f6", acc2="#38bdf8",
                   pos="#22c55e", neg="#f43f5e", warn="#f59e0b", dark="#0b0c0f", navon="#16191f",
                   fnbg="#1a1e26", fnfg="#b6bfd0", opbg="#1b2a44", clrbg="#2d1a20", mode="dark"),
    "Daylight": dict(bg="#f2f4fa", side="#ffffff", card="#ffffff", card2="#eef1f8", line="#d8deee",
                     text="#141a33", mute="#68718f", acc="#5b3df5", acc2="#0891b2",
                     pos="#059669", neg="#e11d48", warn="#d97706", dark="#ffffff", navon="#eef1f8",
                     fnbg="#e7ebf6", fnfg="#3b4466", opbg="#dfe5ff", clrbg="#fde2e8", mode="light"),
}
C, TONE, SEGCOL, KEYCOL = {}, {}, {}, {}
SET = dict(fee=0.05, lev=10.0, risk=1.0, mmr=0.5)  # user defaults, editable in Settings
FONT = MONO = "TkDefaultFont"


def apply_theme(name):
    if name not in THEMES:
        name = "Nebula"
    C.clear()
    C.update(THEMES[name])
    C["name"] = name
    TONE.clear()
    TONE.update(pos=C["pos"], neg=C["neg"], warn=C["warn"], acc=C["acc2"], neu=C["text"], mute=C["mute"])
    SEGCOL.clear()
    SEGCOL.update({"Long": C["pos"], "Short": C["neg"], "Up move": C["pos"], "Down move": C["neg"]})
    KEYCOL.clear()
    KEYCOL.update(num=(C["card2"], C["text"]), fn=(C["fnbg"], C["fnfg"]), op=(C["opbg"], C["acc2"]),
                  eq=(C["acc"], "#ffffff"), clr=(C["clrbg"], C["neg"]), mem=(C["side"], C["mute"]))


apply_theme("Nebula")


def F(size, bold=False):
    return (FONT, size, "bold" if bold else "normal")


def FM(size, bold=False):
    return (MONO, size, "bold" if bold else "normal")


def pick_fonts():
    global FONT, MONO
    fams = set(tkfont.families())
    FONT = next((f for f in ("Inter", "Segoe UI", "Ubuntu", "Cantarell", "Noto Sans", "DejaVu Sans")
                 if f in fams), "TkDefaultFont")
    MONO = next((f for f in ("JetBrains Mono", "Fira Code", "Cascadia Mono", "Consolas", "Ubuntu Mono",
                             "DejaVu Sans Mono", "Liberation Mono") if f in fams), "Courier")


_FCACHE = {}


def fit_size(text, width, max_size, family=None):
    """Largest font size (<= max_size) at which `text` still fits in `width` pixels."""
    fam = family or MONO
    for s in range(max_size, 8, -1):
        f = _FCACHE.get((fam, s))
        if f is None:
            f = _FCACHE[(fam, s)] = tkfont.Font(family=fam, size=s, weight="bold")
        if f.measure(text) <= width:
            return s
    return 8


def shade(hex_color, amt):
    r, g, b = (int(hex_color[i:i + 2], 16) for i in (1, 3, 5))
    return "#%02x%02x%02x" % tuple(max(0, min(255, v + amt)) for v in (r, g, b))


def hover(bg, amt=22):
    return shade(bg, amt if C["mode"] == "dark" else -amt)


# ----------------------------------------------------------------- persistence
def read_json(path, default):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return default


def write_json(path, obj):
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_name(path.name + ".tmp")
        tmp.write_text(json.dumps(obj), encoding="utf-8")
        tmp.replace(path)
    except (OSError, TypeError, ValueError):
        pass


class Store:
    """Small JSON-backed key/value store with debounced writes."""

    def __init__(self):
        d = read_json(CONF / "state.json", {})
        self.data = d if isinstance(d, dict) else {}
        self.root, self._job = None, None

    def get(self, key, default=None):
        return self.data.get(key, default)

    def put(self, key, value):
        self.data[key] = value
        self.dirty()

    def dirty(self):
        if self.root is None:
            return
        try:
            if self._job:
                self.root.after_cancel(self._job)
            self._job = self.root.after(600, self.flush)
        except tk.TclError:
            pass

    def flush(self):
        self._job = None
        write_json(CONF / "state.json", self.data)


STORE = Store()


# ----------------------------------------------------------------- formatting
_NUM = re.compile(r"[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?")
_SUFFIX = {"k": 1e3, "m": 1e6, "b": 1e9}


def parse(s):
    """'1,234.5' '50%' '$10' '2.5k' '1.2m' (and Persian digits) -> float. Blank -> None. Bad -> ValueError."""
    s = s.translate({0x2212: "-", 0x2013: "-"})  # PATCH: unicode minus / en dash (golden parse.json #18, #19)
    s = re.sub(r"\s+", "", s)  # PATCH: any whitespace incl. NBSP (golden parse.json #21)
    s = (s.strip().replace(",", "").replace("٬", "").replace("٫", ".").replace(" ", "")
         .replace("%", "").replace("٪", "").replace("$", ""))
    if s == "":
        return None
    mult = 1.0
    if len(s) > 1 and s[-1].lower() in _SUFFIX:
        mult, s = _SUFFIX[s[-1].lower()], s[:-1]
    if not _NUM.fullmatch(s):
        raise ValueError(s)
    x = float(s) * mult
    if not math.isfinite(x):
        raise ValueError(s)
    return x


def money(x):
    return f"{x:,.2f}"


def smoney(x):
    return f"{x:+,.2f}"


def pct(x):
    return f"{x:+,.2f}%"


def num(x):
    a = abs(x)
    s = f"{x:,.2f}" if a >= 1000 else f"{x:,.4f}" if a >= 1 else f"{x:.8f}"
    return s.rstrip("0").rstrip(".") if "." in s else s


def ax(x):
    """Compact axis label."""
    a = abs(x)
    if a >= 1e9:
        return f"{x / 1e9:.3g}B"
    if a >= 1e6:
        return f"{x / 1e6:.3g}M"
    if a >= 1e4:
        return f"{x / 1e3:.3g}K"
    return num(x)


def dflt(x):
    return f"{x:g}"


def tone(x):
    return "pos" if x > 0 else "neg" if x < 0 else "neu"


def direction(v):
    return 1 if v["side"] in ("Long", "Up move") else -1


def pctl(sorted_vals, p):
    if not sorted_vals:
        return 0.0
    k = (len(sorted_vals) - 1) * p / 100
    f = math.floor(k)
    c = min(f + 1, len(sorted_vals) - 1)
    return sorted_vals[f] + (sorted_vals[c] - sorted_vals[f]) * (k - f)


# ----------------------------------------------------------------- statistics helpers
def p_streak(q, k, n):
    """Probability of at least one run of k losses (loss probability q) within n trades."""
    dp = [1.0] + [0.0] * (k - 1)
    for _ in range(n):
        nd = [0.0] * k
        nd[0] = sum(dp) * (1 - q)
        for j in range(k - 1):
            nd[j + 1] = dp[j] * q
        dp = nd
    return 1 - sum(dp)


def mc_run(start, w, rr, risk, n, sims, seed):
    """Monte Carlo of compounding R-based trades. Returns (sample indices, columns, finals, max drawdowns)."""
    rnd = random.Random(seed)
    rand = rnd.random
    k = min(n, 60)
    idxs = sorted({round(i * n / k) for i in range(k + 1)})
    col = {t: j for j, t in enumerate(idxs)}
    cols = [[] for _ in idxs]
    finals, mdds = [], []
    gain, loss = risk * rr, risk
    for _ in range(sims):
        b = peak = start
        mdd = 0.0
        cols[0].append(start)
        for t in range(1, n + 1):
            if rand() < w:
                b += b * gain
            else:
                b -= b * loss
            if b > peak:
                peak = b
            else:
                dd = 1 - b / peak
                if dd > mdd:
                    mdd = dd
            j = col.get(t)
            if j is not None:
                cols[j].append(b)
        finals.append(b)
        mdds.append(mdd)
    return idxs, cols, finals, mdds


def trade_result(side, en, ex, qty, fee_pct, risk=None):
    d = 1 if side == "Long" else -1
    fee = fee_pct / 100
    pnl = (ex - en) * qty * d - fee * qty * (en + ex)
    return pnl, (pnl / risk if risk else None)


def journal_stats(trades):
    if not trades:
        return None
    pnls = [t["pnl"] for t in trades]
    wins = [p for p in pnls if p > 0]
    losses = [p for p in pnls if p < 0]
    gw, gl = sum(wins), -sum(losses)
    eq, peak, mdd = [0.0], 0.0, 0.0
    for p in pnls:
        eq.append(eq[-1] + p)
        peak = max(peak, eq[-1])
        mdd = max(mdd, peak - eq[-1])
    rs = [t["r"] for t in trades if t.get("r") is not None]
    streak = 0
    for p in reversed(pnls):
        s = 1 if p > 0 else -1 if p < 0 else 0
        if s == 0 or (streak and (streak > 0) != (s > 0)):
            break
        streak += s
    return dict(n=len(pnls), wins=len(wins), losses=len(losses), wr=len(wins) / len(pnls) * 100,
                net=sum(pnls), pf=(gw / gl if gl > 0 else math.inf if gw > 0 else 0.0),
                avg_win=gw / len(wins) if wins else 0.0, avg_loss=gl / len(losses) if losses else 0.0,
                exp=sum(pnls) / len(pnls), avg_r=(sum(rs) / len(rs) if rs else None),
                best=max(pnls), worst=min(pnls), mdd=mdd, eq=eq, streak=streak)


# ----------------------------------------------------------------- calculators
# Each function takes (values, ctx) and returns a list of (text, tone) in the order of the page
# outputs, or a string with a message for the user. ctx may carry chart data, a "verdict"
# (text, tone) pill and optional dynamic "labels" for the result cards.
def c_quick(v, ctx):
    inv = v["inv"]
    if inv == 0:
        return "Invested amount can't be zero."
    if v["pct"] is not None:
        r = v["pct"]
        p = inv * r / 100
        tot = inv + p
    elif v["cur"] is not None:
        tot = v["cur"]
        p = tot - inv
        r = p / inv * 100
    else:
        return "Enter a profit % or the current value."
    return [(smoney(p), tone(p)), (pct(r), tone(r)), (money(tot), "neu")]


def c_pnl(v, ctx):
    d = direction(v)
    m, lev, en, ex = v["margin"], v["lev"], v["entry"], v["exit"]
    if m <= 0 or en <= 0 or ex <= 0 or lev < 1:
        return "Margin and prices must be positive, leverage at least 1x."
    fee = (v["fee"] or 0) / 100
    notional = m * lev
    qty = notional / en
    gross = (ex - en) * qty * d
    fees = notional * fee + qty * ex * fee
    net = gross - fees
    move = d * (ex - en) / en * 100
    be = en * (1 + d * fee) / (1 - d * fee)
    liq = en * (1 - d * (1 / lev - SET["mmr"] / 100))
    if d * (ex - liq) <= 0:
        ctx["verdict"] = ("Exit is beyond the liquidation price - the margin is gone", "neg")
    elif net > 0:
        ctx["verdict"] = (f"Profit of {money(net)} on {money(m)} margin", "pos")
    elif net < 0:
        ctx["verdict"] = (f"Loss of {money(-net)} on {money(m)} margin", "neg")
    return [(pct(move), tone(move)), (num(qty), "neu"), (money(notional), "neu"),
            (smoney(gross), tone(gross)), (money(fees), "warn" if fees else "neu"),
            (smoney(net), tone(net)), (pct(net / m * 100), tone(net)), (money(m + net), tone(net)),
            (num(be), "warn"), (num(liq), "neg")]


def c_size(v, ctx):
    d = direction(v)
    bal, rk, en, sl, lev = v["bal"], v["risk"], v["entry"], v["sl"], v["lev"]
    if bal <= 0 or rk <= 0 or en <= 0 or sl <= 0 or lev < 1:
        return "Balance, risk and prices must be positive, leverage at least 1x."
    if d * (en - sl) <= 0:
        return "Stop loss must be below entry for Long (above entry for Short)."
    fee = (v["fee"] or 0) / 100
    risk_amt = bal * rk / 100
    dist = abs(en - sl) / en
    notional = risk_amt / (dist + 2 * fee)
    margin = notional / lev
    liq = en * (1 - d * (1 / lev - SET["mmr"] / 100))
    safe = d * (sl - liq) > 0
    mp = margin / bal * 100
    tp2 = en + d * 2 * abs(en - sl)
    if not safe:
        ctx["verdict"] = ("Liquidation comes before your stop - lower the leverage", "neg")
    elif mp > 100:
        ctx["verdict"] = (f"Margin needed is {mp:.0f}% of your balance - raise leverage or cut risk", "warn")
    else:
        ctx["verdict"] = ("Your stop is hit well before liquidation", "pos")
    return [(money(risk_amt), "warn"), (f"{dist * 100:.2f}%", "neu"), (num(notional / en), "acc"),
            (money(notional), "neu"), (money(margin), "neu"), (f"{mp:.1f}%", "neg" if mp > 100 else "neu"),
            (f"{notional / bal:.2f}x", "neu"), (num(liq), "neg"),
            ("Safe" if safe else "Liq. before stop!", "pos" if safe else "neg"), (num(tp2), "pos")]


def c_rr(v, ctx):
    d = direction(v)
    en, sl, tp = v["entry"], v["sl"], v["tp"]
    if en <= 0 or sl <= 0 or tp <= 0:
        return "Prices must be positive."
    if d * (en - sl) <= 0 or d * (tp - en) <= 0:
        return "Long: stop < entry < target.  Short: target < entry < stop."
    risk_p = abs(en - sl) / en * 100
    rew_p = abs(tp - en) / en * 100
    rr = rew_p / risk_p
    be = 100 / (1 + rr)
    ctx["rr"], ctx["rrp"] = rr, (sl, en, tp)
    ev, evt = "-", "neu"
    if v["wr"] is not None:
        e = v["wr"] / 100 * rr - (1 - v["wr"] / 100)
        ev, evt = f"{e:+.2f}R", tone(e)
    gain = "-" if v["risk"] is None else money(v["risk"] * rr)
    if rr < 1:
        ctx["verdict"] = (f"Reward is smaller than risk - you must win more than {be:.0f}% of trades", "neg")
    elif rr < 2:
        ctx["verdict"] = (f"Acceptable, but you need a {be:.0f}% win rate just to break even", "warn")
    else:
        ctx["verdict"] = (f"Healthy ratio - only a {be:.0f}% win rate is needed to break even", "pos")
    return [(f"1 : {rr:.2f}", "acc"), (f"-{risk_p:.2f}%", "neg"), (f"+{rew_p:.2f}%", "pos"),
            (f"{be:.1f}%", "warn"), (ev, evt), (gain, "pos" if gain != "-" else "neu")]


def c_scale(v, ctx):
    d = direction(v)
    en, sl, qty = v["entry"], v["sl"], v["qty"]
    if en <= 0 or sl <= 0 or qty <= 0:
        return "Entry, stop and size must be positive."
    if d * (en - sl) <= 0:
        return "Stop loss must be below entry for Long (above entry for Short)."
    fee = (v["fee"] or 0) / 100
    used, tot_pct, exit_val = 0, 0.0, 0.0
    for i in range(1, 5):
        tp, pc = v[f"t{i}"], v[f"c{i}"]
        if tp is None and pc is None:
            continue
        if tp is None or pc is None or tp <= 0 or pc <= 0 or pc > 100:
            return f"Target {i}: enter a price and a close % between 0 and 100."
        if d * (tp - en) <= 0:
            return f"Target {i} must be {'above' if d > 0 else 'below'} the entry."
        used += 1
        tot_pct += pc
        exit_val += tp * qty * pc / 100
    if used == 0:
        return "Enter at least one target (price + close %)."
    if tot_pct > 100.0001:
        return f"Close percentages add up to {tot_pct:.0f}% - they can't exceed 100%."
    closed = qty * tot_pct / 100
    avg_exit = exit_val / closed
    gross = (avg_exit - en) * closed * d
    fees = fee * (en * closed + exit_val)
    net = gross - fees
    risk = qty * abs(en - sl)
    br = net / risk
    if tot_pct < 99.999:
        ctx["verdict"] = (f"{100 - tot_pct:.0f}% of the position stays open - set a final target or trail it", "warn")
    elif br >= 2:
        ctx["verdict"] = (f"Plan returns {br:.2f}R on the full risk", "pos")
    else:
        ctx["verdict"] = (f"Plan returns only {br:.2f}R - push targets further or size down", "warn")
    return [(money(risk), "warn"), (num(avg_exit), "acc"), (f"{tot_pct:.1f}%", "neu"), (smoney(gross), tone(gross)),
            (money(fees), "warn" if fees else "neu"), (smoney(net), tone(net)), (f"{br:+.2f}R", tone(br)),
            (num(qty - closed), "neu")]


def c_dca(v, ctx):
    d = direction(v)
    tq = tc = 0.0
    for i in range(1, 6):
        p, q = v[f"p{i}"], v[f"q{i}"]
        if p is None and q is None:
            continue
        if p is None or q is None or p <= 0 or q <= 0:
            return f"Entry {i}: enter both a price and a quantity (positive numbers)."
        tq += q
        tc += p * q
    if tq == 0:
        return "Enter at least one entry (price + quantity)."
    avg = tc / tq
    out = [(num(avg), "acc"), (num(tq), "neu"), (money(tc), "neu")]
    cur = v["cur"]
    if cur is None:
        return out + [("-", "neu")] * 3
    pnl = (cur - avg) * tq * d
    return out + [(money(cur * tq), "neu"), (smoney(pnl), tone(pnl)), (pct(d * (cur - avg) / avg * 100), tone(pnl))]


def c_liq(v, ctx):
    d = direction(v)
    en, lev = v["entry"], v["lev"]
    mmr = SET["mmr"] if v["mmr"] is None else v["mmr"]
    if en <= 0:
        return "Entry price must be positive."
    if lev < 1:
        return "Leverage must be at least 1x."
    if not 0 <= mmr < 100 / lev:
        return "Maintenance margin is too high for this leverage."
    liq = en * (1 - d * (1 / lev - mmr / 100))
    ctx["liq"] = dict(d=d, en=en, lev=lev, mmr=mmr)
    dist = abs(liq - en) / en * 100
    if lev >= 50:
        ctx["verdict"] = (f"At {lev:g}x a {dist:.2f}% move against you wipes out the position", "neg")
    elif lev >= 20:
        ctx["verdict"] = (f"A {dist:.2f}% adverse move liquidates you - keep a tight stop", "warn")
    return [(num(liq), "neg"), (pct((liq - en) / en * 100), "neg"),
            (f"{100 / lev:.2f}%", "neu"), (f"{lev:.2f}% of margin", "warn")]


def c_fund(v, ctx):
    d = direction(v)
    nv, rate, hrs, days = v["notional"], v["rate"], v["hours"], v["days"]
    if nv <= 0 or hrs <= 0 or days <= 0:
        return "Position value, interval and holding time must be positive."
    n = days * 24 / hrs
    pay = d * nv * rate / 100  # positive = you pay each interval
    total = pay * n
    apr = d * rate * (24 / hrs) * 365
    mg = v["margin"]
    if total > 0:
        ctx["verdict"] = (f"Holding costs you {money(total)} in funding - price must move {total / nv * 100:.3f}% "
                          f"just to cover it", "warn")
    elif total < 0:
        ctx["verdict"] = (f"Funding pays you {money(-total)} over this holding period", "pos")
    cover = f"{total / nv * 100:.3f}%" if total > 0 else "-"
    return [(f"{n:.1f}", "neu"), (smoney(-pay), tone(-pay)), (smoney(-total), tone(-total)),
            (pct(-apr), tone(-apr)), (pct(-total / nv * 100), tone(-total)),
            (pct(-total / mg * 100) if mg and mg > 0 else "-", tone(-total) if mg and mg > 0 else "neu"),
            (cover, "warn" if total > 0 else "neu")]


def c_comp(v, ctx):
    s, g, n = v["start"], v["g"] / 100, int(v["n"])
    add = v["add"] or 0
    if s <= 0:
        return "Starting balance must be positive."
    if g <= -1:
        return "Gain per period must be above -100%."
    if n < 1 or n > 1000:
        return "Periods must be between 1 and 1000."
    bal, curve = s, [s]
    for _ in range(n):
        bal = bal * (1 + g) + add
        curve.append(bal)
    if not math.isfinite(bal):
        return "Result is too large to display."
    ctx["curve"] = curve
    profit = bal - s - add * n
    invested = s + add * n
    reach = "-"
    if v["target"] is not None:
        b, k = s, 0
        while k < 10000 and b < v["target"]:
            b = b * (1 + g) + add
            k += 1
        reach = str(k) if b >= v["target"] else "Never"
    dbl = f"{math.log(2) / math.log(1 + g):.1f}" if g > 0 else "-"
    return [(money(bal), tone(profit)), (smoney(profit), tone(profit)),
            (pct(profit / invested * 100) if invested > 0 else "-", tone(profit)), (f"{bal / s:.2f}x", "acc"),
            (reach, "warn"), (smoney(curve[-1] - curve[-2]), tone(curve[-1] - curve[-2])), (dbl, "neu")]


def c_dd(v, ctx):
    if v["dd"] is not None:
        d = v["dd"]
    elif v["peak"] is not None and v["cur"] is not None:
        d = (v["peak"] - v["cur"]) / v["peak"] * 100
    else:
        return "Enter a drawdown %, or both peak and current balance."
    if d <= 0:
        return "No drawdown - you're at (or above) the peak."
    if d >= 100:
        return "A 100% loss can't be recovered."
    ctx["dd"] = d
    gain = d / (100 - d) * 100
    amt = "-" if v["peak"] is None else money(v["peak"] * d / 100)
    if d < 10:
        ctx["verdict"] = (f"A {d:.1f}% dip needs {gain:.1f}% to recover - very manageable", "pos")
    elif d < 30:
        ctx["verdict"] = (f"Recovery needs {gain:.1f}% - cut size until the curve turns", "warn")
    else:
        ctx["verdict"] = (f"Deep hole: you now need +{gain:.0f}% - protect what is left", "neg")
    return [(f"-{d:.2f}%", "neg"), (f"+{gain:.2f}%", "pos"), (amt, "warn"), (f"{100 / (100 - d):.2f}x", "acc")]


def c_kelly(v, ctx):
    w, aw, al = v["wr"] / 100, v["aw"], v["al"]
    k, n = int(v["streak"] or 5), int(v["n"] or 100)
    if not 0 < w < 1:
        return "Win rate must be between 0 and 100%."
    if aw <= 0 or al <= 0:
        return "Average win and average loss must be positive."
    if not 1 <= k <= 50 or not 1 <= n <= 5000:
        return "Streak length must be 1-50 and trades 1-5000."
    rr = aw / al
    exp = w * aw - (1 - w) * al
    pf = w * aw / ((1 - w) * al)
    be = 100 / (1 + rr)
    kelly = (w - (1 - w) / rr) * 100
    q = 1 - w
    longest = max(1.0, math.log(n * w) / math.log(1 / q)) if n * w > 1 else 1.0
    ks = lambda f: (f"{f:.1f}%", "acc") if kelly > 0 else ("0% - no edge", "neg")
    ctx["labels"] = [None] * 8 + [f"{k} losses in a row (within {n} trades)"]
    if exp > 0:
        ctx["verdict"] = (f"Positive edge: {exp / al:+.2f}R expected per trade", "pos")
    else:
        ctx["verdict"] = ("No edge: this system loses money on average - don't size up", "neg")
    return [(f"1 : {rr:.2f}", "acc"), (smoney(exp), tone(exp)), (f"{exp / al:+.2f}R", tone(exp)),
            ("inf" if math.isinf(pf) else f"{pf:.2f}", "pos" if pf > 1 else "neg"), (f"{be:.1f}%", "warn"),
            ks(kelly), ks(kelly / 2), ks(kelly / 4), (f"{p_streak(q, k, n) * 100:.1f}%", "warn"),
            (f"~ {longest:.1f} trades", "neu")]


def c_mc(v, ctx):
    start, w, rr, risk = v["start"], v["wr"] / 100, v["rr"], v["risk"] / 100
    n, sims, ddl, seed = int(v["n"]), int(v["sims"]), v["dd"] / 100, int(v["seed"] or 0)
    if start <= 0 or rr <= 0 or not 0 < w < 1 or not 0 < risk < 1 or not 0 < ddl < 1:
        return "Check: balance > 0, win rate 0-100%, reward:risk > 0, risk 0-100%, drawdown 0-100%."
    if not 1 <= n <= 1000 or not 10 <= sims <= 1000 or rr > 100:
        return "Use 1-1000 trades, 10-1000 simulations and reward:risk up to 100."
    idxs, cols, finals, mdds = mc_run(start, w, rr, risk, n, sims, seed)
    if not all(math.isfinite(x) for x in finals):
        return "Result is too large to display."
    finals.sort()
    mdds.sort()
    ps = (5, 25, 50, 75, 95)
    ctx["mc"] = dict(idxs=idxs, start=start, bands={p: [pctl(sorted(c), p) for c in cols] for p in ps})
    prof = sum(1 for x in finals if x > start) / sims * 100
    hit = sum(1 for x in mdds if x >= ddl) / sims * 100
    exp_r = w * rr - (1 - w)
    ctx["labels"] = [None] * 4 + [f"Chance of a -{v['dd']:g}% drawdown"]
    if exp_r <= 0:
        ctx["verdict"] = (f"Negative expectancy ({exp_r:+.2f}R) - most paths drift down", "neg")
    elif hit > 50:
        ctx["verdict"] = (f"Edge is positive, but a -{v['dd']:g}% drawdown hits {hit:.0f}% of runs", "warn")
    else:
        ctx["verdict"] = (f"Positive edge ({exp_r:+.2f}R per trade) and {prof:.0f}% of runs end in profit", "pos")
    med = pctl(finals, 50)
    return [(money(med), tone(med - start)), (money(pctl(finals, 5)), tone(pctl(finals, 5) - start)),
            (money(pctl(finals, 95)), tone(pctl(finals, 95) - start)), (f"{prof:.1f}%", "acc"),
            (f"{hit:.1f}%", "warn" if hit > 10 else "neu"), (f"-{pctl(mdds, 50) * 100:.1f}%", "neg"),
            (f"-{pctl(mdds, 95) * 100:.1f}%", "neg"), (f"{exp_r:+.2f}R", tone(exp_r))]


FIB = [(0, "0.0"), (0.236, "0.236"), (0.382, "0.382"), (0.5, "0.5 - EQ"), (0.618, "0.618 - OTE"),
       (0.705, "0.705 - OTE"), (0.786, "0.786 - OTE"), (1, "1.0"), (1.272, "1.272 - EXT"),
       (1.618, "1.618 - EXT"), (2.0, "2.0 - EXT"), (2.618, "2.618 - EXT")]


def fib_price(hi, lo, up, r):
    rng = hi - lo
    if up:
        return hi - r * rng if r <= 1 else lo + r * rng
    return lo + r * rng if r <= 1 else hi - r * rng


def c_fib(v, ctx):
    hi, lo = v["high"], v["low"]
    rng = hi - lo
    if rng <= 0:
        return "High must be above Low."
    up = v["side"] == "Up move"
    out = []
    for r, lab in FIB:
        out.append((num(fib_price(hi, lo, up, r)),
                    "warn" if "OTE" in lab else "acc" if "EXT" in lab else "neu"))
    cur = v["cur"]
    ctx["fib"] = (hi, lo, up, cur)
    if cur is not None:
        ratio = (hi - cur) / rng if up else (cur - lo) / rng
        if 0 <= ratio <= 1:
            ote = " - inside the OTE zone" if 0.618 <= ratio <= 0.786 else ""
            ctx["verdict"] = (f"Price sits at the {ratio:.3f} retracement{ote}", "warn" if ote else "neu")
        else:
            ctx["verdict"] = ("Price is outside the swing range", "neu")
    return out


def c_pivot(v, ctx):
    hi, lo, cl, m = v["high"], v["low"], v["close"], v["method"]
    rng = hi - lo
    if rng <= 0:
        return "High must be above Low."
    pp = (hi + lo + 2 * cl) / 4 if m == "Woodie" else (hi + lo + cl) / 3
    if m in ("Classic", "Woodie"):
        r1, s1 = 2 * pp - lo, 2 * pp - hi
        r2, s2 = pp + rng, pp - rng
        r3, s3 = hi + 2 * (pp - lo), lo - 2 * (hi - pp)
    elif m == "Fibonacci":
        r1, r2, r3 = pp + 0.382 * rng, pp + 0.618 * rng, pp + rng
        s1, s2, s3 = pp - 0.382 * rng, pp - 0.618 * rng, pp - rng
    else:  # Camarilla
        k = 1.1 * rng
        r1, r2, r3 = cl + k / 12, cl + k / 6, cl + k / 4
        s1, s2, s3 = cl - k / 12, cl - k / 6, cl - k / 4
    ctx["piv"] = [("R3", r3, "pos"), ("R2", r2, "pos"), ("R1", r1, "pos"), ("PP", pp, "acc"),
                  ("S1", s1, "neg"), ("S2", s2, "neg"), ("S3", s3, "neg")]
    return [(num(r3), "pos"), (num(s3), "neg"), (num(r2), "pos"), (num(s2), "neg"), (num(r1), "pos"),
            (num(s1), "neg"), (num(pp), "acc"), (num(rng), "neu")]


# ----------------------------------------------------------------- charts
def placeholder(cv, text="Chart appears when inputs are valid"):
    cv.create_text(cv.winfo_width() / 2, cv.winfo_height() / 2, text=text, fill=C["mute"], font=F(10))


class Plot:
    """Tiny coordinate helper for line/area charts."""

    def __init__(self, cv, lo, hi, n, l=70, r=20, t=18, b=28):
        self.cv, self.n = cv, max(n, 2)
        self.w, self.h = cv.winfo_width(), cv.winfo_height()
        self.l, self.r, self.t, self.b = l, r, t, b
        if hi - lo < 1e-12:
            lo, hi = lo - 1, hi + 1
        pad = (hi - lo) * 0.06
        self.lo, self.hi = lo - pad, hi + pad
        self.span = self.hi - self.lo

    def ok(self):
        return self.w > 140 and self.h > 90

    def x(self, i):
        return self.l + (self.w - self.l - self.r) * i / (self.n - 1)

    def y(self, v):
        return self.t + (self.h - self.t - self.b) * (1 - (v - self.lo) / self.span)

    def grid(self, fmt=ax, rows=4):
        for k in range(rows):
            val = self.hi - self.span * k / (rows - 1)
            gy = self.y(val)
            self.cv.create_line(self.l, gy, self.w - self.r, gy, fill=C["line"])
            self.cv.create_text(self.l - 8, gy, text=fmt(val), anchor="e", fill=C["mute"], font=F(8))


def draw_rr(cv, ctx):
    if "rr" not in ctx:
        return placeholder(cv)
    rr, (sl, en, tp), w, h = ctx["rr"], ctx["rrp"], cv.winfo_width(), cv.winfo_height()
    x0, x1, y, bh = 28, w - 28, h / 2 - 26, 36
    sp = x0 + (x1 - x0) / (1 + rr)
    cv.create_rectangle(x0, y, sp, y + bh, fill=C["neg"], outline="")
    cv.create_rectangle(sp, y, x1, y + bh, fill=C["pos"], outline="")
    cv.create_line(sp, y - 8, sp, y + bh + 8, fill=C["text"], width=2)
    cv.create_text(x0, y + bh + 20, text="STOP", anchor="w", fill=C["neg"], font=F(9, True))
    cv.create_text(x0, y + bh + 36, text=num(sl), anchor="w", fill=C["mute"], font=FM(9))
    cv.create_text(sp, y - 20, text="ENTRY", fill=C["text"], font=F(9, True))
    cv.create_text(sp, y + bh + 20, text=num(en), fill=C["mute"], font=FM(9))
    cv.create_text(x1, y + bh + 20, text="TARGET", anchor="e", fill=C["pos"], font=F(9, True))
    cv.create_text(x1, y + bh + 36, text=num(tp), anchor="e", fill=C["mute"], font=FM(9))
    cv.create_text((x0 + sp) / 2, y + bh / 2, text="1R", fill=C["dark"], font=F(11, True))
    cv.create_text((sp + x1) / 2, y + bh / 2, text=f"{rr:.2f}R", fill=C["dark"], font=F(11, True))


def draw_curve(cv, ctx):
    if "curve" not in ctx:
        return placeholder(cv)
    pts = ctx["curve"]
    p = Plot(cv, min(pts), max(pts), len(pts))
    if not p.ok():
        return
    p.grid()
    xy = [(p.x(i), p.y(val)) for i, val in enumerate(pts)]
    flat = [c for q in xy for c in q]
    cv.create_polygon(p.l, p.h - p.b, *flat, p.w - p.r, p.h - p.b, fill=C["acc"], stipple="gray25", outline="")
    cv.create_line(*flat, fill=C["acc2"], width=2)
    cv.create_oval(xy[-1][0] - 4, xy[-1][1] - 4, xy[-1][0] + 4, xy[-1][1] + 4, fill=C["pos"], outline="")
    cv.create_text(p.l, p.h - 10, text="start", anchor="w", fill=C["mute"], font=F(8))
    cv.create_text(p.w - p.r, p.h - 10, text=f"period {len(pts) - 1}", anchor="e", fill=C["mute"], font=F(8))
    cv.hv = [(x, y, f"Period {i}:  {money(pts[i])}") for i, (x, y) in enumerate(xy)]


def draw_fan(cv, ctx):
    m = ctx.get("mc")
    if not m:
        return placeholder(cv)
    b, idxs = m["bands"], m["idxs"]
    p = Plot(cv, min(b[5]), max(b[95]), len(idxs), r=44)
    if not p.ok():
        return
    p.grid()

    def band(lo_k, hi_k, col, stip):
        up = [(p.x(i), p.y(val)) for i, val in enumerate(b[hi_k])]
        dn = [(p.x(i), p.y(val)) for i, val in reversed(list(enumerate(b[lo_k])))]
        cv.create_polygon(*[c for q in up + dn for c in q], fill=col, stipple=stip, outline="")

    band(5, 95, C["acc"], "gray25")
    band(25, 75, C["acc"], "gray50")
    if p.lo < m["start"] < p.hi:
        cv.create_line(p.l, p.y(m["start"]), p.w - p.r, p.y(m["start"]), fill=C["mute"], dash=(4, 3))
    med = [(p.x(i), p.y(val)) for i, val in enumerate(b[50])]
    cv.create_line(*[c for q in med for c in q], fill=C["acc2"], width=2)
    for k, col in ((95, C["pos"]), (50, C["acc2"]), (5, C["neg"])):
        cv.create_text(p.w - p.r + 6, p.y(b[k][-1]), text=f"p{k}", anchor="w", fill=col, font=F(8, True))
    cv.create_text(p.l, p.h - 10, text="trade 0", anchor="w", fill=C["mute"], font=F(8))
    cv.create_text(p.w - p.r, p.h - 10, text=f"trade {idxs[-1]}", anchor="e", fill=C["mute"], font=F(8))
    cv.hv = [(med[i][0], med[i][1], f"Trade {idxs[i]}:  median {money(b[50][i])}\n"
                                    f"5-95%:  {money(b[5][i])}  to  {money(b[95][i])}") for i in range(len(idxs))]


def draw_equity(cv, eq):
    if not eq or len(eq) < 2:
        return placeholder(cv, "Log trades to see your equity curve")
    p = Plot(cv, min(eq + [0.0]), max(eq + [0.0]), len(eq))
    if not p.ok():
        return
    p.grid()
    if p.lo < 0 < p.hi:
        cv.create_line(p.l, p.y(0), p.w - p.r, p.y(0), fill=C["mute"], dash=(4, 3))
    xy = [(p.x(i), p.y(val)) for i, val in enumerate(eq)]
    flat = [c for q in xy for c in q]
    base = min(max(p.y(0), p.t), p.h - p.b)
    cv.create_polygon(xy[0][0], base, *flat, xy[-1][0], base, fill=C["acc"], stipple="gray25", outline="")
    cv.create_line(*flat, fill=C["acc2"], width=2)
    last = C["pos"] if eq[-1] >= 0 else C["neg"]
    cv.create_oval(xy[-1][0] - 4, xy[-1][1] - 4, xy[-1][0] + 4, xy[-1][1] + 4, fill=last, outline="")
    cv.create_text(p.w - p.r, p.h - 10, text=f"{len(eq) - 1} trades", anchor="e", fill=C["mute"], font=F(8))
    cv.hv = [(x, y, "Start" if i == 0 else f"Trade {i}:  {smoney(eq[i])}") for i, (x, y) in enumerate(xy)]


def draw_dd(cv, ctx):
    w, h = cv.winfo_width(), cv.winfo_height()
    rows = [(d, False) for d in range(10, 100, 10)]
    if "dd" in ctx:
        rows.insert(0, (ctx["dd"], True))
    rh = (h - 8) / len(rows)
    x0, x1 = 60, w - 90
    for i, (d, you) in enumerate(rows):
        g = d / (100 - d) * 100
        y = 4 + i * rh
        bw = (x1 - x0) * math.sqrt(g) / math.sqrt(900)
        col = C["warn"] if you else C["acc"]
        cv.create_rectangle(x0, y + 2, x0 + max(bw, 2), y + rh - 2, fill=col, outline="")
        cv.create_text(x0 - 8, y + rh / 2, text=("YOU " if you else "") + f"-{d:.0f}%", anchor="e",
                       fill=col if you else C["mute"], font=F(9, you))
        cv.create_text(x0 + bw + 8, y + rh / 2, text=f"+{g:.0f}%", anchor="w", fill=C["pos"], font=F(9, True))


def draw_liq(cv, ctx):
    L = ctx.get("liq")
    if not L:
        return placeholder(cv)
    w, h = cv.winfo_width(), cv.winfo_height()
    levs = sorted({2, 3, 5, 10, 20, 25, 50, 100, L["lev"]})
    rh = (h - 8) / len(levs)
    x0, x1 = 54, w - 150
    top = math.sqrt(max(1 / lv - L["mmr"] / 100 for lv in levs if 1 / lv > L["mmr"] / 100) * 100)
    for i, lv in enumerate(levs):
        dist = max(1 / lv - L["mmr"] / 100, 0) * 100
        price = L["en"] * (1 - L["d"] * dist / 100)
        you = lv == L["lev"]
        col = C["warn"] if you else C["acc"]
        y = 4 + i * rh
        bw = (x1 - x0) * math.sqrt(dist) / top if top else 0
        cv.create_rectangle(x0, y + 2, x0 + max(bw, 2), y + rh - 2, fill=col, outline="")
        cv.create_text(x0 - 8, y + rh / 2, text=f"{lv:g}x", anchor="e", fill=col if you else C["mute"], font=F(9, you))
        cv.create_text(x0 + max(bw, 2) + 8, y + rh / 2, text=f"-{dist:.2f}%  @ {num(price)}", anchor="w",
                       fill=C["neg"] if you else C["mute"], font=FM(9, you))


def draw_fib(cv, ctx):
    f = ctx.get("fib")
    if not f:
        return placeholder(cv)
    hi, lo, up, cur = f
    w, h = cv.winfo_width(), cv.winfo_height()
    x0, x1, y, bh = 30, w - 30, h / 2 - 8, 24

    def X(r):
        return x0 + (x1 - x0) * r

    cv.create_rectangle(x0, y, x1, y + bh, fill=C["line"], outline="")
    cv.create_rectangle(X(0.618), y, X(0.786), y + bh, fill=C["warn"], outline="")
    key = (0, 0.382, 0.5, 0.618, 0.786, 1)
    for r in (0, 0.236, 0.382, 0.5, 0.618, 0.705, 0.786, 1):
        cv.create_line(X(r), y - 4, X(r), y + bh + 4, fill=C["text"] if r in key else C["mute"])
        cv.create_text(X(r), y + bh + 16, text=f"{r:g}", fill=C["mute"], font=FM(8))
        if r in key:
            cv.create_text(X(r), y - 14, text=num(fib_price(hi, lo, up, r)), fill=C["text"], font=FM(8))
    cv.create_text(x0, h - 12, text="swing high" if up else "swing low", anchor="w", fill=C["mute"], font=F(8))
    cv.create_text(x1, h - 12, text="swing low" if up else "swing high", anchor="e", fill=C["mute"], font=F(8))
    cv.create_text(X(0.702), 12, text="OTE ZONE", fill=C["warn"], font=F(8, True))
    if cur is not None:
        r = (hi - cur) / (hi - lo) if up else (cur - lo) / (hi - lo)
        rc = max(-0.05, min(1.05, r))
        cv.create_polygon(X(rc), y - 2, X(rc) - 7, y - 16, X(rc) + 7, y - 16, fill=C["acc2"], outline="")
        cv.create_text(X(rc), y + bh + 34, text=f"NOW {num(cur)}", fill=C["acc2"], font=F(9, True))


def draw_pivot(cv, ctx):
    lv = ctx.get("piv")
    if not lv:
        return placeholder(cv)
    w, h = cv.winfo_width(), cv.winfo_height()
    top, bot = max(p for _, p, _ in lv), min(p for _, p, _ in lv)
    span = (top - bot) or 1
    y0, y1, x0, x1 = 16, h - 16, 64, w - 100
    for lab, price, tn in lv:
        y = y0 + (y1 - y0) * (1 - (price - bot) / span)
        col = TONE[tn]
        cv.create_line(x0, y, x1, y, fill=col, width=2 if lab == "PP" else 1, dash=(5, 3) if lab == "PP" else ())
        cv.create_text(x0 - 10, y, text=lab, anchor="e", fill=col, font=F(9, True))
        cv.create_text(x1 + 10, y, text=num(price), anchor="w", fill=C["text"], font=FM(9))


# ----------------------------------------------------------------- calculator engine
class CalcError(Exception):
    pass


_TOKEN = re.compile(r"\s*(?:(\d+\.?\d*(?:[eE][+-]?\d+)?|\.\d+(?:[eE][+-]?\d+)?)|([A-Za-z_]+)|(\S))")
_CONST = {"pi": math.pi, "e": math.e, "tau": math.tau}
_FUNCS = {"sin", "cos", "tan", "asin", "acos", "atan", "ln", "log", "log2", "sqrt", "cbrt", "abs", "exp",
          "floor", "ceil", "round"}
_FUNC_MAP = {"ln": math.log, "log": math.log10, "log2": math.log2, "sqrt": math.sqrt, "abs": abs, "exp": math.exp,
             "cbrt": lambda x: math.copysign(abs(x) ** (1 / 3), x), "floor": lambda x: float(math.floor(x)),
             "ceil": lambda x: float(math.ceil(x)), "round": lambda x: float(math.floor(x + 0.5))}


def tokenize(text):
    text = (text.replace("**", "^").replace("×", "*").replace("÷", "/").replace("−", "-").replace("–", "-")
            .replace("π", " pi ").replace("√", " sqrt ").replace(",", "").replace("٬", "").replace("٫", ".")
            .replace("٪", "%").strip())
    out, pos = [], 0
    while pos < len(text):
        m = _TOKEN.match(text, pos)
        if not m:
            break
        pos = m.end()
        if m.group(1):
            out.append(("num", float(m.group(1))))
        elif m.group(2):
            out.append(("name", m.group(2).lower()))
        else:
            out.append(("op", m.group(3)))
    return out


def _factorial(x):
    if x < 0 or x != int(x):
        raise CalcError("Factorial needs a whole number >= 0")
    if x > 170:
        raise CalcError("Result too large")
    return float(math.factorial(int(x)))


def _power(a, b):
    try:
        r = a ** b
    except ZeroDivisionError:
        raise CalcError("Cannot divide by zero")
    except OverflowError:
        raise CalcError("Result too large")
    if isinstance(r, complex):
        raise CalcError("Invalid power")
    return r


class _Parser:
    # Recursive-descent parser: + - * / mod ^ ! % functions, constants, implicit multiplication.
    # "200 + 10%" means 200 + 10% of 200 (like a pocket calculator).
    def __init__(self, tokens, deg, ans):
        self.t, self.i, self.deg, self.ans = tokens, 0, deg, ans

    def peek(self):
        return self.t[self.i] if self.i < len(self.t) else (None, None)

    def take(self):
        tok = self.peek()
        self.i += 1
        return tok

    def expect(self, ch):
        if self.take() != ("op", ch):
            raise CalcError("Syntax error")

    def run(self):
        if not self.t:
            raise CalcError("Empty")
        v = self.expr()
        if self.i < len(self.t):
            raise CalcError("Syntax error")
        return v

    def expr(self):
        v = self.term()
        while self.peek() in (("op", "+"), ("op", "-")):
            op = self.take()[1]
            r = self.term()
            if self.t[self.i - 1] == ("op", "%"):
                r = v * r  # r is already divided by 100
            v = v + r if op == "+" else v - r
        return v

    def term(self):
        v = self.unary()
        while True:
            k, s = self.peek()
            if k == "op" and s in ("*", "/"):
                self.take()
                r = self.unary()
                if s == "*":
                    v *= r
                elif r == 0:
                    raise CalcError("Cannot divide by zero")
                else:
                    v /= r
            elif (k, s) == ("name", "mod"):
                self.take()
                r = self.unary()
                if r == 0:
                    raise CalcError("Cannot divide by zero")
                v = v % r
            elif k == "name" or (k, s) == ("op", "("):
                v *= self.unary()  # implicit multiplication: 2pi, 3(4+5), 2sin(30)
            else:
                return v

    def unary(self):
        k, s = self.peek()
        if (k, s) == ("op", "-"):
            self.take()
            return -self.unary()
        if (k, s) == ("op", "+"):
            self.take()
            return self.unary()
        return self.power()

    def power(self):
        base = self.postfix()
        if self.peek() == ("op", "^"):
            self.take()
            return _power(base, self.unary())  # right-associative
        return base

    def postfix(self):
        v = self.primary()
        while True:
            t = self.peek()
            if t == ("op", "!"):
                self.take()
                v = _factorial(v)
            elif t == ("op", "%"):
                self.take()
                v /= 100
            else:
                return v

    def primary(self):
        k, s = self.take()
        if k == "num":
            return s
        if k == "name":
            if s in _CONST:
                return _CONST[s]
            if s == "ans":
                return self.ans
            if s in _FUNCS:
                if self.peek() == ("op", "("):
                    self.take()
                    a = self.expr()
                    self.expect(")")
                else:
                    a = self.unary()
                return self.call(s, a)
            raise CalcError(f"Unknown name: {s}")
        if (k, s) == ("op", "("):
            v = self.expr()
            self.expect(")")
            return v
        raise CalcError("Syntax error")

    def call(self, name, a):
        try:
            if name in ("sin", "cos", "tan"):
                if name == "tan" and self.deg:
                    m = (a - 90) % 180
                    if min(m, 180 - m) < 1e-9:
                        raise CalcError("Undefined")
                r = getattr(math, name)(math.radians(a) if self.deg else a)
                return 0.0 if abs(r) < 1e-14 else r
            if name in ("asin", "acos", "atan"):
                r = getattr(math, name)(a)
                return math.degrees(r) if self.deg else r
            return _FUNC_MAP[name](a)
        except ValueError:
            raise CalcError("Invalid input")
        except OverflowError:
            raise CalcError("Result too large")


def calc_eval(text, deg=True, ans=0.0):
    tokens = tokenize(text)
    depth = sum(t == ("op", "(") for t in tokens) - sum(t == ("op", ")") for t in tokens)
    tokens += [("op", ")")] * max(0, depth)  # auto-close open brackets
    try:
        r = _Parser(tokens, deg, ans).run()
    except RecursionError:
        raise CalcError("Expression too complex")
    except (OverflowError, ValueError):
        raise CalcError("Invalid input")
    if not math.isfinite(r):
        raise CalcError("Result too large")
    return float(f"{r:.15g}")


def fmt_calc(x):
    if x == 0:
        return "0"
    if x == int(x) and abs(x) < 1e15:
        return f"{int(x):,}"
    s = f"{x:.12g}"
    if "e" in s:
        m, ex = s.split("e")
        return f"{m}e{int(ex)}"
    sign = "-" if s.startswith("-") else ""
    head, dot, tail = s.lstrip("-").partition(".")
    return f"{sign}{int(head):,}{dot}{tail}"


def raw_calc(x):
    if x == 0:
        return "0"
    return str(int(x)) if x == int(x) and abs(x) < 1e15 else f"{x:.12g}"


def load_history():
    data = read_json(CONF / "history.json", [])
    if not isinstance(data, list):
        return []
    return [h for h in data if isinstance(h, dict) and {"expr", "res", "raw"} <= set(h)][-200:]


def save_history(items):
    write_json(CONF / "history.json", items[-200:])


# ----------------------------------------------------------------- page specs
def N(key, label, default=""):
    return dict(key=key, label=label, default=default)


def S(key, options):
    return dict(key=key, label="", default=options[0], options=options)


def resolve(default):
    """'@fee' style defaults follow the values in Settings."""
    return dflt(SET[default[1:]]) if default.startswith("@") else default


SIDE = ["Long", "Short"]
PAGES = [
    dict(name="Calculator", group="CALCULATE", kind="calc"),
    dict(name="Quick %", group="CALCULATE", title="Quick profit %", sub="Fill the profit % OR the current value.",
         cols=1, inputs=[N("inv", "Invested amount"), N("pct", "Profit %"), N("cur", "Current value")],
         req=["inv"], outs=["Profit / Loss", "Return", "Total value"], fn=c_quick),
    dict(name="Trade P&L", group="TRADE", title="Trade P&L",
         sub="Net result of a trade including fees and leverage.",
         inputs=[S("side", SIDE), N("margin", "Margin (capital used)"), N("lev", "Leverage (x)", "1"),
                 N("entry", "Entry price"), N("exit", "Exit / current price"), N("fee", "Fee % per side", "@fee")],
         req=["margin", "lev", "entry", "exit"],
         outs=["Price move", "Position size", "Position value", "Gross P&L", "Fees", "Net P&L",
               "ROE (on margin)", "Balance after", "Break-even price", "Liquidation price"], fn=c_pnl),
    dict(name="Position Size", group="TRADE", title="Position size",
         sub="How big can I trade for a fixed risk per trade?",
         inputs=[S("side", SIDE), N("bal", "Account balance"), N("risk", "Risk per trade %", "@risk"),
                 N("entry", "Entry price"), N("sl", "Stop loss"), N("lev", "Leverage (x)", "@lev"),
                 N("fee", "Fee % per side", "@fee")],
         req=["bal", "risk", "entry", "sl", "lev"],
         outs=["Risk amount", "Stop distance", "Position size", "Position value", "Margin required",
               "Margin % of balance", "Min leverage needed", "Liquidation price", "Liquidation check",
               "Target at 2R"], fn=c_size),
    dict(name="Risk / Reward", group="TRADE", title="Risk / Reward",
         sub="R:R, break-even win rate and expectancy.",
         inputs=[S("side", SIDE), N("entry", "Entry price"), N("sl", "Stop loss"), N("tp", "Take profit"),
                 N("wr", "Win rate % (optional)"), N("risk", "Risk amount (optional)")],
         req=["entry", "sl", "tp"],
         outs=["Risk : Reward", "Risk", "Reward", "Break-even win rate", "Expectancy", "Potential gain"],
         fn=c_rr, draw=draw_rr, ch=150),
    dict(name="Scale Out", group="TRADE", title="Scale out planner",
         sub="Take profit in steps. Blank target rows are ignored.",
         inputs=[S("side", SIDE), N("entry", "Entry price"), N("sl", "Stop loss"),
                 N("qty", "Position size (qty)"), N("fee", "Fee % per side", "@fee")]
                + [N(f"{k}{i}", f"{n} {i}") for i in range(1, 5) for k, n in (("t", "Target"), ("c", "Close %"))],
         req=["entry", "sl", "qty"],
         outs=["Risk at stop", "Average exit", "Position closed", "Gross profit", "Fees", "Net profit",
               "Blended R", "Remaining size"], fn=c_scale),
    dict(name="Average Entry", group="TRADE", title="Average entry (DCA)",
         sub="Up to 5 entries. Blank rows are ignored.",
         inputs=[S("side", SIDE)] + [N(f"{k}{i}", f"{n} {i}") for i in range(1, 6)
                                      for k, n in (("p", "Price"), ("q", "Quantity"))] + [N("cur", "Current price")],
         req=[], outs=["Average entry", "Total quantity", "Total cost", "Current value", "Unrealized P&L",
                       "P&L %"], fn=c_dca),
    dict(name="Liquidation", group="TRADE", title="Liquidation price",
         sub="Isolated-margin estimate. Exchanges differ slightly.",
         inputs=[S("side", SIDE), N("entry", "Entry price"), N("lev", "Leverage (x)", "@lev"),
                 N("mmr", "Maintenance margin %", "@mmr")],
         req=["entry", "lev"], outs=["Liquidation price", "Distance from entry", "Initial margin",
                                     "Loss per 1% move"], fn=c_liq, draw=draw_liq, ch=250),
    dict(name="Funding", group="TRADE", title="Funding cost",
         sub="What a perpetual position costs (or pays) to hold. Positive rate: longs pay shorts.",
         inputs=[S("side", SIDE), N("notional", "Position value"), N("rate", "Funding rate % per interval", "0.01"),
                 N("hours", "Interval (hours)", "8"), N("days", "Holding time (days)", "7"),
                 N("margin", "Margin (optional)")],
         req=["notional", "rate", "hours", "days"],
         outs=["Payments", "Per payment", "Total funding", "Annualized rate", "% of position value",
               "% of margin", "Move to cover it"], fn=c_fund),
    dict(name="Compounding", group="PLAN", title="Compounding planner",
         sub="Grow an account with a steady gain per period.",
         inputs=[N("start", "Starting balance"), N("g", "Gain per period %"), N("n", "Number of periods"),
                 N("add", "Deposit per period (optional)"), N("target", "Target balance (optional)")],
         req=["start", "g", "n"],
         outs=["Final balance", "Total profit", "Return on capital", "Growth multiple", "Periods to target",
               "Last period profit", "Doubling time"], fn=c_comp, draw=draw_curve, ch=200),
    dict(name="Drawdown", group="PLAN", title="Drawdown recovery",
         sub="Why a loss needs a bigger gain to recover.",
         inputs=[N("dd", "Drawdown %"), N("peak", "Peak balance"), N("cur", "Current balance")],
         req=[], outs=["Drawdown", "Gain needed", "Amount to recover", "Multiplier needed"],
         fn=c_dd, draw=draw_dd, ch=250),
    dict(name="Edge & Kelly", group="PLAN", title="Edge & Kelly",
         sub="Is your system worth trading, and how much should you risk? Use R or $ - just stay consistent.",
         inputs=[N("wr", "Win rate %"), N("aw", "Average win"), N("al", "Average loss"),
                 N("streak", "Losing streak length", "5"), N("n", "Number of trades", "100")],
         req=["wr", "aw", "al"],
         outs=["Reward : Risk", "Expectancy / trade", "Expectancy (R)", "Profit factor", "Break-even win rate",
               "Kelly stake", "Half Kelly", "Quarter Kelly", "Losing streak odds", "Typical worst streak"],
         fn=c_kelly),
    dict(name="Monte Carlo", group="PLAN", title="Monte Carlo",
         sub="Thousands of random trade sequences from your win rate and R:R. Same seed = same result.",
         inputs=[N("start", "Starting balance", "10000"), N("wr", "Win rate %", "45"),
                 N("rr", "Reward : Risk (avg win in R)", "2"), N("risk", "Risk per trade %", "@risk"),
                 N("n", "Number of trades", "100"), N("sims", "Simulations", "300"),
                 N("dd", "Drawdown to test %", "20"), N("seed", "Random seed", "7")],
         req=["start", "wr", "rr", "risk", "n", "sims", "dd"],
         outs=["Median final balance", "Bad luck (5th pct)", "Good luck (95th pct)", "Chance of profit",
               "Chance of drawdown", "Typical max drawdown", "Worst-case drawdown", "Expectancy / trade"],
         fn=c_mc, draw=draw_fan, ch=210, slow=True),
    dict(name="Fibonacci", group="LEVELS", title="Fibonacci levels",
         sub="Retracements and extensions. OTE = optimal trade entry zone.",
         inputs=[S("side", ["Up move", "Down move"]), N("high", "Swing high"), N("low", "Swing low"),
                 N("cur", "Current price (optional)")],
         req=["high", "low"], outs=[lab for _, lab in FIB], fn=c_fib, ocols=3, draw=draw_fib, ch=130),
    dict(name="Pivot Points", group="LEVELS", title="Pivot points",
         sub="Support and resistance from the previous session's high, low and close.",
         inputs=[S("method", ["Classic", "Fibonacci", "Camarilla", "Woodie"]), N("high", "Previous high"),
                 N("low", "Previous low"), N("close", "Previous close")],
         req=["high", "low", "close"],
         outs=["R3", "S3", "R2", "S2", "R1", "S1", "Pivot (PP)", "Range"], fn=c_pivot, draw=draw_pivot, ch=210),
    dict(name="Journal", group="TRACK", kind="journal"),
    dict(name="Settings", group="APP", kind="settings"),
]


# ----------------------------------------------------------------- widgets
def after_safe(widget, ms, fn):
    def run():
        try:
            fn()
        except tk.TclError:
            pass  # widget was destroyed in the meantime
    return widget.after(ms, run)


def focus_next(w):
    try:
        w.tk_focusNext().focus_set()
    except tk.TclError:
        pass
    return "break"


def make_entry(parent, var, width=10, size=13, mono=True):
    e = tk.Entry(parent, textvariable=var, bg=C["card2"], fg=C["text"], insertbackground=C["acc2"],
                 relief="flat", font=FM(size) if mono else F(size), highlightthickness=1,
                 highlightbackground=C["line"], highlightcolor=C["acc"], selectbackground=C["acc"],
                 selectforeground="#ffffff", width=width)
    e.bind("<Return>", lambda ev: focus_next(ev.widget))
    return e


def button(master, text, bg, fg, cmd, size=10):
    b = tk.Button(master, text=text, command=cmd, bg=bg, fg=fg, activebackground=hover(bg, 30),
                  activeforeground=fg, relief="flat", bd=0, padx=18, pady=8, cursor="hand2",
                  font=F(size, True), highlightthickness=0)
    b.bind("<Enter>", lambda e: b.config(bg=hover(bg)))
    b.bind("<Leave>", lambda e: b.config(bg=bg))
    return b


def panel(parent):
    return tk.Frame(parent, bg=C["card"], highlightthickness=1, highlightbackground=C["line"])


def page_header(parent, title, sub, pad=26):
    tk.Label(parent, text=title, bg=C["bg"], fg=C["text"], font=F(22, True)).pack(anchor="w", padx=pad, pady=(20, 0))
    tk.Label(parent, text=sub, bg=C["bg"], fg=C["mute"], font=F(10), justify="left").pack(
        anchor="w", padx=pad, pady=(2, 10))
    Gradient(parent, C["acc"], C["acc2"]).pack(fill="x", padx=pad)


class Gradient(tk.Canvas):
    def __init__(self, master, c1, c2, h=3):
        super().__init__(master, height=h, bg=C["bg"], highlightthickness=0, bd=0)
        self.c1 = [int(c1[i:i + 2], 16) for i in (1, 3, 5)]
        self.c2 = [int(c2[i:i + 2], 16) for i in (1, 3, 5)]
        self.bind("<Configure>", self.paint)

    def paint(self, _=None):
        self.delete("all")
        w, h = self.winfo_width(), int(self["height"])
        for x in range(0, w, 4):
            t = x / max(w, 1)
            col = "#" + "".join(f"{int(a + (b - a) * t):02x}" for a, b in zip(self.c1, self.c2))
            self.create_rectangle(x, 0, x + 4, h, fill=col, outline="")


class Segment(tk.Frame):
    def __init__(self, master, options, var):
        super().__init__(master, bg=C["card2"], highlightthickness=1, highlightbackground=C["line"])
        self.var, self.btns = var, {}
        wide = len(options) <= 2
        for o in options:
            b = tk.Label(self, text=o, font=F(11 if wide else 10, True), padx=18 if wide else 8, pady=8,
                         cursor="hand2")
            b.pack(side="left", fill="x", expand=True)
            b.bind("<Button-1>", lambda e, o=o: var.set(o))
            self.btns[o] = b
        var.trace_add("write", lambda *_: self.paint())
        self.paint()

    def paint(self):
        try:
            for o, b in self.btns.items():
                on = self.var.get() == o
                b.config(bg=SEGCOL.get(o, C["acc"]) if on else C["card2"], fg=C["dark"] if on else C["mute"])
        except tk.TclError:
            pass


class OutCard(tk.Frame):
    """A result tile: caption, big value, a stripe in the tone colour. Click to copy the value."""

    def __init__(self, master, label, size=18, on_click=None):
        super().__init__(master, bg=C["card"], highlightthickness=1, highlightbackground=C["line"])
        self.size, self.text, self.cap, self.on_click, self._fs = size, "-", label, on_click, None
        self.stripe = tk.Frame(self, width=3, bg=C["line"])
        self.stripe.pack(side="left", fill="y")
        body = tk.Frame(self, bg=C["card"])
        body.pack(side="left", fill="both", expand=True)
        self.lab = tk.Label(body, text=label.upper(), bg=C["card"], fg=C["mute"], font=F(8, True), anchor="w")
        self.lab.pack(fill="x", padx=12, pady=(9, 0))
        self.val = tk.Label(body, text="-", bg=C["card"], fg=C["text"], font=FM(size, True), anchor="w")
        self.val.pack(fill="x", padx=12, pady=(0, 9))
        for w in (self, body, self.lab, self.val):
            w.config(cursor="hand2")
            w.bind("<Button-1>", self.click)
        self.bind("<Configure>", lambda e: self.fit())

    def click(self, _=None):
        if self.on_click and self.text != "-":
            self.on_click(self)

    def fit(self):
        w = self.winfo_width() - 40
        if w < 40:
            w = 150
        s = fit_size(self.text, w, self.size)
        if s != self._fs:
            self._fs = s
            self.val.config(font=FM(s, True))

    def set_label(self, cap):
        if cap != self.cap:
            self.cap = cap
            self.lab.config(text=cap.upper())

    def set(self, text, tn="neu"):
        self.text = text
        col = TONE[tn]
        self.val.config(text=text, fg=col)
        self.stripe.config(bg=col if tn != "neu" and text != "-" else C["line"])
        self.fit()


def note_row(parent, height=46):
    """Fixed-height strip for a warning message or a verdict pill, so the cards below never jump."""
    row = tk.Frame(parent, bg=C["bg"], height=height)
    row.pack(fill="x", pady=(0, 8))
    row.pack_propagate(False)
    msg = tk.Label(row, bg=C["bg"], font=F(10), justify="left", anchor="w", wraplength=430)
    pill = tk.Label(row, font=F(10, True), padx=12, pady=5, justify="left", wraplength=430)

    def show(text="", tn="warn", as_pill=False):
        msg.pack_forget()
        pill.pack_forget()
        if not text:
            return
        if as_pill:
            pill.config(text=text, bg=TONE[tn] if tn != "neu" else C["card2"],
                        fg=C["dark"] if tn != "neu" else C["text"])
            pill.pack(side="left")
        else:
            msg.config(text=text, fg=TONE[tn])
            msg.pack(side="left", fill="x", expand=True)
    return show


class Page(tk.Frame):
    def __init__(self, master, spec, app):
        super().__init__(master, bg=C["bg"])
        self.spec, self.app = spec, app
        self.vars, self.entries, self.cards, self.opts = {}, {}, [], {}
        self.ctx, self.out_vals = {}, []
        self._mute, self._job = True, None
        pad = 26
        page_header(self, spec["title"], spec["sub"])

        main = tk.Frame(self, bg=C["bg"])
        main.pack(fill="both", expand=True, padx=pad, pady=(14, 16))
        main.columnconfigure((0, 1), weight=1, uniform="c")
        main.rowconfigure(0, weight=1)

        left = panel(main)
        left.grid(row=0, column=0, sticky="nsew", padx=(0, 10))
        bar = tk.Frame(left, bg=C["card"])
        bar.pack(side="bottom", fill="x", padx=18, pady=(0, 14))
        self.copy_btn = button(bar, "Copy results", C["acc"], "#ffffff", self.copy)
        self.copy_btn.pack(side="left")
        button(bar, "Clear", C["card2"], C["mute"], self.clear).pack(side="left", padx=8)
        form = tk.Frame(left, bg=C["card"])
        form.pack(fill="x", padx=18, pady=(14, 4))
        cols = spec.get("cols", 2)
        form.columnconfigure(tuple(range(cols)), weight=1, uniform="f")
        r = c = 0
        for f in spec["inputs"]:
            var = tk.StringVar(value=resolve(f["default"]))
            self.vars[f["key"]] = var
            if f.get("options"):
                self.opts[f["key"]] = f["options"]
                if c:
                    r, c = r + 1, 0
                Segment(form, f["options"], var).grid(row=r, column=0, columnspan=cols, sticky="ew", pady=(0, 10))
                r += 1
                continue
            cell = tk.Frame(form, bg=C["card"])
            cell.grid(row=r, column=c, sticky="ew", padx=(0, 10) if c < cols - 1 else 0, pady=(0, 10))
            tk.Label(cell, text=f["label"], bg=C["card"], fg=C["mute"], font=F(9)).pack(anchor="w", pady=(0, 3))
            e = make_entry(cell, var)
            e.pack(fill="x", ipady=6)
            self.entries[f["key"]] = e
            c += 1
            if c == cols:
                r, c = r + 1, 0

        right = tk.Frame(main, bg=C["bg"])
        right.grid(row=0, column=1, sticky="nsew", padx=(10, 0))
        self.note = note_row(right)
        grid = tk.Frame(right, bg=C["bg"])
        grid.pack(fill="x")
        oc = spec.get("ocols", 2)
        grid.columnconfigure(tuple(range(oc)), weight=1, uniform="o")
        for i, lab in enumerate(spec["outs"]):
            card = OutCard(grid, lab, 15 if oc == 3 else 18, self.copy_card)
            card.grid(row=i // oc, column=i % oc, sticky="ew", padx=4, pady=4)
            self.cards.append(card)
        self.cv = None
        if spec.get("draw"):
            self.cv = tk.Canvas(right, height=spec["ch"], bg=C["card"], highlightthickness=1,
                                highlightbackground=C["line"])
            self.cv.pack(fill="x", padx=4, pady=(10, 0))
            self.cv.hv = None
            self.cv.bind("<Configure>", lambda e: self.redraw())
            self.cv.bind("<Motion>", lambda e: hover_chart(self.cv, e.x))
            self.cv.bind("<Leave>", lambda e: self.cv.delete("hv"))

        for var in self.vars.values():
            var.trace_add("write", self.refresh)
        self._mute = False
        self._compute(save=False)

    # ---- state
    def snapshot(self):
        return {k: v.get() for k, v in self.vars.items()}

    def restore(self, d):
        self._mute = True
        for k, val in d.items():
            if k in self.vars and isinstance(val, str) and (k not in self.opts or val in self.opts[k]):
                self.vars[k].set(val)
        self._mute = False
        self._compute()

    def retarget(self, key, old, new):
        """A default in Settings changed: update inputs that still hold the old default."""
        for f in self.spec["inputs"]:
            if f["default"] == "@" + key and self.vars[f["key"]].get() == dflt(old):
                self.vars[f["key"]].set(dflt(new))

    def on_show(self):
        for e in self.entries.values():
            e.focus_set()
            break

    # ---- compute
    def refresh(self, *_):
        if self._mute:
            return
        if self.spec.get("slow"):  # heavy calculations wait until typing pauses
            if self._job:
                self.after_cancel(self._job)
            self._job = after_safe(self, 220, self._compute)
        else:
            self._compute()

    def _compute(self, save=True):
        if not self.winfo_exists():
            return
        s, v, bad = self.spec, {}, set()
        for f in s["inputs"]:
            k = f["key"]
            if f.get("options"):
                v[k] = self.vars[k].get()
                continue
            try:
                v[k] = parse(self.vars[k].get())
            except ValueError:
                v[k] = None
                bad.add(k)
        for k, e in self.entries.items():
            e.config(highlightbackground=C["neg"] if k in bad else C["line"],
                     highlightcolor=C["neg"] if k in bad else C["acc"])
        labels = {f["key"]: f["label"] for f in s["inputs"]}
        missing = [labels[k] for k in s["req"] if v[k] is None]
        self.ctx, res = {}, None
        if bad:
            res = "Invalid number in the highlighted field."
        elif missing:
            res = "Enter: " + ", ".join(missing)
        else:
            try:
                res = s["fn"](v, self.ctx)
            except (ZeroDivisionError, ValueError, OverflowError):
                res = "Those numbers don't work together - check the inputs."
        if isinstance(res, str):
            self.note(res, "warn")
            self.out_vals = []
            for card, cap in zip(self.cards, s["outs"]):
                card.set_label(cap)
                card.set("-")
        else:
            vd = self.ctx.get("verdict")
            self.note(vd[0], vd[1], True) if vd else self.note()
            self.out_vals = res
            labs = self.ctx.get("labels") or []
            for i, (card, (t, tn)) in enumerate(zip(self.cards, res)):
                card.set_label(labs[i] if i < len(labs) and labs[i] else s["outs"][i])
                card.set(t, tn)
        self.redraw()
        if save:
            STORE.data.setdefault("inputs", {})[s["name"]] = self.snapshot()
            STORE.dirty()

    def redraw(self):
        if self.cv:
            self.cv.delete("all")
            self.cv.hv = None
            self.spec["draw"](self.cv, self.ctx)

    # ---- actions
    def clear(self):
        for f in self.spec["inputs"]:
            self.vars[f["key"]].set(resolve(f["default"]))

    def copy_card(self, card):
        self.app.copy_text(card.text, f"Copied {card.cap}")

    def copy(self):
        lines = [self.spec["title"]]
        for f in self.spec["inputs"]:
            val = self.vars[f["key"]].get().strip()
            if val:
                lines.append(f"{f['label'] or 'Side'}: {val}")
        lines.append("--")
        for card, (t, _) in zip(self.cards, self.out_vals):
            if t != "-":
                lines.append(f"{card.cap}: {t}")
        self.app.copy_text("\n".join(lines), "Results copied")
        self.copy_btn.config(text="Copied!")
        after_safe(self, 1200, lambda: self.copy_btn.config(text="Copy results"))


def hover_chart(cv, mx):
    """Crosshair + tooltip for charts that publish cv.hv = [(x, y, label), ...]."""
    cv.delete("hv")
    pts = getattr(cv, "hv", None)
    if not pts:
        return
    x, y, label = min(pts, key=lambda p: abs(p[0] - mx))
    w = cv.winfo_width()
    cv.create_line(x, 8, x, cv.winfo_height() - 24, fill=C["mute"], dash=(3, 3), tags="hv")
    cv.create_oval(x - 4, y - 4, x + 4, y + 4, fill=C["text"], outline=C["acc2"], width=2, tags="hv")
    right = x < w * 0.6
    t = cv.create_text(x + 12 if right else x - 12, max(y, 34), text=label, anchor="w" if right else "e",
                       fill=C["text"], font=FM(9, True), justify="left", tags="hv")
    bb = cv.bbox(t)
    if bb:
        box = cv.create_rectangle(bb[0] - 6, bb[1] - 4, bb[2] + 6, bb[3] + 4, fill=C["card2"],
                                  outline=C["line"], tags="hv")
        cv.tag_lower(box, t)


# ----------------------------------------------------------------- scientific calculator page
FN_NORMAL = {"sin": ("sin", "sin("), "cos": ("cos", "cos("), "tan": ("tan", "tan("),
             "ln": ("ln", "ln("), "log": ("log", "log(")}
FN_INV = {"sin": ("sin⁻¹", "asin("), "cos": ("cos⁻¹", "acos("), "tan": ("tan⁻¹", "atan("),
          "ln": ("eˣ", "exp("), "log": ("10ˣ", "10^(")}
# (label, style, action): plain text is inserted, ":name" calls a method, "~name" is an invertible function
KEYS = [
    [("MC", "mem", ":mc"), ("MR", "mem", ":mr"), ("M+", "mem", ":mplus"), ("M−", "mem", ":mminus"), ("MS", "mem", ":ms")],
    [("sin", "fn", "~sin"), ("cos", "fn", "~cos"), ("tan", "fn", "~tan"), ("⌫", "clr", ":back"), ("AC", "clr", ":ac")],
    [("π", "fn", "π"), ("ln", "fn", "~ln"), ("log", "fn", "~log"), ("√", "fn", "√("), ("x²", "fn", "^2")],
    [("e", "fn", "e"), ("xʸ", "fn", "^"), ("1/x", "fn", "1/("), ("n!", "fn", "!"), ("|x|", "fn", "abs(")],
    [("(", "fn", "("), ("7", "num", "7"), ("8", "num", "8"), ("9", "num", "9"), ("÷", "op", "÷")],
    [(")", "fn", ")"), ("4", "num", "4"), ("5", "num", "5"), ("6", "num", "6"), ("×", "op", "×")],
    [("%", "fn", "%"), ("1", "num", "1"), ("2", "num", "2"), ("3", "num", "3"), ("−", "op", "−")],
    [("Ans", "fn", "ans"), ("0", "num", "0"), (".", "num", "."), ("=", "eq", ":eq"), ("+", "op", "+")],
]
_PLAIN = re.compile(r"^[\d.,\s]+$")
_FN_TAIL = re.compile(r"(?:a?sin|a?cos|a?tan|ln|log2|log|sqrt|cbrt|abs|exp|floor|ceil|round)\($|√\($")


class CalcPage(tk.Frame):
    name = "Calculator"

    def __init__(self, master, app):
        super().__init__(master, bg=C["bg"])
        self.app = app
        self.deg, self.inv, self.fresh = True, False, False
        self.mem, self.ans, self.last_raw = 0.0, 0.0, ""
        self.history = load_history()
        self.hpos = len(self.history)
        self.fn_btns = {}
        pad = 26
        page_header(self, "Calculator", "Scientific calculator with live preview, memory and history. "
                                        "Try 200 + 10% or 2pi.")

        main = tk.Frame(self, bg=C["bg"])
        main.pack(fill="both", expand=True, padx=pad, pady=(14, 16))
        main.columnconfigure(0, weight=3, uniform="c")
        main.columnconfigure(1, weight=2, uniform="c")
        main.rowconfigure(0, weight=1)

        # ---- left: display + keypad
        left = tk.Frame(main, bg=C["bg"])
        left.grid(row=0, column=0, sticky="nsew", padx=(0, 10))
        disp = panel(left)
        disp.pack(fill="x")
        top = tk.Frame(disp, bg=C["card"])
        top.pack(fill="x", padx=14, pady=(10, 0))
        self.deg_chip = self.chip(top, "DEG", self.toggle_deg, C["acc2"])
        self.inv_chip = self.chip(top, "INV", self.toggle_inv, C["mute"])
        self.mem_lbl = tk.Label(top, text="", bg=C["card"], fg=C["warn"], font=F(9, True))
        self.mem_lbl.pack(side="left", padx=8)
        self.copy_chip = self.chip(top, "COPY", self.copy, C["mute"], side="right")

        self.var = tk.StringVar()
        self.entry = tk.Entry(disp, textvariable=self.var, justify="right", font=FM(24, True), bg=C["card"],
                              fg=C["text"], insertbackground=C["acc2"], relief="flat", bd=0, highlightthickness=0,
                              selectbackground=C["acc"], selectforeground="#ffffff")
        self.entry.pack(fill="x", padx=16, pady=(6, 0), ipady=4)
        self.res = tk.Label(disp, text="", bg=C["card"], fg=C["mute"], font=FM(18, True), anchor="e")
        self.res.pack(fill="x", padx=16, pady=(0, 12))

        keys = tk.Frame(left, bg=C["bg"])
        keys.pack(fill="both", expand=True, pady=(10, 0))
        for r, row in enumerate(KEYS):
            keys.rowconfigure(r, weight=1, uniform="r")
            for c, (label, kind, act) in enumerate(row):
                keys.columnconfigure(c, weight=1, uniform="k")
                if act.startswith(":"):
                    cmd = getattr(self, act[1:])
                elif act.startswith("~"):
                    cmd = lambda n=act[1:]: self.press((FN_INV if self.inv else FN_NORMAL)[n][1])
                else:
                    cmd = lambda a=act: self.press(a)
                b = self.make_key(keys, label, kind, cmd)
                b.grid(row=r, column=c, sticky="nsew", padx=3, pady=3)
                if act.startswith("~"):
                    self.fn_btns[act[1:]] = b

        # ---- right: history
        right = tk.Frame(main, bg=C["bg"])
        right.grid(row=0, column=1, sticky="nsew", padx=(10, 0))
        head = tk.Frame(right, bg=C["bg"])
        head.pack(fill="x")
        tk.Label(head, text="HISTORY", bg=C["bg"], fg=C["mute"], font=F(9, True)).pack(side="left")
        clr = tk.Label(head, text="Clear", bg=C["bg"], fg=C["neg"], font=F(9, True), cursor="hand2")
        clr.pack(side="right")
        clr.bind("<Button-1>", lambda e: self.clear_history())
        tk.Label(right, text="Click an expression to reload it, a result to reuse it. Up/Down recalls.",
                 bg=C["bg"], fg=C["mute"], font=F(9), anchor="w", justify="left", wraplength=330).pack(
            fill="x", pady=(2, 0))
        self.hist = tk.Text(right, bg=C["card"], fg=C["text"], relief="flat", bd=0, wrap="word", width=10,
                            highlightthickness=1, highlightbackground=C["line"], padx=14, pady=10,
                            cursor="arrow", state="disabled", font=F(10))
        self.hist.pack(fill="both", expand=True, pady=(8, 0))
        self.hist.tag_configure("expr", justify="right", foreground=C["mute"], font=FM(10), spacing1=12)
        self.hist.tag_configure("res", justify="right", foreground=C["acc2"], font=FM(15, True))
        self.hist.tag_configure("hint", justify="center", foreground=C["mute"], font=F(10), spacing1=30)
        self.render_history()

        self.entry.bind("<Return>", lambda e: self.eq() or "break")
        self.entry.bind("<KP_Enter>", lambda e: self.eq() or "break")
        self.entry.bind("<Escape>", lambda e: self.ac() or "break")
        self.entry.bind("<Up>", lambda e: self.recall(-1))
        self.entry.bind("<Down>", lambda e: self.recall(1))
        self.entry.bind("<Key>", self.on_key)
        self.var.trace_add("write", self.on_change)

    # ---- widget helpers
    def chip(self, parent, text, cmd, fg, side="left"):
        lb = tk.Label(parent, text=text, bg=C["card2"], fg=fg, font=F(9, True), padx=9, pady=3, cursor="hand2")
        lb.pack(side=side, padx=(0, 6) if side == "left" else 0)
        lb.bind("<Button-1>", lambda e: (cmd(), self.entry.focus_set()))
        return lb

    def make_key(self, parent, label, kind, cmd):
        bg, fg = KEYCOL[kind]
        b = tk.Button(parent, text=label, command=lambda: (cmd(), self.entry.focus_set()), bg=bg, fg=fg,
                      activebackground=hover(bg, 30), activeforeground=fg, relief="flat", bd=0,
                      highlightthickness=0, takefocus=0, cursor="hand2", font=F(10 if kind == "mem" else 13, True))
        b.bind("<Enter>", lambda e: b.config(bg=hover(bg)))
        b.bind("<Leave>", lambda e: b.config(bg=bg))
        return b

    def on_show(self):
        self.entry.focus_set()

    def snapshot(self):
        return {"expr": self.var.get()}

    def restore(self, d):
        if isinstance(d.get("expr"), str):
            self.set_text(d["expr"])

    # ---- editing
    def set_text(self, s):
        self.var.set(s)
        self.entry.icursor(tk.END)

    def press(self, text):
        if self.fresh:  # a result is on screen: operators continue from it, anything else starts fresh
            self.fresh = False
            if text == "1/(":
                self.set_text("1/(ans")
                return
            self.set_text("ans" if text[0] in "+−×÷-*/^%!" else "")
        self.entry.insert(tk.INSERT, text)
        self.entry.focus_set()

    def insert_value(self, raw):
        if self.fresh:
            self.fresh = False
            self.set_text("")
        self.entry.insert(tk.INSERT, raw)
        self.entry.focus_set()

    def on_key(self, e):
        if e.keysym in ("BackSpace", "Delete"):
            self.fresh = False
            return
        ch = e.char
        if self.fresh and ch and ch.isprintable() and not (e.state & 0x4):
            self.fresh = False
            self.set_text("ans" if ch in "+-*/^%!" else "")

    def recall(self, step):
        if not self.history:
            return "break"
        self.hpos = max(0, min(len(self.history), self.hpos + step))
        self.fresh = False
        self.set_text("" if self.hpos == len(self.history) else self.history[self.hpos]["expr"])
        return "break"

    def back(self):
        self.fresh = False
        pos = self.entry.index(tk.INSERT)
        m = _FN_TAIL.search(self.var.get()[:pos])
        n = len(m.group()) if m else 1
        if pos > 0:
            self.entry.delete(max(0, pos - n), pos)

    def ac(self):
        self.fresh = False
        self.var.set("")
        self.res.config(text="", fg=C["mute"])
        self.last_raw = ""

    clear = ac

    # ---- evaluation
    def on_change(self, *_):
        if self.fresh:
            return
        text, val = self.var.get().strip(), None
        if text and not _PLAIN.match(text):
            try:
                val = calc_eval(text, self.deg, self.ans)
            except CalcError:
                val = None
        if val is None:
            self.res.config(text="", fg=C["mute"])
            self.last_raw = ""
        else:
            self.res.config(text=fmt_calc(val), fg=C["mute"], font=FM(18, True))
            self.last_raw = raw_calc(val)

    def eq(self):
        text = self.var.get().strip()
        if not text:
            return
        try:
            val = calc_eval(text, self.deg, self.ans)
        except CalcError as err:
            self.res.config(text=str(err), fg=C["neg"], font=F(13, True))
            return
        self.ans, self.fresh = val, True
        self.last_raw = raw_calc(val)
        self.res.config(text=fmt_calc(val), fg=C["pos"], font=FM(22, True))
        rec = dict(expr=text, res=fmt_calc(val), raw=self.last_raw)
        if not self.history or self.history[-1] != rec:
            self.history.append(rec)
            self.history = self.history[-200:]
            save_history(self.history)
            self.render_history()
        self.hpos = len(self.history)

    def current_value(self):
        text = self.var.get().strip()
        if not text:
            return self.ans
        try:
            return calc_eval(text, self.deg, self.ans)
        except CalcError:
            return None

    # ---- memory
    def upd_mem(self):
        self.mem_lbl.config(text=f"M = {fmt_calc(self.mem)}" if self.mem else "")

    def mc(self):
        self.mem = 0.0
        self.upd_mem()

    def mr(self):
        self.insert_value(raw_calc(self.mem))

    def ms(self):
        v = self.current_value()
        if v is not None:
            self.mem = v
            self.upd_mem()

    def mplus(self):
        v = self.current_value()
        if v is not None:
            self.mem += v
            self.upd_mem()

    def mminus(self):
        v = self.current_value()
        if v is not None:
            self.mem -= v
            self.upd_mem()

    # ---- toggles
    def toggle_deg(self):
        self.deg = not self.deg
        self.deg_chip.config(text="DEG" if self.deg else "RAD")
        self.on_change()

    def toggle_inv(self):
        self.inv = not self.inv
        for name, btn in self.fn_btns.items():
            btn.config(text=(FN_INV if self.inv else FN_NORMAL)[name][0])
        self.inv_chip.config(bg=C["acc"] if self.inv else C["card2"], fg="#ffffff" if self.inv else C["mute"])

    # ---- history / clipboard
    def render_history(self):
        h = self.hist
        h.config(state="normal")
        h.delete("1.0", "end")
        if not self.history:
            h.insert("end", "No calculations yet.\nResults appear here.", "hint")
        for n, rec in enumerate(reversed(self.history[-100:])):
            et, rt = f"e{n}", f"r{n}"
            h.insert("end", rec["expr"] + "\n", ("expr", et))
            h.insert("end", "= " + rec["res"] + "\n", ("res", rt))
            h.tag_bind(et, "<Button-1>", lambda e, r=rec: self.load_expr(r))
            h.tag_bind(rt, "<Button-1>", lambda e, r=rec: self.insert_value(r["raw"]))
            for t in (et, rt):
                h.tag_bind(t, "<Enter>", lambda e: h.config(cursor="hand2"))
                h.tag_bind(t, "<Leave>", lambda e: h.config(cursor="arrow"))
        h.config(state="disabled")

    def load_expr(self, rec):
        self.fresh = False
        self.set_text(rec["expr"])
        self.entry.focus_set()

    def clear_history(self):
        self.history = []
        self.hpos = 0
        save_history(self.history)
        self.render_history()
        self.entry.focus_set()

    def copy(self):
        if not self.last_raw:
            return
        self.app.copy_text(self.last_raw, "Result copied")
        self.copy_chip.config(text="COPIED")
        after_safe(self, 1000, lambda: self.copy_chip.config(text="COPY"))


# ----------------------------------------------------------------- journal page
def _row(t):
    """One fixed-width journal line (monospace font keeps the columns aligned)."""
    r = "" if t.get("r") is None else f"{t['r']:+.2f}R"
    return (f"{t['ts'][5:10]:<7}{t['sym'][:8]:<9}{t['side']:<6}{num(t['entry'])[:9]:>9}{num(t['exit'])[:9]:>10}"
            f"{smoney(t['pnl'])[:11]:>12}{r:>8}  ")


class JournalPage(tk.Frame):
    name = "Journal"
    HEAD = f"{'DATE':<7}{'SYMBOL':<9}{'SIDE':<6}{'ENTRY':>9}{'EXIT':>10}{'P&L':>12}{'R':>8}"

    def __init__(self, master, app):
        super().__init__(master, bg=C["bg"])
        self.app = app
        data = read_json(CONF / "journal.json", [])
        self.trades = [t for t in data if isinstance(t, dict) and all(
            k in t for k in ("id", "ts", "sym", "side", "entry", "exit", "pnl"))] if isinstance(data, list) else []
        self.undo = []
        self.vars = {k: tk.StringVar(value=v) for k, v in (
            ("sym", ""), ("side", "Long"), ("qty", ""), ("entry", ""), ("exit", ""),
            ("fee", dflt(SET["fee"])), ("risk", ""), ("note", ""))}
        pad = 26
        page_header(self, "Trade journal", "Log closed trades. Stats and the equity curve build themselves.")

        main = tk.Frame(self, bg=C["bg"])
        main.pack(fill="both", expand=True, padx=pad, pady=(14, 16))
        main.columnconfigure(0, weight=2, uniform="j")
        main.columnconfigure(1, weight=3, uniform="j")
        main.rowconfigure(0, weight=1)

        left = panel(main)
        left.grid(row=0, column=0, sticky="nsew", padx=(0, 10))
        bar = tk.Frame(left, bg=C["card"])
        bar.pack(side="bottom", fill="x", padx=18, pady=(0, 14))
        button(bar, "Add trade", C["acc"], "#ffffff", self.add).pack(side="left")
        button(bar, "Reset form", C["card2"], C["mute"], self.reset_form).pack(side="left", padx=8)
        form = tk.Frame(left, bg=C["card"])
        form.pack(fill="x", padx=18, pady=(14, 4))
        form.columnconfigure((0, 1), weight=1, uniform="f")
        Segment(form, SIDE, self.vars["side"]).grid(row=0, column=0, columnspan=2, sticky="ew", pady=(0, 10))
        self.entries = {}
        layout = [("sym", "Symbol", 0, 1, False), ("qty", "Quantity", 1, 1, True),
                  ("entry", "Entry price", 0, 2, True), ("exit", "Exit price", 1, 2, True),
                  ("fee", "Fee % per side", 0, 3, True), ("risk", "Risk amount (for R)", 1, 3, True)]
        for key, label, c, r, mono in layout:
            cell = tk.Frame(form, bg=C["card"])
            cell.grid(row=r, column=c, sticky="ew", padx=(0, 10) if c == 0 else 0, pady=(0, 10))
            tk.Label(cell, text=label, bg=C["card"], fg=C["mute"], font=F(9)).pack(anchor="w", pady=(0, 3))
            e = make_entry(cell, self.vars[key], mono=mono)
            e.pack(fill="x", ipady=6)
            self.entries[key] = e
        cell = tk.Frame(form, bg=C["card"])
        cell.grid(row=4, column=0, columnspan=2, sticky="ew", pady=(0, 10))
        tk.Label(cell, text="Note (optional)", bg=C["card"], fg=C["mute"], font=F(9)).pack(anchor="w", pady=(0, 3))
        ne = make_entry(cell, self.vars["note"], mono=False)
        ne.pack(fill="x", ipady=6)
        ne.bind("<Return>", lambda e: self.add())
        self.entries["note"] = ne
        self.say = note_row(left, 40)

        right = tk.Frame(main, bg=C["bg"])
        right.grid(row=0, column=1, sticky="nsew", padx=(10, 0))
        grid = tk.Frame(right, bg=C["bg"])
        grid.pack(fill="x")
        grid.columnconfigure((0, 1, 2), weight=1, uniform="o")
        self.cards = []
        for i, lab in enumerate(["Trades", "Win rate", "Net P&L", "Profit factor", "Expectancy", "Max drawdown"]):
            card = OutCard(grid, lab, 14, lambda c: self.app.copy_text(c.text, f"Copied {c.cap}"))
            card.grid(row=i // 3, column=i % 3, sticky="ew", padx=4, pady=4)
            self.cards.append(card)
        self.cv = tk.Canvas(right, height=140, bg=C["card"], highlightthickness=1, highlightbackground=C["line"])
        self.cv.pack(fill="x", padx=4, pady=(8, 0))
        self.cv.hv = None
        self.cv.bind("<Configure>", lambda e: self.redraw())
        self.cv.bind("<Motion>", lambda e: hover_chart(self.cv, e.x))
        self.cv.bind("<Leave>", lambda e: self.cv.delete("hv"))

        head = tk.Frame(right, bg=C["bg"])
        head.pack(fill="x", padx=4, pady=(10, 0))
        tk.Label(head, text=self.HEAD, bg=C["bg"], fg=C["mute"], font=FM(9, True)).pack(side="left")
        for text, cmd, col in (("Clear all", self.clear_all, C["neg"]), ("Export CSV", self.export, C["acc2"]),
                               ("Undo", self.undo_delete, C["warn"])):
            lb = tk.Label(head, text=text, bg=C["bg"], fg=col, font=F(9, True), cursor="hand2")
            lb.pack(side="right", padx=(10, 0))
            lb.bind("<Button-1>", lambda e, cmd=cmd: cmd())
        self.lst = tk.Text(right, bg=C["card"], fg=C["text"], relief="flat", bd=0, wrap="none", height=6,
                           highlightthickness=1, highlightbackground=C["line"], padx=10, pady=6,
                           cursor="arrow", state="disabled", font=FM(9))
        self.lst.pack(fill="both", expand=True, padx=4, pady=(4, 0))
        self.lst.tag_configure("win", foreground=C["pos"])
        self.lst.tag_configure("loss", foreground=C["neg"])
        self.lst.tag_configure("flat", foreground=C["mute"])
        self.lst.tag_configure("del", foreground=C["mute"])
        self.lst.tag_configure("hint", foreground=C["mute"], justify="center", spacing1=24, font=F(10))
        self.refresh()

    # ---- state
    def snapshot(self):
        return {k: v.get() for k, v in self.vars.items()}

    def restore(self, d):
        for k, val in d.items():
            if k in self.vars and isinstance(val, str) and (k != "side" or val in SIDE):
                self.vars[k].set(val)

    def retarget(self, key, old, new):
        if key == "fee" and self.vars["fee"].get() == dflt(old):
            self.vars["fee"].set(dflt(new))

    def on_show(self):
        self.entries["sym"].focus_set()

    def clear(self):
        self.reset_form()

    def save(self):
        write_json(CONF / "journal.json", self.trades)

    def reset_form(self):
        for k in ("sym", "qty", "entry", "exit", "risk", "note"):
            self.vars[k].set("")
        self.vars["fee"].set(dflt(SET["fee"]))
        self.vars["side"].set("Long")

    # ---- actions
    def add(self):
        try:
            en, ex, qty = (parse(self.vars[k].get()) for k in ("entry", "exit", "qty"))
            fee = parse(self.vars["fee"].get()) or 0.0
            risk = parse(self.vars["risk"].get())
        except ValueError:
            return self.say("Invalid number in the form.", "warn")
        if en is None or ex is None or qty is None:
            return self.say("Enter entry, exit and quantity.", "warn")
        if en <= 0 or ex <= 0 or qty <= 0 or fee < 0 or (risk is not None and risk <= 0):
            return self.say("Prices, quantity and risk must be positive.", "warn")
        side = self.vars["side"].get()
        pnl, r = trade_result(side, en, ex, qty, fee, risk)
        tid = max((t["id"] for t in self.trades), default=0) + 1
        self.trades.append(dict(id=tid, ts=time.strftime("%Y-%m-%d %H:%M"),
                                sym=(self.vars["sym"].get().strip().upper() or "-")[:12], side=side, entry=en,
                                exit=ex, qty=qty, fee=fee, risk=risk, note=self.vars["note"].get().strip()[:80],
                                pnl=pnl, r=r))
        self.save()
        for k in ("qty", "entry", "exit", "risk", "note"):
            self.vars[k].set("")
        self.say(f"Logged {smoney(pnl)}" + ("" if r is None else f"  ({r:+.2f}R)"), "pos" if pnl >= 0 else "neg", True)
        self.refresh()
        self.entries["entry"].focus_set()

    def delete(self, tid):
        for i, t in enumerate(self.trades):
            if t["id"] == tid:
                self.undo.append(self.trades.pop(i))
                break
        self.save()
        self.say("Trade deleted - press Undo to bring it back.", "warn", True)
        self.refresh()

    def undo_delete(self):
        if not self.undo:
            return
        self.trades.append(self.undo.pop())
        self.trades.sort(key=lambda t: t["id"])
        self.save()
        self.refresh()

    def clear_all(self):
        if self.trades and messagebox.askyesno("Clear journal", f"Delete all {len(self.trades)} trades?"):
            self.undo.extend(reversed(self.trades))
            self.trades = []
            self.save()
            self.refresh()

    def export(self):
        if not self.trades:
            return self.say("Nothing to export yet.", "warn")
        path = filedialog.asksaveasfilename(defaultextension=".csv", initialfile="trader_journal.csv",
                                            filetypes=[("CSV", "*.csv")])
        if not path:
            return
        cols = ["ts", "sym", "side", "entry", "exit", "qty", "fee", "risk", "pnl", "r", "note"]
        try:
            with open(path, "w", newline="", encoding="utf-8") as fh:
                w = csv.writer(fh)
                w.writerow(cols)
                for t in self.trades:
                    w.writerow([t.get(c, "") if t.get(c) is not None else "" for c in cols])
            self.app.toast(f"Exported {len(self.trades)} trades", "pos")
        except OSError as err:
            self.say(f"Could not write file: {err.strerror or err}", "warn")

    # ---- rendering
    def refresh(self):
        st = journal_stats(self.trades)
        self.eq = st["eq"] if st else []
        if not st:
            for c, cap in zip(self.cards, ["Trades", "Win rate", "Net P&L", "Profit factor", "Expectancy",
                                           "Max drawdown"]):
                c.set_label(cap)
                c.set("-")
        else:
            pf = st["pf"]
            c = self.cards
            c[0].set_label(f"Trades - {st['wins']}W {st['losses']}L")
            c[0].set(str(st["n"]), "neu")
            c[1].set(f"{st['wr']:.1f}%", "pos" if st["wr"] >= 50 else "warn")
            c[2].set(smoney(st["net"]), tone(st["net"]))
            c[3].set("inf" if math.isinf(pf) else f"{pf:.2f}", "pos" if pf >= 1.5 else "warn" if pf >= 1 else "neg")
            if st["avg_r"] is not None:
                c[4].set_label("Avg R per trade")
                c[4].set(f"{st['avg_r']:+.2f}R", tone(st["avg_r"]))
            else:
                c[4].set_label("Expectancy / trade")
                c[4].set(smoney(st["exp"]), tone(st["exp"]))
            c[5].set(money(st["mdd"]), "neg" if st["mdd"] > 0 else "neu")
        self.redraw()
        self.render_list()

    def redraw(self):
        self.cv.delete("all")
        self.cv.hv = None
        draw_equity(self.cv, getattr(self, "eq", []))

    def render_list(self):
        h = self.lst
        h.config(state="normal")
        h.delete("1.0", "end")
        if not self.trades:
            h.insert("end", "No trades yet.\nFill the form and press Add trade.", "hint")
        for t in reversed(self.trades[-300:]):
            tag = "win" if t["pnl"] > 0 else "loss" if t["pnl"] < 0 else "flat"
            h.insert("end", _row(t), tag)
            xt = f"x{t['id']}"
            h.insert("end", "✕", ("del", xt))
            h.insert("end", "\n")
            h.tag_bind(xt, "<Button-1>", lambda e, tid=t["id"]: self.delete(tid))
            h.tag_bind(xt, "<Enter>", lambda e: h.config(cursor="hand2"))
            h.tag_bind(xt, "<Leave>", lambda e: h.config(cursor="arrow"))
        h.config(state="disabled")


# ----------------------------------------------------------------- settings page
class SettingsPage(tk.Frame):
    name = "Settings"
    DEFAULTS = [("fee", "Fee % per side"), ("lev", "Leverage (x)"), ("risk", "Risk per trade %"),
                ("mmr", "Maintenance margin %")]
    KEYS_HELP = [("Ctrl + P", "Jump to any tool or action"), ("Ctrl + 1..9, 0", "First ten tools"),
                 ("Ctrl + Tab / PgDn", "Next tool (add Shift / PgUp for previous)"),
                 ("Ctrl + L", "Clear the current tool"), ("Enter", "Move to the next input field"),
                 ("Click a result", "Copy that value"), ("Up / Down", "Recall calculator history"),
                 ("Typing", "10k = 10,000   2.5m = 2,500,000   50% works too")]

    def __init__(self, master, app):
        super().__init__(master, bg=C["bg"])
        self.app = app
        pad = 26
        page_header(self, "Settings", "Look, defaults and shortcuts. Everything is saved automatically.")
        main = tk.Frame(self, bg=C["bg"])
        main.pack(fill="both", expand=True, padx=pad, pady=(14, 16))
        main.columnconfigure((0, 1), weight=1, uniform="s")

        # ---- appearance
        left = panel(main)
        left.grid(row=0, column=0, sticky="new", padx=(0, 10))
        tk.Label(left, text="APPEARANCE", bg=C["card"], fg=C["mute"], font=F(9, True)).pack(
            anchor="w", padx=18, pady=(16, 8))
        for name, th in THEMES.items():
            on = name == C["name"]
            row = tk.Frame(left, bg=C["card2"], highlightthickness=2 if on else 1,
                           highlightbackground=C["acc"] if on else C["line"], cursor="hand2")
            row.pack(fill="x", padx=18, pady=(0, 8))
            sw = tk.Frame(row, bg=C["card2"])
            sw.pack(side="left", padx=12, pady=12)
            for k in ("bg", "card", "acc", "acc2", "pos", "neg"):
                tk.Frame(sw, bg=th[k], width=18, height=18, highlightthickness=1,
                         highlightbackground=C["line"]).pack(side="left", padx=1)
            tk.Label(row, text=name + ("   (active)" if on else ""), bg=C["card2"], fg=C["text"],
                     font=F(11, True)).pack(side="left", padx=6)
            for w in [row, sw] + list(row.winfo_children()) + list(sw.winfo_children()):
                w.bind("<Button-1>", lambda e, n=name: self.app.set_theme(n))
        tk.Frame(left, bg=C["card"], height=8).pack()

        # ---- defaults
        right = panel(main)
        right.grid(row=0, column=1, sticky="new", padx=(10, 0))
        tk.Label(right, text="DEFAULTS FOR NEW CALCULATIONS", bg=C["card"], fg=C["mute"], font=F(9, True)).pack(
            anchor="w", padx=18, pady=(16, 8))
        grid = tk.Frame(right, bg=C["card"])
        grid.pack(fill="x", padx=18)
        grid.columnconfigure((0, 1), weight=1, uniform="d")
        self.vars = {}
        for i, (key, label) in enumerate(self.DEFAULTS):
            cell = tk.Frame(grid, bg=C["card"])
            cell.grid(row=i // 2, column=i % 2, sticky="ew", padx=(0, 10) if i % 2 == 0 else 0, pady=(0, 10))
            tk.Label(cell, text=label, bg=C["card"], fg=C["mute"], font=F(9)).pack(anchor="w", pady=(0, 3))
            var = tk.StringVar(value=dflt(SET[key]))
            make_entry(cell, var).pack(fill="x", ipady=6)
            var.trace_add("write", lambda *_, k=key, v=var: self.changed(k, v))
            self.vars[key] = var
        tk.Label(right, text="Used by Trade P&L, Position Size, Scale Out, Liquidation, Monte Carlo and the "
                             "journal. Inputs you already changed by hand are left alone.",
                 bg=C["card"], fg=C["mute"], font=F(9), justify="left", wraplength=360, anchor="w").pack(
            fill="x", padx=18, pady=(0, 10))
        bar = tk.Frame(right, bg=C["card"])
        bar.pack(fill="x", padx=18, pady=(0, 16))
        button(bar, "Reset all inputs", C["card2"], C["warn"], self.app.reset_all).pack(side="left")

        # ---- shortcuts
        keys = panel(main)
        keys.grid(row=1, column=0, columnspan=2, sticky="ew", pady=(14, 0))
        tk.Label(keys, text="SHORTCUTS & TIPS", bg=C["card"], fg=C["mute"], font=F(9, True)).pack(
            anchor="w", padx=18, pady=(16, 8))
        for k, d in self.KEYS_HELP:
            row = tk.Frame(keys, bg=C["card"])
            row.pack(fill="x", padx=18, pady=2)
            tk.Label(row, text=k, bg=C["card2"], fg=C["acc2"], font=FM(9, True), padx=8, pady=2, width=18,
                     anchor="w").pack(side="left")
            tk.Label(row, text=d, bg=C["card"], fg=C["text"], font=F(10)).pack(side="left", padx=12)
        tk.Label(keys, text=f"Data folder: {CONF}", bg=C["card"], fg=C["mute"], font=FM(8)).pack(
            anchor="w", padx=18, pady=(10, 14))

    def changed(self, key, var):
        try:
            x = parse(var.get())
        except ValueError:
            return
        if x is None or x < 0 or (key == "lev" and x < 1) or (key == "mmr" and x >= 50):
            return
        old, SET[key] = SET[key], x
        if x != old:
            STORE.put("settings", dict(SET))
            self.app.defaults_changed(key, old, x)


# ----------------------------------------------------------------- command palette
class Palette(tk.Toplevel):
    def __init__(self, app, items):
        super().__init__(app, bg=C["line"])
        self.app, self.items, self.shown = app, items, items
        self.title("Jump to")
        self.transient(app)
        self.resizable(False, False)
        w, h = 460, 380
        x = app.winfo_rootx() + max(0, (app.winfo_width() - w) // 2)
        y = app.winfo_rooty() + 90
        self.geometry(f"{w}x{h}+{x}+{y}")
        box = tk.Frame(self, bg=C["card"])
        box.pack(fill="both", expand=True, padx=1, pady=1)
        self.var = tk.StringVar()
        self.entry = tk.Entry(box, textvariable=self.var, bg=C["card2"], fg=C["text"], insertbackground=C["acc2"],
                              relief="flat", font=F(13), highlightthickness=0)
        self.entry.pack(fill="x", padx=14, pady=(14, 8), ipady=8)
        self.lb = tk.Listbox(box, bg=C["card"], fg=C["text"], selectbackground=C["acc"], selectforeground="#ffffff",
                             activestyle="none", relief="flat", highlightthickness=0, bd=0, font=F(11))
        self.lb.pack(fill="both", expand=True, padx=14, pady=(0, 14))
        self.var.trace_add("write", lambda *_: self.filter())
        for seq, fn in (("<Escape>", lambda e: self.destroy()), ("<Return>", self.run), ("<Down>", self.move_down),
                        ("<Up>", self.move_up)):
            self.entry.bind(seq, fn)
        self.lb.bind("<Double-Button-1>", self.run)
        self.lb.bind("<Button-1>", lambda e: after_safe(self, 10, self.run))
        self.filter()
        self.entry.focus_force()

    def filter(self):
        words = self.var.get().lower().split()
        self.shown = [it for it in self.items if all(w in it[0].lower() for w in words)]
        self.lb.delete(0, "end")
        for label, _ in self.shown:
            self.lb.insert("end", "  " + label)
        if self.shown:
            self.lb.selection_set(0)

    def sel(self):
        cur = self.lb.curselection()
        return cur[0] if cur else 0

    def move(self, d):
        if not self.shown:
            return "break"
        i = max(0, min(len(self.shown) - 1, self.sel() + d))
        self.lb.selection_clear(0, "end")
        self.lb.selection_set(i)
        self.lb.see(i)
        return "break"

    def move_down(self, _=None):
        return self.move(1)

    def move_up(self, _=None):
        return self.move(-1)

    def run(self, _=None):
        if not self.shown:
            return "break"
        fn = self.shown[self.sel()][1]
        self.destroy()
        self.app.after(20, fn)
        return "break"


# ----------------------------------------------------------------- app
class App(tk.Tk):
    def __init__(self):
        super().__init__(className="TraderCalc")  # WM_CLASS, used to match the launcher icon
        pick_fonts()
        STORE.root = self
        apply_theme(STORE.get("theme", "Nebula"))
        saved = STORE.get("settings")
        if isinstance(saved, dict):
            for k in SET:
                if isinstance(saved.get(k), (int, float)) and saved[k] >= 0:
                    SET[k] = float(saved[k])
        self.title("Trader Calc")
        icon = Path(__file__).resolve().with_name("trader_calc.png")
        if icon.exists():
            try:
                self._icon = tk.PhotoImage(file=str(icon))  # keep a reference so it isn't garbage collected
                self.iconphoto(True, self._icon)
            except tk.TclError:
                pass
        size = "1200x800"
        m = re.match(r"(\d{3,4})x(\d{3,4})", str(STORE.get("size", "")))
        if m:
            size = f"{max(1040, int(m.group(1)))}x{max(700, int(m.group(2)))}"
        self.geometry(size)
        self.minsize(1040, 700)
        self.cur, self.pages, self._toast_job = None, [], None
        self.build()
        self.bind_all("<Control-p>", lambda e: self.open_palette())
        self.bind_all("<Control-l>", lambda e: self.clear_current())
        self.bind_all("<Control-Tab>", lambda e: self.step(1))
        self.bind_all("<Control-ISO_Left_Tab>", lambda e: self.step(-1))
        self.bind_all("<Control-Next>", lambda e: self.step(1))
        self.bind_all("<Control-Prior>", lambda e: self.step(-1))
        for i in range(10):
            self.bind_all(f"<Control-Key-{(i + 1) % 10}>", lambda e, i=i: self.show(i) if i < len(PAGES) else None)
        if STORE.get("pinned"):
            self.toggle_pin(save=False)
        self.show(int(STORE.get("page", 0) or 0))
        self.protocol("WM_DELETE_WINDOW", self.on_close)

    # ---- layout
    def build(self):
        for w in self.winfo_children():
            w.destroy()
        self.configure(bg=C["bg"])
        self.cur, self.pages = None, [None] * len(PAGES)
        side = tk.Frame(self, bg=C["side"], width=224)
        side.pack(side="left", fill="y")
        side.pack_propagate(False)
        logo = tk.Frame(side, bg=C["side"])
        logo.pack(fill="x", padx=20, pady=(20, 2))
        tk.Label(logo, text="TRADER", bg=C["side"], fg=C["text"], font=F(17, True)).pack(side="left")
        tk.Label(logo, text="CALC", bg=C["side"], fg=C["acc2"], font=F(17, True)).pack(side="left", padx=(5, 0))
        tk.Label(side, text="Numbers for every trade", bg=C["side"], fg=C["mute"], font=F(9)).pack(
            anchor="w", padx=20, pady=(0, 8))

        # footer first, so it always stays visible
        self.pin = tk.Label(side, text="Pin on top: OFF", bg=C["card2"], fg=C["mute"], font=F(10, True),
                            pady=8, cursor="hand2")
        self.pin.pack(side="bottom", fill="x", padx=16, pady=(4, 14))
        self.pin.bind("<Button-1>", lambda e: self.toggle_pin())
        tk.Label(side, text="Ctrl+P  jump to any tool", bg=C["side"], fg=C["mute"], font=F(8)).pack(
            side="bottom", anchor="w", padx=20)

        self.body = tk.Frame(self, bg=C["bg"])
        self.body.pack(side="left", fill="both", expand=True)
        self.navs, last = [], None
        for i, spec in enumerate(PAGES):
            if spec["group"] != last:
                last = spec["group"]
                tk.Label(side, text=last, bg=C["side"], fg=C["mute"], font=F(8, True)).pack(
                    anchor="w", padx=20, pady=(9, 1))
            row = tk.Frame(side, bg=C["side"], cursor="hand2")
            row.pack(fill="x", pady=1)
            bar = tk.Frame(row, width=4, bg=C["side"])
            bar.pack(side="left", fill="y")
            name = tk.Label(row, text=spec["name"], bg=C["side"], fg=C["mute"], font=F(10), anchor="w",
                            padx=12, pady=4)
            name.pack(side="left", fill="x", expand=True)
            key = tk.Label(row, text=str((i + 1) % 10) if i < 10 else "", bg=C["side"], fg=C["line"],
                           font=F(8), padx=12)
            key.pack(side="right")
            for w in (row, name, key):
                w.bind("<Button-1>", lambda e, i=i: self.show(i))
                w.bind("<Enter>", lambda e, i=i: self.paint_nav(hover=i))
                w.bind("<Leave>", lambda e: self.paint_nav())
            self.navs.append((row, bar, name, key))
        self.toast_lbl = tk.Label(self, text="", font=F(10, True), padx=16, pady=9)

    def paint_nav(self, hover=None):
        for i, (row, bar, name, key) in enumerate(self.navs):
            on = i == self.cur
            bg = C["navon"] if on or i == hover else C["side"]
            for w in (row, name, key):
                w.config(bg=bg)
            bar.config(bg=C["acc2"] if on else bg)
            name.config(fg=C["text"] if on or i == hover else C["mute"], font=F(10, on))

    def page(self, i):
        if self.pages[i] is None:
            spec = PAGES[i]
            snap = dict((STORE.get("inputs") or {}).get(spec["name"]) or {})
            kind = spec.get("kind", "form")
            if kind == "calc":
                pg = CalcPage(self.body, self)
            elif kind == "journal":
                pg = JournalPage(self.body, self)
            elif kind == "settings":
                pg = SettingsPage(self.body, self)
            else:
                pg = Page(self.body, spec, self)
            if snap and hasattr(pg, "restore"):
                pg.restore(snap)
            self.pages[i] = pg
        return self.pages[i]

    def show(self, i):
        i = max(0, min(i, len(PAGES) - 1))
        if self.cur is not None and self.pages[self.cur] is not None:
            self.pages[self.cur].pack_forget()
        self.cur = i
        pg = self.page(i)
        pg.pack(fill="both", expand=True)
        self.paint_nav()
        STORE.put("page", i)
        if hasattr(pg, "on_show"):
            pg.on_show()

    def step(self, d):
        self.show(((self.cur or 0) + d) % len(PAGES))
        return "break"

    # ---- actions
    def current(self):
        return self.pages[self.cur] if self.cur is not None else None

    def clear_current(self):
        pg = self.current()
        if pg is not None and hasattr(pg, "clear"):
            pg.clear()

    def copy_current(self):
        pg = self.current()
        if pg is not None and hasattr(pg, "copy"):
            pg.copy()

    def copy_text(self, text, what="Copied"):
        self.clipboard_clear()
        self.clipboard_append(text)
        self.toast(what, "pos")

    def toast(self, text, tn="neu"):
        col = TONE[tn] if tn != "neu" else C["card2"]
        self.toast_lbl.config(text=text, bg=col, fg=C["dark"] if tn != "neu" else C["text"])
        self.toast_lbl.place(relx=1.0, rely=1.0, x=-24, y=-24, anchor="se")
        self.toast_lbl.lift()
        if self._toast_job:
            self.after_cancel(self._toast_job)
        self._toast_job = after_safe(self, 1500, self.toast_lbl.place_forget)

    def toggle_pin(self, save=True):
        on = not self.attributes("-topmost")
        self.attributes("-topmost", on)
        self.pin.config(text=f"Pin on top: {'ON' if on else 'OFF'}", bg=C["acc"] if on else C["card2"],
                        fg="#ffffff" if on else C["mute"])
        if save:
            STORE.put("pinned", bool(on))

    def open_palette(self):
        items = [(f"Go to  -  {s['name']}", lambda i=i: self.show(i)) for i, s in enumerate(PAGES)]
        items += [(f"Theme  -  {t}", lambda t=t: self.set_theme(t)) for t in THEMES]
        items += [("Toggle pin on top", self.toggle_pin), ("Clear current tool", self.clear_current),
                  ("Copy current results", self.copy_current)]
        Palette(self, items)

    def collect(self):
        inputs = STORE.data.setdefault("inputs", {})
        for spec, pg in zip(PAGES, self.pages):
            if pg is not None and hasattr(pg, "snapshot"):
                inputs[spec["name"]] = pg.snapshot()
        STORE.dirty()

    def set_theme(self, name):
        if name == C["name"] or name not in THEMES:
            return
        self.collect()
        cur = self.cur or 0
        apply_theme(name)
        STORE.put("theme", name)
        self.build()
        self.show(cur)

    def defaults_changed(self, key, old, new):
        for pg in self.pages:
            if pg is not None and hasattr(pg, "retarget"):
                pg.retarget(key, old, new)

    def reset_all(self):
        if not messagebox.askyesno("Reset inputs", "Clear the saved inputs of every tool?"):
            return
        STORE.data["inputs"] = {}
        for pg in self.pages:
            if pg is not None and hasattr(pg, "clear") and not isinstance(pg, SettingsPage):
                pg.clear()
        self.toast("All inputs reset", "pos")

    def on_close(self):
        try:
            self.collect()
            STORE.data["size"] = f"{self.winfo_width()}x{self.winfo_height()}"
            STORE.flush()
        finally:
            self.destroy()


if __name__ == "__main__":
    App().mainloop()
