# Shared kit for chapter villages (ch2+): palette-driven background, building primitives,
# stage sheet + S2 preview writers. Buildings: 120x120, ground y=96, light top-left, stage 0 = broken.
import math, os, random, subprocess
from art_lib import R, hexmix, sparkle, star5_pts, leaf, lin, rad, facet_fan
from c_village_ch1 import (tone, base_defs, ground, box, rust, patch, crack, glyph, arc, beacon, rock, BW, BH, LIT, LIT2)

W_ = "#FFFFFF"
INK = "#141833"

def lighten(c, t=.35): return hexmix(c, W_, t)
def darken(c, t=.35): return hexmix(c, INK, t)

def lit_from(mx): return min(2, mx)

def win(p, x, y, w, h, st, mx, r=2, shape="rect"):
    """window: broken at 0, dim before lit_from, warm glow after"""
    lf = lit_from(mx)
    if shape == "round":
        cx, cy, rr = x + w / 2, y + h / 2, w / 2
        if st == 0:
            return f'<circle cx="{cx}" cy="{cy}" r="{rr}" fill="#1E2244"/>' + crack([(cx - rr * .5, cy - rr * .4), (cx, cy + rr * .2), (cx - rr * .1, cy + rr * .8)], "#4A5080", .8)
        if st < lf:
            return f'<circle cx="{cx}" cy="{cy}" r="{rr}" fill="#6A6650"/>'
        return (f'<circle cx="{cx}" cy="{cy}" r="{rr+2.5}" fill="{LIT}" opacity=".55" filter="url(#{p}glow)"/>'
                f'<circle cx="{cx}" cy="{cy}" r="{rr}" fill="url(#{p}lit)"/><circle cx="{cx-rr*.35:.1f}" cy="{cy-rr*.35:.1f}" r="{rr*.3:.1f}" fill="#fff" opacity=".6"/>')
    if st == 0:
        return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="#1E2244"/>'
                f'<path d="M{x+w*.2:.1f},{y+h*.15:.1f} L{x+w*.55:.1f},{y+h*.6:.1f} L{x+w*.4:.1f},{y+h*.95:.1f}" stroke="#4A5080" stroke-width=".8" fill="none"/>')
    if st < lf:
        return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="#5B5A58"/>'
                f'<rect x="{x}" y="{y}" width="{w}" height="{h*.45:.1f}" rx="{r}" fill="#8E8A6A" opacity=".55"/>')
    return (f'<rect x="{x-2}" y="{y-2}" width="{w+4}" height="{h+4}" rx="{r+2}" fill="{LIT}" opacity=".55" filter="url(#{p}glow)"/>'
            f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="url(#{p}lit)"/>'
            f'<rect x="{x+1}" y="{y+1}" width="{w*.35:.1f}" height="{h*.4:.1f}" rx="1" fill="#fff" opacity=".6"/>')

def blk(x, y, w, h, c, st, d=6):
    """extruded box colored from one base color"""
    c = tone(c, st)
    return box(x, y, w, h, lighten(c, .4), c, darken(c, .3), d)

def gable(x0, x1, yb, ypk, c, st, d=6):
    c = tone(c, st); cx = (x0 + x1) / 2
    return (f'<polygon points="{cx},{ypk} {x1},{yb} {x1+d},{yb-d*.6} {cx+d},{ypk-d*.6}" fill="{darken(c, .3)}"/>'
            f'<polygon points="{cx},{ypk} {x0},{yb} {x1},{yb}" fill="{c}"/>'
            f'<polygon points="{cx},{ypk} {x0},{yb} {x0+(x1-x0)*.16:.1f},{yb} {cx},{ypk+(yb-ypk)*.22:.1f}" fill="{lighten(c, .3)}"/>'
            f'<path d="M{x0},{yb} L{x1},{yb}" stroke="{darken(c, .3)}" stroke-width="2" stroke-linecap="round"/>')

def dome(cx, yb, rx, ry, c, st, op=1):
    c = tone(c, st)
    return (f'<path d="M{cx-rx},{yb} A{rx},{ry} 0 0 1 {cx+rx},{yb} Z" fill="{c}" opacity="{op}"/>'
            f'<path d="M{cx-rx*.72:.1f},{yb-ry*.35:.1f} A{rx*.8:.1f},{ry*.8:.1f} 0 0 1 {cx-rx*.1:.1f},{yb-ry*.95:.1f}" stroke="#fff" stroke-width="2" fill="none" opacity=".55" stroke-linecap="round"/>')

def plinth(p, st, x0, x1, c, y=88, h=6):
    c = tone(c, st)
    s = f'<path d="M{x0},{y} L{x0+5},{y-4} L{x1+5},{y-4} L{x1},{y} Z" fill="{lighten(c, .35)}"/>'
    s += f'<rect x="{x0}" y="{y}" width="{x1-x0}" height="{h}" fill="{c}"/><polygon points="{x1},{y} {x1+5},{y-4} {x1+5},{y+h-4} {x1},{y+h}" fill="{darken(c, .3)}"/>'
    return s

def door(x, y, w, h, c, st, arch=True):
    c = tone(c, st)
    top = f"Q{x+w/2},{y-w*.45:.1f} {x+w},{y}" if arch else f"L{x+w},{y}"
    return f'<path d="M{x},{y+h} L{x},{y} {top} L{x+w},{y+h}Z" fill="{c}"/><circle cx="{x+w*.78:.1f}" cy="{y+h*.55:.1f}" r=".9" fill="{tone("#F0B45C", st)}"/>'

def broken(st, cracks=(), rusts=()):
    if st: return ""
    return "".join(crack(c, "#3A3F6A") for c in cracks) + "".join(rust(x, y, r, .7) for x, y, r in rusts)

def patched(st, mx, x, y, w=7, h=6):
    return patch(x, y, w, h) if 0 < st < lit_from(mx) or (st == 1 and mx >= 3) else ""

def finale(p, st, mx, spots=((22, 30, 3.4), (100, 40, 2.8))):
    return "".join(sparkle(x, y, r, .9) for x, y, r in spots) if st == mx else ""

def glowdot(p, x, y, c, r=2, st=1, need=1):
    return beacon(p, x, y, c, r) if st >= need else f'<circle cx="{x}" cy="{y}" r="{r*.8:.1f}" fill="{darken(c, .45)}"/>'

def rubble(st, pts, c="#8A8FB0"):
    if st: return ""
    c = tone(c, 0)
    return "".join(f'<polygon points="{x},{y} {x+s},{y-s*.8:.1f} {x+s*1.8:.1f},{y}" fill="{c}"/><polygon points="{x+s},{y-s*.8:.1f} {x+s*1.8:.1f},{y} {x+s*1.2:.1f},{y}" fill="{darken(c, .3)}"/>' for x, y, s in pts)

def defs_for(p, st, extra=""):
    d = base_defs(p) + lin(p, "lit", [(0, "#FFF6C8"), (.5, LIT), (1, LIT2)], horiz=False)
    return f"<defs>{d}{extra}</defs>"

# ---------------------------------------------------------------- background
TOP = [(18, 206), (40, 166), (110, 148), (200, 140), (290, 146), (352, 164), (374, 204), (350, 246), (270, 266), (190, 272), (110, 268), (44, 250)]

def background(pal, p, far="", under="", on_top="", near="", seed=7, platform=True):
    """pal: sky0, sky1, sky2, neb1, neb2, top0, top1, top2, side0, side1, rim, seam, path"""
    rnd = random.Random(seed)
    d = (f'<linearGradient id="{p}sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{pal["sky0"]}"/><stop offset=".6" stop-color="{pal["sky1"]}"/><stop offset="1" stop-color="{pal["sky2"]}"/></linearGradient>'
         f'<linearGradient id="{p}top" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{pal["top0"]}"/><stop offset=".55" stop-color="{pal["top1"]}"/><stop offset="1" stop-color="{pal["top2"]}"/></linearGradient>'
         f'<linearGradient id="{p}side" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{pal["side0"]}"/><stop offset="1" stop-color="{pal["side1"]}"/></linearGradient>'
         f'<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>'
         f'<filter id="{p}far" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.2"/></filter>'
         f'<filter id="{p}neb" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="22"/></filter>' + pal.get("defs", ""))
    s = f'<defs>{d}</defs><rect width="{BW}" height="{BH}" fill="url(#{p}sky)"/>'
    s += f'<ellipse cx="300" cy="60" rx="110" ry="50" fill="{pal["neb1"]}" opacity=".25" filter="url(#{p}neb)"/><ellipse cx="70" cy="110" rx="90" ry="40" fill="{pal["neb2"]}" opacity=".16" filter="url(#{p}neb)"/>'
    for _ in range(pal.get("stars", 40)):
        x, y, r = rnd.uniform(0, BW), rnd.uniform(0, BH * .7), rnd.choice((.6, .8, 1, 1.3))
        s += f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{r}" fill="#fff" opacity="{rnd.uniform(.3, .85):.2f}"/>'
    s += far
    if platform:
        pts = " ".join(f"{x},{y}" for x, y in TOP)
        side = TOP[7:] + [TOP[0]]
        sp = " ".join(f"{x},{y}" for x, y in side) + " " + " ".join(f"{x},{y+26}" for x, y in reversed(side))
        s += under
        s += f'<polygon points="{sp}" fill="url(#{p}side)"/><polygon points="{pts}" fill="url(#{p}top)"/>'
        s += f'<polyline points="{" ".join(f"{x},{y}" for x, y in TOP[:5])}" stroke="{pal["rim"]}" stroke-width="2" fill="none" stroke-linejoin="round" opacity=".85"/>'
        s += f'<path d="M60,236 Q140,218 196,210 Q260,204 334,222" stroke="{pal["path"]}" stroke-width="9" fill="none" stroke-linecap="round" opacity=".55"/>'
        s += f'<path d="M196,210 L198,176" stroke="{pal["path"]}" stroke-width="8" fill="none" stroke-linecap="round" opacity=".55"/>'
    s += on_top + near
    return s

def floaters(fn, items):
    return "".join(fn(*it) for it in items)

# ---------------------------------------------------------------- chapter assembly
SLOTS = {"back": (198, 184, 142), "left": (96, 204, 124), "right": (302, 208, 124),
         "fl": (58, 252, 112), "fc": (160, 258, 120), "fr": (262, 260, 116)}

class Chapter:
    def __init__(self, n, title, buildings, bg, preview, rows, cost=(8, 18), cores=None):
        # buildings: list of (key, name, maxst, fn, slot); bg: () -> svg string
        self.n, self.title, self.b, self.bg, self.preview, self.rows = n, title, buildings, bg, preview, rows
        self.cost, self.cores = cost, cores if cores is not None else cost[0]

    def body(self, key, st):
        for k, name, mx, fn, slot in self.b:
            if k == key:
                p = f"c{self.n}{k[:4]}{st}_"
                return fn(p, st, mx)
        raise KeyError(key)

    def stage_cost(self, st):
        # cost per build step: chapter range lo→hi, rising with the stage being built
        lo, hi = self.cost
        M = max(b[2] for b in self.b)
        return round(lo + (hi - lo) * (st - 1) / max(1, M - 1))

    def compose(self, stages):
        s = self.bg()
        for k, name, mx, fn, slot in sorted(self.b, key=lambda b: SLOTS[b[4]][1]):
            gx, gy, sz = SLOTS[slot]
            s += (f'<svg x="{gx - sz/2:.1f}" y="{gy - sz*96/120:.1f}" width="{sz}" height="{sz}" viewBox="0 0 120 120" overflow="visible">'
                  f'{self.body(k, stages[k])}</svg>')
        return s

    def write(self):
        out = os.path.join(R, "village", f"ch{self.n}")
        os.makedirs(out, exist_ok=True)
        open(os.path.join(out, "background.svg"), "w").write(
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {BW} {BH}" width="{BW*2}" height="{BH*2}">\n{self.bg()}\n</svg>\n')
        for k, name, mx, fn, slot in self.b:
            for st in range(mx + 1):
                open(os.path.join(out, f"{k}-{st}.svg"), "w").write(
                    f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120" width="240" height="240">\n{self.body(k, st)}\n</svg>\n')
        chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
        pv = os.path.join(R, "previews")
        # stage sheet
        rows = ""
        for k, name, mx, fn, slot in self.b:
            cells = "".join(f'<div class="t"><svg viewBox="0 0 120 120" width="130" height="130">{self.body(k, st)}</svg><div class="n">{st}단계</div></div>' for st in range(mx + 1))
            rows += f'<div class="row"><div class="lab">{name}</div>{cells}</div>'
        css = ("body{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}h3{font-size:14px;margin:4px 0 8px}"
               ".row{display:flex;align-items:center;gap:8px;margin-bottom:6px}.lab{width:120px;font-size:13px;font-weight:700}"
               ".t{background:linear-gradient(160deg,#2A3260,#1C2246);border-radius:14px;text-align:center;padding:2px 2px 6px}.n{font-size:11px;color:#BFD0FF}")
        hp = os.path.join(pv, f"ch{self.n}-buildings.html")
        open(hp, "w").write(f'<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>ch{self.n} buildings</title><style>{css}</style></head><body><h3>챕터 {self.n} {self.title} · 건물 단계</h3>{rows}</body></html>')
        subprocess.run([chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=900,1000", "--screenshot=" + os.path.join(pv, f"ch{self.n}-buildings.png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
        # S2 preview
        import c_ui
        stages = self.preview
        done = sum(stages.values()); total = sum(b[2] for b in self.b)
        rows2 = []
        for k, prog in self.rows:
            mx = next(b[2] for b in self.b if b[0] == k); name = next(b[1] for b in self.b if b[0] == k)
            cur = stages[k]
            cost = self.stage_cost(cur + 1)
            ok = cost <= self.cores
            rows2.append((self.body(k, min(cur + 1, mx)), name, f"{cur}단계 → {cur+1}단계", "건설 가능" if ok else "코어 부족", prog, str(cost), ok))
        avail = sum(1 for r in rows2 if r[6])
        svg = c_ui.doc(f"0 0 {c_ui.W} {c_ui.H}", c_ui.s2(self.title, done, total, str(self.cores), self.compose(stages), rows2, avail), c_ui.W, c_ui.H)
        sp = os.path.join(pv, f"ch{self.n}-village.svg")
        open(sp, "w").write(svg)
        subprocess.run([chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=390,844", "--screenshot=" + os.path.join(pv, f"ch{self.n}-village.png"), "file://" + sp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
        print("wrote ch", self.n, out)
