# Chapter 5 village: 볼타라 (lightning planet). Dark basalt + electric yellow + violet.
import math, random
from village_kit import *

BAS, BASD = "#6E6890", "#3E3860"
VOLT, VIO, VIOL = "#FFE45C", "#B58CFF", "#D9C8FF"

def bolt(x, y, s=1, c=VOLT, w=1.6):
    return f'<path d="M{x},{y} l{-3*s:.1f},{6*s:.1f} l{3*s:.1f},0 l{-3*s:.1f},{6*s:.1f}" stroke="{c}" stroke-width="{w}" fill="none" stroke-linecap="round" stroke-linejoin="round"/>'

def arcs(p, x0, y0, x1, y1, n=5, amp=4, c=VOLT, seed=1):
    rnd = random.Random(seed)
    pts = [(x0, y0)] + [(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n + rnd.uniform(-amp, amp)) for i in range(1, n)] + [(x1, y1)]
    d = " ".join(f"{x:.1f},{y:.1f}" for x, y in pts)
    return (f'<polyline points="{d}" stroke="{c}" stroke-width="4" fill="none" opacity=".35" filter="url(#{p}glow)"/>'
            f'<polyline points="{d}" stroke="#FFFBE0" stroke-width="1.2" fill="none" stroke-linejoin="round"/>')

def basalt(p, st, x0, x1, y=88):
    c = tone(BAS, st)
    s = f'<path d="M{x0},{y} L{x0+6},{y-5} L{x1+4},{y-5} L{x1},{y}Z" fill="{lighten(c, .25)}"/><rect x="{x0}" y="{y}" width="{x1-x0}" height="6" fill="{c}"/>'
    s += "".join(f'<path d="M{x},{y} L{x},{y+6}" stroke="{darken(c, .3)}" stroke-width=".8"/>' for x in range(x0 + 9, x1, 9))
    if st >= 2:
        s += f'<path d="M{x0+10},{y-2.5} L{x0+24},{y-3} L{x0+30},{y-1.5}" stroke="{VOLT}" stroke-width="1" fill="none" opacity=".8"/>'
    return s

def coil(x, y, h, st):
    c = tone("#C9B9F0", st)
    return f'<rect x="{x-2}" y="{y}" width="4" height="{h}" fill="{tone("#8E99C9", st)}"/>' + "".join(f'<ellipse cx="{x}" cy="{y+4+i*4}" rx="4" ry="1.4" fill="{c}"/>' for i in range(int(h / 4) - 1))

def b_pad(p, st, mx):
    s = defs_for(p, st) + ground(p, 90) + basalt(p, st, 16, 102)
    # hex landing plate
    pc = tone("#8A86B0", st)
    s += f'<path d="M34,84 L44,76 L76,76 L86,84 L76,90 L44,90Z" fill="{darken(pc, .2)}" transform="translate(1 1.5)"/><path d="M34,84 L44,76 L76,76 L86,84 L76,90 L44,90Z" fill="{pc}"/>'
    if st == 0:
        s += f'<g transform="rotate(-50 28 86)"><rect x="26" y="50" width="4" height="36" fill="{tone("#8E99C9", 0)}"/></g>' + f'<rect x="88" y="64" width="4" height="22" fill="{tone("#8E99C9", 0)}"/>'
        s += crack([(46, 80), (54, 84), (60, 80), (70, 86)], "#3A3460") + rust(76, 82, 2.4)
        return s
    s += f'<path d="M50,83 L70,83 M60,79 L60,87" stroke="{tone(VOLT, st)}" stroke-width="1.6"/>'
    for x in (26, 94):
        s += coil(x, 40, 44, st) + f'<path d="M{x},40 L{x},28" stroke="{tone("#E6EEFF", st)}" stroke-width="1.6"/><circle cx="{x}" cy="27" r="2.4" fill="{tone(VOLT, st) if st >= 2 else "#8E86A0"}"/>'
    if st == 1: s += patch(62, 78, 7, 4)
    if st >= 2:
        s += beacon(p, 26, 27, VOLT, 2) + beacon(p, 94, 27, VOLT, 2)
    if st == 3:
        s += arcs(p, 27, 28, 93, 28, 6, 5, VOLT, 3)
        s += f'<ellipse cx="60" cy="83" rx="22" ry="5" fill="{VOLT}" opacity=".3" filter="url(#{p}glow)"/>' + finale(p, st, mx, ((60, 14, 3), (10, 50, 2.6), (110, 50, 2.6)))
    return s

def b_plant(p, st, mx):
    s = defs_for(p, st, rad(p, "plasma", [(0, "#FFFFFF"), (.35, "#FFE9FF"), (.7, VIO), (1, "#6A3FD8")], ".42", ".38", ".7")) + ground(p, 86) + basalt(p, st, 18, 100)
    s += blk(24, 64, 70, 24, "#7E78A8", st, 6)
    s += "".join(f'<rect x="{x}" y="68" width="3" height="16" fill="{tone("#5A5488", st)}"/>' for x in (28, 34, 82, 88))
    # cage + sphere
    cg = tone("#C9B9F0", st)
    if st == 0:
        s += f'<circle cx="59" cy="48" r="14" fill="#2A2650"/>' + crack([(52, 40), (58, 48), (54, 56)], "#5A5088") + crack([(62, 44), (66, 52)], "#5A5088")
        s += f'<path d="M45,64 L45,40 M73,64 L73,48" stroke="{cg}" stroke-width="2"/><g transform="rotate(30 76 86)"><rect x="70" y="84" width="16" height="3" fill="{cg}"/></g>'
        return s + rust(40, 76, 2.4)
    s += f'<circle cx="59" cy="46" r="{20 if st >= 2 else 14}" fill="{VIO}" opacity="{.5 if st >= 2 else .2}" filter="url(#{p}glow)"/>'
    s += f'<circle cx="59" cy="46" r="14" fill="url(#{p}plasma)" opacity="{.6 if st == 1 else 1}"/>'
    s += f'<path d="M45,64 L45,40 Q45,28 59,28 Q73,28 73,40 L73,64" stroke="{cg}" stroke-width="2" fill="none"/><path d="M59,28 L59,64 M45,46 L73,46" stroke="{cg}" stroke-width="1.2" opacity=".8"/>'
    s += f'<rect x="54" y="24" width="10" height="5" rx="1.5" fill="{tone("#8E99C9", st)}"/>'
    s += win(p, 30, 70, 0.1, 0.1, st, mx) if False else ""
    if st == 1: s += patch(76, 68, 6, 6)
    if st >= 2:
        s += f'<path d="M24,72 L94,72" stroke="{VIO}" stroke-width="1.2" opacity=".9"/>' + beacon(p, 59, 22, VOLT, 1.6)
    if st == 3:
        s += arcs(p, 50, 40, 68, 52, 4, 3, "#FFE9FF", 5) + arcs(p, 66, 38, 52, 54, 4, 3, "#FFE9FF", 8)
        s += finale(p, st, mx, ((16, 34, 3), (104, 36, 2.6)))
    return s

def b_workshop(p, st, mx):
    s = defs_for(p, st) + ground(p, 88) + basalt(p, st, 16, 102)
    s += blk(22, 58, 66, 30, "#D98A5A", st, 6)
    # sawtooth roof
    rc = tone("#8E7AC8", st)
    if st == 0:
        s += f'<path d="M22,58 L34,46 L34,58 Z M58,58 L66,50 L70,58Z" fill="{rc}"/>' + crack([(30, 64), (34, 72)]) + rubble(0, ((90, 90, 5), (40, 92, 4)), "#8E7AC8")
        s += f'<rect x="44" y="70" width="16" height="18" fill="#1E2244"/>'
        return s
    for i in range(3):
        x = 22 + i * 22
        s += f'<path d="M{x},58 L{x+22},44 L{x+22},58Z" fill="{rc}"/><path d="M{x+22},44 L{x+22},58 L{x+26},55 L{x+26},42Z" fill="{darken(rc, .3)}"/>'
        s += f'<path d="M{x+1},58 L{x+20},46" stroke="#fff" stroke-width="1" opacity=".4"/>'
        s += f'<path d="M{x+17},48 L{x+21},46 L{x+21},56 L{x+17},57Z" fill="{LIT if st >= 2 else "#5B5A58"}" opacity="{.95 if st >= 2 else .8}"/>'
    s += f'<rect x="44" y="70" width="16" height="18" rx="1" fill="{tone("#5A3E2E", st)}"/>' + "".join(f'<path d="M44,{y} L60,{y}" stroke="{tone("#8A5E4A", st)}" stroke-width=".8"/>' for y in (74, 78, 82))
    s += win(p, 28, 66, 10, 8, st, mx) + win(p, 68, 66, 12, 8, st, mx)
    # gear sign
    gc = tone(VOLT, st) if st >= 2 else tone("#C9A060", st)
    s += f'<circle cx="52" cy="62" r="5" fill="{gc}"/>' + "".join(f'<rect x="51" y="55.4" width="2" height="3" fill="{gc}" transform="rotate({a} 52 62)"/>' for a in range(0, 360, 45)) + f'<circle cx="52" cy="62" r="2" fill="{tone("#D98A5A", st)}"/>'
    # anvil
    s += f'<path d="M92,80 L104,80 L101,84 L98,84 L98,88 L102,90 L92,90 L96,88 L96,84 L94,84Z" fill="{tone("#5A5488", st)}"/>'
    if st == 1: s += patch(76, 76, 6, 6)
    if st == 3:
        s += "".join(f'<circle cx="{x}" cy="{y}" r="1" fill="{VOLT}"/>' for x, y in ((98, 74), (102, 72), (95, 71), (100, 68)))
        s += beacon(p, 100, 76, "#FFB45C", 1.4) + finale(p, st, mx, ((16, 34, 3), (104, 34, 2.6)))
    return s

def b_rail(p, st, mx):
    s = defs_for(p, st) + ground(p, 92)
    pc = tone("#8A86B0", st)
    for x in (24, 60, 96):
        s += f'<rect x="{x-3}" y="62" width="6" height="28" fill="{darken(pc, .2)}"/><rect x="{x-3}" y="62" width="4" height="28" fill="{pc}"/><rect x="{x-6}" y="88" width="12" height="4" rx="1" fill="{darken(pc, .3)}"/>'
    rc = tone("#C9B9F0", st)
    if st == 0:
        s += f'<path d="M10,62 L50,60" stroke="{rc}" stroke-width="4"/><g transform="rotate(22 74 70)"><rect x="66" y="66" width="34" height="4" fill="{rc}"/></g>'
        s += rubble(0, ((40, 94, 4), (82, 94, 5)), "#8A86B0") + rust(60, 74, 2.4)
        return s
    s += f'<path d="M8,60 L112,56" stroke="{darken(rc, .3)}" stroke-width="5"/><path d="M8,58 L112,54" stroke="{rc}" stroke-width="3"/>'
    if st == 1: s += patch(70, 54, 8, 5)
    if st >= 2:
        s += f'<path d="M8,58 L112,54" stroke="{VOLT}" stroke-width="5" opacity=".35" filter="url(#{p}glow)"/><path d="M8,58 L112,54" stroke="{VOLT}" stroke-width="1" opacity=".9"/>'
    if st == 3:
        # tram car
        s += f'<rect x="44" y="38" width="32" height="16" rx="5" fill="{darken("#FFE9B0", .15)}" transform="translate(1.5 1.5)"/><rect x="44" y="38" width="32" height="16" rx="5" fill="#FFE9B0"/>'
        s += f'<rect x="44" y="47" width="32" height="3" fill="{VIO}"/>' + win(p, 48, 41, 7, 5, st, mx, 1.5) + win(p, 58, 41, 7, 5, st, mx, 1.5) + win(p, 68, 41, 5, 5, st, mx, 1.5)
        s += f'<path d="M52,38 L56,32 L64,32" stroke="#8E99C9" stroke-width="1.2" fill="none"/>'
        s += f'<path d="M12,52 L40,48" stroke="{VOLT}" stroke-width="3" opacity=".4" filter="url(#{p}glow)" stroke-linecap="round"/>' + finale(p, st, mx, ((104, 34, 3), (16, 34, 2.6)))
    return s

def b_observ(p, st, mx):
    s = defs_for(p, st) + ground(p, 82) + basalt(p, st, 24, 96)
    s += blk(32, 60, 50, 28, "#B9B0D8", st, 6) + win(p, 38, 68, 8, 8, st, mx) + door(56, 70, 12, 18, "#5A5488", st)
    if st == 0:
        s += f'<path d="M30,60 Q36,40 50,38 L56,50 L48,60Z" fill="{tone("#E6E0F8", 0)}"/>' + crack([(70, 64), (74, 72)]) + rubble(0, ((86, 90, 5),), "#E6E0F8")
        s += f'<g transform="rotate(40 90 84)"><rect x="80" y="82" width="18" height="4" rx="2" fill="{tone("#8E99C9", 0)}"/></g>'
        return s
    s += dome(57, 60, 26, 24, "#E6E0F8", st)
    s += f'<path d="M57,36 L57,60" stroke="{tone("#B9B0D8", st)}" stroke-width="2.4" opacity=".7"/>'
    s += f'<g transform="rotate(-35 64 44)"><rect x="60" y="38" width="22" height="7" rx="3" fill="{tone("#8E99C9", st)}"/><rect x="80" y="37" width="4" height="9" rx="1" fill="{tone("#5A5488", st)}"/></g>'
    # anemometer
    s += f'<path d="M86,60 L86,30" stroke="{tone("#B9C3E8", st)}" stroke-width="1.4"/>' + "".join(f'<path d="M86,30 L{86+8*math.cos(math.radians(a)):.1f},{30+3*math.sin(math.radians(a)):.1f}" stroke="{tone("#B9C3E8", st)}" stroke-width="1"/><circle cx="{86+8*math.cos(math.radians(a)):.1f}" cy="{30+3*math.sin(math.radians(a)):.1f}" r="1.6" fill="{tone(VOLT, st)}"/>' for a in (0, 120, 240))
    if st == 1: s += patch(66, 46, 6, 5)
    if st >= 2:
        s += beacon(p, 86, 26, "#FF9AD5", 1.6)
    if st == 3:
        s += f'<path d="M16,18 Q30,10 44,16 Q56,8 68,16 Q60,22 44,22 Q28,24 16,18Z" fill="#5A5488" opacity=".8"/>' + bolt(36, 22, 1.2) + bolt(54, 22, .9)
        s += finale(p, st, mx, ((104, 46, 2.6), (14, 46, 2.4)))
    return s

def b_archive(p, st, mx):
    s = defs_for(p, st, lin(p, "cry", [(0, "#FFFFFF"), (.4, VIOL), (1, "#7A5EE6")], horiz=False)) + ground(p, 88)
    stc = "#B8A890"
    s += plinth(p, st, 22, 98, stc, 86, 6)
    if st == 0:
        s += f'<path d="M30,86 L30,62 L40,58 L44,66 L44,86Z M70,86 L70,56 L84,60 L84,86Z" fill="{tone(stc, 0)}"/>'
        s += rubble(0, ((48, 90, 5), (58, 90, 4), (88, 92, 4)), stc) + f'<polygon points="56,86 60,74 64,86" fill="{tone(VIO, 0)}" opacity=".5"/>'
        return s
    s += blk(28, 56, 62, 30, stc, st, 6)
    s += "".join(f'<rect x="{x}" y="58" width="5" height="28" fill="{tone("#D8CBB0", st)}"/>' for x in (32, 48, 66, 82))
    s += f'<path d="M24,58 L59,40 L94,58Z" fill="{tone("#9A8A70", st)}"/><path d="M30,56 L59,42 L88,56Z" fill="{tone("#C9B898", st)}"/>'
    # runes
    rc = tone(VIO, st) if st < 2 else VIOL
    s += "".join(f'<path d="M{x},{64} l2,3 l-2,3 M{x+3},64 l0,6" stroke="{rc}" stroke-width=".9" fill="none"/>' for x in (39, 58, 74))
    s += door(54, 72, 10, 14, "#5A4A3A", st)
    s += f'<polygon points="56,52 59,44 62,52 59,55" fill="url(#{p}cry)" opacity="{.7 if st == 1 else 1}"/>'
    if st == 1: s += patch(78, 66, 6, 5)
    if st >= 2:
        s += f'<circle cx="59" cy="50" r="6" fill="{VIO}" opacity=".5" filter="url(#{p}glow)"/>' + "".join(f'<path d="M{x},{64} l2,3 l-2,3 M{x+3},64 l0,6" stroke="{VIOL}" stroke-width="2.4" fill="none" opacity=".35" filter="url(#{p}glow)"/>' for x in (39, 58, 74))
    if st == 3:
        for x, y, h in ((18, 88, 12), (100, 88, 10), (24, 88, 7)):
            s += f'<polygon points="{x-3},{y} {x},{y-h} {x+3},{y}" fill="url(#{p}cry)"/><polygon points="{x-3},{y} {x},{y-h} {x},{y}" fill="#fff" opacity=".4"/>'
        s += finale(p, st, mx, ((104, 34, 3), (16, 34, 2.6)))
    return s

PAL = dict(sky0="#0E0B26", sky1="#221A4E", sky2="#14102E", neb1=VIO, neb2=VOLT,
           top0="#9A94BE", top1="#77709E", top2="#58507E", side0="#4A4470", side1="#221E40", rim="#D9C8FF", path="#B9B0D8", stars=24)

def bg():
    p = "c5bg_"
    rnd = random.Random(51)
    far = ""
    # storm clouds
    for x, y, r in ((40, 60, 26), (120, 40, 30), (220, 56, 28), (320, 36, 32), (380, 70, 22)):
        far += f'<ellipse cx="{x}" cy="{y}" rx="{r*1.6:.0f}" ry="{r*.6:.0f}" fill="#2E2660" opacity=".9"/><ellipse cx="{x-8}" cy="{y-6}" rx="{r*1.1:.0f}" ry="{r*.45:.0f}" fill="#3A3274"/>'
    far += f'<path d="M150,62 l-8,22 l9,0 l-10,26" stroke="{VOLT}" stroke-width="5" fill="none" opacity=".25" filter="url(#{p}glow)"/><path d="M150,62 l-8,22 l9,0 l-10,26" stroke="#FFFBE0" stroke-width="1.4" fill="none" stroke-linejoin="round"/>'
    far += f'<path d="M330,58 l-5,14 l6,0 l-6,16" stroke="{VIO}" stroke-width="4" fill="none" opacity=".3" filter="url(#{p}glow)"/><path d="M330,58 l-5,14 l6,0 l-6,16" stroke="#F0E8FF" stroke-width="1.1" fill="none" stroke-linejoin="round"/>'
    under = ""
    for x in (80, 130, 190, 250, 310):
        h = rnd.uniform(14, 26)
        under += f'<polygon points="{x-10},{290-8} {x},{290+h:.0f} {x+10},{290-8}" fill="#2E2850"/>'
    under += "".join(f'<polygon points="{x-4},{y} {x},{y+12} {x+4},{y}" fill="{VIO}" opacity=".7"/>' for x, y in ((100, 290), (220, 296), (290, 286)))
    on = f'<path d="M60,226 L84,220 L96,228 L120,222 M250,160 L270,168 L286,164 M300,236 L320,230" stroke="{VOLT}" stroke-width="1.2" fill="none" opacity=".75"/>'
    on += "".join(f'<polygon points="{x-3},{y} {x},{y-h} {x+3},{y}" fill="{VIOL}"/><polygon points="{x-3},{y} {x},{y-h} {x},{y}" fill="#fff" opacity=".4"/>' for x, y, h in ((40, 214, 10), (46, 214, 6), (350, 200, 12), (134, 160, 7)))
    near = "".join(rock(x, y, r, i, "#8A84B0", "#2A2448") for i, (x, y, r) in enumerate(((16, 120, 13), (372, 112, 10), (352, 288, 15), (28, 292, 12))))
    near += "".join(f'<polygon points="{x-4},{y} {x},{y-14} {x+4},{y}" fill="{VIOL}"/>' for x, y in ((356, 278), (30, 282)))
    return background(PAL, p, far, under, on, near, seed=52)

CH = Chapter(5, "볼타라", [
    ("rod-pad", "피뢰침 착륙장", 3, b_pad, "back"),
    ("plasma-plant", "플라즈마 발전소", 3, b_plant, "left"),
    ("lizard-workshop", "도마뱀 공방", 3, b_workshop, "right"),
    ("lightning-rail", "번개 레일", 3, b_rail, "fl"),
    ("storm-observatory", "폭풍 관측소", 3, b_observ, "fc"),
    ("ancient-archive", "고대 기록 보관소", 3, b_archive, "fr"),
], bg,
    preview={"rod-pad": 3, "plasma-plant": 2, "lizard-workshop": 1, "lightning-rail": 0, "storm-observatory": 0, "ancient-archive": 0},
    rows=[("storm-observatory", .7), ("lizard-workshop", .4), ("plasma-plant", .15)], cost=(20, 36))

if __name__ == "__main__":
    CH.write()
