import math, os, sys

R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def shadow(p, w):
    return f'''<ellipse cx="60" cy="97" rx="{w*0.46:.1f}" ry="5" fill="#04061A" opacity=".45" filter="url(#{p}blur)"/>
<ellipse cx="60" cy="96.5" rx="{w*0.30:.1f}" ry="2.6" fill="#04061A" opacity=".55" filter="url(#{p}blur1)"/>'''

def defs_common(p):
    return f'''<filter id="{p}blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="2.6"/></filter>
<filter id="{p}blur1" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1"/></filter>
<filter id="{p}soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.4"/></filter>'''

def sparkle(cx, cy, r, op=1, fill="#fff"):
    k = r * 0.22
    return (f'<path d="M{cx},{cy-r} Q{cx+k},{cy-k} {cx+r},{cy} Q{cx+k},{cy+k} {cx},{cy+r} '
            f'Q{cx-k},{cy+k} {cx-r},{cy} Q{cx-k},{cy-k} {cx},{cy-r}Z" fill="{fill}" opacity="{op}"/>')

def star5_pts(cx, cy, R, r, rot=-90):
    out = []
    for i in range(10):
        a = math.radians(rot + i * 36)
        rr = R if i % 2 == 0 else r
        out.append(f"{cx + rr*math.cos(a):.2f},{cy + rr*math.sin(a):.2f}")
    return " ".join(out)

def star3d(cx, cy, R, face, side, depth=2.2, rot=-90):
    # extruded star: darker copies stepping down-right, then lit face + facet shine
    s = "".join(f'<polygon points="{star5_pts(cx+depth*t*.6, cy+depth*t, R, R*.48, rot)}" fill="{side}" stroke="{side}" stroke-width="1.6" stroke-linejoin="round"/>' for t in (1, .5))
    s += f'<polygon points="{star5_pts(cx, cy, R, R*.48, rot)}" fill="{face}" stroke="{face}" stroke-width="1.6" stroke-linejoin="round"/>'
    s += f'<polygon points="{star5_pts(cx-R*.12, cy-R*.12, R*.45, R*.2, rot)}" fill="#fff" opacity=".55"/>'
    return s

def leaf(bx, by, ang, ln, wd, light, dark, rib="#fff", rib_op=.55):
    # two-tone leaf: lit upper half, shaded lower half, midrib
    return (f'<g transform="translate({bx} {by}) rotate({ang})">'
            f'<path d="M0,0 Q{ln*.45},{-wd} {ln},0 Z" fill="{light}"/>'
            f'<path d="M0,0 Q{ln*.45},{wd} {ln},0 Z" fill="{dark}"/>'
            f'<path d="M1,0 L{ln*.85},0" stroke="{rib}" stroke-width=".9" opacity="{rib_op}" stroke-linecap="round"/></g>')

def sphere_defs(p, name, c0, c1, c2):
    return (f'<radialGradient id="{p}{name}" cx=".36" cy=".32" r=".75">'
            f'<stop offset="0" stop-color="{c0}"/><stop offset=".55" stop-color="{c1}"/><stop offset="1" stop-color="{c2}"/></radialGradient>')

def sphere(p, name, cx, cy, r, gloss=True, rim="#8FD3FF"):
    s = f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#{p}{name})"/>'
    s += f'<path d="M{cx+r*.2:.1f},{cy+r*.93:.1f} A{r},{r} 0 0 0 {cx+r*.93:.1f},{cy+r*.2:.1f}" stroke="{rim}" stroke-width="{max(1,r*.12):.1f}" fill="none" opacity=".4" stroke-linecap="round"/>'
    if gloss:
        s += f'<ellipse cx="{cx-r*.35:.1f}" cy="{cy-r*.42:.1f}" rx="{r*.32:.1f}" ry="{r*.2:.1f}" fill="#fff" opacity=".9" transform="rotate(-35 {cx-r*.35:.1f} {cy-r*.42:.1f})"/>'
        s += f'<circle cx="{cx-r*.05:.1f}" cy="{cy-r*.62:.1f}" r="{r*.07:.1f}" fill="#fff" opacity=".9"/>'
    else:
        s += f'<ellipse cx="{cx-r*.3:.1f}" cy="{cy-r*.38:.1f}" rx="{r*.4:.1f}" ry="{r*.25:.1f}" fill="#fff" opacity=".35" filter="url(#{p}soft)"/>'
    return s

def calyx(cx, cy, R, rot=-90):
    return (f'<polygon points="{star5_pts(cx+.8, cy+1.4, R, R*.38, rot)}" fill="#3E8F6E" stroke="#3E8F6E" stroke-width="1.4" stroke-linejoin="round"/>'
            f'<polygon points="{star5_pts(cx, cy, R, R*.38, rot)}" fill="#7EDBA6" stroke="#7EDBA6" stroke-width="1.4" stroke-linejoin="round"/>'
            f'<polygon points="{star5_pts(cx-.6, cy-.8, R*.5, R*.2, rot)}" fill="#CFF7DE" opacity=".7"/>'
            f'<rect x="{cx-1.4}" y="{cy-R*.75:.1f}" width="2.8" height="{R*.75:.1f}" rx="1.4" fill="#4FA57E"/>'
            f'<rect x="{cx-1.4}" y="{cy-R*.75:.1f}" width="1.1" height="{R*.75:.1f}" rx=".5" fill="#B6F0CC"/>')

GREEN_L, GREEN_D = "#A8F0C4", "#55B98C"

def halo(p, color, strong=False, cy=58, r=54):
    if strong:
        return (f'<defs><radialGradient id="{p}halo" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#B9A4FF" stop-opacity=".85"/>'
                f'<stop offset=".35" stop-color="{color}" stop-opacity=".5"/><stop offset=".7" stop-color="#8FD3FF" stop-opacity=".15"/>'
                f'<stop offset="1" stop-color="#8FD3FF" stop-opacity="0"/></radialGradient></defs><circle cx="60" cy="52" r="52" fill="url(#{p}halo)"/>')
    return (f'<defs><radialGradient id="{p}halo" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="{color}" stop-opacity=".44"/>'
            f'<stop offset=".6" stop-color="{color}" stop-opacity=".15"/><stop offset="1" stop-color="{color}" stop-opacity="0"/></radialGradient></defs>'
            f'<circle cx="60" cy="{cy}" r="{r}" fill="url(#{p}halo)"/>')

def svg(body, standalone):
    ns = ' xmlns="http://www.w3.org/2000/svg"' if standalone else ''
    size = ' width="240" height="240"' if standalone else ''
    return f'<svg{ns} viewBox="0 0 120 120"{size}>\n{body}\n</svg>'

def write(chain, title, items, sub="items"):
    d = os.path.join(R, sub, chain)
    os.makedirs(d, exist_ok=True)
    os.makedirs(os.path.join(R, "previews"), exist_ok=True)
    for fn, name, lv, body in items:
        with open(os.path.join(d, fn + ".svg"), "w") as f:
            f.write(svg(body, True) + "\n")
    tiles = "\n".join(f'<div class="tile"><span class="lv">{lv}</span>{svg(body, False)}<div class="nm">{name}</div></div>' for fn, name, lv, body in items)
    html = f'''<!DOCTYPE html>
<html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Merge Orbit {title}</title>
<style>
body{{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}}
h3{{font-size:15px;margin:4px 0 12px}}
.board{{background:radial-gradient(120% 90% at 30% 0%,#1B2048 0%,#141833 60%);border-radius:18px;padding:16px;display:grid;grid-template-columns:repeat(4,1fr);gap:12px;max-width:760px}}
.tile{{background:linear-gradient(160deg,#2A3260,#232A52 45%,#1C2246);border-radius:16px;padding:6px 6px 10px;text-align:center;position:relative;box-shadow:inset 0 1px 0 rgba(255,255,255,.08),inset 0 -3px 6px rgba(0,0,0,.25)}}
.tile svg{{width:100%;height:auto;display:block}}
.lv{{position:absolute;top:6px;left:8px;font-size:11px;font-weight:700;color:#CFD6FF;background:rgba(255,255,255,.1);border-radius:8px;padding:1px 6px}}
.nm{{font-size:12px;margin-top:-2px}}
@media (max-width:520px){{.board{{grid-template-columns:repeat(2,1fr)}}}}
</style></head><body>
<h3>{title} · 입체 v2</h3>
<div class="board">
{tiles}
</div>
</body></html>
'''
    hp = os.path.join(R, "previews", chain + ".html")
    open(hp, "w").write(html)
    rows = (len(items) + 3) // 4
    h = 60 + rows * 205 + 20
    import subprocess
    subprocess.run(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars",
                    f"--window-size=800,{h}", "--force-device-scale-factor=1", "--screenshot=" + os.path.join(R, "previews", chain + ".png"), "file://" + hp],
                   stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    print("wrote", chain, len(items))

def hexmix(a, b, t):
    a = [int(a[i:i+2], 16) for i in (1, 3, 5)]; b = [int(b[i:i+2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x + (y - x) * t):02X}" for x, y in zip(a, b))

def facet_fan(points, c, light, dark, lv=(-0.6, -0.8), stroke=True):
    # gem-like facets: each triangle (c, p_i, p_i+1) shaded by its outward direction vs the light
    out = []
    n = len(points)
    for i in range(n):
        a, b = points[i], points[(i + 1) % n]
        mx, my = (a[0] + b[0]) / 2 - c[0], (a[1] + b[1]) / 2 - c[1]
        L = math.hypot(mx, my) or 1
        dot = (mx * lv[0] + my * lv[1]) / L
        t = (1 - dot) / 2
        col = hexmix(light, dark, t)
        sw = f' stroke="{col}" stroke-width=".6" stroke-linejoin="round"' if stroke else ''
        out.append(f'<polygon points="{a[0]:.1f},{a[1]:.1f} {b[0]:.1f},{b[1]:.1f} {c[0]:.1f},{c[1]:.1f}" fill="{col}"{sw}/>')
    return "".join(out)

def cyl(x, y, w, h, grad, top_fill, ry=None, bottom=True):
    # upright cylinder: body + bottom ellipse + top ellipse
    ry = ry or w * 0.18
    s = f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{grad}"/>'
    if bottom:
        s += f'<ellipse cx="{x+w/2}" cy="{y+h}" rx="{w/2}" ry="{ry}" fill="{grad}"/>'
    s += f'<ellipse cx="{x+w/2}" cy="{y}" rx="{w/2}" ry="{ry}" fill="{top_fill}"/>'
    return s

def lin(p, name, stops, horiz=True):
    x2, y2 = ("1", "0") if horiz else ("0", "1")
    st = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
    return f'<linearGradient id="{p}{name}" x1="0" y1="0" x2="{x2}" y2="{y2}">{st}</linearGradient>'

def rad(p, name, stops, cx=".36", cy=".32", r=".75"):
    st = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
    return f'<radialGradient id="{p}{name}" cx="{cx}" cy="{cy}" r="{r}">{st}</radialGradient>'

METAL_H = [(0, "#8E99C9"), (.3, "#F2F5FF"), (.6, "#B9C3E8"), (1, "#5F6A9B")]
GLASS_H = [(0, "#E9F7FF"), (.25, "#FFFFFF"), (.6, "#BFE6FF"), (1, "#7FB6E6")]
