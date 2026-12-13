# Chapter 7 village: 라스트 라이트 (lighthouse island). Night sea blue + rock/grass island + warm lamp gold.
# The lit lighthouse top throws a beam out toward a new sea route (not an ending).
import math, random
from village_kit import *

ROCK, GRASS, SEA = "#B8B0A0", "#9FD9A0", "#2E5A8A"
WHITE, RED, LAMP = "#F6F2EA", "#E8786A", "#FFD27A"
WOOD = "#C9965E"

def grass_base(p, st, x0, x1, y=90):
    g, r = tone(GRASS, st), tone(ROCK, st)
    return (f'<path d="M{x0},{y} Q{x0+6},{y-7} {x0+16},{y-6} L{x1-16},{y-6} Q{x1-6},{y-7} {x1},{y}Z" fill="{g}"/>'
            f'<path d="M{x0},{y} L{x1},{y} L{x1-4},{y+5} L{x0+4},{y+5}Z" fill="{r}"/>'
            + "".join(f'<path d="M{x},{y-5} l1.4,-4 l1.4,4" fill="{lighten(g, .2)}"/>' for x in range(x0 + 8, x1 - 8, 10)))

def stripes_tower(x0b, x1b, x0t, x1t, yb, yt, st, n=3):
    w, r = tone(WHITE, st), tone(RED, st)
    s = f'<polygon points="{x0b},{yb} {x0t},{yt} {x1t},{yt} {x1b},{yb}" fill="{w}"/>'
    h = (yb - yt) / (n * 2)
    for i in range(n):
        ya, yb2 = yb - h * (2 * i + 1), yb - h * (2 * i + 2)
        fa = (ya - yt) / (yb - yt); fb = (yb2 - yt) / (yb - yt)
        xa0, xa1 = x0t + (x0b - x0t) * fa, x1t + (x1b - x1t) * fa
        xb0, xb1 = x0t + (x0b - x0t) * fb, x1t + (x1b - x1t) * fb
        s += f'<polygon points="{xa0:.1f},{ya:.1f} {xb0:.1f},{yb2:.1f} {xb1:.1f},{yb2:.1f} {xa1:.1f},{ya:.1f}" fill="{r}"/>'
    s += f'<polygon points="{(x0b+x1b)/2+ (x1b-x0b)*.22:.1f},{yb} {(x0t+x1t)/2+(x1t-x0t)*.22:.1f},{yt} {x1t},{yt} {x1b},{yb}" fill="#141833" opacity=".18"/>'
    return s

def b_top(p, st, mx):
    s = defs_for(p, st, lin(p, "beam", [(0, LAMP), (1, LAMP)], horiz=True).replace(f'<stop offset="1" stop-color="{LAMP}"/>', f'<stop offset="1" stop-color="{LAMP}" stop-opacity="0"/>')) + ground(p, 60)
    s += stripes_tower(44, 76, 48, 72, 94, 56, st, 2)
    s += f'<path d="M42,58 L78,58 L80,54 L40,54Z" fill="{tone("#5A6A8A", st)}"/>'  # gallery
    s += "".join(f'<path d="M{x},54 L{x},48" stroke="{tone("#5A6A8A", st)}" stroke-width="1"/>' for x in range(42, 80, 6)) + f'<path d="M40,48 L80,48" stroke="{tone("#5A6A8A", st)}" stroke-width="1.2"/>'
    # lantern room
    if st == 0:
        s += f'<path d="M48,54 L48,36 L56,32 L58,40 L66,30 L72,36 L72,54Z" fill="#1E2244"/><path d="M48,36 L60,24 L64,28" stroke="{tone("#5A6A8A", 0)}" stroke-width="2" fill="none"/>'
        s += "".join(f'<polygon points="{x},{y} {x+3},{y-2} {x+4},{y+1}" fill="#BFE6FF" opacity=".5"/>' for x, y in ((30, 92), (84, 90), (88, 94)))
        return s + crack([(52, 66), (56, 74), (52, 82)], "#5A5A6A")
    s += f'<rect x="48" y="32" width="24" height="22" fill="{tone("#BFE6FF", st)}" opacity=".55"/>'
    s += "".join(f'<path d="M{x},32 L{x},54" stroke="{tone("#5A6A8A", st)}" stroke-width="1.4"/>' for x in (48, 56, 64, 72))
    s += f'<path d="M44,32 L60,20 L76,32Z" fill="{tone(RED, st)}"/><path d="M44,32 L60,20 L62,22 L48,32Z" fill="{lighten(tone(RED, st), .3)}"/><circle cx="60" cy="18" r="2" fill="{tone("#5A6A8A", st)}"/>'
    if st == 1:
        s += f'<circle cx="60" cy="43" r="5" fill="#8A8060"/>' + patch(64, 70, 6, 6)
    if st >= 2:
        s += f'<circle cx="60" cy="43" r="12" fill="{LAMP}" opacity=".6" filter="url(#{p}glow)"/><circle cx="60" cy="43" r="5.4" fill="#FFF4D0"/>'
    if st == 3:
        # beam toward the upper right: a new route over the sea
        s += f'<polygon points="62,40 120,14 120,40 62,46" fill="url(#{p}beam)" opacity=".75"/>'
        s += f'<polygon points="58,40 0,30 0,40 58,46" fill="url(#{p}beam)" opacity=".18" transform="scale(1 1)"/>'
        s += "".join(sparkle(x, y, r, .9, "#FFF4D0") for x, y, r in ((96, 22, 2.6), (108, 18, 2), (86, 28, 1.6)))
        s += finale(p, st, mx, ((16, 20, 2.6),))
    return s

def b_stairs(p, st, mx):  # 4 stages
    s = defs_for(p, st) + ground(p, 70) + grass_base(p, st, 22, 98)
    stc = tone("#D8CEC0", st)
    # spiral stair tower: rises with each stage
    hmax = {0: 14, 1: 26, 2: 42, 3: 58, 4: 62}[st]
    yb = 86
    s += f'<rect x="48" y="{yb-hmax}" width="24" height="{hmax}" fill="{stc}"/><rect x="66" y="{yb-hmax}" width="6" height="{hmax}" fill="{darken(stc, .2)}"/><rect x="48" y="{yb-hmax}" width="3" height="{hmax}" fill="{lighten(stc, .3)}"/>'
    # steps winding around
    n = int(hmax / 6)
    for i in range(n):
        y = yb - 4 - i * 6
        x = 40 if i % 2 == 0 else 72
        w = 10
        s += f'<path d="M{x},{y} L{x+w},{y} L{x+w},{y+2.4} L{x},{y+2.4}Z" fill="{tone(WOOD, st)}"/>'
    if st == 0:
        s += rubble(0, ((30, 90, 5), (80, 90, 6), (66, 88, 4)), "#D8CEC0") + crack([(54, 76), (58, 82)])
        return s
    if st >= 3:
        s += f'<path d="M40,{yb-hmax+8} L40,{yb-4} M82,{yb-hmax+8} L82,{yb-4}" stroke="{tone("#5A6A8A", st)}" stroke-width="1"/>'
    s += win(p, 56, yb - hmax / 2 - 4, 6, 8, st, mx, 3)
    if st == 1: s += patch(54, 72, 6, 5)
    if st == 4:
        s += f'<rect x="46" y="{yb-hmax-3}" width="28" height="3" fill="{tone("#5A6A8A", st)}"/>'
        s += beacon(p, 40, yb - hmax + 6, LAMP, 1.6) + beacon(p, 82, yb - hmax + 6, LAMP, 1.6) + beacon(p, 40, yb - 30, LAMP, 1.4) + beacon(p, 82, yb - 34, LAMP, 1.4)
        s += finale(p, st, mx, ((18, 30, 3), (102, 26, 2.6)))
    elif st >= 2:
        s += beacon(p, 40, yb - 20, LAMP, 1.4)
    return s

def b_lens(p, st, mx):  # 4 stages
    s = defs_for(p, st, rad(p, "lens", [(0, "#FFFFFF"), (.45, "#DFF4FF"), (.8, "#9FD0F0"), (1, "#6A9AD0")], ".38", ".34", ".75")) + ground(p, 88) + grass_base(p, st, 16, 104)
    if st == 0:
        s += blk(26, 70, 20, 18, "#D8CEC0", 0, 4) + f'<path d="M50,88 L56,70 L66,72 L70,88Z" fill="{tone("#D8CEC0", 0)}"/>' + rubble(0, ((76, 90, 5), (90, 90, 4)), "#D8CEC0")
        return s + f'<polygon points="80,84 86,80 88,86" fill="#BFE6FF" opacity=".5"/>'
    s += blk(22, 58, 46, 30, "#EDE4D6", st, 6) + gable(18, 72, 59, 40, "#6A8AB0", st, 6)
    s += win(p, 28, 66, 9, 8, st, mx) + door(44, 70, 12, 18, "#8A6A4A", st)
    if st == 1:
        s += patch(56, 46, 6, 5)
        return s
    # lens on a stand
    fc = tone("#C9A060", st)
    s += f'<path d="M86,88 L86,72 M80,88 L92,88" stroke="{fc}" stroke-width="2.4"/>'
    s += f'<circle cx="86" cy="58" r="15" fill="none" stroke="{fc}" stroke-width="3"/>'
    if st == 2:
        s += f'<circle cx="86" cy="58" r="13" fill="#9FB0C8" opacity=".5"/>'
    if st >= 3:
        s += f'<circle cx="86" cy="58" r="13" fill="url(#{p}lens)"/>' + "".join(f'<circle cx="86" cy="58" r="{r}" fill="none" stroke="#fff" stroke-width=".7" opacity=".7"/>' for r in (5, 9))
        s += f'<path d="M78,52 Q82,46 88,46" stroke="#fff" stroke-width="1.6" fill="none" stroke-linecap="round"/>'
    if st == 4:
        s += f'<circle cx="86" cy="58" r="20" fill="{LAMP}" opacity=".35" filter="url(#{p}glow)"/>'
        s += "".join(f'<path d="M86,58 L{86+24*math.cos(math.radians(a)):.1f},{58+24*math.sin(math.radians(a)):.1f}" stroke="{c}" stroke-width="1.2" opacity=".55"/>' for a, c in ((-100, "#FF9AD5"), (-70, LAMP), (-40, "#8FD3FF"), (-130, "#9FFFC8")))
        s += finale(p, st, mx, ((14, 30, 3), (60, 24, 2.4)))
    return s

def b_garden(p, st, mx):
    s = defs_for(p, st) + ground(p, 90) + grass_base(p, st, 16, 104)
    # little fence + path stones
    fc = tone(WOOD, st)
    s += "".join(f'<rect x="{x}" y="78" width="2.4" height="10" rx="1" fill="{fc}"/>' for x in (20, 30, 90, 100)) + f'<path d="M20,81 L32,81 M90,81 L102,81" stroke="{fc}" stroke-width="1.4"/>'
    if st == 0:
        s += "".join(f'<path d="M{x},88 L{x},{80} M{x},84 l-3,-3" stroke="#7A6F62" stroke-width="1.4" fill="none"/>' for x in (44, 58, 72)) + rubble(0, ((80, 90, 4),), "#B8B0A0")
        return s
    s += "".join(f'<ellipse cx="{x}" cy="{y}" rx="3" ry="1.4" fill="{tone("#E8E2D2", st)}"/>' for x, y in ((40, 92), (52, 93), (66, 93), (80, 92)))
    flowers = {1: [(48, 80, "#FFE08A"), (70, 82, "#FF9AD5")],
               2: [(40, 80, "#FFE08A"), (52, 76, "#FF9AD5"), (64, 79, "#8FD3FF"), (78, 80, "#FFE08A")],
               3: [(36, 80, "#FFE08A"), (46, 74, "#FF9AD5"), (58, 72, "#FFE08A"), (70, 76, "#8FD3FF"), (82, 78, "#FF9AD5"), (52, 82, "#9FFFC8")]}[st]
    for x, y, c in flowers:
        s += f'<path d="M{x},88 L{x},{y}" stroke="#55B98C" stroke-width="1.2"/>' + leaf(x, y + 5, -140, 4, 1.6, "#A8F0C4", "#55B98C")
        if st >= 2: s += f'<circle cx="{x}" cy="{y}" r="5" fill="{c}" opacity=".45" filter="url(#{p}glow)"/>'
        s += f'<polygon points="{star5_pts(x, y, 3.6, 1.6)}" fill="{tone(c, st)}"/>'
    if st >= 2:
        # star lamps on posts
        for x in (26, 96):
            s += f'<path d="M{x},78 L{x},64" stroke="{fc}" stroke-width="1.2"/><polygon points="{star5_pts(x, 62, 3.4, 1.5)}" fill="{LAMP}"/>' + f'<circle cx="{x}" cy="62" r="6" fill="{LAMP}" opacity=".45" filter="url(#{p}glow)"/>'
    if st == 3:
        s += f'<path d="M30,50 Q60,30 90,50" stroke="{fc}" stroke-width="2" fill="none"/><path d="M30,50 L30,78 M90,50 L90,78" stroke="{fc}" stroke-width="2"/>'
        s += "".join(f'<polygon points="{star5_pts(x, y, 2.4, 1)}" fill="{c}"/>' for x, y, c in ((40, 42, LAMP), (52, 37, "#FF9AD5"), (64, 36, "#8FD3FF"), (76, 39, LAMP)))
        s += finale(p, st, mx, ((14, 34, 3), (106, 30, 2.6), (60, 18, 2.2)))
    return s

def b_room(p, st, mx):
    s = defs_for(p, st) + ground(p, 82) + grass_base(p, st, 24, 96)
    s += blk(32, 58, 52, 30, "#F3E6D6", st, 6)
    s += "".join(f'<path d="M32,{y} L84,{y}" stroke="{tone("#D9C2A8", st)}" stroke-width=".6"/>' for y in (66, 74, 82))
    s += blk(72, 30, 7, 16, "#B9806A", st, 3)
    s += gable(26, 90, 59, 32, "#4E6E9E", st, 6)
    s += win(p, 54, 40, 10, 10, st, mx, shape="round")
    s += door(51, 72, 13, 16, "#A9765F", st)
    s += win(p, 38, 66, 8, 9, st, mx, 1.5) + win(p, 70, 66, 8, 9, st, mx, 1.5)
    if st == 0:
        s += f'<polygon points="38,50 46,44 50,52 42,56" fill="#141833"/>' + crack([(36, 62), (40, 70)]) + rust(80, 84, 2)
        s += f'<path d="M32,58 L40,58 M32,58 L32,65 M32,58 L38,64" stroke="#E6E9FF" stroke-width=".5" opacity=".7"/>'
        return s
    if st == 1:
        s += patch(40, 46, 8, 7, "#C9A47A")
        return s
    s += "".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#E6E9FF" opacity="{o}"/>' for x, y, r, o in ((76, 25, 3.2, .5), (80, 19, 2.4, .36), (85, 14, 1.8, .24)))
    s += f'<path d="M28,58 L28,62" stroke="#8A5E4A" stroke-width="1"/><rect x="25.5" y="62" width="5" height="7" rx="1.5" fill="#C98538"/>' + beacon(p, 28, 65.5, "#FFC46B", 1.6)
    if st == 3:
        # window box flowers + a small telescope by the door (watching the sea routes)
        s += f'<rect x="36" y="76" width="12" height="3" fill="#C98A5A"/><circle cx="39" cy="74.6" r="1.6" fill="#FF9AD5"/><circle cx="43" cy="74" r="1.6" fill="#FFE08A"/><circle cx="46" cy="74.6" r="1.6" fill="#8FD3FF"/>'
        s += f'<path d="M92,88 L94,80 L96,88" stroke="#8A6A5A" stroke-width="1" fill="none"/><g transform="rotate(-25 94 78)"><rect x="88" y="76" width="12" height="3.4" rx="1.6" fill="#C9A060"/></g>'
        s += finale(p, st, mx, ((104, 36, 2.6), (16, 40, 2.4)))
    return s

def b_pier(p, st, mx):
    s = defs_for(p, st, lin(p, "sea", [(0, "#4F86BE"), (1, "#24477A")], horiz=False)) + ground(p, 84)
    s += f'<ellipse cx="66" cy="92" rx="46" ry="7" fill="url(#{p}sea)"/><path d="M30,92 q4,-2 8,0 t8,0 M70,94 q4,-2 8,0 t8,0" stroke="#BFE6FF" stroke-width=".9" fill="none" opacity=".7"/>'
    s += grass_base(p, st, 8, 40, 88)
    wd = tone(WOOD, st)
    if st == 0:
        s += f'<path d="M36,82 L56,80 L54,84 L36,86Z" fill="{wd}"/>' + "".join(f'<rect x="{x}" y="80" width="3" height="12" fill="{darken(wd, .3)}"/>' for x in (54, 72))
        s += f'<g transform="rotate(24 86 86)"><rect x="76" y="82" width="20" height="4" fill="{wd}"/></g>'
        return s
    s += f'<path d="M34,82 L38,78 L104,78 L100,82Z" fill="{lighten(wd, .2)}"/><rect x="34" y="82" width="66" height="3" fill="{darken(wd, .25)}"/>'
    s += "".join(f'<rect x="{x}" y="85" width="3" height="8" fill="{darken(wd, .35)}"/>' for x in (44, 66, 88))
    s += "".join(f'<path d="M{x},78 L{x-4},82" stroke="{darken(wd, .2)}" stroke-width=".8"/>' for x in range(46, 104, 8))
    if st == 1: s += patch(70, 78.6, 8, 3.4)
    for x in (40, 98):
        s += f'<rect x="{x}" y="62" width="2.4" height="16" fill="{darken(wd, .3)}"/>' + glowdot(p, x + 1.2, 60, LAMP, 1.8, st, 2)
    if st == 3:
        # small sailboat moored, sail facing out to sea
        s += f'<path d="M64,86 Q76,92 92,86 L90,90 Q76,94 66,90Z" fill="#F6F2EA"/><path d="M64,86 Q76,92 92,86" stroke="{RED}" stroke-width="1.4" fill="none"/>'
        s += f'<path d="M78,86 L78,58" stroke="#8A6A5A" stroke-width="1.2"/><path d="M79,60 L94,82 L79,82Z" fill="#FFF4D0"/><path d="M77,64 L68,82 L77,82Z" fill="#E6EEFF"/>'
        s += f'<path d="M78,58 L86,60 L78,62Z" fill="{LAMP}"/>' + finale(p, st, mx, ((106, 50, 2.6), (20, 40, 2.4)))
    return s

PAL = dict(sky0="#0A0F2E", sky1="#1E2E5E", sky2="#F0B88A", neb1="#8FD3FF", neb2=LAMP,
           top0="#C8EFB8", top1="#9FD9A0", top2="#76B88A", side0="#A89C8A", side1="#5E5448", rim="#F4FFE8", path="#EDE4D6", stars=60)

def bg():
    p = "c7bg_"
    rnd = random.Random(71)
    far = ""
    # sea with horizon glow (a new route ahead, early dawn colors)
    far += f'<rect x="0" y="176" width="390" height="144" fill="{SEA}"/><rect x="0" y="176" width="390" height="10" fill="#F0B88A" opacity=".45"/>'
    far += f'<ellipse cx="300" cy="178" rx="120" ry="14" fill="#FFD27A" opacity=".25" filter="url(#{p}glow)"/>'
    far += "".join(f'<path d="M{x},{y} q5,-2.4 10,0" stroke="#BFE6FF" stroke-width="1" fill="none" opacity="{rnd.uniform(.3, .7):.2f}"/>' for x, y in ((rnd.uniform(0, 380), rnd.uniform(190, 310)) for _ in range(30)))
    # distant islands
    far += '<path d="M20,178 Q40,166 64,178Z M340,178 Q356,170 376,178Z" fill="#1A2E50"/>'
    # route of little star markers across the sea
    far += "".join(sparkle(x, y, r, .7, "#FFF4D0") for x, y, r in ((250, 186, 2), (290, 182, 1.8), (330, 180, 1.6), (360, 179, 1.4)))
    under = f'<ellipse cx="196" cy="282" rx="190" ry="20" fill="#24477A"/><path d="M30,282 Q196,306 362,282" stroke="#BFE6FF" stroke-width="1.6" fill="none" opacity=".55"/>'
    under += "".join(f'<path d="M{x},{y} q6,-3 12,0 t12,0" stroke="#E6F7FF" stroke-width="1.2" fill="none" opacity=".7"/>' for x, y in ((40, 288), (130, 298), (230, 298), (316, 290)))
    on = "".join(f'<path d="M{x},{y} l1.4,-5 l1.4,5 M{x+3},{y} l1.4,-4 l1.4,4" stroke="#5E9E6A" stroke-width="1.2" fill="none"/>' for x, y in ((40, 210), (130, 156), (260, 152), (340, 196), (90, 254), (300, 246)))
    on += "".join(f'<ellipse cx="{x}" cy="{y}" rx="{r}" ry="{r*.6:.1f}" fill="#B8B0A0"/>' for x, y, r in ((30, 222, 5), (352, 214, 6), (200, 150, 4)))
    on += "".join(f'<circle cx="{x}" cy="{y}" r="1.6" fill="{c}"/>' for x, y, c in ((60, 226, "#FFE08A"), (72, 230, "#FF9AD5"), (320, 232, "#FFE08A"), (150, 160, "#8FD3FF")))
    near = "".join(rock(x, y, r, i, "#C8C0B0", "#5E5448") for i, (x, y, r) in enumerate(((14, 300, 14), (378, 296, 12), (360, 252, 7))))
    near += "".join(sparkle(x, y, r, .8) for x, y, r in ((40, 30, 4), (210, 20, 3), (330, 60, 2.6), (120, 50, 2)))
    return background(PAL, p, far, under, on, near, seed=72)

CH = Chapter(7, "라스트 라이트", [
    ("lighthouse-top", "등대 꼭대기", 3, b_top, "back"),
    ("lens-workshop", "렌즈 공방", 4, b_lens, "left"),
    ("lighthouse-stairs", "등대 계단", 4, b_stairs, "right"),
    ("grandma-room", "할머니의 방", 3, b_room, "fl"),
    ("star-child-garden", "별의 아이 정원", 3, b_garden, "fc"),
    ("island-pier", "등대 섬 부두", 3, b_pier, "fr"),
], bg,
    preview={"lighthouse-top": 0, "lens-workshop": 2, "lighthouse-stairs": 3, "grandma-room": 1, "star-child-garden": 0, "island-pier": 0},
    rows=[("island-pier", .7), ("grandma-room", .4), ("lens-workshop", .15)], cost=(25, 45))

if __name__ == "__main__":
    CH.write()
