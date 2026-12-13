import math, os, re, random, subprocess
from art_lib import R, lin, rad, star5_pts, sparkle
import c_cosmetics_s1 as S1
import c_customers as CU

yuri_full, vivo, common, ground, VS = S1.yuri_full, S1.vivo, S1.common, S1.ground, S1.VS
thumb, svgdoc, star_field = S1.thumb, S1.svgdoc, S1.star_field


def fabric(p, name, stops, deco):
    st = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
    return (f'<linearGradient id="{p}{name}G" x1="60" y1="0" x2="160" y2="0" gradientUnits="userSpaceOnUse">{st}</linearGradient>'
            f'<pattern id="{p}{name}" patternUnits="userSpaceOnUse" x="0" y="0" width="200" height="260">'
            f'<rect width="200" height="260" fill="url(#{p}{name}G)"/>{deco}</pattern>')


def recolor_suit(p, s, suit, suitD, deco1, deco2, trims, extra_defs=""):
    s = re.sub(rf'<linearGradient id="{p}suit".*?</linearGradient>', "", s, count=1)
    s = re.sub(rf'<linearGradient id="{p}suitD".*?</linearGradient>', "", s, count=1)
    s = s.replace("</defs>", fabric(p, "suit", suit, deco1) + fabric(p, "suitD", suitD, deco2) + extra_defs + "</defs>", 1)
    for a, b in trims:
        s = s.replace(f'fill="{a}"', f'fill="{b}"').replace(f'stroke="{a}"', f'stroke="{b}"')
    return s


CORAL_TRIMS = ("#FFC9B6", "#F5B09C", "#FFB9A4", "#D9725C", "#C4604C")


# ---------------- season 2: Frostia winter festival ----------------
def quilt(seed):
    # padded-jacket seams + a few tiny snow dots
    s = "".join(f'<path d="M40,{y} Q100,{y+3} 180,{y}" stroke="#FFFFFF" stroke-width="1.6" fill="none" opacity=".75"/>'
                f'<path d="M40,{y+1.6} Q100,{y+4.6} 180,{y+1.6}" stroke="#7FB6E6" stroke-width=".8" fill="none" opacity=".45"/>' for y in range(136, 236, 11))
    rnd = random.Random(seed)
    return s + "".join(f'<circle cx="{rnd.uniform(55, 170):.0f}" cy="{rnd.uniform(130, 230):.0f}" r="1" fill="#fff" opacity=".9"/>' for _ in range(24))


def fur(cx, cy, r, col="#FFFFFF", shade="#CFE6F7"):
    s = f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{shade}"/>'
    for i in range(8):
        a = math.radians(i * 45)
        s += f'<circle cx="{cx + r*.55*math.cos(a):.1f}" cy="{cy + r*.55*math.sin(a):.1f}" r="{r*.5:.1f}" fill="{col}"/>'
    return s + f'<circle cx="{cx - r*.25:.1f}" cy="{cy - r*.3:.1f}" r="{r*.35:.1f}" fill="#fff"/>'


def yuri_winter(p):
    s = yuri_full(p)
    s = recolor_suit(p, s, [(0, "#FFFFFF"), (.45, "#D6EEFF"), (1, "#7FB2E0")], [(0, "#BFE0FA"), (1, "#6E9CCF")],
                     quilt(1), quilt(2), [(a, b) for a, b in zip(CORAL_TRIMS, ("#FFFFFF", "#E6F4FF", "#FFFFFF", "#7FB2E0", "#6E9CCF"))],
                     lin(p, "snowboot", [(0, "#FFFFFF"), (1, "#B9D4EE")], horiz=False) + lin(p, "band", [(0, "#BFEAFF"), (1, "#5A9AE0")], horiz=False))
    s = s.replace(f'fill="url(#{p}boot)"', f'fill="url(#{p}snowboot)"')
    # fur trims on boots, cuffs and hem
    s = s.replace('<path d="M76,229 Q80,225 88,225"', fur(80, 226, 4.6) + fur(90, 225, 4.6) + fur(110, 225, 4.6) + fur(120, 226, 4.6) + '<path d="M76,229 Q80,225 88,225"', 1)
    s = s.replace('<rect x="57" y="164" width="21" height="8" rx="4" fill="#FFFFFF"/>', fur(61, 168, 4.4) + fur(68, 168, 4.4) + fur(75, 168, 4.4), 1)
    # pom-pom earmuffs over the helmet: a blue band arching across the top, fluffy muffs on each side
    muffs = ('<path d="M45,62 C44,-2 156,-2 155,62" stroke="#5A9AE0" stroke-width="7" fill="none" stroke-linecap="round"/>'
             '<path d="M45,62 C44,-2 156,-2 155,62" stroke="#BFEAFF" stroke-width="3" fill="none" stroke-linecap="round" opacity=".8"/>'
             + fur(42, 70, 15) + fur(158, 70, 15, "#F4FAFF", "#B9D4EE") + fur(100, 15, 8)
             + '<circle cx="42" cy="70" r="6" fill="#8FD3FF" opacity=".55"/><circle cx="158" cy="70" r="6" fill="#8FD3FF" opacity=".55"/>')
    return s + muffs


def vivo_paint(p, cx, cy, expr, sc, body, dome, band, rivet, deco):
    g = vivo(p, cx, cy, expr, sc)
    body_old = lin(p, "body", [(0, "#E6FBF5"), (.35, "#9FE3D0"), (.8, "#6BB8A6"), (1, "#4E9484")])
    dome_old = rad(p, "dome", [(0, "#F2FFFB"), (.6, "#A9E8D8"), (1, "#6BB8A6")], cx=".4", cy=".3", r=".8")
    assert body_old in g and dome_old in g
    g = g.replace(body_old, lin(p, "body", body)).replace(dome_old, rad(p, "dome", dome, cx=".4", cy=".3", r=".8"))
    g = g.replace('stroke="#4E9484"', f'stroke="{band}"').replace('fill="#E6FBF5"', f'fill="{rivet}"')
    g = re.sub(r'<path d="M24,30 q6,-4 10,2[^>]*/><circle cx="-30" cy="-6"[^>]*/><path d="M-34,34[^>]*/>', "", g)
    anchor = '<path d="M-38,30 Q0,40 38,30"'
    assert anchor in g
    return g.replace(anchor, deco + anchor, 1)


def flake_deco():
    s = ""
    for x, y, r in ((-34, -10, 3.6), (-34, 10, 2.8), (34, -6, 3.4), (34, 16, 2.8), (-14, -36, 3), (10, -40, 2.4), (22, -32, 3.2), (-2, 36, 3), (24, 34, 2.4)):
        s += CU.snowflake(x, y, r, .95, "#5AAEE8", .9)
    return s


def vivo_winter(p, cx, cy, expr, sc):
    return vivo_paint(p, cx, cy, expr, sc, [(0, "#FFFFFF"), (.4, "#F2F8FF"), (.8, "#C9DEF5"), (1, "#8FB2DA")],
                      [(0, "#FFFFFF"), (.6, "#EEF6FF"), (1, "#C9DEF5")], "#8FB2DA", "#FFFFFF", flake_deco())


# ---------------- season 3: Verdun blossom-spore festival ----------------
def flower(cx, cy, r, petal="#FF9AD5", centre="#FFE08A"):
    s = "".join(f'<ellipse cx="{cx}" cy="{cy - r*.55:.1f}" rx="{r*.42:.1f}" ry="{r*.6:.1f}" fill="{petal}" transform="rotate({a} {cx} {cy})"/>' for a in range(0, 360, 72))
    return s + f'<circle cx="{cx}" cy="{cy}" r="{r*.32:.1f}" fill="{centre}"/>'


def spores(seed, n, x0, y0, x1, y1, cols=("#FFF6B8", "#FFFFFF", "#FFB3E0")):
    rnd = random.Random(seed)
    return "".join(f'<circle cx="{rnd.uniform(x0, x1):.1f}" cy="{rnd.uniform(y0, y1):.1f}" r="{rnd.uniform(.8, 1.6):.1f}" fill="{rnd.choice(cols)}" opacity=".9"/>' for _ in range(n))


def yuri_blossom(p):
    s = yuri_full(p)
    s = recolor_suit(p, s, [(0, "#F4FFE0"), (.45, "#C8F09A"), (1, "#7FB85A")], [(0, "#A8DA80"), (1, "#5E9A44")],
                     spores(1, 40, 55, 130, 170, 230), spores(2, 20, 70, 195, 130, 230),
                     [(a, b) for a, b in zip(CORAL_TRIMS, ("#E6FFC8", "#C8EBA8", "#F4FFE0", "#7FB85A", "#5E9A44"))],
                     lin(p, "gboot", [(0, "#C99A82"), (1, "#6E4636")], horiz=False))
    s = s.replace(f'fill="url(#{p}boot)"', f'fill="url(#{p}gboot)"')
    # little flower patch on the chest pocket
    s = s.replace('<circle cx="113.5" cy="148" r="1" fill="#F0B45C"/>', flower(113.5, 152, 4.4), 1)
    # flower crown resting on top of the helmet
    crown = ""
    for i, a in enumerate(range(-160, -15, 16)):
        r = math.radians(a)
        x, y = 100 + 55 * math.cos(r), 70 + 55 * math.sin(r)
        crown += CU.leaf(round(x, 1), round(y, 1), a + 70, 10, 4, "#A8F0C4", "#55B98C")
    crown += '<path d="M47,52 C52,20 148,20 153,52" stroke="#55B98C" stroke-width="3" fill="none" opacity=".8"/>'
    cols = ("#FF9AD5", "#FFFFFF", "#FFE08A", "#FFB3E0", "#C9A8FF")
    for i, a in enumerate(range(-152, -20, 22)):
        r = math.radians(a)
        x, y = 100 + 56 * math.cos(r), 70 + 56 * math.sin(r)
        crown += flower(round(x, 1), round(y, 1), 7 if i % 2 == 0 else 5.6, cols[i % len(cols)], "#FFE08A" if cols[i % len(cols)] != "#FFE08A" else "#FF9AD5")
    return s + crown + spores(3, 10, 40, 10, 160, 60)


def blossom_deco():
    s = ""
    for x, y, r, c in ((-33, -8, 4, "#FF9AD5"), (34, 4, 4.4, "#FFB3E0"), (-33, 18, 3.2, "#FFFFFF"), (-12, -37, 3.6, "#FF9AD5"), (16, -38, 3, "#FFFFFF"), (26, 34, 3.4, "#FF9AD5")):
        s += flower(x, y, r, c)
    return s + spores(9, 22, -37, -42, 37, 40, ("#FFF6B8", "#FFFFFF", "#FFE08A"))


def vivo_blossom(p, cx, cy, expr, sc):
    return vivo_paint(p, cx, cy, expr, sc, [(0, "#F4FFE0"), (.35, "#D2F5A8"), (.8, "#90C86A"), (1, "#5E9A44")],
                      [(0, "#FBFFF0"), (.6, "#DDF7BC"), (1, "#90C86A")], "#5E9A44", "#F4FFE0", blossom_deco())


# ---------------- output ----------------
def main():
    yd = os.path.join(R, "characters", "yuri", "outfits"); vd = os.path.join(R, "characters", "vivo", "paints")
    os.makedirs(yd, exist_ok=True); os.makedirs(vd, exist_ok=True)
    vfull = lambda p, fn, e: f'<defs>{common(p)}</defs>' + ground(p, 100, 246, 70 * VS) + fn(p, 100, 174, e, VS)
    ythumb = lambda p, fn, halo: thumb(p + "t_", f'<g transform="translate(10 -2) scale(.9)">{fn(p)}</g>', halo)
    vthumb = lambda p, fn, halo: thumb(p + "t_", f'<defs>{common(p)}</defs>' + fn(p, 100, 110, "joy", 1.25), halo)
    sets = [("winter", yuri_winter, vivo_winter, "#BFEAFF"), ("blossom", yuri_blossom, vivo_blossom, "#FFC2E6")]
    for name, yf, vf, halo in sets:
        open(os.path.join(yd, f"{name}.svg"), "w").write(svgdoc("0 0 200 260", yf(f"y{name[:2]}_"), 400, 520))
        open(os.path.join(vd, f"{name}.svg"), "w").write(svgdoc("0 0 200 260", vfull(f"v{name[:2]}_", vf, "joy"), 400, 520))
        open(os.path.join(yd, f"{name}-thumb.svg"), "w").write(svgdoc("0 0 200 200", ythumb(f"y{name[:2]}t", yf, halo), 400, 400))
        open(os.path.join(vd, f"{name}-thumb.svg"), "w").write(svgdoc("0 0 200 200", vthumb(f"v{name[:2]}t", vf, halo), 400, 400))

    def tile(vb, body, label, w=170):
        return f'<div class="t" style="width:{w}px"><svg viewBox="{vb}">{body}</svg><div class="n">{label}</div></div>'
    ys = [("기본 정비복", yuri_full), ("시즌 1 별빛 소풍", S1.yuri_picnic), ("시즌 2 겨울 축제", yuri_winter), ("시즌 3 꽃포자 축제", yuri_blossom)]
    vs = [("기본 민트", vivo), ("시즌 1 별빛 소풍", S1.vivo_picnic), ("시즌 2 겨울 축제", vivo_winter), ("시즌 3 꽃포자 축제", vivo_blossom)]
    row1 = "".join(tile("0 0 200 260", fn(f"qy{i}_"), "유리 · " + n) for i, (n, fn) in enumerate(ys))
    row2 = "".join(tile("0 0 200 260", vfull(f"qv{i}_", fn, "joy"), "비보 · " + n) for i, (n, fn) in enumerate(vs))
    row3 = "".join(tile("0 0 200 200", ythumb(f"qa{i}", yf, h), f"썸네일 · 유리 {n}", 130) + tile("0 0 200 200", vthumb(f"qb{i}", vf, h), f"썸네일 · 비보 {n}", 130)
                   for i, (n, yf, vf, h) in enumerate((("시즌 2", yuri_winter, vivo_winter, "#BFEAFF"), ("시즌 3", yuri_blossom, vivo_blossom, "#FFC2E6"))))
    html = f'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>Merge Orbit 시즌 2·3 꾸미기</title><style>
body{{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}}
h3{{font-size:15px;margin:8px 0}}.row{{display:flex;flex-wrap:wrap;gap:10px;align-items:flex-end;background:#141833;border-radius:16px;padding:12px;max-width:760px;margin-bottom:12px}}
.t{{background:linear-gradient(160deg,#2A3260,#232A52 45%,#1C2246);border-radius:14px;padding:4px 4px 8px;text-align:center}}.t svg{{width:100%;height:auto;display:block}}.n{{font-size:11px;color:#CFD6FF}}
</style></head><body>
<h3>시즌 2 "프로스티아 겨울 축제" · 시즌 3 "버던 꽃포자 축제" (기본, 시즌 1과 비교)</h3>
<div class="row">{row1}</div><div class="row">{row2}</div><div class="row">{row3}</div></body></html>'''
    hp = os.path.join(R, "previews", "season2-3-cosmetics.html")
    open(hp, "w").write(html)
    subprocess.run(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=800,1000",
                    "--screenshot=" + os.path.join(R, "previews", "season2-3-cosmetics.png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    print("ok")


if __name__ == "__main__":
    main()
