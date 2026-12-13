# Chapter 6 village: 에코 (echo ruins). Dusk teal + sandstone + jade + old gold.
import math, random
from village_kit import *

SAND, SANDD, SANDL = "#E2C9A0", "#A88A66", "#F4E4C4"
JADE, JADEL, OLDG = "#5FD6B4", "#B8FFE8", "#E0B060"

def rings(p, cx, cy, n=3, c=JADE, r0=6, step=6, a0=-60, a1=60):
    return "".join(f'<path d="{arc(cx, cy, r0 + i*step, a0, a1)}" stroke="{c}" stroke-width="1.6" fill="none" opacity="{.9 - i*.25:.2f}" stroke-linecap="round"/>' for i in range(n))

def stone(x, y, w, h, st, c=SAND, d=5):
    return blk(x, y, w, h, c, st, d)

def runes(xs, y, c, w=.9):
    return "".join(f'<path d="M{x},{y} l2,3 l-2,3 M{x+3},{y} l0,6" stroke="{c}" stroke-width="{w}" fill="none"/>' for x in xs)

def b_gate(p, st, mx):
    s = defs_for(p, st) + ground(p, 92) + plinth(p, st, 14, 104, SANDD, 88, 6)
    if st == 0:
        s += stone(20, 50, 18, 38, st) + stone(80, 62, 18, 26, st)
        s += f'<g transform="rotate(16 60 84)">{stone(40, 80, 30, 7, st)}</g>' + rubble(0, ((44, 92, 5), (66, 92, 4)), SAND)
        return s + crack([(26, 58), (30, 66), (28, 74)])
    s += stone(20, 40, 18, 48, st) + stone(82, 40, 18, 48, st)
    s += f'<path d="M20,42 Q60,8 100,42 L100,32 Q60,0 20,32Z" fill="{tone(SAND, st)}"/><path d="M20,32 Q60,0 100,32 L104,29 Q64,-3 24,29Z" fill="{lighten(tone(SAND, st), .35)}"/>'
    s += f'<path d="M56,14 L64,14 L63,22 L57,22Z" fill="{tone(OLDG, st)}"/>'
    s += runes((23, 29, 85, 91), 52, tone(JADE, st) if st >= 2 else tone("#8A7A60", st))
    # hanging bells
    for x in (44, 60, 76):
        y = 26 if x == 60 else 30
        s += f'<path d="M{x},{y-6} L{x},{y}" stroke="#8A6A5A" stroke-width=".8"/><path d="M{x-3},{y+5} Q{x-3},{y} {x},{y} Q{x+3},{y} {x+3},{y+5}Z" fill="{tone(OLDG, st)}"/>'
    if st == 1: s += patch(84, 60, 7, 6)
    if st >= 2: s += glowdot(p, 60, 18, JADEL, 1.6)
    if st == 3:
        s += rings(p, 60, 60, 3, JADE, 10, 7, -150, -30) + rings(p, 60, 60, 2, JADEL, 10, 7, 30, 150)
        s += finale(p, st, mx, ((10, 30, 3), (110, 30, 2.6)))
    return s

def b_dig(p, st, mx):  # 4 stages
    s = defs_for(p, st, rad(p, "relic", [(0, "#FFFFFF"), (.4, JADEL), (1, "#2F9A80")], ".4", ".35", ".7")) + ground(p, 90)
    dirt = tone("#C9A07A", st)
    s += f'<path d="M14,92 Q26,76 46,78 Q62,72 78,80 Q98,78 106,92Z" fill="{dirt}"/><path d="M14,92 Q26,76 46,78 Q36,82 32,92Z" fill="{lighten(dirt, .25)}"/>'
    if st == 0:
        s += rubble(0, ((30, 86, 6), (54, 82, 7), (76, 86, 5)), SAND) + f'<path d="M84,74 L92,64" stroke="{tone("#8A6A5A", 0)}" stroke-width="1.6"/>'
        return s
    # pit
    s += f'<ellipse cx="60" cy="86" rx="22" ry="5" fill="{darken(dirt, .45)}"/>'
    # fence posts + rope
    s += "".join(f'<rect x="{x}" y="76" width="2" height="12" fill="{tone("#A9765F", st)}"/>' for x in (30, 44, 76, 90)) + f'<path d="M31,79 Q38,82 45,79 M77,79 Q84,82 91,79" stroke="{tone("#FF9A6A", st)}" stroke-width="1" fill="none"/>'
    # tent
    s += f'<path d="M86,74 L98,54 L110,74Z" fill="{tone("#F3D9B0", st)}"/><path d="M98,54 L110,74 L104,74Z" fill="{tone("#D9B07A", st)}"/><path d="M95,74 L98,64 L101,74Z" fill="#3A2E2A"/>'
    if st >= 2:
        # scaffold over the pit
        sc = tone("#C9B9A0", st)
        s += f'<path d="M42,86 L46,54 M78,86 L74,54 M44,70 L76,70 M46,56 L74,56 M44,70 L74,56" stroke="{sc}" stroke-width="1.6" fill="none"/>'
        s += f'<path d="M60,56 L60,78" stroke="#8A6A5A" stroke-width=".8"/>'
    if st == 2:
        s += f'<path d="M54,86 A6,3 0 0 1 66,86" fill="{tone(JADE, st)}"/>'  # just a rim showing
    if st >= 3:
        s += glowdot(p, 46, 52, LIT, 1.6) + glowdot(p, 74, 52, LIT, 1.6)
    if st == 3:
        s += f'<ellipse cx="60" cy="84" rx="8" ry="4" fill="none" stroke="url(#{p}relic)" stroke-width="3"/><circle cx="60" cy="84" r="2" fill="url(#{p}relic)"/>'
    if st == 4:
        s += f'<rect x="54" y="80" width="12" height="6" fill="{tone(SAND, st)}"/>'
        s += f'<circle cx="60" cy="66" r="12" fill="{JADE}" opacity=".45" filter="url(#{p}glow)"/>'
        s += f'<circle cx="60" cy="66" r="8" fill="none" stroke="url(#{p}relic)" stroke-width="3.4"/><circle cx="60" cy="66" r="2.6" fill="url(#{p}relic)"/><ellipse cx="60" cy="66" rx="12" ry="4" fill="none" stroke="{OLDG}" stroke-width="1" transform="rotate(-20 60 66)"/>'
        s += finale(p, st, mx, ((20, 40, 3), (40, 26, 2.4), (100, 34, 2.6)))
    return s

def b_library(p, st, mx):
    s = defs_for(p, st) + ground(p, 82) + plinth(p, st, 26, 94, SANDD, 88, 5)
    tw = tone("#D8C2A0", st)
    s += f'<rect x="38" y="44" width="40" height="44" fill="{tw}"/><rect x="70" y="44" width="8" height="44" fill="{darken(tw, .2)}"/><rect x="38" y="44" width="4" height="44" fill="{lighten(tw, .25)}"/>'
    s += "".join(f'<path d="M38,{y} L78,{y}" stroke="{darken(tw, .15)}" stroke-width=".7"/>' for y in (56, 68, 80))
    if st == 0:
        s += f'<path d="M36,44 L46,32 L52,40 L36,46Z" fill="{tone("#5A7A8A", 0)}"/>' + crack([(46, 50), (52, 58), (48, 66)]) + rubble(0, ((80, 90, 5), (28, 92, 4)), "#D8C2A0")
        s += f'<rect x="52" y="74" width="12" height="14" fill="#1E2244"/>'
        return s
    # roof with two ear-like peaks (owl motif)
    rc = tone("#4E7E8E", st)
    s += f'<path d="M34,46 L40,22 L50,36 L66,36 L76,22 L82,46Z" fill="{rc}"/><path d="M34,46 L40,22 L44,30 L40,46Z" fill="{lighten(rc, .25)}"/><path d="M34,46 L82,46" stroke="{darken(rc, .3)}" stroke-width="2"/>'
    s += win(p, 46, 52, 9, 9, st, mx, shape="round") + win(p, 61, 52, 9, 9, st, mx, shape="round")
    s += door(52, 72, 12, 16, "#7A5A3A", st)
    # book stacks
    for i, (x, c) in enumerate(((84, "#FF9A6A"), (86, JADE), (84, OLDG))):
        s += f'<rect x="{x}" y="{84-i*3}" width="10" height="3" rx=".6" fill="{tone(c, st)}"/>'
    if st == 1: s += patch(66, 62, 6, 5)
    if st >= 2: s += f'<path d="M32,72 L32,86" stroke="#8A6A5A" stroke-width="1"/>' + beacon(p, 32, 70, "#FFC46B", 1.6)
    if st == 3:
        s += "".join(f'<path d="M{x},{y} l4,-2 l4,2 l0,5 l-4,-2 l-4,2z" fill="{c}" opacity=".9"/>' for x, y, c in ((18, 34, SANDL), (96, 28, JADEL), (100, 46, SANDL)))
        s += finale(p, st, mx, ((58, 14, 3), (16, 54, 2.4)))
    return s

def b_tower(p, st, mx):
    s = defs_for(p, st, lin(p, "cry", [(0, "#FFFFFF"), (.45, JADEL), (1, "#2F9A80")], horiz=False)) + ground(p, 78) + plinth(p, st, 34, 88, SANDD, 88, 5)
    tw = tone(SAND, st)
    if st == 0:
        s += f'<polygon points="48,86 50,56 66,56 70,86" fill="{tw}"/><polygon points="50,56 56,50 62,58 66,56" fill="{tw}"/>'
        s += f'<g transform="rotate(70 84 84)"><rect x="76" y="64" width="10" height="22" fill="{tw}"/></g>' + crack([(56, 62), (60, 70), (56, 78)])
        return s
    s += f'<polygon points="48,86 52,30 64,30 70,86" fill="{tw}"/><polygon points="64,30 70,86 74,84 67,30" fill="{darken(tw, .25)}"/><path d="M50,84 L53.5,32" stroke="#fff" stroke-width="1" opacity=".4"/>'
    s += "".join(f'<path d="M{50+(86-y)*.07:.1f},{y} L{68-(86-y)*.03:.1f},{y}" stroke="{darken(tw, .15)}" stroke-width=".8"/>' for y in (44, 58, 72))
    # tuning fork top
    fc = tone(OLDG, st)
    s += f'<path d="M52,30 L52,16 M64,30 L64,16 M52,30 Q58,36 64,30" stroke="{fc}" stroke-width="3" fill="none" stroke-linecap="round"/>'
    s += f'<polygon points="55,30 58,22 61,30 58,34" fill="url(#{p}cry)" opacity="{.6 if st == 1 else 1}"/>'
    s += runes((54, 60), 62, tone(JADE, st) if st >= 2 else tone("#8A7A60", st))
    if st == 1: s += patch(60, 46, 6, 6)
    if st >= 2: s += f'<circle cx="58" cy="28" r="6" fill="{JADE}" opacity=".5" filter="url(#{p}glow)"/>'
    if st == 3:
        s += rings(p, 58, 22, 3, JADE, 12, 7, -160, -20) + finale(p, st, mx, ((20, 40, 3), (100, 50, 2.6)))
    return s

def b_plaza(p, st, mx):
    s = defs_for(p, st) + ground(p, 92)
    tc = tone(SANDL, st)
    s += f'<ellipse cx="60" cy="86" rx="44" ry="10" fill="{darken(tc, .3)}"/><ellipse cx="60" cy="84" rx="44" ry="10" fill="{tc}"/>'
    s += f'<ellipse cx="60" cy="84" rx="30" ry="6.6" fill="none" stroke="{darken(tc, .15)}" stroke-width="1"/>' + "".join(f'<path d="M60,84 L{60+44*math.cos(math.radians(a)):.1f},{84+10*math.sin(math.radians(a)):.1f}" stroke="{darken(tc, .12)}" stroke-width=".7"/>' for a in range(0, 360, 45))
    if st == 0:
        s += rubble(0, ((40, 86, 5), (64, 82, 6), (78, 88, 4)), SAND) + crack([(30, 84), (40, 88), (52, 86)], "#8A7A60")
        s += f'<g transform="rotate(-60 70 82)">{stone(64, 70, 6, 14, 0)}</g>'
        return s
    # obelisk + basin
    s += f'<ellipse cx="60" cy="82" rx="12" ry="3.4" fill="{tone(SANDD, st)}"/>'
    if st >= 2: s += f'<ellipse cx="60" cy="81" rx="10" ry="2.6" fill="{JADE}" opacity=".85"/>'
    s += f'<polygon points="56,82 57,46 63,46 64,82" fill="{tone(SAND, st)}"/><polygon points="63,46 64,82 66,80 64.5,46" fill="{darken(tone(SAND, st), .25)}"/><polygon points="57,46 60,40 63,46" fill="{tone(OLDG, st)}"/>'
    s += runes((58,), 56, tone(JADE, st) if st >= 2 else "#8A7A60")
    # benches
    s += "".join(stone(x, 84, 10, 3, st, SANDD, 2) for x in (24, 86))
    if st == 1: s += patch(62, 64, 5, 6)
    if st >= 2:
        s += f'<ellipse cx="60" cy="84" rx="30" ry="6.6" fill="none" stroke="{JADE}" stroke-width="1.4" opacity=".8"/>'
    if st == 3:
        s += f'<ellipse cx="60" cy="84" rx="30" ry="6.6" fill="none" stroke="{JADE}" stroke-width="4" opacity=".35" filter="url(#{p}glow)"/>' + glowdot(p, 60, 38, JADEL, 1.8)
        s += rings(p, 60, 50, 2, JADEL, 12, 8, -150, -30) + finale(p, st, mx, ((16, 50, 3), (104, 48, 2.6)))
    return s

def b_door(p, st, mx):
    s = defs_for(p, st) + ground(p, 94)
    cl = tone("#B89A78", st)
    s += f'<path d="M10,94 L16,40 L34,22 L60,16 L86,22 L104,40 L110,94Z" fill="{darken(cl, .25)}"/>'
    s += f'<path d="M10,94 L16,40 L34,22 L60,16 L80,22 L96,40 L102,94Z" fill="{cl}"/><path d="M14,90 L18,42 L34,26 L44,24 L28,44 L24,90Z" fill="{lighten(cl, .25)}"/>'
    # door frame + leaves
    s += f'<path d="M36,94 L36,48 Q60,30 84,48 L84,94Z" fill="{tone(SAND, st)}"/><path d="M40,94 L40,50 Q60,36 80,50 L80,94Z" fill="{tone("#7A6A58", st)}"/>'
    s += f'<path d="M60,40 L60,94" stroke="{darken(tone("#7A6A58", st), .3)}" stroke-width="1.4"/>'
    # seal
    sc = tone(OLDG, st)
    gop = 1 if st else .45
    s += f'<g opacity="{gop}"><circle cx="60" cy="66" r="11" fill="none" stroke="{sc}" stroke-width="2"/><circle cx="60" cy="66" r="6" fill="none" stroke="{sc}" stroke-width="1.2"/>'
    s += "".join(f'<path d="M60,66 L{60+11*math.cos(math.radians(a)):.1f},{66+11*math.sin(math.radians(a)):.1f}" stroke="{sc}" stroke-width=".9"/>' for a in range(0, 360, 60)) + '</g>'
    if st == 0:
        s += f'<path d="M30,94 Q38,72 52,76 Q62,66 72,76 Q86,72 90,94Z" fill="{tone("#C9A07A", 0)}"/>' + rubble(0, ((40, 92, 6), (70, 90, 7)), SAND)
        return s + crack([(22, 50), (26, 60), (22, 70)])
    if st == 1: s += rubble(1, ()) + patch(86, 60, 7, 6) + f'<path d="M30,94 Q36,88 40,94Z M80,94 Q86,86 92,94Z" fill="{tone("#C9A07A", st)}"/>'
    if st >= 2:
        s += runes((44, 50, 66, 72), 52, JADE, 1)
        s += f'<path d="M30,92 L30,72" stroke="#8A6A5A" stroke-width="1"/>' + beacon(p, 30, 70, "#FFC46B", 1.6) + f'<path d="M90,92 L90,72" stroke="#8A6A5A" stroke-width="1"/>' + beacon(p, 90, 70, "#FFC46B", 1.6)
    if st == 3:
        s += f'<circle cx="60" cy="66" r="15" fill="{JADE}" opacity=".35" filter="url(#{p}glow)"/><circle cx="60" cy="66" r="11" fill="none" stroke="{JADEL}" stroke-width="2.4"/><circle cx="60" cy="66" r="3" fill="{JADEL}"/>'
        s += finale(p, st, mx, ((60, 10, 3), (14, 30, 2.4), (106, 30, 2.4)))
    return s

PAL = dict(sky0="#0C2630", sky1="#1E4A50", sky2="#C98A5A", neb1=JADE, neb2="#FFB46B",
           top0="#F6E6C6", top1="#E0C69C", top2="#BFA078", side0="#A88A66", side1="#5E4A38", rim="#FFF4DC", path="#FFF4DC", stars=26)

def bg():
    p = "c6bg_"
    rnd = random.Random(61)
    far = f'<circle cx="300" cy="150" r="34" fill="#FFC98A" opacity=".55"/><circle cx="300" cy="150" r="56" fill="#FFB46B" opacity=".18" filter="url(#{p}glow)"/>'
    # far ruin pillars and arches
    for x, h in ((30, 70), (60, 50), (140, 60), (250, 80), (280, 46), (360, 64)):
        far += f'<rect x="{x}" y="{170-h}" width="10" height="{h}" fill="#2E5458" opacity=".85"/><rect x="{x-2}" y="{170-h}" width="14" height="4" fill="#3A6466"/>'
    far += '<path d="M180,170 L180,120 Q200,96 220,120 L220,170 L212,170 L212,124 Q200,110 188,124 L188,170Z" fill="#2E5458" opacity=".85"/>'
    far += "".join(f'<g opacity=".7" filter="url(#{p}far)"><rect x="{x}" y="{y}" width="{w}" height="{w*.6:.1f}" fill="#C9A87A" transform="rotate({rnd.uniform(-20, 20):.0f} {x} {y})"/></g>' for x, y, w in ((90, 60, 10), (200, 40, 8), (330, 90, 9), (40, 120, 7)))
    under = ""
    for x in (80, 140, 200, 260, 320):
        under += f'<polygon points="{x-14},{280} {x-6},{300+rnd.uniform(0, 12):.0f} {x+8},{298} {x+14},{280}" fill="#5E4A38"/>'
    on = ""
    on += "".join(f'<rect x="{x}" y="{y}" width="14" height="8" rx="1" fill="none" stroke="#C9A87A" stroke-width=".8" opacity=".7"/>' for x, y in ((40, 210), (54, 214), (300, 230), (314, 226), (240, 156), (120, 158)))
    on += f'<path d="M110,236 l6,2 M280,180 l8,-3" stroke="{JADE}" stroke-width="1.4" opacity=".8"/>'
    on += "".join(stone(x, y, 8, 12, 2, SAND, 3) for x, y in ((24, 196), (360, 190)))
    near = "".join(f'<g transform="rotate({a} {x} {y})">{stone(x - w/2, y - w/2, w, w*.7, 2, SAND, 4)}</g>' for x, y, w, a in ((16, 124, 18, -12), (372, 112, 14, 10), (354, 290, 20, 6), (26, 296, 16, -8)))
    near += "".join(sparkle(x, y, r, .8) for x, y, r in ((40, 30, 4), (210, 20, 3), (340, 60, 2.6)))
    return background(PAL, p, far, under, on, near, seed=62)

CH = Chapter(6, "에코", [
    ("echo-valley-gate", "메아리 계곡 입구", 3, b_gate, "back"),
    ("dig-site", "유물 발굴 현장", 4, b_dig, "left"),
    ("owl-library", "부엉이 도서관", 3, b_library, "right"),
    ("sealed-door", "봉인된 문", 3, b_door, "fl"),
    ("resonance-tower", "공명 탑", 3, b_tower, "fc"),
    ("echo-plaza", "메아리 광장", 3, b_plaza, "fr"),
], bg,
    preview={"echo-valley-gate": 3, "dig-site": 2, "owl-library": 1, "sealed-door": 0, "resonance-tower": 0, "echo-plaza": 0},
    rows=[("resonance-tower", .7), ("owl-library", .4), ("dig-site", .15)], cost=(22, 42))

if __name__ == "__main__":
    CH.write()
