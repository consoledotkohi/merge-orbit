import json, os, re, subprocess
from art_lib import R
import c_customers as CU

OUT = os.path.join(R, "characters", "customers", "village")
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
GY = 88          # ground line inside the 96x96 village sprite
MAXH, MAXW = 78, 86

# how each species moves: walk (split legs), roll (wheel), hop, inch (caterpillar), bounce (jelly), float
# walk entries carry (hip line, centre x) in the source 200x260 drawing
MOTION = {
    "tinkerbot": ("roll",), "porong": ("bounce",), "pengla": ("walk", 232, 100), "fros": ("float",),
    "murimuri": ("walk", 214, 100), "kkumul": ("inch",), "octo": ("walk", 202, 100), "sparky": ("float",),
    "lepto": ("walk", 212, 96), "echoling": ("float",), "owlprof": ("hop",), "oldlumen": ("walk", 222, 106),
    "nova": ("float",),
}
ORDER = ["tinkerbot", "porong", "pengla", "fros", "murimuri", "kkumul", "octo", "lumiwhale",
         "sparky", "lepto", "echoling", "owlprof", "oldlumen", "nova"]
FLIP = {"oldlumen", "kkumul"}
NAMES = dict((k, n) for k, n, *_ in CU.CHARS)


def strip(key, s):
    """drop the floor shadow and card-only extras (speech bubbles, text) that clutter a 48pt sprite."""
    s = re.sub(r'<g opacity="[\d.]+"><ellipse cx="[\d.]+" cy="246"[^>]*/><ellipse[^>]*/></g>', "", s, count=1)
    if key == "murimuri":
        s = re.sub(r'<path d="M140,86 h34[^>]*/>', "", s)
        s = re.sub(r'<circle cx="(148|157|166)" cy="98" r="2.4" fill="#8A6CFF"/>', "", s)
        s = re.sub(r'<path d="M36,118 h18[^>]*/>', "", s)
        s = re.sub(r'<text[^>]*>♪</text>', "", s)
    if key == "owlprof":
        s = re.sub(r'<path d="M128,62 h50[^>]*/>', "", s)
        s = re.sub(r'<rect x="128" y="\d+" width="\d+" height="3" rx="1.5" fill="#9AA3D6"/>', "", s)
        s = re.sub(r'<text[^>]*>…</text>', "", s)
        for x, y, w, h in ((64, 228, 72, 12), (70, 216, 62, 12), (66, 204, 66, 12)):
            s = re.sub(rf'<rect x="{x}" y="{y}"[^>]*/>', "", s)
            s = re.sub(rf'<rect x="{x+w-10}" y="{y+1.5}"[^>]*/>', "", s)
            s = re.sub(rf'<path d="M{x+6},{y+h*.7:.1f}[^>]*/>', "", s)
        # little feet so the owl can hop
        s += '<ellipse cx="88" cy="200" rx="9" ry="5" fill="#F0B45C"/><ellipse cx="112" cy="200" rx="9" ry="5" fill="#D9963C"/>'
    if key == "echoling":
        s = re.sub(r'<text[^>]*>…요</text>', "", s)
    return s


def measure(bodies):
    """bounding boxes of each stripped drawing, via headless Chrome getBBox."""
    groups = "".join(f'<svg viewBox="0 0 200 260" width="200" height="260"><g id="b_{k}">{b}</g></svg>' for k, b in bodies.items())
    js = ("var o={};document.querySelectorAll('g[id^=b_]').forEach(function(g){var b=g.getBBox();o[g.id.slice(2)]=[b.x,b.y,b.width,b.height];});"
          "document.getElementById('out').textContent=JSON.stringify(o);")
    hp = os.path.join(R, "previews", "_village_measure.html")
    open(hp, "w").write(f'<!DOCTYPE html><html><body>{groups}<pre id="out"></pre><script>{js}</script></body></html>')
    dom = subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--dump-dom", "file://" + hp], capture_output=True, text=True).stdout
    os.remove(hp)
    return json.loads(re.search(r'<pre id="out">(.*?)</pre>', dom, re.S).group(1))


def svgdoc(vb, body, w, h):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}" width="{w}" height="{h}">\n{body}\n</svg>\n'


def shadow(p, w, op=.4):
    return (f'<defs><filter id="{p}vs" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.2"/></filter></defs>'
            f'<ellipse cx="48" cy="{GY+1}" rx="{w:.1f}" ry="{w*.2:.1f}" fill="#04061A" opacity="{op}" filter="url(#{p}vs)"/>')


def frames(key, fn):
    p = f"v{key[:3]}_"
    body = strip(key, fn(p))
    return p, body


def build(key, fn, box):
    x, y, w, h = box
    k = min(MAXH / h, MAXW / w)
    bx, by = x + w / 2, y + h          # bottom-centre of the drawing, in source units
    place = f"translate(48 {GY}) scale({k:.4f}) translate({-bx:.1f} {-by:.1f})"
    motion = MOTION[key]
    out = {}
    for frame in ("idle", "walk1", "walk2"):
        p = f"{key[:3]}{frame[-1] if frame != 'idle' else 'i'}_"
        src = strip(key, fn(p))
        if key in FLIP:   # drawn facing left on the card; turn to face the walking direction
            src = f'<g transform="translate({2 * bx:.1f} 0) scale(-1 1)">{src}</g>'
        sw = w * k * .42
        if frame == "idle":
            out[frame] = shadow(p, sw) + f'<g transform="{place}">{src}</g>'
            continue
        a = 1 if frame == "walk1" else -1
        kind = motion[0]
        if kind == "walk":
            hip, cx = motion[1], motion[2]
            lift, fwd = 9, 4
            defs = (f'<defs><g id="{p}b">{src}</g>'
                    f'<clipPath id="{p}up"><rect x="-50" y="-50" width="320" height="{hip + 50}"/></clipPath>'
                    f'<clipPath id="{p}ll"><rect x="-50" y="{hip}" width="{cx + 50}" height="120"/></clipPath>'
                    f'<clipPath id="{p}lr"><rect x="{cx}" y="{hip}" width="200" height="120"/></clipPath></defs>')
            # walk1: viewer-left foot lifted and swung forward (to the right); walk2: the other foot
            ll = f"translate({fwd if a > 0 else -fwd * .4:.1f} {-lift if a > 0 else 0:.1f})"
            lr = f"translate({fwd if a < 0 else -fwd * .4:.1f} {-lift if a < 0 else 0:.1f})"
            g = (f'<g transform="rotate(4 {bx:.0f} {by:.0f}) translate(0 -3)"><use href="#{p}b" clip-path="url(#{p}up)"/></g>'
                 f'<g transform="rotate(4 {bx:.0f} {by:.0f})"><use href="#{p}b" clip-path="url(#{p}ll)" transform="{ll}"/>'
                 f'<use href="#{p}b" clip-path="url(#{p}lr)" transform="{lr}"/></g>')
            out[frame] = shadow(p, sw) + defs + f'<g transform="{place}">{g}</g>'
        elif kind == "roll":
            t = f"rotate({4 if a > 0 else 2} {bx:.0f} {by:.0f}) translate(0 {-3 if a > 0 else 0})"
            out[frame] = shadow(p, sw) + f'<g transform="{place}"><g transform="{t}">{src}</g></g>'
        elif kind in ("hop", "bounce"):
            if a > 0:   # crouch / squash on the ground
                t = f"translate({bx:.0f} {by:.0f}) scale(1.08 .9) translate({-bx:.0f} {-by:.0f})"
                out[frame] = shadow(p, sw * 1.1) + f'<g transform="{place}"><g transform="{t}">{src}</g></g>'
            else:       # in the air, stretched, a little to the right
                t = f"translate(5 -13) translate({bx:.0f} {by:.0f}) scale(.94 1.07) translate({-bx:.0f} {-by:.0f})"
                out[frame] = shadow(p, sw * .7, .25) + f'<g transform="{place}"><g transform="{t}">{src}</g></g>'
        elif kind == "inch":
            t = (f"translate({bx:.0f} {by:.0f}) scale(1.08 .94) translate({-bx:.0f} {-by:.0f})" if a > 0
                 else f"translate(4 -4) translate({bx:.0f} {by:.0f}) scale(.92 1.06) translate({-bx:.0f} {-by:.0f})")
            out[frame] = shadow(p, sw) + f'<g transform="{place}"><g transform="{t}">{src}</g></g>'
        elif kind == "float":
            t = f"translate(0 {-12 if a > 0 else -2}) rotate({3 * a} {bx:.0f} {by:.0f})"
            out[frame] = shadow(p, sw * (.7 if a > 0 else .9), .3) + f'<g transform="{place}"><g transform="{t}">{src}</g></g>'
    return out


def whale():
    p = "vlum_"
    src = CU.lumiwhale(p)
    src = re.sub(r'<ellipse cx="104" cy="248"[^>]*/>', "", src, count=1)   # in the sky: no floor shadow
    # mirrored so it swims to the right like the walkers; long strip for the village sky
    return f'<g transform="translate(176 4) scale(-.38 .38)">{src}</g>'


def main():
    os.makedirs(OUT, exist_ok=True)
    fns = {k: f for k, n, f, _ in CU.CHARS}
    bodies = {k: strip(k, fns[k]("m_")) for k in ORDER if k != "lumiwhale"}
    boxes = measure(bodies)
    tiles = []
    for key in ORDER:
        if key == "lumiwhale":
            w = whale()
            open(os.path.join(OUT, "lumiwhale-idle.svg"), "w").write(svgdoc("0 0 192 96", w, 384, 192))
            tiles.append(f'<div class="c wide"><div class="nm">{NAMES[key]} · 하늘을 지나는 옆모습</div><div class="fr"><div class="f2"><svg viewBox="0 0 192 96">{w}</svg><span>idle</span></div></div></div>')
            continue
        fr = build(key, fns[key], boxes[key])
        cells = ""
        for name in ("idle", "walk1", "walk2"):
            open(os.path.join(OUT, f"{key}-{name}.svg"), "w").write(svgdoc("0 0 96 96", fr[name], 192, 192))
            cells += f'<div class="f"><svg viewBox="0 0 96 96">{fr[name].replace("_", "P_")}</svg><span>{name}</span></div>'
        tiles.append(f'<div class="c"><div class="nm">{NAMES[key]} · {MOTION[key][0]}</div><div class="fr">{cells}</div></div>')
    html = f'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>Merge Orbit 마을 주민</title><style>
body{{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}}
h3{{font-size:15px;margin:4px 0 4px}} p{{font-size:12px;color:#9AA3D6;margin:0 0 10px}}
.grid{{display:grid;grid-template-columns:repeat(3,1fr);gap:10px;max-width:970px}}
.c{{background:linear-gradient(180deg,#2E3570,#3E4596 84%,#55B98C 84%,#3E8F6E);border-radius:14px;padding:8px}}
.c.wide{{grid-column:span 1}}
.nm{{font-size:12px;color:#E8EBFF;margin-bottom:4px}}
.fr{{display:flex;gap:4px}}.f{{width:96px;flex:0 0 96px;text-align:center;position:relative}}.f2{{width:192px;text-align:center}}
.f svg,.f2 svg{{width:100%;height:auto;display:block}}span{{font-size:10px;color:#CFD6FF}}
.anim svg{{position:absolute;top:0;left:0}}.anim{{height:110px}}.anim span{{position:absolute;bottom:0;left:0;right:0}}
.a1{{animation:a 0.5s steps(1) infinite}}.a2{{animation:a 0.5s steps(1) infinite reverse;opacity:0;animation-name:b}}
@keyframes a{{0%{{opacity:1}}50%{{opacity:0}}}}@keyframes b{{0%{{opacity:0}}50%{{opacity:1}}}}
</style></head><body>
<h3>마을 주민 14종 · 정면 idle + 걷기 2프레임 (96x96, 오른쪽 진행)</h3><p>실제 크기 48pt의 2배로 표시. 칸 아래 초록 띠 = 마을 바닥선. 루미웨일은 하늘을 지나는 옆모습 1장(192x96).</p>
<div class="grid">{"".join(tiles)}</div></body></html>'''
    hp = os.path.join(R, "previews", "customers-village.html")
    open(hp, "w").write(html)
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=1000,1060",
                    "--screenshot=" + os.path.join(R, "previews", "customers-village.png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    print("ok", boxes)


if __name__ == "__main__":
    main()
