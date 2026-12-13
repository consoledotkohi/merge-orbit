# Brand: "Merge Orbit" logo (hand-built rounded stroke lettering, no font dependency),
# app icon drafts (1024, full square, no text), S0 loading screen.
import math, os, subprocess
from art_lib import R, sparkle, star5_pts, facet_fan, hexmix

SW = 14  # letter stroke width
# glyphs on baseline y=0, x-height 40, cap 60. items: ("p", path) or ("c", cx, cy, rx, ry)
G = {
    "M": (44, [("p", "M0,0 L0,-58 L22,-26 L44,-58 L44,0")]),
    "e": (40, [("p", "M3,-20 L38,-20 A19,20 0 1 0 33,-6")]),
    "r": (26, [("p", "M0,0 L0,-40 M0,-22 Q4,-40 25,-40")]),
    "g": (40, [("c", 19, -20, 19, 20), ("p", "M38,-40 L38,0 Q38,13 25,13 L16,13")]),
    "O": (58, [("c", 29, -30, 29, 30)]),
    "b": (40, [("p", "M0,-62 L0,0"), ("c", 20, -20, 20, 20)]),
    "i": (2, [("p", "M1,0 L1,-40")]),
    "t": (22, [("p", "M8,-58 L8,-12 Q8,0 21,0 M0,-40 L22,-40")]),
}
GAP = 14

def word(text, x0, y0, grad, p, ring=False):
    """returns (svg, width). layers: navy outline, white rim, extrude, gradient face, highlight"""
    parts, dots, x = [], [], x0
    ring_c = None
    for ch in text:
        w, prims = G[ch]
        for pr in prims:
            if pr[0] == "p":
                parts.append(f'<path d="{pr[1]}" transform="translate({x} {y0})"/>')
            else:
                parts.append(f'<ellipse cx="{x+pr[1]}" cy="{y0+pr[2]}" rx="{pr[3]}" ry="{pr[4]}"/>')
        if ch == "i": dots.append((x + 1, y0 - 61))
        if ch == "O": ring_c = (x + 29, y0 - 30)
        x += w + GAP
    body = "".join(parts)
    stars = "".join(f'<polygon points="{star5_pts(cx, cy, 12, 5.5)}" fill="#141833" stroke="#141833" stroke-width="7" stroke-linejoin="round"/>'
                    f'<polygon points="{star5_pts(cx, cy, 12, 5.5)}" fill="url(#{p}gold)" stroke="#F7C46A" stroke-width="2" stroke-linejoin="round"/>'
                    f'<polygon points="{star5_pts(cx-1.5, cy-1.5, 5, 2.3)}" fill="#FFF6D8" opacity=".8"/>' for cx, cy in dots)
    dots = ""
    def layer(stroke, width, dx=0, dy=0, op=1):
        return (f'<g fill="none" stroke="{stroke}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round" opacity="{op}" transform="translate({dx} {dy})">{body}'
                f'<g stroke-width="{width+2}">{dots}</g></g>')
    s = ""
    ring_back = ring_front = ""
    if ring and ring_c:
        rx, ry = ring_c
        rot = f'rotate(-16 {rx} {ry})'
        e = f'cx="{rx}" cy="{ry}" rx="52" ry="13" transform="{rot}"'
        def half(tag, y):
            return (f'<clipPath id="{p}r{tag}"><rect x="{rx-80}" y="{y}" width="160" height="60" transform="{rot}"/></clipPath>'
                    f'<g clip-path="url(#{p}r{tag})"><ellipse {e} fill="none" stroke="#141833" stroke-width="13"/><ellipse {e} fill="none" stroke="url(#{p}gold)" stroke-width="7"/>'
                    f'<ellipse {e} fill="none" stroke="#FFF6D8" stroke-width="2" opacity=".8"/></g>')
        ring_back = half("b", ry - 60)
        ring_front = half("f", ry)
    s += ring_back
    s += layer("#141833", SW + 12, 0, 7) + layer("#141833", SW + 12) + layer("#FFFFFF", SW + 7)
    s += layer(grad[1], SW, 0, 4.5) + layer(f"url(#{p}{grad[0]})", SW) + layer("#FFFFFF", 3.2, -2, -3, .55)
    s += ring_front + stars
    if ring and ring_c:
        s += sparkle(ring_c[0] + 50, ring_c[1] - 30, 7)
    return s, x - x0 - GAP

def logo_defs(p):
    return (f'<linearGradient id="{p}pink" x1="0" y1="-60" x2="0" y2="20" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#FFD6EE"/><stop offset=".55" stop-color="#FF9AD5"/><stop offset="1" stop-color="#C77AE0"/></linearGradient>'
            f'<linearGradient id="{p}cyan" x1="0" y1="-60" x2="0" y2="20" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#E3FBFF"/><stop offset=".5" stop-color="#8FD3FF"/><stop offset="1" stop-color="#6A8CFF"/></linearGradient>'
            f'<linearGradient id="{p}gold" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#FFE9B0"/><stop offset=".5" stop-color="#F7C46A"/><stop offset="1" stop-color="#E0A048"/></linearGradient>')

def logo_stacked(p="lg_"):
    """two lines, centered in a 300x190 box"""
    m, mw = word("Merge", 0, 0, ("pink", "#B25C92"), p)
    o, ow = word("Orbit", 0, 0, ("cyan", "#3F78C7"), p, ring=True)
    s = f'<defs>{logo_defs(p)}</defs>'
    s += f'<g transform="translate({150-mw/2:.1f} 72)">{m}</g><g transform="translate({150-ow/2:.1f} 166)">{o}</g>'
    return s

def logo_svg():
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 300 190" width="600" height="380">\n{logo_stacked()}\n</svg>\n'

# ---------------------------------------------------------------- app icons (1024)
def icon_bg(p, c0="#2A3170", c1="#141833", c2="#0A0C22"):
    s = (f'<defs><radialGradient id="{p}bg" cx=".5" cy=".42" r=".75"><stop offset="0" stop-color="{c0}"/><stop offset=".6" stop-color="{c1}"/><stop offset="1" stop-color="{c2}"/></radialGradient>'
         f'<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="28"/></filter>'
         f'<filter id="{p}soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="8"/></filter></defs>'
         f'<rect width="1024" height="1024" fill="url(#{p}bg)"/>')
    for x, y, r, o in ((150, 170, 6, .8), (860, 140, 5, .7), (900, 760, 6, .6), (120, 820, 5, .6), (780, 300, 3.5, .6), (250, 560, 3, .5), (640, 880, 4, .5)):
        s += f'<circle cx="{x}" cy="{y}" r="{r}" fill="#fff" opacity="{o}"/>'
    return s

def orb(p, name, cx, cy, r, c0, c1, c2):
    return (f'<defs><radialGradient id="{p}{name}" cx=".36" cy=".3" r=".8"><stop offset="0" stop-color="{c0}"/><stop offset=".5" stop-color="{c1}"/><stop offset="1" stop-color="{c2}"/></radialGradient></defs>'
            f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#{p}{name})"/>'
            f'<ellipse cx="{cx-r*.32:.0f}" cy="{cy-r*.4:.0f}" rx="{r*.36:.0f}" ry="{r*.2:.0f}" fill="#fff" opacity=".65"/>')

def ring(p, cx, cy, rx, ry, rot, front, color="#F7C46A", w=26):
    half = f'<rect x="{cx-rx-40}" y="{cy if front else cy-ry-200}" width="{2*rx+80}" height="{ry+200}" transform="rotate({rot} {cx} {cy})"/>'
    e = f'cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" transform="rotate({rot} {cx} {cy})"'
    tag = "f" if front else "b"
    return (f'<clipPath id="{p}r{tag}">{half}</clipPath>'
            f'<g clip-path="url(#{p}r{tag})"><ellipse {e} fill="none" stroke="#0A0C22" stroke-width="{w+14}" opacity=".6"/><ellipse {e} fill="none" stroke="{color}" stroke-width="{w}"/>'
            f'<ellipse {e} fill="none" stroke="#FFF3D0" stroke-width="{w*.25:.0f}" opacity=".7"/></g>')

def burst(cx, cy, r):
    k = r * .2
    return (f'<path d="M{cx},{cy-r} Q{cx+k},{cy-k} {cx+r},{cy} Q{cx+k},{cy+k} {cx},{cy+r} Q{cx-k},{cy+k} {cx-r},{cy} Q{cx-k},{cy-k} {cx},{cy-r}Z" fill="#fff"/>')

def icon_a():
    # two glowing orbs merging at the center of a gold orbit ring
    p = "ia_"
    s = icon_bg(p)
    s += ring(p, 512, 540, 400, 120, -16, False)
    s += f'<circle cx="512" cy="520" r="250" fill="#B9A4FF" opacity=".35" filter="url(#{p}glow)"/>'
    s += orb(p, "o1", 400, 540, 175, "#E3FBFF", "#8FD3FF", "#3F6FD0") + orb(p, "o2", 630, 500, 175, "#FFE6F6", "#FF9AD5", "#B04A9A")
    s += ring(p, 512, 540, 400, 120, -16, True)
    s += f'<circle cx="515" cy="520" r="120" fill="#FFF6D0" opacity=".75" filter="url(#{p}glow)"/>' + burst(515, 520, 120) + burst(515, 520, 52)
    s += sparkle(250, 300, 40) + sparkle(790, 780, 32, .9)
    return s

def icon_b():
    # two small stars swirling into one big star, ringed planet behind
    p = "ib_"
    s = icon_bg(p, "#3A2C7A", "#1A1745", "#0A0820")
    s += orb(p, "pl", 760, 300, 120, "#FFE6F6", "#C79BE8", "#5E44A2") + ring(p, 760, 300, 200, 46, -18, True, "#FFD6EE", 16)
    s += f'<circle cx="512" cy="560" r="260" fill="#FFE08A" opacity=".35" filter="url(#{p}glow)"/>'
    # swirl trails
    s += f'<path d="M210,700 Q260,420 470,470" stroke="#8FD3FF" stroke-width="34" fill="none" stroke-linecap="round" opacity=".55"/>'
    s += f'<path d="M820,780 Q800,560 570,600" stroke="#FF9AD5" stroke-width="34" fill="none" stroke-linecap="round" opacity=".55"/>'
    # small stars
    s += f'<polygon points="{star5_pts(220, 700, 70, 32)}" fill="#BFF0FF" stroke="#BFF0FF" stroke-width="10" stroke-linejoin="round"/>'
    s += f'<polygon points="{star5_pts(820, 790, 70, 32, -60)}" fill="#FFD6EE" stroke="#FFD6EE" stroke-width="10" stroke-linejoin="round"/>'
    # big star (extruded)
    s += f'<polygon points="{star5_pts(524, 588, 230, 108)}" fill="#C9862F" stroke="#C9862F" stroke-width="30" stroke-linejoin="round"/>'
    s += f'<polygon points="{star5_pts(512, 560, 230, 108)}" fill="#F7C46A" stroke="#F7C46A" stroke-width="30" stroke-linejoin="round"/>'
    s += f'<polygon points="{star5_pts(512, 560, 230, 108)}" fill="url(#{p}st)"/><defs><radialGradient id="{p}st" cx=".4" cy=".3" r=".7"><stop offset="0" stop-color="#FFF6D8"/><stop offset=".6" stop-color="#FFD98A"/><stop offset="1" stop-color="#F0A848"/></radialGradient></defs>'
    s += f'<polygon points="{star5_pts(470, 510, 90, 40)}" fill="#fff" opacity=".55"/>'
    s += sparkle(300, 250, 34) + sparkle(700, 900, 26, .9)
    return s

def icon_c():
    # two faceted gems colliding with a flash, small orbit dots around
    p = "ic_"
    s = icon_bg(p, "#22365E", "#141833", "#0A0C22")
    s += f'<ellipse cx="512" cy="512" rx="420" ry="420" fill="none" stroke="#8FD3FF" stroke-width="8" stroke-dasharray="4 30" stroke-linecap="round" opacity=".55"/>'
    s += ring(p, 830, 230, 120, 28, -18, False, "#FFD6EE", 12) + orb(p, "m1", 830, 230, 64, "#FFE6F6", "#FF9AD5", "#B04A9A") + ring(p, 830, 230, 120, 28, -18, True, "#FFD6EE", 12)
    s += orb(p, "m2", 190, 760, 40, "#E3FBFF", "#8FD3FF", "#3F6FD0")
    s += f'<circle cx="512" cy="512" r="230" fill="#8FD3FF" opacity=".3" filter="url(#{p}glow)"/>'
    def gem(cx, cy, r, light, dark, tilt):
        pts = [(cx + r * math.cos(math.radians(a + tilt)), cy + r * 1.1 * math.sin(math.radians(a + tilt))) for a in range(-90, 270, 60)]
        return facet_fan(pts, (cx - r * .15, cy - r * .2), light, dark, stroke=True)
    s += gem(370, 540, 190, "#E3FBFF", "#3F6FD0", -12) + gem(660, 490, 190, "#F0E6FF", "#6A4AD0", 14)
    s += f'<circle cx="515" cy="515" r="110" fill="#FFFFFF" opacity=".75" filter="url(#{p}glow)"/>' + burst(515, 515, 150) + burst(515, 515, 60)
    s += sparkle(260, 260, 36) + sparkle(800, 820, 30, .9)
    return s

ICONS = [("icon-a", icon_a, "A · 궤도 고리 속 두 구슬"), ("icon-b", icon_b, "B · 두 별이 큰 별로"), ("icon-c", icon_c, "C · 보석 두 개 충돌")]

def icon_svg(body, size=1024):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="{size}" height="{size}">\n{body}\n</svg>\n'

# ---------------------------------------------------------------- S0 loading
def s0():
    import c_ui
    from c_village_ch1 import compose, BW, BH
    W, H = 390, 844
    s = c_ui.space_bg(W, H, 11) + c_ui.status_bar(W)
    s += f'<circle cx="320" cy="150" r="40" fill="#C79BE8" opacity=".9"/><ellipse cx="320" cy="150" rx="66" ry="12" fill="none" stroke="#FFD6EE" stroke-width="3" opacity=".7" transform="rotate(-14 320 150)"/>'
    # Orbit 7 station seen from afar (fully repaired chapter-1 village, small)
    full = {"gate": 3, "greenhouse": 3, "storage": 2, "lounge": 3, "control": 2, "attic": 2}
    sw = 300
    sh = sw * BH / BW
    s += f'<circle cx="{W/2}" cy="520" r="150" fill="#8FD3FF" opacity=".12" filter="url(#uGlow)"/>'
    s += (f'<svg x="{(W-sw)/2}" y="{520-sh/2:.0f}" width="{sw}" height="{sh:.0f}" viewBox="0 0 {BW} {BH}">'
          f'<defs><radialGradient id="s0m" cx=".5" cy=".55" r=".5"><stop offset=".55" stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>'
          f'<mask id="s0mk"><rect width="{BW}" height="{BH}" fill="url(#s0m)"/></mask></defs><g mask="url(#s0mk)">{compose(full)}</g></svg>')
    # logo
    s += f'<svg x="35" y="150" width="320" height="203" viewBox="0 0 300 190">{logo_stacked("s0lg_")}</svg>'
    # loading bar + Vivo face
    by = 744
    s += f'<rect x="80" y="{by}" width="250" height="8" rx="4" fill="#0A0D28" stroke="#3A4488" stroke-width="1"/><rect x="80" y="{by}" width="{250*.62:.0f}" height="8" rx="4" fill="url(#uXp)"/>'
    s += f'<circle cx="54" cy="{by+4}" r="20" fill="#2A3262" stroke="#9FE3D0" stroke-width="2"/>'
    src = open(os.path.join(R, "characters", "vivo", "vivo-face-joy.svg")).read()
    import re
    vb = re.search(r'viewBox="([^"]+)"', src).group(1)
    inner = re.sub(r'^<svg[^>]*>|</svg>\s*$', '', src.strip())
    s += f'<clipPath id="s0vc"><circle cx="54" cy="{by+4}" r="18"/></clipPath><g clip-path="url(#s0vc)"><svg x="34" y="{by-16}" width="40" height="40" viewBox="{vb}">{inner}</svg></g>'
    s += c_ui.txt(205, by + 30, "정류장에 접속하는 중…", 12, fill="#9FB0E8", stroke=None, weight=700)
    s += f'<rect x="{W/2-67}" y="{H-13}" width="134" height="5" rx="2.5" fill="#fff" opacity=".85"/>'
    return c_ui.doc(f"0 0 {W} {H}", s, W, H)

if __name__ == "__main__":
    chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
    os.makedirs(os.path.join(R, "app-icon"), exist_ok=True)
    tiles = ""
    for name, fn, lab in ICONS:
        body = fn()
        open(os.path.join(R, "app-icon", name + ".svg"), "w").write(icon_svg(body))
        big = f'<svg viewBox="0 0 1024 1024" width="300" height="300" style="border-radius:66px">{body}</svg>'
        small = f'<svg viewBox="0 0 1024 1024" width="60" height="60" style="border-radius:13px">{body}</svg>'
        tiles += f'<div class="t"><div>{big}</div><div class="s">{small}<span>60pt</span></div><div class="n">{lab}</div></div>'
    css = "body{margin:0;padding:20px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}h3{font-size:14px;margin:0 0 12px}.g{display:flex;gap:24px}.t{background:#1B2150;border-radius:18px;padding:16px;text-align:center}.s{display:flex;align-items:center;justify-content:center;gap:8px;margin-top:12px;font-size:11px;color:#9FB0E8}.n{margin-top:8px;font-size:13px;font-weight:700}"
    hp = os.path.join(R, "previews", "app-icon.html")
    open(hp, "w").write(f'<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>App icon drafts</title><style>{css}</style></head><body><h3>앱 아이콘 시안 (큰 크기 · 60pt)</h3><div class="g">{tiles}</div></body></html>')
    subprocess.run([chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=1080,520", "--screenshot=" + os.path.join(R, "previews", "app-icon.png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    open(os.path.join(R, "ui", "logo.svg"), "w").write(logo_svg())
    s0svg = s0()
    open(os.path.join(R, "ui", "s0-loading.svg"), "w").write(s0svg)
    hp2 = os.path.join(R, "previews", "s0-loading.html")
    open(hp2, "w").write(f'<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>S0 loading</title><style>body{{margin:0;padding:16px;background:#0D1026;display:flex;gap:16px;align-items:flex-start}}svg{{border-radius:26px}}</style></head><body>{s0svg}<div style="background:#1B2150;border-radius:18px;padding:16px">{logo_svg()}</div></body></html>')
    subprocess.run([chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=1060,880", "--screenshot=" + os.path.join(R, "previews", "s0-loading.png"), "file://" + hp2], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    print("ok")
