import os, re, random, subprocess
from art_lib import R, lin, rad, star5_pts, sparkle

# reuse the confirmed Yuri / Vivo drawings from c_yuri_vivo.py without running its file output
_src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "c_yuri_vivo.py")).read()
_ns = {}
exec(compile(_src.split("# ---------------- output ----------------")[0], "c_yuri_vivo.py", "exec"), _ns)
yuri_full, vivo, common, ground, glyph = (_ns[k] for k in ("yuri_full", "vivo", "common", "ground", "glyph"))
VS = 0.96

CREAM = [(0, "#FFFDF4"), (.4, "#FFF1CF"), (1, "#E2C489")]
CREAM_D = [(0, "#F4E2B4"), (1, "#D2AE6C")]


def star_field(seed, n, x0, y0, x1, y1, cols=("#F0B45C", "#FF9AD5", "#8FD3FF"), r=(1.6, 2.6)):
    rnd = random.Random(seed)
    return "".join(f'<polygon points="{star5_pts(rnd.uniform(x0, x1), rnd.uniform(y0, y1), rnd.uniform(*r), rnd.uniform(*r) * .45)}" fill="{rnd.choice(cols)}" opacity=".85"/>' for _ in range(n))


# ---------------- Yuri picnic outfit ----------------
def yuri_picnic(p):
    s = yuri_full(p)
    # suit fabric -> cream with little stars (one canvas-size tile, so the left-lit shading stays continuous)
    def fabric(name, stops, seed):
        st = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
        return (f'<linearGradient id="{p}{name}G" x1="60" y1="0" x2="160" y2="0" gradientUnits="userSpaceOnUse">{st}</linearGradient>'
                f'<pattern id="{p}{name}" patternUnits="userSpaceOnUse" x="0" y="0" width="200" height="260">'
                f'<rect width="200" height="260" fill="url(#{p}{name}G)"/>{star_field(seed, 70, 50, 80, 175, 230)}</pattern>')
    s = re.sub(rf'<linearGradient id="{p}suit".*?</linearGradient>', "", s, count=1)
    s = re.sub(rf'<linearGradient id="{p}suitD".*?</linearGradient>', "", s, count=1)
    s = s.replace("</defs>", fabric("suit", CREAM, 1) + fabric("suitD", CREAM_D, 2) +
                  lin(p, "ribbon", [(0, "#FFC2E6"), (1, "#E07AB8")], horiz=False) +
                  lin(p, "shoe", [(0, "#FFE9A0"), (1, "#D9A040")], horiz=False) +
                  lin(p, "wicker", [(0, "#F2C88A"), (1, "#B98A4C")], horiz=False) + "</defs>", 1)
    # trims recoloured from coral to butter / cream
    for a, b in (("#FFC9B6", "#FFF6DC"), ("#F5B09C", "#F2DDB0"), ("#FFB9A4", "#FFE6A8"), ("#D9725C", "#E0B060"), ("#C4604C", "#C9A060"), ("#FFB9A4", "#FFE6A8")):
        s = s.replace(f'fill="{a}"', f'fill="{b}"').replace(f'stroke="{a}"', f'stroke="{b}"')
    # tool belt -> pink ribbon sash with a bow; no pouches, no wrench
    s = s.replace(f'fill="url(#{p}belt)"', f'fill="url(#{p}ribbon)"')
    s = re.sub(r'<rect x="94" y="187" width="12" height="10" rx="2" fill="url\(#' + p + r'gold\)"/><rect x="97" y="190"[^>]*/>',
               '<path d="M100,192 L88,184 Q84,192 88,200Z M100,192 L112,184 Q116,192 112,200Z" fill="#FF9AD5"/><circle cx="100" cy="192" r="3.6" fill="#FFC2E6"/>'
               '<path d="M98,194 L94,206 M102,194 L108,205" stroke="#E07AB8" stroke-width="3" stroke-linecap="round"/>', s)
    s = re.sub(r'<rect x="74" y="189" width="13" height="14" rx="3" fill="#A9765F"/><rect x="74" y="189" width="13" height="4" rx="2" fill="#C99A82"/>', "", s)
    s = re.sub(r'<rect x="114" y="190" width="11" height="13" rx="3" fill="#8B5E4A"/><rect x="114" y="190" width="11" height="4" rx="2" fill="#A9765F"/>', "", s)
    s = re.sub(r'<g transform="rotate\(14 128 200\)">.*?</g>', "", s, count=1)
    s = s.replace(f'fill="url(#{p}boot)"', f'fill="url(#{p}shoe)"').replace('stroke="#B9AEDD"', 'stroke="#FFF6DC"')
    # round collar + star brooch
    s = s.replace(f'<path d="M76,128 Q100,116 124,128"', '<path d="M80,134 Q90,146 100,138 Q110,146 120,134" stroke="#FFFDF4" stroke-width="3" fill="none"/><path d="M76,128 Q100,116 124,128"', 1)
    # picnic basket in the free (left) hand
    basket = (f'<path d="M54,196 Q67,178 80,196" stroke="#B98A4C" stroke-width="3" fill="none"/>'
              f'<path d="M50,196 L84,196 L80,216 Q67,220 54,216Z" fill="url(#{p}wicker)"/>'
              '<path d="M52,202 L82,202 M53,208 L81,208" stroke="#B98A4C" stroke-width="1.2" opacity=".7"/>'
              '<path d="M50,196 L84,196 L82,200 L52,200Z" fill="#FF9AD5"/><path d="M56,196 l4,4 4,-4 4,4 4,-4 4,4 4,-4 4,4" stroke="#fff" stroke-width="1.4" fill="none"/>'
              '<circle cx="62" cy="192" r="4" fill="#FF6A7A"/><rect x="70" y="186" width="8" height="10" rx="2" fill="#FFF3D6"/>')
    hand = f'<circle cx="67" cy="190" r="8" fill="url(#{p}skin)"/>'
    assert hand in s
    s = s.replace(hand, basket + hand, 1)
    return s


# ---------------- Vivo picnic paint ----------------
def vivo_picnic(p, cx, cy, expr, sc):
    g = vivo(p, cx, cy, expr, sc)
    body_old = lin(p, "body", [(0, "#E6FBF5"), (.35, "#9FE3D0"), (.8, "#6BB8A6"), (1, "#4E9484")])
    dome_old = rad(p, "dome", [(0, "#F2FFFB"), (.6, "#A9E8D8"), (1, "#6BB8A6")], cx=".4", cy=".3", r=".8")
    assert body_old in g and dome_old in g
    g = g.replace(body_old, lin(p, "body", [(0, "#FFFDF0"), (.35, "#FFEDB0"), (.8, "#EBC46C"), (1, "#C49444")]))
    g = g.replace(dome_old, rad(p, "dome", [(0, "#FFFFF8"), (.6, "#FFF0BC"), (1, "#EBC46C")], cx=".4", cy=".3", r=".8"))
    g = g.replace('stroke="#4E9484"', 'stroke="#C49444"').replace('fill="#E6FBF5"', 'fill="#FFFDF0"')
    # fresh paint: no rust (grandma's star sticker stays)
    g = re.sub(r'<path d="M24,30 q6,-4 10,2[^>]*/><circle cx="-30" cy="-6"[^>]*/><path d="M-34,34[^>]*/>', "", g)
    stars = star_field(5, 6, -37, -14, -31, 26, r=(1.8, 2.6)) + star_field(6, 6, 31, -14, 37, 26, r=(1.8, 2.6))
    stars += star_field(7, 7, -24, -40, 24, -28, r=(1.6, 2.4)) + star_field(8, 4, -12, 30, 30, 40, r=(1.6, 2.2))
    anchor = '<path d="M-38,30 Q0,40 38,30"'
    assert anchor in g
    g = g.replace(anchor, stars + anchor, 1)
    return g


def thumb(p, inner, halo):
    return (f'<defs>{rad(p, "th", [(0, halo), (.6, halo + "55"), (1, halo + "00")], cx=".5", cy=".5", r=".5")}</defs>'
            f'<rect width="200" height="200" rx="28" fill="#232A52"/><circle cx="100" cy="104" r="96" fill="url(#{p}th)"/>'
            + inner + sparkle(30, 34, 7) + sparkle(172, 44, 5, .8) + sparkle(168, 170, 6, .7))


def svgdoc(vb, body, w, h):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}" width="{w}" height="{h}">\n{body}\n</svg>\n'


def main():
    yd = os.path.join(R, "characters", "yuri", "outfits"); vd = os.path.join(R, "characters", "vivo", "paints")
    os.makedirs(yd, exist_ok=True); os.makedirs(vd, exist_ok=True)
    vfull = lambda p, fn, e: f'<defs>{common(p)}</defs>' + ground(p, 100, 246, 70 * VS) + fn(p, 100, 174, e, VS)
    yp = yuri_picnic("yp_")
    open(os.path.join(yd, "picnic.svg"), "w").write(svgdoc("0 0 200 260", yp, 400, 520))
    open(os.path.join(vd, "picnic.svg"), "w").write(svgdoc("0 0 200 260", vfull("vp_", vivo_picnic, "joy"), 400, 520))
    yt = thumb("ypt_", f'<g transform="translate(10 -8) scale(.9)">{yuri_picnic("ypt")}</g>', "#FFE9A0")
    vt = thumb("vpt_", f'<defs>{common("vpq_")}</defs>' + vivo_picnic("vpq_", 100, 110, "joy", 1.25), "#FFE9A0")
    open(os.path.join(yd, "picnic-thumb.svg"), "w").write(svgdoc("0 0 200 200", yt, 400, 400))
    open(os.path.join(vd, "picnic-thumb.svg"), "w").write(svgdoc("0 0 200 200", vt, 400, 400))

    def tile(vb, body, label, w=200):
        return f'<div class="t" style="width:{w}px"><svg viewBox="{vb}">{body}</svg><div class="n">{label}</div></div>'
    row1 = (tile("0 0 200 260", yuri_full("q1_"), "유리 기본 정비복") + tile("0 0 200 260", yuri_picnic("q2_"), "유리 별빛 소풍 의상") +
            tile("0 0 200 260", vfull("q3_", vivo, "joy"), "비보 기본 민트") + tile("0 0 200 260", vfull("q4_", vivo_picnic, "joy"), "비보 별빛 소풍 페인트"))
    row2 = (tile("0 0 200 200", thumb("q5_", f'<g transform="translate(10 -8) scale(.9)">{yuri_picnic("q5y")}</g>', "#FFE9A0"), "상점 썸네일 · 유리", 150) +
            tile("0 0 200 200", thumb("q6_", f'<defs>{common("q6v")}</defs>' + vivo_picnic("q6v", 100, 110, "joy", 1.25), "#FFE9A0"), "상점 썸네일 · 비보", 150))
    html = f'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>Merge Orbit 시즌 1 꾸미기</title><style>
body{{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}}
h3{{font-size:15px;margin:8px 0}}.row{{display:flex;flex-wrap:wrap;gap:10px;align-items:flex-end;background:#141833;border-radius:16px;padding:12px;max-width:900px;margin-bottom:12px}}
.t{{background:linear-gradient(160deg,#2A3260,#232A52 45%,#1C2246);border-radius:14px;padding:4px 4px 8px;text-align:center}}.t svg{{width:100%;height:auto;display:block}}.n{{font-size:12px;color:#CFD6FF}}
</style></head><body>
<h3>시즌 1 "별빛 소풍" 꾸미기 · 기본과 비교</h3><div class="row">{row1}</div><div class="row">{row2}</div></body></html>'''
    hp = os.path.join(R, "previews", "season1-cosmetics.html")
    open(hp, "w").write(html)
    subprocess.run(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=940,620",
                    "--screenshot=" + os.path.join(R, "previews", "season1-cosmetics.png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    print("ok")


if __name__ == "__main__":
    main()
