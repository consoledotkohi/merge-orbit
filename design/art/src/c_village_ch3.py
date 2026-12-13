# Chapter 3 village: 버던 (mushroom forest). Mossy green + warm caps + glowing teal spores.
import math, random
from village_kit import *

MOSS, MOSSD = "#8FD69A", "#4E9E6A"
CAP, CAP2, GLOW = "#FF7E7E", "#FFB46B", "#7FFFD8"
STEM = "#F3E2C8"

def cap(cx, yb, rx, ry, c, st, dots=True, d=4):
    c = tone(c, st)
    s = f'<path d="M{cx-rx},{yb} Q{cx-rx},{yb-ry} {cx},{yb-ry} Q{cx+rx},{yb-ry} {cx+rx},{yb} Z" fill="{darken(c, .25)}" transform="translate({d*.5} {d*.4})"/>'
    s += f'<path d="M{cx-rx},{yb} Q{cx-rx},{yb-ry} {cx},{yb-ry} Q{cx+rx},{yb-ry} {cx+rx},{yb} Z" fill="{c}"/>'
    s += f'<path d="M{cx-rx},{yb} Q{cx},{yb+ry*.18:.1f} {cx+rx},{yb}" fill="{darken(c, .3)}"/>'
    s += f'<path d="M{cx-rx*.7:.1f},{yb-ry*.4:.1f} Q{cx-rx*.5:.1f},{yb-ry*.85:.1f} {cx-rx*.05:.1f},{yb-ry*.9:.1f}" stroke="#fff" stroke-width="1.8" fill="none" opacity=".55" stroke-linecap="round"/>'
    if dots:
        s += "".join(f'<ellipse cx="{cx+dx*rx:.1f}" cy="{yb-dy*ry:.1f}" rx="{rx*.1:.1f}" ry="{rx*.07:.1f}" fill="{tone("#FFF4E8", st)}"/>' for dx, dy in ((-.45, .5), (.1, .72), (.5, .45), (-.1, .35)))
    return s

def stem(cx, y0, y1, w, st):
    c = tone(STEM, st)
    return f'<path d="M{cx-w/2},{y1} Q{cx-w*.35:.1f},{(y0+y1)/2} {cx-w*.4:.1f},{y0} L{cx+w*.4:.1f},{y0} Q{cx+w*.35:.1f},{(y0+y1)/2} {cx+w/2},{y1}Z" fill="{c}"/><path d="M{cx+w*.15:.1f},{y0} Q{cx+w*.2:.1f},{(y0+y1)/2} {cx+w/2},{y1} L{cx+w*.3:.1f},{y1}Z" fill="{darken(c, .18)}"/>'

def shroom(p, cx, yb, h, r, c, st, glow=False):
    s = stem(cx, yb - h, yb, r * .5, st) + cap(cx, yb - h, r, r * .8, c, st, dots=not glow, d=2)
    if glow and st:
        s = f'<ellipse cx="{cx}" cy="{yb-h-r*.3:.1f}" rx="{r*1.6:.1f}" ry="{r*1.2:.1f}" fill="{c}" opacity=".45" filter="url(#{p}glow)"/>' + s
    return s

def moss_base(p, st, x0, x1, y=90):
    c = tone(MOSS, st)
    return (f'<path d="M{x0},{y} Q{x0+4},{y-6} {x0+14},{y-6} L{x1-14},{y-6} Q{x1-4},{y-6} {x1},{y} Z" fill="{c}"/>'
            f'<rect x="{x0}" y="{y}" width="{x1-x0}" height="4" rx="2" fill="{darken(c, .35)}"/>'
            + "".join(f'<path d="M{x},{y-5} l1.5,-4 l1.5,4" fill="{lighten(c, .2)}"/>' for x in range(x0 + 8, x1 - 8, 11)))

def spores(p, pts, c=GLOW):
    return "".join(f'<circle cx="{x}" cy="{y}" r="{r*2.4:.1f}" fill="{c}" opacity=".45" filter="url(#{p}glow)"/><circle cx="{x}" cy="{y}" r="{r}" fill="#EFFFF8"/>' for x, y, r in pts)

def b_pad(p, st, mx):
    s = defs_for(p, st) + ground(p, 90) + moss_base(p, st, 16, 104)
    s += stem(60, 56, 88, 22, st)
    if st == 0:
        c = tone("#C9A08A", 0)
        s += f'<path d="M22,58 Q24,40 60,38 Q90,40 98,56 L84,60 L78,52 L70,60 L50,56 L40,62Z" fill="{c}"/><path d="M50,46 l6,3 l-4,4z M74,46 l5,4 l-6,2z" fill="#141833" opacity=".6"/>'
        s += rubble(0, ((88, 90, 5), (26, 90, 4)), "#C9A08A")
        return s
    s += cap(60, 58, 42, 22, "#D98A6A", st, dots=False, d=5)
    # landing deck on top of cap
    s += f'<ellipse cx="60" cy="44" rx="26" ry="6" fill="{tone("#F3E2C8", st)}"/><ellipse cx="60" cy="44" rx="18" ry="4" fill="none" stroke="{tone("#F0B45C", st)}" stroke-width="1.6" stroke-dasharray="4 3"/>'
    s += f'<path d="M55,44 L65,44 M60,41.5 L60,46.5" stroke="{tone("#F0B45C", st)}" stroke-width="1.6"/>'
    s += win(p, 54, 68, 12, 10, st, mx, 5)
    if st == 1: s += patch(80, 50, 7, 5)
    if st >= 2:
        for a in range(200, 345, 24):
            x, y = 60 + 40 * math.cos(math.radians(a)), 57 + 10 * math.sin(math.radians(a)) + 2
            s += glowdot(p, round(x, 1), round(y + 4, 1), GLOW, 1.4)
    if st == 3:
        s += f'<ellipse cx="60" cy="40" rx="20" ry="8" fill="{GLOW}" opacity=".35" filter="url(#{p}glow)"/>' + spores(p, ((24, 30, 1.4), (96, 26, 1.2), (82, 16, 1), (34, 18, 1)))
        s += beacon(p, 60, 28, "#FFC46B", 2.2) + f'<path d="M60,38 L60,31" stroke="#B9C3E8" stroke-width="1.4"/>'
    return s

def b_farm(p, st, mx):
    s = defs_for(p, st, lin(p, "jar", [(0, "#E9FFF8"), (.4, "#FFFFFF"), (1, "#7FD8C0")])) + ground(p, 90)
    soil = "#8A6046"
    for i, y in enumerate((70, 82)):
        x0 = 18 + i * 4
        s += blk(x0, y, 56, 8, soil, st, 4) + f'<rect x="{x0}" y="{y}" width="56" height="2" fill="{tone("#5A3E2E", st)}"/>'
        if st == 0:
            s += "".join(f'<path d="M{x},{y} l-1,-4 M{x},{y} l2,-3" stroke="#7A6F62" stroke-width="1.2"/>' for x in range(x0 + 8, x0 + 56, 12))
        else:
            n = {1: 2, 2: 4, 3: 5}[st]
            for k in range(n):
                x = x0 + 8 + k * 11
                c = (CAP, CAP2, "#FF9AD5")[(k + i) % 3]
                s += shroom(p, x, y + 1, 4 + (st - 1) * 2, 3 + st * .8, c, st)
    # spore jar
    s += blk(80, 74, 18, 16, "#9AA3CC", st, 4)
    if st == 0:
        s += f'<path d="M82,74 L82,56 L90,52 L96,58 L96,74" stroke="{tone("#B9C3E8", 0)}" stroke-width="1.4" fill="none"/>' + rubble(0, ((84, 92, 3),), "#BFE6FF")
        return s
    s += f'<rect x="82" y="48" width="14" height="26" rx="5" fill="url(#{p}jar)" opacity=".85"/><rect x="81" y="46" width="16" height="4" rx="1.5" fill="{tone("#B9C3E8", st)}"/>'
    if st >= 2:
        s += f'<rect x="80" y="50" width="18" height="24" rx="6" fill="{GLOW}" opacity=".35" filter="url(#{p}glow)"/>' + spores(p, ((86, 62, 1.2), (91, 56, 1), (89, 68, 1.1)))
    if st == 1: s += patch(84, 78, 6, 5)
    if st == 3:
        s += spores(p, ((30, 50, 1.3), (52, 44, 1.1), (70, 52, 1.2), (40, 36, 1))) + finale(p, st, mx, ((104, 34, 2.8), (16, 40, 2.6)))
    return s

def b_camp(p, st, mx):
    s = defs_for(p, st, f'<pattern id="{p}cv" width="8" height="8" patternUnits="userSpaceOnUse"><rect width="8" height="8" fill="{tone("#F3D9B0", st)}"/><rect width="4" height="8" fill="{tone("#E9B87A", st)}"/></pattern>') + ground(p, 90)
    if st == 0:
        s += f'<path d="M22,90 L40,74 L52,82 L66,70 L84,90Z" fill="{tone("#F3D9B0", 0)}"/><path d="M40,74 L44,90 M66,70 L62,90" stroke="{tone("#A9765F", 0)}" stroke-width="1.4"/>'
        s += f'<g transform="rotate(-30 92 86)"><rect x="84" y="80" width="18" height="6" rx="2" fill="{tone("#A9765F", 0)}"/></g>' + rubble(0, ((30, 92, 4),), "#A9765F")
        s += f'<circle cx="96" cy="88" r="3" fill="{tone("#A9765F", 0)}"/>'
        return s
    # tent
    s += f'<path d="M24,90 L54,40 L60,46 L36,90Z" fill="{tone("#C9905A", st)}"/>'
    s += f'<path d="M36,90 L60,46 L88,90Z" fill="url(#{p}cv)"/><path d="M60,46 L88,90 L94,86 L64,42Z" fill="{darken(tone("#E9B87A", st), .25)}"/>'
    s += f'<path d="M54,90 L60,64 L68,90Z" fill="#2A1E3A"/>'
    s += f'<path d="M57,40 L57,30" stroke="{tone("#A9765F", st)}" stroke-width="1.4"/>'
    s += f'<path d="M57,30 L68,33 L57,36Z" fill="{tone("#FF7E7E", st)}"/>'
    # wagon crates
    s += blk(90, 78, 12, 12, "#F0B45C", st, 3) + blk(92, 68, 9, 9, "#8FD69A", st, 3)
    if st == 1: s += patch(70, 72, 6, 6)
    if st >= 2:
        # campfire + lantern
        s += f'<ellipse cx="18" cy="90" rx="8" ry="2.4" fill="#5A3E2E"/><path d="M14,90 Q16,80 18,84 Q20,78 22,90Z" fill="#FFB45C"/><path d="M16,90 Q18,84 20,90Z" fill="#FFE08A"/>'
        s += f'<circle cx="18" cy="84" r="9" fill="#FFB45C" opacity=".4" filter="url(#{p}glow)"/>'
        s += f'<path d="M64,56 L74,56" stroke="#8A6A5A" stroke-width="1"/>' + beacon(p, 74, 59, "#FFC46B", 1.6)
    if st == 3:
        s += f'<path d="M57,32 Q40,40 24,52 M57,32 Q76,40 96,52" stroke="#8A6A5A" stroke-width=".7" fill="none"/>'
        for i, (x, y) in enumerate(((50, 36), (42, 41), (34, 47), (64, 36), (72, 41), (80, 46), (88, 50))):
            c = (CAP, LIT, GLOW, "#FF9AD5")[i % 4]
            s += f'<path d="M{x-2},{y} L{x+2},{y} L{x},{y+4}Z" fill="{c}"/>'
        s += finale(p, st, mx, ((104, 30, 3), (16, 30, 2.6)))
    return s

def b_tree(p, st, mx):
    s = defs_for(p, st) + ground(p, 80)
    bark = tone("#9A6A4E", st)
    s += f'<path d="M48,92 Q50,70 52,54 L68,54 Q70,70 74,92 Q66,88 60,92 Q54,88 48,92Z" fill="{bark}"/><path d="M62,54 L68,54 Q70,70 74,92 L66,90 Q66,70 62,54Z" fill="{darken(bark, .25)}"/>'
    s += f'<path d="M48,92 Q40,90 36,94 M74,92 Q82,90 86,94" stroke="{bark}" stroke-width="3" fill="none" stroke-linecap="round"/>'
    # canopy (big mushroom cap behind)
    s += cap(60, 34, 40, 22, "#C77AE0", st, dots=True, d=4)
    s += stem(60, 34, 54, 12, st) if st == 0 else ""
    if st == 0:
        s += f'<path d="M34,56 L52,54 L50,58 L36,62Z" fill="{tone("#C9905A", 0)}"/><path d="M72,52 L84,58 L80,60Z" fill="{tone("#C9905A", 0)}"/>'
        s += f'<path d="M58,92 L56,62" stroke="{tone("#C9905A", 0)}" stroke-width="1.2" stroke-dasharray="2 3"/>' + rubble(0, ((84, 92, 4),), "#C9905A")
        return s
    # platform + cabin
    s += f'<path d="M30,58 L90,58 L94,54 L34,54Z" fill="{tone("#E0B07A", st)}"/><rect x="30" y="58" width="60" height="4" fill="{tone("#A9765F", st)}"/>'
    s += blk(40, 38, 34, 16, "#F3D9B0", st, 5) + gable(36, 78, 39, 26, "#8FD69A", st, 5)
    s += win(p, 46, 42, 7, 7, st, mx) + win(p, 61, 42, 7, 7, st, mx)
    # ladder
    s += f'<path d="M80,62 L84,92 M86,62 L90,92" stroke="{tone("#C9905A", st)}" stroke-width="1.4"/>' + "".join(f'<path d="M{80+(y-62)*.13:.1f},{y} L{86+(y-62)*.13:.1f},{y}" stroke="{tone("#C9905A", st)}" stroke-width="1.2"/>' for y in range(66, 92, 6))
    if st == 1: s += patch(66, 30, 6, 5)
    if st == 3:
        s += f'<path d="M30,58 Q20,64 10,60" stroke="#C9905A" stroke-width="1.2" fill="none"/>' + "".join(f'<path d="M{x},{y} L{x},{y+5}" stroke="#C9905A" stroke-width="1"/>' for x, y in ((14, 60), (20, 61), (26, 60)))
        s += beacon(p, 32, 64, "#FFC46B", 1.6) + beacon(p, 92, 64, GLOW, 1.4) + spores(p, ((22, 30, 1.2), (100, 26, 1.1)))
    elif st == 2:
        s += beacon(p, 32, 64, "#FFC46B", 1.6)
    return s

def b_glow(p, st, mx):
    s = defs_for(p, st) + ground(p, 86) + moss_base(p, st, 20, 100)
    # little fence
    fc = tone("#C9905A", st)
    s += "".join(f'<rect x="{x}" y="78" width="2.4" height="10" rx="1" fill="{fc}"/>' for x in (22, 32, 88, 98)) + f'<path d="M22,81 L34,81 M88,81 L100,81" stroke="{fc}" stroke-width="1.4"/>'
    if st == 0:
        s += "".join(stem(x, 88 - h, 88, 4, 0) + f'<path d="M{x-4},{88-h} Q{x},{88-h-4} {x+4},{88-h}Z" fill="{tone("#7A88A8", 0)}"/>' for x, h in ((46, 10), (58, 14), (70, 9)))
        s += rubble(0, ((80, 90, 4),), "#7A88A8")
        return s
    cfg = {1: [(52, 12, 7, "#5FE0D0"), (68, 9, 5, "#B58CFF")],
           2: [(44, 12, 7, "#5FE0D0"), (60, 20, 10, "#7FFFD8"), (76, 13, 7, "#B58CFF")],
           3: [(40, 14, 8, "#5FE0D0"), (58, 26, 13, "#7FFFD8"), (78, 16, 9, "#B58CFF"), (50, 8, 5, "#FF9AD5"), (88, 8, 5, "#5FE0D0")]}[st]
    for x, h, r, c in sorted(cfg, key=lambda t: -t[1]):
        s += shroom(p, x, 88, h, r, c, st, glow=st >= 2)
    if st >= 2:
        s += "".join(f'<ellipse cx="{x}" cy="{y}" rx="2.6" ry="1.4" fill="#E8E2D2"/>' for x, y in ((40, 92), (52, 93), (66, 93), (80, 92)))
    if st == 3:
        s += spores(p, ((30, 50, 1.2), (90, 46, 1.2), (70, 36, 1), (44, 30, 1), (100, 64, 1)), "#FFE08A") + finale(p, st, mx, ((20, 34, 2.8), (104, 30, 2.4)))
    return s

def b_hut(p, st, mx):
    s = defs_for(p, st) + ground(p, 82)
    s += blk(32, 64, 50, 26, "#F3E2C8", st, 5)
    s += "".join(f'<path d="M32,{y} L82,{y}" stroke="{tone("#D9BFA0", st)}" stroke-width=".6"/>' for y in (72, 80))
    # chimney
    s += blk(70, 36, 7, 16, "#C98A6A", st, 3)
    # mushroom-cap roof
    s += cap(58, 66, 34, 30, "#FF7E7E", st, dots=True, d=5)
    # round door
    dc = tone("#A9765F", st)
    s += f'<path d="M50,90 L50,80 A7,7 0 0 1 64,80 L64,90Z" fill="{dc}"/><circle cx="61" cy="84" r=".9" fill="{tone("#F0B45C", st)}"/>'
    s += win(p, 38, 72, 8, 8, st, mx, shape="round") + win(p, 70, 72, 8, 8, st, mx, shape="round")
    if st == 0:
        s += f'<polygon points="44,48 52,44 54,52 46,54" fill="#141833"/>' + crack([(36, 68), (40, 74)]) + rust(76, 86, 2)
        s += f'<path d="M32,64 L40,64 M32,64 L32,70 M32,64 L38,69" stroke="#E6E9FF" stroke-width=".5" opacity=".7"/>'
        return s
    if st == 1:
        s += patch(44, 46, 8, 7, "#E9B87A") + f'<circle cx="74" cy="31" r="3" fill="#E6E9FF" opacity=".35"/>'
        return s
    s += "".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#E6E9FF" opacity="{o}"/>' for x, y, r, o in ((74, 30, 3.4, .5), (78, 24, 2.6, .38), (83, 19, 1.8, .25)))
    s += shroom(p, 26, 90, 6, 4, "#FFB46B", st) + shroom(p, 92, 90, 8, 5, "#FF9AD5", st) + shroom(p, 99, 90, 4, 3, "#FFB46B", st)
    s += f'<path d="M30,64 L30,68" stroke="#8A5E4A" stroke-width="1"/><rect x="27.5" y="68" width="5" height="7" rx="1.5" fill="#C98538"/>' + beacon(p, 30, 71.5, "#FFC46B", 1.6)
    s += finale(p, st, mx, ((100, 40, 2.6), (16, 40, 2.4)))
    return s

PAL = dict(sky0="#1E1540", sky1="#22305A", sky2="#10213A", neb1="#B58CFF", neb2=GLOW,
           top0="#B8EFA8", top1="#86CF8A", top2="#5EA872", side0="#7A5A48", side1="#43302A", rim="#E6FFD8", path="#F3E2C8", stars=30)

def bg():
    p = "c3bg_"
    rnd = random.Random(31)
    far = ""
    # far giant mushrooms silhouettes
    for x, h, r, c in ((40, 120, 34, "#3A2E6A"), (120, 90, 26, "#2E3A6A"), (300, 130, 40, "#3A2E6A"), (370, 96, 24, "#2E3A6A"), (210, 70, 20, "#34306A")):
        far += f'<path d="M{x-4},{170} L{x-3},{170-h} L{x+3},{170-h} L{x+4},170Z" fill="{c}" opacity=".8"/><path d="M{x-r},{170-h} Q{x},{170-h-r*.9:.0f} {x+r},{170-h}Z" fill="{c}"/>'
        far += f'<ellipse cx="{x}" cy="{170-h}" rx="{r*.8:.0f}" ry="3" fill="{GLOW}" opacity=".25"/>'
    far += "".join(f'<circle cx="{rnd.uniform(0, 390):.0f}" cy="{rnd.uniform(20, 160):.0f}" r="{rnd.choice((1, 1.4, 2))}" fill="{GLOW}" opacity="{rnd.uniform(.4, .9):.2f}"/>' for _ in range(30))
    under = ""
    # hanging roots and moss
    for x in (70, 100, 140, 180, 220, 260, 300, 336):
        y = 262 if 100 < x < 300 else 250
        h = rnd.uniform(16, 36)
        under += f'<path d="M{x},{y+20} Q{x+rnd.uniform(-6, 6):.0f},{y+20+h/2:.0f} {x+rnd.uniform(-4, 4):.0f},{y+20+h:.0f}" stroke="#5A3E2E" stroke-width="2.4" fill="none" stroke-linecap="round"/>'
        under += f'<circle cx="{x}" cy="{y+20+h*.6:.0f}" r="1.8" fill="{GLOW}" opacity=".8"/>'
    on = ""
    on += "".join(f'<path d="M{x},{y} l2,-6 l2,6 M{x+3},{y} l2,-5 l2,5" stroke="#4E9E6A" stroke-width="1.4" fill="none"/>' for x, y in ((40, 210), (130, 156), (260, 152), (340, 196), (90, 254), (300, 246)))
    on += "".join(shroom(p, x, y, h, r, c, 2) for x, y, h, r, c in ((30, 220, 6, 5, CAP), (350, 210, 7, 5, CAP2), (240, 152, 5, 4, "#FF9AD5"), (110, 160, 5, 4, CAP)))
    near = ""
    for x, y, h, r, c in ((14, 160, 40, 18, "#C77AE0"), (378, 150, 36, 16, CAP), (360, 300, 30, 18, "#5FE0D0"), (26, 304, 26, 14, CAP2)):
        near += shroom(p, x, y, h, r, c, 2, glow=(c == "#5FE0D0"))
    near += "".join(f'<circle cx="{x}" cy="{y}" r="{r*2.4:.1f}" fill="{GLOW}" opacity=".4" filter="url(#{p}glow)"/><circle cx="{x}" cy="{y}" r="{r}" fill="#EFFFF8"/>' for x, y, r in ((60, 130, 1.6), (190, 112, 1.3), (320, 120, 1.5), (250, 290, 1.4)))
    return background(PAL, p, far, under, on, near, seed=32)

CH = Chapter(3, "버던", [
    ("mushroom-pad", "버섯 착륙장", 3, b_pad, "back"),
    ("spore-farm", "포자 농장", 3, b_farm, "left"),
    ("caravan-camp", "상단 캠프", 3, b_camp, "right"),
    ("grandma-hut", "할머니의 오두막", 2, b_hut, "fl"),
    ("treehouse", "나무 위 숙소", 3, b_tree, "fc"),
    ("glow-garden", "빛버섯 정원", 3, b_glow, "fr"),
], bg,
    preview={"mushroom-pad": 3, "spore-farm": 2, "caravan-camp": 1, "grandma-hut": 0, "treehouse": 0, "glow-garden": 0},
    rows=[("treehouse", .7), ("caravan-camp", .4), ("spore-farm", .15)], cost=(12, 24))

if __name__ == "__main__":
    CH.write()
