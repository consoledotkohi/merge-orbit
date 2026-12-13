# Shared helpers for the remaining UI screens (S3 shop, S4 profile, O1~O9), same language as c_ui (S1/S2).
import os, re, subprocess
import c_ui
from c_ui import (W, H, R, DEFS, txt, btn, circ_icon, i_bolt, i_coin, i_dm, i_core, i_check, i_bag, i_locker, i_house,
                  pill, top_level, top_energy, top_credit, top_dm, top_shop, top_core, icon, space_bg, status_bar, doc)
from art_lib import sparkle, star5_pts

UI = os.path.join(R, "ui")
PV = os.path.join(R, "previews")
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
EDGE = 6  # minimal outer margin

_ext = {}
def embed(rel, x, y, w, h, vb=None, extra=""):
    """inline another SVG (path relative to design/art) keeping its own viewBox"""
    if rel not in _ext:
        src = open(os.path.join(R, rel)).read().strip()
        m = re.search(r'viewBox="([^"]+)"', src)
        _ext[rel] = (m.group(1) if m else "0 0 120 120", re.sub(r'^<svg[^>]*>|</svg>\s*$', '', src))
    v, body = _ext[rel]
    return f'<svg x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" viewBox="{vb or v}" {extra}>{body}</svg>'

def card(x, y, w, h, r=12, face="url(#uCard)", side="#8E99C9", border="#FFFFFF", bw=1.2, depth=3):
    return (f'<rect x="{x}" y="{y+depth}" width="{w}" height="{h}" rx="{r}" fill="{side}"/>'
            f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{face}" stroke="{border}" stroke-width="{bw}"/>')

def panel(x, y, w, h, r=18):
    return (f'<rect x="{x}" y="{y+5}" width="{w}" height="{h}" rx="{r}" fill="#0A0D24"/>'
            f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="url(#uPanel)" stroke="#4A5596" stroke-width="1.4"/>'
            f'<path d="M{x+r},{y+1.4} L{x+w-r},{y+1.4}" stroke="#6F7CC8" stroke-width="1" opacity=".7"/>')

def close_btn(x, y, s=44):
    """big close button (top-left on full screens)"""
    k = s * .22
    return (btn(x, y, s, s, s / 2 - 2, "url(#uGrey)", "#7A80A0", depth=4) +
            f'<path d="M{x+s/2-k},{y+s/2-k} L{x+s/2+k},{y+s/2+k} M{x+s/2+k},{y+s/2-k} L{x+s/2-k},{y+s/2+k}" stroke="#4A5080" stroke-width="{s*.11:.1f}" stroke-linecap="round"/>')

def tabs(x, y, w, labels, active, h=36):
    n = len(labels); tw = (w - (n - 1) * 3) / n
    s = f'<rect x="{x-3}" y="{y-3}" width="{w+6}" height="{h+6}" rx="{(h+6)/2}" fill="#0A0D28" stroke="#3A4488" stroke-width="1.2"/>'
    for i, lab in enumerate(labels):
        tx = x + i * (tw + 3)
        if i == active:
            s += btn(tx, y, tw, h - 3, (h - 3) / 2, "url(#uPink)", "#B25C92", depth=3) + txt(tx + tw / 2, y + h / 2 + 3, lab, 13, stroke="#7A2F66", sw=2.6)
        else:
            s += txt(tx + tw / 2, y + h / 2 + 4, lab, 13, fill="#9FB0E8", stroke=None, weight=700)
    return s

def price_btn(x, y, w, kind, val, ok=True, h=28):
    face, side, st = ("url(#uGreen)", "#2F8F55", "#2F7A4A") if ok else ("url(#uGrey)", "#7A80A0", "#5A6080")
    s = btn(x, y, w, h, h / 2 - 2, face, side, depth=3)
    if kind == "dm":
        s += i_dm(x + 15, y + h / 2, 8) + txt(x + w / 2 + 8, y + h / 2 + 5, val, 13, stroke=st, sw=2.6)
    elif kind == "coin":
        s += i_coin(x + 15, y + h / 2, 8) + txt(x + w / 2 + 8, y + h / 2 + 5, val, 13, stroke=st, sw=2.6)
    elif kind == "free":
        s += txt(x + w / 2, y + h / 2 + 5, val, 13, stroke=st, sw=2.6)
    else:  # real money
        s = btn(x, y, w, h, h / 2 - 2, "url(#uGold)", "#B9772F", depth=3) + txt(x + w / 2, y + h / 2 + 5, val, 13, stroke="#8A5520", sw=2.6)
    return s

def dim(op=.6):
    return f'<rect width="{W}" height="{H}" fill="#04061A" opacity="{op}"/>'

def home_bar():
    return f'<rect x="{W/2-67}" y="{H-13}" width="134" height="5" rx="2.5" fill="#fff" opacity=".85"/>'

def topbar_currency(y0=56):
    return top_credit(W - 6 - 84 - 4 - 76, y0) + top_dm(W - 6 - 76, y0)

def hearts(x, y, n, total=5, r=5):
    s = ""
    for i in range(total):
        cx = x + i * (r * 2.3)
        c = "#FF7EA8" if i < n else "#3A4488"
        s += (f'<path d="M{cx},{y+r*.9:.1f} C{cx-r*1.6:.1f},{y-r*.2:.1f} {cx-r*.6:.1f},{y-r*1.2:.1f} {cx},{y-r*.35:.1f} '
              f'C{cx+r*.6:.1f},{y-r*1.2:.1f} {cx+r*1.6:.1f},{y-r*.2:.1f} {cx},{y+r*.9:.1f}Z" fill="{c}"/>')
        if i < n:
            s += f'<circle cx="{cx-r*.45:.1f}" cy="{y-r*.35:.1f}" r="{r*.22:.1f}" fill="#fff" opacity=".7"/>'
    return s

def lock(cx, cy, s=1, c="#9FB0E8"):
    return (f'<path d="M{cx-4*s},{cy-1*s} L{cx-4*s},{cy-4*s} A{4*s},{4*s} 0 0 1 {cx+4*s},{cy-4*s} L{cx+4*s},{cy-1*s}" stroke="{c}" stroke-width="{1.8*s}" fill="none"/>'
            f'<rect x="{cx-6*s}" y="{cy-1.5*s}" width="{12*s}" height="{9*s}" rx="{2*s}" fill="{c}"/>')

def write_svg(name, body):
    p = os.path.join(UI, name + ".svg")
    open(p, "w").write(doc(f"0 0 {W} {H}", body, W, H))
    return p

def sheet(out, title, shots, cols=4):
    css = "body{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}h3{font-size:14px;margin:4px 0 8px}.g{display:grid;grid-template-columns:repeat(%d,390px);gap:14px}.g div{font-size:12px;color:#BFD0FF}svg{display:block;border-radius:26px;margin-top:4px}" % cols
    cells = "".join(f'<div>{lab}{doc(f"0 0 {W} {H}", body, W, H)}</div>' for lab, body in shots)
    hp = os.path.join(PV, out + ".html")
    open(hp, "w").write(f'<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>{title}</title><style>{css}</style></head><body><h3>{title}</h3><div class="g">{cells}</div></body></html>')
    rows = (len(shots) + cols - 1) // cols
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", f"--window-size={32 + cols*404},{60 + rows*890}",
                    "--screenshot=" + os.path.join(PV, out + ".png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
