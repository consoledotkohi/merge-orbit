import os, re, subprocess, math
from art_lib import R, star5_pts, sparkle

UI = os.path.join(R, "ui")
PARTS = os.path.join(UI, "parts")
os.makedirs(PARTS, exist_ok=True)
FONT = "system-ui,-apple-system,'Apple SD Gothic Neo',sans-serif"

def lg(id, stops, x2=0, y2=1):
    st = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
    return f'<linearGradient id="{id}" x1="0" y1="0" x2="{x2}" y2="{y2}">{st}</linearGradient>'

def rg(id, stops, cx=.38, cy=.3, r=.8):
    st = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
    return f'<radialGradient id="{id}" cx="{cx}" cy="{cy}" r="{r}">{st}</radialGradient>'

DEFS = "".join([
    lg("uBg", [(0, "#1B2150"), (.45, "#121638"), (1, "#0B0E26")]),
    lg("uPill", [(0, "#0A0D28"), (1, "#1A2050")]),
    lg("uCard", [(0, "#F6F7FF"), (1, "#DCE1FA")]),
    lg("uCardDaily", [(0, "#FFF9EA"), (1, "#F6E6C2")]),
    lg("uCyan", [(0, "#BFF0FF"), (.5, "#7FCDF5"), (1, "#4F9BD8")]),
    lg("uPink", [(0, "#FFD6EE"), (.5, "#FF9AD5"), (1, "#E070AE")]),
    lg("uGold", [(0, "#FFE9B0"), (.5, "#F7C46A"), (1, "#E0A048")]),
    lg("uMint", [(0, "#D2FFF0"), (.5, "#8FE6C8"), (1, "#5CC3A2")]),
    lg("uGreen", [(0, "#C9FFD9"), (.5, "#6FDB95"), (1, "#3FAE68")]),
    lg("uPurple", [(0, "#DCD2FF"), (.5, "#A994FF"), (1, "#7A5EE6")]),
    lg("uGrey", [(0, "#E3E6F2"), (1, "#A9AFC8")]),
    lg("uCell", [(0, "#2A3262"), (1, "#212850")]),
    lg("uCellScrap", [(0, "#1A1F40"), (1, "#151933")]),
    lg("uPanel", [(0, "#2C3570"), (1, "#1C2250")]),
    lg("uInfo", [(0, "#F6F7FF"), (1, "#DCE1FA")]),
    lg("uXp", [(0, "#BFF0FF"), (1, "#5BB8F0")], 1, 0),
    lg("uProg", [(0, "#FFE9B0"), (1, "#F0B45C")], 1, 0),
    rg("uCoin", [(0, "#FFF6D8"), (.55, "#F7C46A"), (1, "#C9862F")]),
    rg("uDM", [(0, "#F0EAFF"), (.45, "#A994FF"), (1, "#3B2A8F")]),
    rg("uCore", [(0, "#FFFFFF"), (.45, "#8FE3FF"), (1, "#2F7FC6")]),
    rg("uBolt", [(0, "#FFFFFF"), (.5, "#BFF0FF"), (1, "#3F8FD6")]),
    rg("uLv", [(0, "#E3FBFF"), (.5, "#7FCDF5"), (1, "#3F78C7")]),
    '<linearGradient id="uVTop" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#171C46"/><stop offset="1" stop-color="#171C46" stop-opacity="0"/></linearGradient>',
    '<linearGradient id="uVBot" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#10142F" stop-opacity="0"/><stop offset="1" stop-color="#10142F"/></linearGradient>',
    lg("uMetal", [(0, "#F2F5FF"), (.5, "#B9C3E8"), (1, "#6E79AA")]),
    '<filter id="uSoft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.6"/></filter>',
    '<filter id="uGlow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="2.2"/></filter>',
])

def txt(x, y, s, size=14, anchor="middle", fill="#fff", stroke="#141833", sw=3, weight=800):
    st = f' stroke="{stroke}" stroke-width="{sw}" paint-order="stroke" stroke-linejoin="round"' if stroke else ""
    return f'<text x="{x}" y="{y}" font-family="{FONT}" font-size="{size}" font-weight="{weight}" fill="{fill}" text-anchor="{anchor}"{st}>{s}</text>'

def btn(x, y, w, h, r, face, side, depth=4, gloss=True):
    s = f'<rect x="{x}" y="{y+depth}" width="{w}" height="{h}" rx="{r}" fill="#04061A" opacity=".35" filter="url(#uSoft)"/>'
    s += f'<rect x="{x}" y="{y+depth}" width="{w}" height="{h}" rx="{r}" fill="{side}"/>'
    s += f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{face}"/>'
    if gloss:
        s += f'<rect x="{x+3}" y="{y+2}" width="{w-6}" height="{h*.42:.1f}" rx="{max(2, r-2)}" fill="#fff" opacity=".28"/>'
        s += f'<path d="M{x+r},{y+1.2} L{x+w-r},{y+1.2}" stroke="#fff" stroke-width="1.4" opacity=".8" stroke-linecap="round"/>'
    return s

def circ_icon(cx, cy, r, grad, side):
    return (f'<circle cx="{cx}" cy="{cy+2.6}" r="{r}" fill="{side}"/>'
            f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#{grad})"/>'
            f'<ellipse cx="{cx-r*.25:.1f}" cy="{cy-r*.45:.1f}" rx="{r*.5:.1f}" ry="{r*.28:.1f}" fill="#fff" opacity=".55"/>')

# ---------- small icons ----------
def i_bolt(cx, cy, s=1, fill="#FFD98A"):
    pts = [(2,-10),(-6,1),(-0.5,1),(-3,10),(6,-2),(0.5,-2),(3,-10)]
    P = " ".join(f"{cx+x*s:.1f},{cy+y*s:.1f}" for x, y in pts)
    P2 = " ".join(f"{cx+x*s+.8:.1f},{cy+y*s+1.2:.1f}" for x, y in pts)
    return f'<polygon points="{P2}" fill="#B9772F" stroke="#B9772F" stroke-width="1.2" stroke-linejoin="round"/><polygon points="{P}" fill="{fill}" stroke="{fill}" stroke-width="1.2" stroke-linejoin="round"/>'

def i_coin(cx, cy, r):
    return (f'<circle cx="{cx}" cy="{cy+r*.14:.1f}" r="{r}" fill="#A9672A"/><circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#uCoin)"/>'
            f'<circle cx="{cx}" cy="{cy}" r="{r*.72:.1f}" fill="none" stroke="#E0A048" stroke-width="{r*.1:.1f}"/>'
            f'<polygon points="{star5_pts(cx, cy+r*.04, r*.5, r*.22)}" fill="#FFF3D6"/>')

def i_dm(cx, cy, r):
    return (f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#uDM)"/>'
            f'<path d="M{cx-r*.55:.1f},{cy+r*.1:.1f} A{r*.55:.1f},{r*.3:.1f} -20 1 1 {cx+r*.6:.1f},{cy-r*.2:.1f}" stroke="#FF9AD5" stroke-width="{r*.14:.1f}" fill="none" stroke-linecap="round"/>'
            f'<circle cx="{cx}" cy="{cy}" r="{r*.22:.1f}" fill="#fff"/><ellipse cx="{cx-r*.35:.1f}" cy="{cy-r*.45:.1f}" rx="{r*.3:.1f}" ry="{r*.18:.1f}" fill="#fff" opacity=".7"/>')

def i_core(cx, cy, r):
    hexp = " ".join(f"{cx+r*math.cos(math.radians(a)):.1f},{cy+r*1.1*math.sin(math.radians(a)):.1f}" for a in range(-90, 270, 60))
    hexi = " ".join(f"{cx+r*.5*math.cos(math.radians(a)):.1f},{cy-r*.15+r*.55*math.sin(math.radians(a)):.1f}" for a in range(-90, 270, 60))
    return f'<polygon points="{hexp}" fill="url(#uCore)"/><polygon points="{hexi}" fill="#fff" opacity=".6"/>'

def i_check(cx, cy, r):
    return (f'<circle cx="{cx}" cy="{cy+1}" r="{r}" fill="#2F8F55"/><circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#uGreen)"/>'
            f'<path d="M{cx-r*.45:.1f},{cy} L{cx-r*.1:.1f},{cy+r*.38:.1f} L{cx+r*.5:.1f},{cy-r*.35:.1f}" stroke="#fff" stroke-width="{r*.32:.1f}" fill="none" stroke-linecap="round" stroke-linejoin="round"/>')

def i_bag(cx, cy, s=1):
    return (f'<path d="M{cx-9*s},{cy-3*s} L{cx+9*s},{cy-3*s} L{cx+11*s},{cy+11*s} Q{cx},{cy+14*s} {cx-11*s},{cy+11*s}Z" fill="#FFF0FA"/>'
            f'<path d="M{cx-9*s},{cy-3*s} L{cx+9*s},{cy-3*s} L{cx+9.6*s},{cy+1*s} L{cx-9.6*s},{cy+1*s}Z" fill="#FFC2E4"/>'
            f'<path d="M{cx-5*s},{cy-3*s} Q{cx-5*s},{cy-11*s} {cx},{cy-11*s} Q{cx+5*s},{cy-11*s} {cx+5*s},{cy-3*s}" stroke="#FFF0FA" stroke-width="{2.4*s}" fill="none"/>'
            f'<polygon points="{star5_pts(cx, cy+6*s, 3.6*s, 1.6*s)}" fill="#F0B45C"/>')

def i_house(cx, cy, s=1):
    return (f'<rect x="{cx-12*s}" y="{cy-2*s}" width="{24*s}" height="{14*s}" rx="{2*s}" fill="#FFF6EA"/>'
            f'<path d="M{cx-15*s},{cy} Q{cx},{cy-22*s} {cx+15*s},{cy}Z" fill="#8FD3FF"/>'
            f'<path d="M{cx-9*s},{cy-5*s} Q{cx-4*s},{cy-13*s} {cx+2*s},{cy-14*s}" stroke="#fff" stroke-width="{2*s}" fill="none" stroke-linecap="round"/>'
            f'<path d="M{cx-4*s},{cy+12*s} L{cx-4*s},{cy+4*s} A{4*s},{4*s} 0 0 1 {cx+4*s},{cy+4*s} L{cx+4*s},{cy+12*s}Z" fill="#F0B45C"/>'
            f'<rect x="{cx+6*s}" y="{cy-16*s}" width="{2*s}" height="{8*s}" fill="#B9C3E8"/><circle cx="{cx+7*s}" cy="{cy-17*s}" r="{2*s}" fill="#FF9AD5"/>')

def i_locker(cx, cy, s=1):
    return (f'<rect x="{cx-12*s}" y="{cy-14*s}" width="{24*s}" height="{28*s}" rx="{4*s}" fill="#F2FBFF"/>'
            f'<rect x="{cx-12*s}" y="{cy-14*s}" width="{24*s}" height="{4*s}" rx="{2*s}" fill="#fff"/>'
            f'<path d="M{cx-12*s},{cy-1*s} L{cx+12*s},{cy-1*s}" stroke="#7FB6E6" stroke-width="{1.6*s}"/>'
            f'<rect x="{cx-4*s}" y="{cy-8*s}" width="{8*s}" height="{3*s}" rx="{1.5*s}" fill="#7FB6E6"/><rect x="{cx-4*s}" y="{cy+4*s}" width="{8*s}" height="{3*s}" rx="{1.5*s}" fill="#7FB6E6"/>'
            f'<polygon points="{star5_pts(cx+7*s, cy-9*s, 2.6*s, 1.1*s)}" fill="#F0B45C"/>')

def i_broom(cx, cy, s=1):
    return (f'<rect x="{cx-1.6*s}" y="{cy-15*s}" width="{3.2*s}" height="{16*s}" rx="{1.6*s}" fill="#A9765F" transform="rotate(-25 {cx} {cy})"/>'
            f'<path d="M{cx-7*s},{cy} L{cx+7*s},{cy} L{cx+10*s},{cy+13*s} L{cx-10*s},{cy+13*s}Z" fill="#FFE08A" transform="rotate(-25 {cx} {cy})"/>'
            f'<path d="M{cx-7*s},{cy} L{cx+7*s},{cy} L{cx+7.6*s},{cy+3*s} L{cx-7.6*s},{cy+3*s}Z" fill="#F0B45C" transform="rotate(-25 {cx} {cy})"/>'
            f'<path d="M{cx-4*s},{cy+5*s} L{cx-5*s},{cy+12*s} M{cx},{cy+5*s} L{cx},{cy+12*s} M{cx+4*s},{cy+5*s} L{cx+5*s},{cy+12*s}" stroke="#C9A050" stroke-width="{1*s}" transform="rotate(-25 {cx} {cy})"/>'
            + sparkle(cx + 11 * s, cy - 8 * s, 3.4 * s))

def i_merge(cx, cy, s=1):
    cells = "".join(f'<rect x="{cx-11*s+i*8*s:.1f}" y="{cy-11*s+j*8*s:.1f}" width="{6.6*s:.1f}" height="{6.6*s:.1f}" rx="{1.6*s:.1f}" fill="{"#FFF0FA" if (i+j)%2==0 else "#FFC2E4"}"/>' for i in range(3) for j in range(3))
    return cells + f'<polygon points="{star5_pts(cx, cy, 5*s, 2.2*s)}" fill="#F0B45C"/>'

# ---------- top bar cells ----------
def pill(x, y, w, h=34):
    return (f'<rect x="{x}" y="{y+2}" width="{w}" height="{h}" rx="{h/2}" fill="#04061A" opacity=".5"/>'
            f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{h/2}" fill="url(#uPill)" stroke="#3A4488" stroke-width="1.4"/>'
            f'<path d="M{x+h/2},{y+1.6} L{x+w-h/2},{y+1.6}" stroke="#6F7CC8" stroke-width="1" opacity=".7"/>')

def top_level(x, y, lv=12, xp=.72):
    s = pill(x, y, 62)
    s += f'<rect x="{x+30}" y="{y+20}" width="26" height="6" rx="3" fill="#0A0D28"/><rect x="{x+30}" y="{y+20}" width="{26*xp:.1f}" height="6" rx="3" fill="url(#uXp)"/>'
    s += txt(x + 43, y + 16, "LV", 9, fill="#BFD0FF", stroke=None, weight=700)
    s += circ_icon(x + 17, y + 17, 17, "uLv", "#2F5FA8")
    s += txt(x + 17, y + 23, str(lv), 15)
    return s

def toggle(x, y, label, on=True):
    face = "url(#uPink)" if on else "url(#uGrey)"
    side = "#B25C92" if on else "#7A80A0"
    return btn(x, y, 30, 22, 8, face, side, depth=3) + txt(x + 15, y + 16, label, 13, stroke="#7A2F66" if on else "#5A6080", sw=2.6)

def top_energy(x, y, val="86", mult="x2", on=True):
    s = pill(x, y, 104)
    s += txt(x + 52, y + 23, val, 16, stroke=None)
    s += txt(x + 52, y + 32, "0:42", 8, fill="#9FB0E8", stroke=None, weight=600)
    s += circ_icon(x + 17, y + 17, 17, "uBolt", "#2F5FA8") + i_bolt(x + 17, y + 17, 1.15)
    s += toggle(x + 70, y + 5, mult, on)
    return s

def top_credit(x, y, val="1,240"):
    s = pill(x, y, 84)
    s += txt(x + 57, y + 23, val, 14, stroke=None)
    s += i_coin(x + 17, y + 17, 16)
    return s

def top_dm(x, y, val="35"):
    s = pill(x, y, 76)
    s += txt(x + 50, y + 23, val, 15, stroke=None)
    s += i_dm(x + 17, y + 17, 16)
    s += f'<circle cx="{x+68}" cy="{y+17}" r="6" fill="#3FAE68"/>' + txt(x + 68, y + 21, "+", 11, stroke=None)
    return s

def top_shop(x, y, dot=True):
    s = f'<circle cx="{x+17}" cy="{y+19}" r="17" fill="#963F78"/><circle cx="{x+17}" cy="{y+17}" r="17" fill="url(#uPink)"/>'
    s += f'<ellipse cx="{x+12}" cy="{y+8}" rx="8" ry="4" fill="#fff" opacity=".45"/>' + i_bag(x + 17, y + 18, .8)
    if dot:
        s += f'<circle cx="{x+30}" cy="{y+4}" r="4.6" fill="#FF5F7A" stroke="#141833" stroke-width="1.4"/>'
    return s

def top_core(x, y, val="128"):
    s = pill(x, y, 84)
    s += txt(x + 53, y + 23, val, 15, stroke=None)
    s += i_core(x + 17, y + 17, 13)
    return s

# ---------- customers (placeholder faces for order cards) ----------
def face_porong(cx, cy, r):
    return (f'<path d="M{cx-r},{cy+r*.8:.1f} Q{cx-r*1.05:.1f},{cy-r*.9:.1f} {cx},{cy-r*.9:.1f} Q{cx+r*1.05:.1f},{cy-r*.9:.1f} {cx+r},{cy+r*.8:.1f}Z" fill="#7EDBA6"/>'
            f'<path d="M{cx},{cy-r*.9:.1f} Q{cx-r*.1:.1f},{cy-r*1.4:.1f} {cx+r*.25:.1f},{cy-r*1.5:.1f}" stroke="#5FBF92" stroke-width="{r*.12:.1f}" fill="none"/>'
            f'<polygon points="{star5_pts(cx+r*.28, cy-r*1.55, r*.25, r*.11)}" fill="#F0B45C"/>'
            f'<circle cx="{cx}" cy="{cy-r*.05:.1f}" r="{r*.45:.1f}" fill="#fff"/><circle cx="{cx+r*.05:.1f}" cy="{cy:.1f}" r="{r*.26:.1f}" fill="#2A2F5E"/><circle cx="{cx-r*.05:.1f}" cy="{cy-r*.12:.1f}" r="{r*.09:.1f}" fill="#fff"/>'
            f'<path d="M{cx-r*.25:.1f},{cy+r*.55:.1f} Q{cx},{cy+r*.75:.1f} {cx+r*.25:.1f},{cy+r*.55:.1f}" stroke="#2F8F55" stroke-width="{r*.1:.1f}" fill="none" stroke-linecap="round"/>'
            f'<ellipse cx="{cx-r*.5:.1f}" cy="{cy-r*.5:.1f}" rx="{r*.18:.1f}" ry="{r*.1:.1f}" fill="#fff" opacity=".6"/>')

def face_pengla(cx, cy, r):
    return (f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="#DDF4FF" opacity=".55"/><circle cx="{cx}" cy="{cy+r*.08:.1f}" r="{r*.8:.1f}" fill="#3A3F6E"/>'
            f'<ellipse cx="{cx}" cy="{cy+r*.25:.1f}" rx="{r*.55:.1f}" ry="{r*.5:.1f}" fill="#fff"/>'
            f'<circle cx="{cx-r*.25:.1f}" cy="{cy+r*.05:.1f}" r="{r*.1:.1f}" fill="#141833"/><circle cx="{cx+r*.25:.1f}" cy="{cy+r*.05:.1f}" r="{r*.1:.1f}" fill="#141833"/>'
            f'<path d="M{cx-r*.16:.1f},{cy+r*.25:.1f} L{cx+r*.16:.1f},{cy+r*.25:.1f} L{cx},{cy+r*.45:.1f}Z" fill="#F0B45C"/>'
            f'<ellipse cx="{cx-r*.38:.1f}" cy="{cy-r*.55:.1f}" rx="{r*.3:.1f}" ry="{r*.16:.1f}" fill="#fff" opacity=".8"/>'
            f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="#B9C3E8" stroke-width="{r*.12:.1f}"/>')

def face_tinker(cx, cy, r):
    return (f'<ellipse cx="{cx}" cy="{cy+r*.1:.1f}" rx="{r*.85:.1f}" ry="{r*.75:.1f}" fill="url(#uMetal)"/>'
            f'<rect x="{cx-r*.55:.1f}" y="{cy-r*.85:.1f}" width="{r*1.1:.1f}" height="{r*.3:.1f}" rx="{r*.12:.1f}" fill="#F0B45C"/>'
            f'<rect x="{cx-r*.05:.1f}" y="{cy-r*1.4:.1f}" width="{r*.1:.1f}" height="{r*.55:.1f}" fill="#8E99C9"/>'
            f'<rect x="{cx+r*.05:.1f}" y="{cy-r*1.5:.1f}" width="{r*.5:.1f}" height="{r*.28:.1f}" rx="{r*.06:.1f}" fill="#FFF3D6"/>'
            f'<rect x="{cx-r*.55:.1f}" y="{cy-r*.25:.1f}" width="{r*1.1:.1f}" height="{r*.55:.1f}" rx="{r*.2:.1f}" fill="#141833"/>'
            f'<circle cx="{cx-r*.25:.1f}" cy="{cy+r*.02:.1f}" r="{r*.1:.1f}" fill="#8FD3FF"/><circle cx="{cx+r*.25:.1f}" cy="{cy+r*.02:.1f}" r="{r*.1:.1f}" fill="#8FD3FF"/>'
            f'<path d="M{cx+r*.85:.1f},{cy:.1f} Q{cx+r*1.25:.1f},{cy-r*.1:.1f} {cx+r*1.2:.1f},{cy-r*.45:.1f}" stroke="#B9C3E8" stroke-width="{r*.16:.1f}" fill="none" stroke-linecap="round"/>')

# ---------- item embedding ----------
_cache = {}
# per-tier crop so every item fills ~90% of its cell (tier art is drawn smaller for low tiers)
FIT = {1: (62, 78), 2: (68, 76), 3: (76, 73), 4: (86, 66), 5: (94, 62), 6: (102, 61), 7: (108, 60), 8: (116, 56)}
STAR = {1: 1, 2: 3, 3: 5, 4: 6, 5: 8}
def icon(path, x, y, size, fit=True):
    if path not in _cache:
        src = open(os.path.join(R, "items", path + ".svg")).read()
        _cache[path] = re.sub(r'^<svg[^>]*>|</svg>\s*$', '', src.strip())
    vb = "0 0 120 120"
    if fit:
        chain, fn = path.split("/")
        if chain == "generators":
            w, cy = (92, 64) if fn.startswith("base-") else (104, 62)
        else:
            t = int(fn[:2])
            t = STAR.get(t, t) if chain == "starlight" else t
            w, cy = FIT[t]
        vb = f"{60-w/2:.1f} {cy-w/2:.1f} {w} {w}"
    return f'<svg x="{x:.1f}" y="{y:.1f}" width="{size:.1f}" height="{size:.1f}" viewBox="{vb}">{_cache[path]}</svg>'

# ---------- order cards ----------
def order_card(x, y, w, h, kind, face, items, reward):
    if kind == "daily":
        bg, side, border, bw = "url(#uCardDaily)", "#C9A050", "url(#uGold)", 3
    elif kind == "done":
        bg, side, border, bw = "url(#uCard)", "#3FAE68", "#5FD08A", 3
    else:
        bg, side, border, bw = "url(#uCard)", "#8E99C9", "#FFFFFF", 1.2
    s = f'<rect x="{x}" y="{y+4}" width="{w}" height="{h}" rx="12" fill="{side}"/>'
    if kind == "done":
        s += f'<rect x="{x-3}" y="{y-3}" width="{w+6}" height="{h+10}" rx="14" fill="#5FD08A" opacity=".45" filter="url(#uGlow)"/>'
    s += f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="12" fill="{bg}" stroke="{border}" stroke-width="{bw}"/>'
    if kind == "daily":
        s += f'<path d="M{x+w-40},{y} L{x+w-12},{y} Q{x+w},{y} {x+w},{y+12} L{x+w},{y+26} Z" fill="#F0B45C"/>'
        s += txt(x + w - 13, y + 12, "일일", 9, stroke="#A9672A", sw=2)
    # face
    s += f'<circle cx="{x+20}" cy="{y+22}" r="17" fill="#2A3262"/><circle cx="{x+20}" cy="{y+22}" r="15" fill="#3A4488"/>'
    s += face(x + 20, y + 24, 12)
    # items
    n = len(items)
    isz = 38
    ix0 = x + 40 + (w - 44 - n * isz) / 2
    for i, (path, have) in enumerate(items):
        ix = ix0 + i * isz
        s += f'<rect x="{ix+2:.1f}" y="{y+6}" width="{isz-4}" height="{isz-2}" rx="8" fill="#C9D1F2" opacity=".55"/>'
        s += icon(path, ix - 2, y + 2, isz + 4)
        if have:
            s += i_check(ix + isz - 6, y + isz - 2, 6)
    # rewards / done button
    ry = y + h - 22
    if kind == "done":
        s += btn(x + 10, ry - 2, w - 20, 20, 9, "url(#uGreen)", "#2F8F55", depth=3) + txt(x + w / 2, ry + 12.5, "완료", 12, stroke="#2F7A4A", sw=2.6)
    else:
        s += f'<rect x="{x+6}" y="{ry-2}" width="{w-12}" height="20" rx="10" fill="#C9D1F2" opacity=".6"/>'
        cx = x + 16
        for kind_r, val in reward:
            if kind_r == "coin":
                s += i_coin(cx, ry + 8, 7)
            elif kind_r == "core":
                s += i_core(cx, ry + 8, 6.4)
            elif kind_r == "dm":
                s += i_dm(cx, ry + 8, 7)
            s += txt(cx + 10, ry + 12.5, val, 11, anchor="start", fill="#2A2F5E", stroke=None)
            cx += 44 if len(val) > 2 else 36
    return s

# ---------- board cells ----------
def cell(x, y, c, state="empty"):
    if state == "scrap":
        s = f'<rect x="{x}" y="{y}" width="{c}" height="{c}" rx="7" fill="url(#uCellScrap)"/>'
        # scrap heap: rusty plates, gear, bolt
        k = c / 50
        g = f'<g transform="translate({x} {y}) scale({k})">'
        g += '<ellipse cx="25" cy="41" rx="18" ry="3.4" fill="#04061A" opacity=".5"/>'
        g += '<path d="M9,40 Q10,30 18,27 L30,25 Q40,27 42,40Z" fill="#5E6488"/>'
        g += '<polygon points="12,34 24,22 30,30 18,40" fill="#8A90B0"/><polygon points="12,34 24,22 25,24 14,35" fill="#B5BAD2"/>'
        g += '<polygon points="26,30 40,24 42,36 30,40" fill="#6E7496"/><path d="M27,31 L40,25.6" stroke="#9DA3C2" stroke-width="1"/>'
        g += '<circle cx="33" cy="20" r="6" fill="#9A7458"/><circle cx="33" cy="20" r="2.2" fill="#1A1F40"/>'
        g += ''.join(f'<rect x="31.6" y="12.4" width="2.8" height="3" fill="#9A7458" transform="rotate({a} 33 20)"/>' for a in range(0, 360, 60))
        g += '<path d="M14,26 L20,18" stroke="#B9C3E8" stroke-width="2.4" stroke-linecap="round"/><circle cx="21" cy="17" r="2" fill="#8E99C9"/>'
        g += '<circle cx="20" cy="36" r="2" fill="#C98A5A" opacity=".8"/><circle cx="36" cy="34" r="1.6" fill="#C98A5A" opacity=".8"/>'
        return s + g + '</g>'
    s = f'<rect x="{x}" y="{y}" width="{c}" height="{c}" rx="7" fill="url(#uCell)"/>'
    s += f'<path d="M{x+6},{y+1.2} L{x+c-6},{y+1.2}" stroke="#4A5596" stroke-width="1" opacity=".8"/>'
    if state == "selected":
        s += f'<rect x="{x-1}" y="{y-1}" width="{c+2}" height="{c+2}" rx="8" fill="none" stroke="#8FD3FF" stroke-width="5" opacity=".5" filter="url(#uSoft)"/>'
        s += f'<rect x="{x+1}" y="{y+1}" width="{c-2}" height="{c-2}" rx="7" fill="#8FD3FF" opacity=".12" stroke="#BFF0FF" stroke-width="2.4"/>'
    if state == "hint":
        s += f'<rect x="{x+1.2}" y="{y+1.2}" width="{c-2.4}" height="{c-2.4}" rx="6.5" fill="none" stroke="#FFE08A" stroke-width="1.8" opacity=".85" stroke-dasharray="7 4"/>'
        s += sparkle(x + c - 7, y + 7, 3.4, .9, "#FFF3D6")
    return s

def badge_charge(x, y, n):
    return f'<circle cx="{x}" cy="{y}" r="8" fill="#3F78C7" stroke="#fff" stroke-width="1.6"/>' + txt(x, y + 4, str(n), 10, stroke=None)

def badge_timer(x, y, w, t):
    return f'<rect x="{x}" y="{y}" width="{w}" height="13" rx="6.5" fill="#141833" opacity=".85"/>' + txt(x + w / 2, y + 10, t, 9, fill="#BFF0FF", stroke=None)

def badge_bolt(x, y):
    return f'<circle cx="{x}" cy="{y}" r="7.5" fill="#E070AE" stroke="#fff" stroke-width="1.4"/>' + i_bolt(x, y, .6, "#FFF3D6")

# ---------- big bottom buttons ----------
def btn_storage(x, y, used="5", cap="8"):
    s = btn(x, y, 68, 68, 16, "url(#uCyan)", "#2F6FB0", depth=5)
    s += i_locker(x + 34, y + 28, 1)
    s += f'<rect x="{x+12}" y="{y+48}" width="44" height="16" rx="8" fill="#141833" opacity=".55"/>' + txt(x + 34, y + 61, f"{used}/{cap}", 12, stroke=None)
    return s

def btn_village(x, y, badge="2"):
    s = btn(x, y, 68, 68, 16, "url(#uGold)", "#B9772F", depth=5)
    s += i_house(x + 34, y + 36, 1.3)
    if badge:
        s += f'<circle cx="{x+62}" cy="{y+5}" r="10" fill="#FF5F7A" stroke="#fff" stroke-width="2"/>' + txt(x + 62, y + 10, badge, 12, stroke=None)
    return s

def btn_merge(x, y):
    s = btn(x, y, 68, 68, 16, "url(#uPink)", "#B25C92", depth=5)
    return s + i_merge(x + 34, y + 34, 1.35)

def btn_tidy(x, y):
    s = btn(x, y, 52, 52, 13, "url(#uMint)", "#3E9C80", depth=4)
    s += i_broom(x + 24, y + 20, .95)
    s += txt(x + 26, y + 47, "정리", 11, stroke="#2F7A64", sw=2.6)
    return s

def info_bar(x, y, w, h, content):
    s = f'<rect x="{x}" y="{y+4}" width="{w}" height="{h}" rx="14" fill="#8E99C9"/>'
    s += f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="14" fill="url(#uInfo)" stroke="#fff" stroke-width="1.2"/>'
    return s + content

def btn_build(x, y, w, cost, ok=True):
    face, side = ("url(#uGreen)", "#2F8F55") if ok else ("url(#uGrey)", "#7A80A0")
    s = btn(x, y, w, 30, 11, face, side, depth=4)
    s += i_core(x + 18, y + 15, 7.5) + txt(x + 30, y + 20, cost, 13, anchor="start", stroke="#2F7A4A" if ok else "#5A6080", sw=2.6)
    return s

# ---------- background ----------
def space_bg(W, H, seed=3):
    import random
    rnd = random.Random(seed)
    s = f'<rect width="{W}" height="{H}" fill="url(#uBg)"/>'
    s += f'<circle cx="{W*.85:.0f}" cy="{H*.07:.0f}" r="60" fill="#8A6CFF" opacity=".12" filter="url(#uGlow)"/>'
    s += f'<circle cx="{W*.1:.0f}" cy="{H*.2:.0f}" r="80" fill="#8FD3FF" opacity=".06" filter="url(#uGlow)"/>'
    for _ in range(70):
        x, y, r = rnd.uniform(0, W), rnd.uniform(0, H), rnd.choice((.6, .8, 1, 1.3))
        s += f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{r}" fill="#fff" opacity="{rnd.uniform(.25, .8):.2f}"/>'
    return s

def status_bar(W):
    return (txt(34, 32, "9:41", 15, fill="#fff", stroke=None, weight=700) +
            f'<rect x="{W-74}" y="22" width="22" height="11" rx="3" fill="none" stroke="#fff" stroke-width="1.2" opacity=".8"/><rect x="{W-72}" y="24" width="16" height="7" rx="1.5" fill="#fff"/>'
            f'<rect x="{W/2-62}" y="11" width="124" height="34" rx="17" fill="#000"/>')

# ================= S1 =================
W, H = 390, 844
c, gap, pad = 50.4, 2.5, 4
bw = 7 * c + 6 * gap + 2 * pad
bx = (W - bw) / 2
by = 216
bh = 9 * c + 8 * gap + 2 * pad

BOARD = [
    ["G:supply-crate-lv2:3", "G:bonus-capsule-m:t01:20", "miner/05-gear", "miner/05-gear", "H:hydrofarm/04-star-tomato", "#", "#"],
    ["G:starlight-lens:5", "miner/03-metal-plate", "miner/03-metal-plate", "hydrofarm/02-sprout", "H:comet-tank/03-water-bottle", "#", "#"],
    ["miner/01-stone-chip", "miner/02-iron-ore", ".", "hydrofarm/01-seed", "comet-tank/02-water-drop", "comet-tank/02-water-drop", "#"],
    ["spore-farm/02-tiny-mushroom", ".", "plasma/03-battery", "plasma/03-battery", ".", "relic/01-dust-clump", "#"],
    ["cargo-dock/02-small-box", "cargo-dock/02-small-box", ".", "S:hydrofarm/04-star-tomato", "comet-tank/01-ice-chip", ".", "."],
    ["spore-farm/03-spotted-mushroom", ".", "starlight/01-starlight-dust", ".", "miner/04-bolt", "relic/03-ancient-coin", "."],
    ["B:plasma", "plasma/01-spark", "plasma/02-wire", ".", "cargo-dock/01-wrapping-paper", ".", "#"],
    ["B:hydrofarm", ".", ".", "comet-tank/04-comet-juice", ".", "#", "#"],
    ["B:miner", "B:comet-tank", ".", "relic/02-broken-pottery", ".", "#", "#"],
]

def board():
    s = f'<rect x="{bx}" y="{by+5}" width="{bw}" height="{bh}" rx="14" fill="#0A0D24"/>'
    s += f'<rect x="{bx}" y="{by}" width="{bw}" height="{bh}" rx="14" fill="url(#uPanel)" stroke="#4A5596" stroke-width="1.4"/>'
    for r, row in enumerate(BOARD):
        for col, v in enumerate(row):
            x = bx + pad + col * (c + gap)
            y = by + pad + r * (c + gap)
            state = "scrap" if v == "#" else "selected" if v.startswith("S:") else "hint" if v.startswith("H:") else "empty"
            s += cell(x, y, c, state)
            if v in ("#", "."):
                continue
            isz = c * 1.0
            ox = x + (c - isz) / 2
            oy = y + (c - isz) / 2 - 1
            if v.startswith("B:"):
                s += icon("generators/base-" + v[2:], ox, oy, isz)
                s += badge_bolt(x + c - 8, y + c - 8)
                continue
            if v.startswith("G:"):
                parts = v.split(":")
                s += icon("generators/" + parts[1], ox, oy, isz)
                if parts[2].startswith("t"):
                    s += badge_timer(x + 6, y + c - 15, c - 12, parts[2][1:] + ":" + parts[3])
                else:
                    s += badge_charge(x + c - 8, y + 8, parts[2])
            else:
                s += icon(v.split(":")[-1], ox, oy, isz)
    return s

def s1():
    s = space_bg(W, H) + status_bar(W)
    y0 = 56
    s += top_level(6, y0) + top_energy(72, y0) + top_credit(180, y0) + top_dm(268, y0) + top_shop(348, y0)
    cw, oy = (W - 12 - 8) / 3, 98
    s += order_card(6, oy, cw, 106, "normal", face_porong, [("hydrofarm/04-star-tomato", True), ("comet-tank/03-water-bottle", False)], [("coin", "+40"), ("core", "+2")])
    s += order_card(6 + cw + 4, oy, cw, 106, "done", face_pengla, [("miner/05-gear", True), ("plasma/03-battery", True)], [])
    s += order_card(6 + 2 * (cw + 4), oy, cw, 106, "daily", face_tinker, [("cargo-dock/02-small-box", True), ("relic/03-ancient-coin", True)], [("coin", "+80"), ("dm", "+1")])
    s += board()
    yb = by + bh + 12
    s += btn_storage(6, yb)
    info = (icon("hydrofarm/04-star-tomato", 84, yb + 4, 46) +
            txt(132, yb + 22, "별 토마토", 14, anchor="start", fill="#2A2F5E", stroke=None) +
            f'<rect x="200" y="{yb+10}" width="40" height="16" rx="8" fill="#FF9AD5"/>' + txt(220, yb + 22, "4단계", 10, stroke=None) +
            txt(132, yb + 42, "합치면 →", 11, anchor="start", fill="#5A6090", stroke=None, weight=600) +
            icon("hydrofarm/05-moonlight-berry", 180, yb + 26, 26) + txt(206, yb + 42, "달빛 베리", 11, anchor="start", fill="#5A6090", stroke=None, weight=700))
    s += info_bar(80, yb + 2, 230, 62, info)
    s += btn_tidy(252, yb + 7)
    s += btn_village(316, yb)
    s += f'<rect x="{W/2-67}" y="{H-13}" width="134" height="5" rx="2.5" fill="#fff" opacity=".85"/>'
    return s

# ================= S2 =================
def building(x, y, s, kind, ok=True):
    op = "1" if ok else ".38"
    g = f'<g transform="translate({x} {y}) scale({s})" opacity="{op}">'
    g += '<ellipse cx="0" cy="2" rx="22" ry="5" fill="#04061A" opacity=".45"/>'
    if kind == "dome":
        g += '<rect x="-16" y="-14" width="32" height="16" rx="3" fill="#FFF6EA"/><path d="M-20,-12 Q0,-40 20,-12Z" fill="url(#uCyan)"/><path d="M-12,-18 Q-6,-28 2,-30" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round"/><path d="M-4,2 L-4,-6 A4,4 0 0 1 4,-6 L4,2Z" fill="#F0B45C"/><circle cx="11" cy="-6" r="3" fill="#FFE08A"/>'
    elif kind == "green":
        g += '<path d="M-20,2 L-20,-12 Q0,-30 20,-12 L20,2Z" fill="#BFF0E0" opacity=".85"/><path d="M-20,-12 Q0,-30 20,-12 M-10,-22 L-10,2 M0,-25 L0,2 M10,-22 L10,2" stroke="#fff" stroke-width="1.4" fill="none"/><circle cx="-6" cy="-6" r="4" fill="#7EDBA6"/><circle cx="7" cy="-8" r="5" fill="#5FBF92"/><circle cx="6" cy="-10" r="1.6" fill="#FF8FA8"/>'
    elif kind == "tower":
        g += '<path d="M-8,2 L-5,-40 L5,-40 L8,2Z" fill="#FFF6EA"/><path d="M-7,-10 L7,-10 L7.4,-4 L-7.4,-4Z M-6,-26 L6,-26 L6.3,-20 L-6.3,-20Z" fill="#FF9AD5"/><rect x="-7" y="-50" width="14" height="10" rx="3" fill="#FFE08A"/><path d="M-9,-50 Q0,-60 9,-50Z" fill="#8A6CFF"/><circle cx="0" cy="-45" r="6" fill="#FFE08A" opacity=".6" filter="url(#uGlow)"/>'
    elif kind == "dock":
        g += '<rect x="-22" y="-14" width="44" height="16" rx="3" fill="#B9C3E8"/><rect x="-22" y="-14" width="44" height="4" rx="2" fill="#F2F5FF"/><rect x="-16" y="-8" width="12" height="10" fill="#6E79AA"/><rect x="2" y="-10" width="9" height="7" rx="2" fill="#F0B45C"/><rect x="12" y="-12" width="7" height="9" rx="2" fill="#8FD3FF"/>'
    elif kind == "gate":
        g += '<rect x="-20" y="-4" width="40" height="6" rx="3" fill="#8E99C9"/><circle cx="0" cy="-20" r="17" fill="none" stroke="#B9C3E8" stroke-width="6"/><circle cx="0" cy="-20" r="17" fill="none" stroke="#F2F5FF" stroke-width="2" transform="translate(-1 -1)"/><circle cx="0" cy="-20" r="11" fill="#8FD3FF" opacity=".45"/><circle cx="0" cy="-37" r="3" fill="#F0B45C"/><circle cx="-17" cy="-20" r="2.4" fill="#FF9AD5"/><circle cx="17" cy="-20" r="2.4" fill="#FF9AD5"/>'
    elif kind == "storage":
        g += '<rect x="-20" y="-16" width="40" height="18" rx="3" fill="#C9D1F2"/><path d="M-22,-16 L0,-26 L22,-16Z" fill="#8E99C9"/><rect x="-14" y="-10" width="12" height="12" fill="#6E79AA"/><path d="M-14,-6 L-2,-6 M-14,-2 L-2,-2" stroke="#B9C3E8" stroke-width="1"/><rect x="2" y="-8" width="8" height="7" rx="1.5" fill="#F0B45C"/><rect x="10" y="-6" width="7" height="8" rx="1.5" fill="#8FD3FF"/>'
    elif kind == "lounge":
        g += '<rect x="-18" y="-14" width="36" height="16" rx="4" fill="#FFF6EA"/><path d="M-22,-14 L22,-14 L18,-22 L-18,-22Z" fill="#FF9AD5"/><path d="M-22,-14 Q-17,-10 -11,-14 Q-6,-10 0,-14 Q6,-10 11,-14 Q17,-10 22,-14" fill="#FFC2E4"/><rect x="-12" y="-9" width="9" height="8" rx="2" fill="#8FD3FF"/><rect x="3" y="-9" width="9" height="11" rx="2" fill="#F0B45C"/><circle cx="0" cy="-26" r="3" fill="#FFE08A"/>'
    elif kind == "control":
        g += '<rect x="-10" y="-22" width="20" height="24" rx="3" fill="#9FE3D0"/><rect x="-14" y="-32" width="28" height="12" rx="5" fill="#C9F5E8"/><rect x="-10" y="-29" width="20" height="6" rx="2" fill="#141833"/><rect x="-7" y="-27.4" width="3" height="2.4" fill="#8FD3FF"/><rect x="3" y="-27.4" width="3" height="2.4" fill="#8FD3FF"/><path d="M8,-32 L14,-42" stroke="#B9C3E8" stroke-width="2"/><path d="M10,-46 A7,7 0 0 1 20,-38Z" fill="#E6EEFF"/><circle cx="-6" cy="-8" r="2.2" fill="#C98A5A" opacity=".8"/>'
    elif kind == "attic":
        g += '<rect x="-14" y="-16" width="28" height="18" rx="2" fill="#F3E6D6"/><path d="M-18,-15 L0,-32 L18,-15Z" fill="#8A6CFF"/><path d="M-18,-15 L0,-32 L2,-30 L-15,-14Z" fill="#A994FF"/><circle cx="0" cy="-20" r="4" fill="#FFE08A"/><path d="M0,-24 L0,-16 M-4,-20 L4,-20" stroke="#C98538" stroke-width="1"/><path d="M-4,2 L-4,-6 A4,4 0 0 1 4,-6 L4,2Z" fill="#A9765F"/><rect x="8" y="-34" width="4" height="8" fill="#B9A08A"/>'
    elif kind == "broken":
        g += '<path d="M-16,2 L-16,-12 L-6,-18 L0,-10 L8,-20 L16,-12 L16,2Z" fill="#6E7496"/><path d="M-10,-4 L-2,-8 M4,-6 L10,-2" stroke="#9DA3C2" stroke-width="1.6"/><circle cx="-8" cy="-2" r="2" fill="#C98A5A"/>'
    return g + '</g>'

def vthumb(x, y, sz, k, ok):
    from c_village_ch1 import building_body
    tgt = {"greenhouse": 3, "lounge": 1, "control": 1}[k]
    op = "1" if ok else ".45"
    return f'<svg x="{x-4}" y="{y-8}" width="{sz+8}" height="{sz+8}" viewBox="14 14 92 92" opacity="{op}">{building_body(k, tgt)}</svg>'

def bthumb(x, y, sz, body, ok):
    # body = a 120x120 building body (defs included)
    op = "1" if ok else ".45"
    return f'<svg x="{x-4}" y="{y-8}" width="{sz+8}" height="{sz+8}" viewBox="14 14 92 92" opacity="{op}">{body}</svg>'

def s2(title="오빗 7호", done=6, total=15, cores="6", village=None, rows=None, avail=1):
    s = space_bg(W, H, 9) + status_bar(W)
    y0 = 56
    # long chapter names: smaller font and the progress bar moves right (stays clear of the core pill)
    fs = 15 if sum(15 if ord(ch) > 0x1100 else 4.5 for ch in title) <= 72 else 13
    est = sum(fs if ord(ch) > 0x1100 else fs * .3 for ch in title)
    bx = max(124, round(48 + est + 6)); bw = min(46, 170 - bx)
    s += pill(6, y0, 196) + txt(48, y0 + 23, title, fs, anchor="start", stroke=None)
    s += circ_icon(23, y0 + 17, 17, "uPurple", "#5E44C2") + f'<circle cx="23" cy="{y0+17}" r="8" fill="#FFE08A"/><ellipse cx="23" cy="{y0+17}" rx="13" ry="4" fill="none" stroke="#fff" stroke-width="1.6" transform="rotate(-20 23 {y0+17})"/>'
    s += f'<rect x="{bx}" y="{y0+12}" width="{bw}" height="10" rx="5" fill="#0A0D28"/><rect x="{bx}" y="{y0+12}" width="{bw*done/total:.1f}" height="10" rx="5" fill="url(#uProg)"/>' + txt(bx + bw + 16, y0 + 22, f"{done}/{total}", 11, stroke=None)
    s += top_core(208, y0, cores) + top_shop(348, y0, dot=False)
    # village view (chapter 1 background + buildings at current stages)
    from c_village_ch1 import compose, PREVIEW_STAGES, BW, BH
    vy = 116
    s += f'<svg x="0" y="{vy}" width="{BW}" height="{BH}" viewBox="0 0 {BW} {BH}">' + (village if village is not None else compose(PREVIEW_STAGES)) + '</svg>'
    s += f'<rect x="0" y="{vy}" width="{W}" height="44" fill="url(#uVTop)"/><rect x="0" y="{vy+BH-30}" width="{W}" height="30" fill="url(#uVBot)"/>'
    # build list panel
    ly = 440
    s += f'<rect x="6" y="{ly+5}" width="{W-12}" height="244" rx="18" fill="#0A0D24"/>'
    s += f'<rect x="6" y="{ly}" width="{W-12}" height="244" rx="18" fill="url(#uPanel)" stroke="#4A5596" stroke-width="1.4"/>'
    s += txt(20, ly + 24, "건설", 15, anchor="start", stroke=None) + txt(64, ly + 24, f"지금 지을 수 있는 것 {avail}", 11, anchor="start", fill="#9FB0E8", stroke=None, weight=600)
    rows = rows or [("greenhouse", "온실", "2단계 → 3단계", "하이드로팜 해금", .7, "6", True),
            ("lounge", "손님 라운지", "0단계 → 1단계", "종족 호감도 해금", .4, "7", False),
            ("control", "비보의 관제실", "0단계 → 1단계", "일일 주문 해금", .15, "7", False)]
    for i, (k, name, stage, unlock, prog, cost, ok) in enumerate(rows):
        ry = ly + 36 + i * 68
        s += f'<rect x="14" y="{ry+3}" width="{W-28}" height="60" rx="12" fill="#8E99C9"/>'
        s += f'<rect x="14" y="{ry}" width="{W-28}" height="60" rx="12" fill="url(#uCard)"/>'
        s += f'<rect x="20" y="{ry+6}" width="48" height="48" rx="10" fill="#2A3262"/>' + (vthumb(20, ry + 6, 48, k, ok) if k in ("greenhouse", "lounge", "control") else bthumb(20, ry + 6, 48, k, ok))
        s += txt(76, ry + 21, name, 13, anchor="start", fill="#2A2F5E", stroke=None)
        s += txt(76, ry + 36, f"{stage} · {unlock}", 10, anchor="start", fill="#5A6090", stroke=None, weight=600)
        s += f'<rect x="76" y="{ry+43}" width="170" height="8" rx="4" fill="#C9D1F2"/><rect x="76" y="{ry+43}" width="{170*prog:.1f}" height="8" rx="4" fill="url(#uProg)"/>'
        s += btn_build(W - 106, ry + 13, 84, cost, ok)
    s += btn_merge(316, round(by + bh + 12))
    s += btn_storage(6, 770).replace("url(#uCyan)", "url(#uCyan)") if False else ""
    s += f'<rect x="{W/2-67}" y="{H-13}" width="134" height="5" rx="2.5" fill="#fff" opacity=".85"/>'
    return s

def doc(vb, body, w=None, h=None):
    size = f' width="{w}" height="{h}"' if w else ""
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}"{size}><defs>{DEFS}</defs>\n{body}\n</svg>\n'

if __name__ == "__main__":
    S1, S2 = s1(), s2()
    open(os.path.join(UI, "s1-merge-screen.svg"), "w").write(doc(f"0 0 {W} {H}", S1, W, H))
    open(os.path.join(UI, "s2-village-screen.svg"), "w").write(doc(f"0 0 {W} {H}", S2, W, H))

    parts = {
        "topbar-level": ("0 0 64 40", top_level(1, 2)),
        "topbar-energy": ("0 0 108 40", top_energy(2, 2)),
        "topbar-credit": ("0 0 88 40", top_credit(2, 2)),
        "topbar-darkmatter": ("0 0 80 40", top_dm(2, 2)),
        "topbar-core": ("0 0 88 40", top_core(2, 2)),
        "btn-shop": ("0 0 40 40", top_shop(3, 2)),
        "toggle-x1": ("0 0 34 28", toggle(2, 1, "x1", False)),
        "toggle-x2": ("0 0 34 28", toggle(2, 1, "x2")),
        "toggle-x4": ("0 0 34 28", toggle(2, 1, "x4")),
        "toggle-x8": ("0 0 34 28", toggle(2, 1, "x8")),
        "order-card-normal": ("0 0 132 122", order_card(4, 6, 122, 106, "normal", face_porong, [("hydrofarm/04-star-tomato", True), ("comet-tank/03-water-bottle", False)], [("coin", "+40"), ("core", "+2")])),
        "order-card-complete": ("0 0 132 122", order_card(4, 6, 122, 106, "done", face_pengla, [("miner/05-gear", True), ("plasma/03-battery", True)], [])),
        "order-card-daily": ("0 0 132 122", order_card(4, 6, 122, 106, "daily", face_tinker, [("cargo-dock/02-small-box", True), ("relic/03-ancient-coin", True)], [("coin", "+80"), ("dm", "+1")])),
        "cell-empty": ("0 0 56 56", cell(3, 3, 50, "empty")),
        "cell-scrap": ("0 0 56 56", cell(3, 3, 50, "scrap")),
        "cell-selected": ("0 0 56 56", cell(3, 3, 50, "selected")),
        "cell-order-hint": ("0 0 56 56", cell(3, 3, 50, "hint")),
        "badge-generator-bolt": ("0 0 20 20", badge_bolt(10, 10)),
        "badge-charge": ("0 0 20 20", badge_charge(10, 10, 3)),
        "btn-storage": ("0 0 72 78", btn_storage(2, 2)),
        "btn-village": ("0 0 80 82", btn_village(2, 10)),
        "btn-merge": ("0 0 72 78", btn_merge(2, 2)),
        "btn-tidy": ("0 0 56 60", btn_tidy(2, 2)),
        "btn-build": ("0 0 92 40", btn_build(4, 3, 84, "30")),
        "btn-build-disabled": ("0 0 92 40", btn_build(4, 3, 84, "120", False)),
    }
    for name, (vb, body) in parts.items():
        _, _, w, h = vb.split()
        open(os.path.join(PARTS, name + ".svg"), "w").write(doc(vb, body, int(w) * 2, int(h) * 2))

    # previews
    def shot(html, out, w, h):
        hp = os.path.join(R, "previews", out + ".html")
        open(hp, "w").write(html)
        subprocess.run(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars", f"--window-size={w},{h}",
                        "--screenshot=" + os.path.join(R, "previews", out + ".png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)

    CSS = "body{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}h3{font-size:14px;margin:4px 0 8px}"
    shot(f'<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>S1 S2</title><style>{CSS}.r{{display:flex;gap:16px}}.r div{{width:390px}}svg{{display:block;border-radius:28px}}</style></head><body><div class="r"><div><h3>S1 머지 화면</h3>{doc(f"0 0 {W} {H}", S1, W, H)}</div><div><h3>S2 마을 화면</h3>{doc(f"0 0 {W} {H}", S2, W, H)}</div></div></body></html>',
         "ui-screens", 830, 910)
    tiles = "".join(f'<div class="t"><div class="b">{doc(vb, body, int(vb.split()[2])*2, int(vb.split()[3])*2)}</div><div class="n">{name}</div></div>' for name, (vb, body) in parts.items())
    shot(f'<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>UI parts</title><style>{CSS}.g{{display:flex;flex-wrap:wrap;gap:10px;background:#141833;padding:12px;border-radius:14px}}.t{{text-align:center}}.b{{background:#1B2150;border-radius:10px;padding:6px;display:flex;align-items:center;justify-content:center;min-height:90px}}.n{{font-size:11px;color:#BFD0FF;margin-top:4px}}</style></head><body><h3>UI 부품</h3><div class="g">{tiles}</div></body></html>',
         "ui-parts", 1100, 760)
    print("ok")
