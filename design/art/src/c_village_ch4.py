# Chapter 4 village: 네불라 하버 (cloud harbor). Sunset lilac/peach + cream clouds; Hyperlink branch is cold slate/cyan.
import math, random
from village_kit import *

CLOUD, CLOUDD = "#FFF6FB", "#C9B8F0"
PEACH, LILAC, TEALC = "#FFC9A0", "#B9A4F0", "#7FD8D0"
WOOD = "#D9A577"

def puff(cx, cy, r, c=CLOUD, shade=CLOUDD, op=1):
    return (f'<g opacity="{op}"><circle cx="{cx-r*.9:.1f}" cy="{cy+r*.2:.1f}" r="{r*.7:.1f}" fill="{shade}"/><circle cx="{cx+r*.9:.1f}" cy="{cy+r*.25:.1f}" r="{r*.65:.1f}" fill="{shade}"/>'
            f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{c}"/><circle cx="{cx-r*.9:.1f}" cy="{cy+r*.1:.1f}" r="{r*.62:.1f}" fill="{c}"/><circle cx="{cx+r*.85:.1f}" cy="{cy+r*.15:.1f}" r="{r*.58:.1f}" fill="{c}"/>'
            f'<rect x="{cx-r*1.5:.1f}" y="{cy+r*.2:.1f}" width="{r*3:.1f}" height="{r*.65:.1f}" rx="{r*.3:.1f}" fill="{c}"/></g>')

def cloud_base(st, x0=20, x1=100, y=90):
    c, d = tone(CLOUD, st), tone(CLOUDD, st)
    return "".join(puff(x, y - 2, 7, c, d) for x in range(x0 + 6, x1 - 2, 14))

def b_pier(p, st, mx):
    s = defs_for(p, st) + ground(p, 88) + cloud_base(st, 14, 106)
    wd = tone(WOOD, st)
    if st == 0:
        s += f'<path d="M20,84 L46,82 L44,86 L20,88Z M60,84 L74,80 L76,84 L62,88Z" fill="{wd}"/>'
        s += f'<g transform="rotate(-18 30 84)"><rect x="28" y="62" width="4" height="22" fill="{darken(wd, .3)}"/></g><rect x="88" y="66" width="4" height="18" fill="{darken(wd, .3)}"/>'
        return s + rubble(0, ((50, 92, 3),), WOOD)
    s += f'<path d="M16,84 L22,78 L104,78 L98,84Z" fill="{lighten(wd, .2)}"/><rect x="16" y="84" width="82" height="4" fill="{darken(wd, .25)}"/>'
    s += "".join(f'<path d="M{x},78 L{x-6},84" stroke="{darken(wd, .2)}" stroke-width=".8"/>' for x in range(30, 104, 10))
    for x in (26, 92):
        s += f'<rect x="{x}" y="52" width="4" height="30" fill="{darken(wd, .3)}"/><path d="M{x-2},52 L{x+6},52" stroke="{tone("#B9C3E8", st)}" stroke-width="2"/>'
        s += glowdot(p, x + 2, 48, LIT, 2, st, 2)
    s += f'<path d="M30,60 Q61,72 92,60" stroke="{tone("#C9A07A", st)}" stroke-width="1.4" fill="none"/>'
    if st == 1: s += patch(54, 79, 8, 4)
    if st == 3:
        # small airship moored
        s += f'<path d="M60,58 L60,74" stroke="#8A6A5A" stroke-width="1"/>'
        s += f'<ellipse cx="60" cy="38" rx="24" ry="11" fill="{darken(PEACH, .2)}"/><ellipse cx="59" cy="36" rx="24" ry="11" fill="{PEACH}"/>'
        s += f'<path d="M42,32 Q52,26 64,28" stroke="#fff" stroke-width="2" fill="none" opacity=".7" stroke-linecap="round"/><path d="M36,36 L82,36" stroke="{darken(PEACH, .2)}" stroke-width="1"/>'
        s += f'<rect x="52" y="48" width="16" height="7" rx="2" fill="{LILAC}"/><path d="M54,47 L52,45 M66,47 L68,45" stroke="#8A6A5A" stroke-width=".8"/>' + win(p, 56, 50, 3, 3, st, mx, 1) + win(p, 61, 50, 3, 3, st, mx, 1)
        s += f'<path d="M82,36 L90,30 L90,42Z" fill="{LILAC}"/>' + finale(p, st, mx, ((18, 26, 3.2), (102, 22, 2.6)))
    return s

def b_bay(p, st, mx):
    s = defs_for(p, st) + ground(p, 90) + cloud_base(st, 16, 104)
    s += blk(22, 50, 64, 38, "#E9DCEF", st, 7)
    # barrel roof
    rc = tone(TEALC, st)
    s += f'<path d="M20,51 Q54,26 88,51 Z" fill="{rc}"/><path d="M88,51 Q54,26 20,51 L27,46.8 Q61,22 95,46.8Z" fill="{darken(rc, .3)}"/><path d="M20,51 Q54,26 88,51" fill="none" stroke="{lighten(rc, .3)}" stroke-width="1.6"/>'
    s += f'<path d="M20,51 Q54,26 88,51 Z" fill="{rc}"/>' + f'<path d="M30,44 Q46,34 60,33" stroke="#fff" stroke-width="1.6" fill="none" opacity=".6"/>'
    # hangar door
    if st == 0:
        s += f'<path d="M34,88 L34,62 L74,62 L74,88Z" fill="#1E2244"/><path d="M34,62 L52,72 L44,88" stroke="{tone("#B9C3E8", 0)}" stroke-width="2" fill="none"/>'
        s += rust(78, 70, 2.4) + crack([(26, 56), (30, 64)]) + rubble(0, ((90, 92, 5),), "#F0B45C")
        return s
    s += f'<rect x="34" y="62" width="40" height="26" rx="2" fill="{tone("#8E99C9", st)}"/>' + "".join(f'<path d="M34,{y} L74,{y}" stroke="{tone("#C9D1F2", st)}" stroke-width="1"/>' for y in range(66, 88, 4))
    s += f'<rect x="44" y="54" width="20" height="6" rx="2" fill="{tone("#F0B45C", st)}"/>'
    if st == 1: s += patch(76, 58, 6, 6)
    if st >= 2:
        s += f'<rect x="43" y="53" width="22" height="8" rx="3" fill="{LIT}" opacity=".5" filter="url(#{p}glow)"/>' + win(p, 26, 56, 6, 8, st, mx, 1) + win(p, 78, 56, 6, 8, st, mx, 1)
        s += blk(90, 78, 12, 10, PEACH, st, 3) + blk(92, 68, 9, 9, LILAC, st, 3)
    if st == 3:
        s += f'<path d="M86,48 L86,24 L104,24" stroke="{PEACH}" stroke-width="2.4" fill="none"/><path d="M102,24 L102,38" stroke="#9AA3CC" stroke-width=".9"/><rect x="99" y="38" width="6" height="5" rx="1" fill="{TEALC}"/>'
        s += beacon(p, 104, 23, "#FF9AD5", 1.4) + finale(p, st, mx, ((16, 30, 3), (60, 18, 2.4)))
    return s

def b_whale(p, st, mx):
    s = defs_for(p, st) + ground(p, 92) + cloud_base(st, 14, 106)
    met = tone("#C9B8F0", st)
    if st == 0:
        s += f'<g transform="rotate(-20 30 88)"><rect x="27" y="50" width="6" height="38" rx="2" fill="{met}"/></g><rect x="86" y="70" width="6" height="18" rx="2" fill="{met}"/>'
        s += f'<path d="M40,84 Q54,78 70,86" stroke="{tone("#C9A07A", 0)}" stroke-width="1.4" fill="none"/>' + rubble(0, ((60, 92, 5),), "#C9B8F0")
        return s
    # two mooring pylons + cradle arc
    for x in (24, 90):
        s += f'<rect x="{x}" y="40" width="7" height="48" rx="2" fill="{darken(met, .25)}" transform="translate(1.5 1)"/><rect x="{x}" y="40" width="7" height="48" rx="2" fill="{met}"/>'
        s += f'<rect x="{x-2}" y="36" width="11" height="6" rx="2" fill="{tone(PEACH, st)}"/>' + glowdot(p, x + 3.5, 32, TEALC, 2, st, 2)
    s += f'<path d="M30,74 Q60,92 94,74" stroke="{tone("#E9DCEF", st)}" stroke-width="4" fill="none"/><path d="M30,54 Q60,64 94,54" stroke="{tone("#C9A07A", st)}" stroke-width="1.2" fill="none"/>'
    if st == 1: s += patch(56, 82, 7, 5)
    if st >= 2:
        s += "".join(beacon(p, x, y, LIT, 1.4) for x, y in ((44, 80), (60, 83), (76, 80)))
    if st == 3:
        # whale-tail weathervane banner between the pylons
        s += f'<path d="M30,48 Q60,40 94,48" stroke="#8A6A5A" stroke-width=".8" fill="none"/>'
        s += f'<path d="M50,44 L70,44 L70,58 L60,54 L50,58Z" fill="{TEALC}"/><path d="M60,48 Q55,47 54,50 Q57,50 60,52 Q63,50 66,50 Q65,47 60,48Z" fill="#fff"/>'
        s += f'<ellipse cx="60" cy="70" rx="28" ry="10" fill="{TEALC}" opacity=".25" filter="url(#{p}glow)"/>' + finale(p, st, mx, ((14, 30, 3), (106, 26, 2.6), (60, 20, 2.2)))
    return s

def b_guild(p, st, mx):
    s = defs_for(p, st) + ground(p, 90) + plinth(p, st, 22, 98, "#E9DCEF", 88, 5)
    s += blk(28, 54, 62, 34, "#FFF1E6", st, 6)
    # columns
    s += "".join(f'<rect x="{x}" y="58" width="4" height="30" fill="{tone("#F3E2D0", st)}"/><rect x="{x+3}" y="58" width="1.2" height="30" fill="{tone("#D9BFA8", st)}"/>' for x in (32, 44, 70, 82))
    s += f'<path d="M26,56 L92,56 L96,52 L30,52Z" fill="{tone("#F0B45C", st)}"/>'
    if st == 0:
        s += f'<path d="M40,52 Q56,30 66,40 L72,52Z" fill="{tone(LILAC, 0)}"/>' + crack([(46, 64), (50, 72)]) + rubble(0, ((84, 92, 5), (30, 92, 4)), "#FFF1E6")
        s += door(54, 70, 12, 18, "#A9765F", 0)
        return s
    s += dome(60, 52, 22, 20, LILAC, st) + f'<rect x="58" y="26" width="4" height="8" fill="{tone("#F0B45C", st)}"/>'
    s += door(53, 68, 14, 20, "#A9765F", st)
    s += win(p, 37, 64, 5, 10, st, mx, 2) + win(p, 76, 64, 5, 10, st, mx, 2)
    if st == 1: s += patch(66, 36, 6, 5)
    if st >= 2:
        s += f'<circle cx="60" cy="24" r="4" fill="{LIT}" opacity=".6" filter="url(#{p}glow)"/><circle cx="60" cy="24" r="3" fill="#F7C46A"/><path d="M58.6,22.4 L61.4,22.4 M58.6,25.6 L61.4,25.6" stroke="#C9862F" stroke-width=".7"/>'
    if st == 3:
        s += f'<path d="M30,52 L22,38 M90,52 L98,38" stroke="#8A6A5A" stroke-width="1"/><path d="M22,38 L30,41 L22,44Z" fill="{PEACH}"/><path d="M98,38 L90,41 L98,44Z" fill="{TEALC}"/>'
        s += finale(p, st, mx, ((16, 28, 3), (104, 26, 2.6)))
    return s

def b_turbine(p, st, mx):
    s = defs_for(p, st) + ground(p, 82) + cloud_base(st, 22, 98)
    s += blk(40, 70, 34, 18, "#E9DCEF", st, 5) + win(p, 46, 74, 8, 7, st, mx) + door(60, 74, 8, 14, "#8E99C9", st, False)
    tw = tone("#F6F0FF", st)
    s += f'<polygon points="54,70 57,26 61,26 64,70" fill="{tw}"/><polygon points="61,26 64,70 66,70 62,26" fill="{darken(tw, .2)}"/>'
    hub = (59, 26)
    s += f'<circle cx="{hub[0]}" cy="{hub[1]}" r="4" fill="{tone(PEACH, st)}"/>'
    blade = tone("#FFFFFF", st)
    angles = (-80, 40, 160) if st else (-80, 160)
    if st >= 2:
        s += f'<circle cx="{hub[0]}" cy="{hub[1]}" r="24" fill="none" stroke="{TEALC}" stroke-width="1.2" opacity=".45" stroke-dasharray="3 4"/>'
    for a in angles:
        s += f'<g transform="rotate({a} {hub[0]} {hub[1]})"><path d="M{hub[0]},{hub[1]-2} Q{hub[0]+12},{hub[1]-4} {hub[0]+24},{hub[1]} Q{hub[0]+12},{hub[1]+3} {hub[0]},{hub[1]+2}Z" fill="{blade}"/></g>'
    s += f'<circle cx="{hub[0]}" cy="{hub[1]}" r="2" fill="{tone("#F0B45C", st)}"/>'
    if st == 0:
        s += f'<g transform="rotate(30 86 88)"><path d="M76,88 Q86,85 98,88 Q86,91 76,88Z" fill="{blade}"/></g>' + rust(58, 54, 2) + crack([(44, 74), (48, 80)])
        return s
    if st == 1: s += patch(54, 46, 5, 6)
    if st >= 2:
        s += glowdot(p, 59, 18, "#FF9AD5", 1.6) + f'<path d="M64,74 L72,74" stroke="{TEALC}" stroke-width="1.6"/>'
    if st == 3:
        s += "".join(f'<path d="M{x},{y} l-3,6 l3,0 l-3,6" stroke="{LIT}" stroke-width="1.4" fill="none" stroke-linecap="round" stroke-linejoin="round"/>' for x, y in ((90, 60), (28, 58)))
        s += finale(p, st, mx, ((20, 30, 3), (102, 40, 2.6)))
    return s

def b_hyper(p, st, mx):
    # rival corp: cold, sleek, slate + cyan lines, no warm light
    SL, SLD, CY = "#4A5878", "#2A344E", "#8FF0FF"
    s = defs_for(p, st, lin(p, "glass", [(0, "#6A7EA8"), (.5, "#3A4A6E"), (1, "#24304A")])) + ground(p, 80)
    s += f'<path d="M28,90 L92,90 L96,86 L32,86Z" fill="{tone("#8A96B8", st)}"/><rect x="28" y="90" width="64" height="3" fill="{tone("#3A4660", st)}"/>'
    if st == 0:
        # unfinished frame
        c = tone("#8A96B8", 0)
        s += f'<path d="M44,86 L44,40 M76,86 L76,52 M44,40 L64,34 M44,60 L76,60 M44,74 L76,74 M44,60 L76,74" stroke="{c}" stroke-width="2.2" fill="none"/>'
        s += f'<g transform="rotate(14 86 86)"><rect x="74" y="82" width="24" height="4" fill="{c}"/></g>' + rubble(0, ((30, 92, 4),), "#8A96B8")
        return s
    s += f'<polygon points="42,86 44,36 66,26 78,40 78,86" fill="url(#{p}glass)"/><polygon points="78,40 84,44 84,84 78,86" fill="{SLD}"/>'
    s += f'<polygon points="44,36 66,26 78,40 72,40 64,32 48,38" fill="#9AB0D8" opacity=".55"/>'
    s += f'<path d="M46,38 L46,84" stroke="#fff" stroke-width="1" opacity=".35"/>'
    if st == 1:
        s += "".join(f'<path d="M46,{y} L76,{y}" stroke="#2A344E" stroke-width="1"/>' for y in (50, 62, 74))
    else:
        s += "".join(f'<path d="M46,{y} L76,{y}" stroke="{CY}" stroke-width="1.2" opacity=".85"/>' for y in (50, 62, 74))
        s += f'<path d="M46,50 L76,50" stroke="{CY}" stroke-width="4" opacity=".3" filter="url(#{p}glow)"/>'
        s += "".join(f'<rect x="{x}" y="{y}" width="5" height="6" fill="{CY}" opacity=".35"/>' for x, y in ((50, 54), (64, 66), (56, 78)))
    s += f'<rect x="56" y="78" width="10" height="8" fill="{SLD}"/>'
    if st == 3:
        # hologram chevron logo, cold cyan
        s += f'<ellipse cx="62" cy="20" rx="12" ry="3" fill="{CY}" opacity=".3"/><path d="M54,18 L62,10 L70,18 M57,22 L62,17 L67,22" stroke="{CY}" stroke-width="2" fill="none" stroke-linejoin="miter"/>'
        s += f'<path d="M54,18 L62,10 L70,18" stroke="{CY}" stroke-width="5" fill="none" opacity=".25" filter="url(#{p}glow)"/>'
        s += f'<path d="M30,86 L30,70 M90,86 L90,70" stroke="#8A96B8" stroke-width="1.2"/><circle cx="30" cy="69" r="1.6" fill="{CY}"/><circle cx="90" cy="69" r="1.6" fill="{CY}"/>'
    return s

PAL = dict(sky0="#2E2460", sky1="#7A5AA8", sky2="#E8A0B8", neb1="#FFC9A0", neb2="#FF9AD5",
           top0="#FFFFFF", top1="#F4E8FF", top2="#D8C6F2", side0="#C9B8F0", side1="#9A86D8", rim="#FFFFFF", path="#FFE3CC", stars=22)

def bg():
    p = "c4bg_"
    rnd = random.Random(41)
    far = f'<circle cx="300" cy="70" r="30" fill="#FFE3CC" opacity=".9"/><circle cx="300" cy="70" r="46" fill="#FFC9A0" opacity=".3" filter="url(#{p}glow)"/>'
    far += "".join(puff(x, y, r, "#F4E0F4", "#C9A8E0", .55) for x, y, r in ((60, 70, 16), (180, 50, 12), (360, 110, 14), (240, 120, 10), (110, 130, 12)))
    # distant airships
    far += "".join(f'<g opacity=".55"><ellipse cx="{x}" cy="{y}" rx="{r}" ry="{r*.45:.1f}" fill="#7A5AA8"/><rect x="{x-r*.3:.1f}" y="{y+r*.4:.1f}" width="{r*.6:.1f}" height="{r*.25:.1f}" fill="#7A5AA8"/></g>' for x, y, r in ((120, 40, 10), (340, 30, 7)))
    under = "".join(puff(x, y, r, "#E6D8FA", "#B6A0E6") for x, y, r in ((60, 270, 14), (110, 286, 16), (170, 292, 18), (230, 292, 17), (290, 282, 15), (340, 266, 13)))
    on = "".join(puff(x, y, r, "#FFFFFF", "#E6D8FA", .9) for x, y, r in ((36, 206, 7), (350, 200, 7), (130, 150, 6), (270, 148, 6)))
    near = "".join(puff(x, y, r, "#FFF6FB", "#D8C6F2") for x, y, r in ((10, 140, 14), (384, 130, 12), (370, 300, 16), (20, 302, 14)))
    near += "".join(sparkle(x, y, r, .8) for x, y, r in ((40, 30, 4), (220, 22, 3), (330, 160, 2.6)))
    return background(PAL, p, far, under, on, near, seed=42)

CH = Chapter(4, "네불라 하버", [
    ("cloud-pier", "구름 부두", 3, b_pier, "back"),
    ("cargo-bay", "화물 도킹베이", 3, b_bay, "left"),
    ("whale-mooring", "고래 정박지", 3, b_whale, "right"),
    ("merchant-guild", "상인 길드", 3, b_guild, "fl"),
    ("turbine-tower", "터빈 발전탑", 3, b_turbine, "fc"),
    ("hyperlink-branch", "하이퍼링크 사 지점", 3, b_hyper, "fr"),
], bg,
    preview={"cloud-pier": 3, "cargo-bay": 2, "whale-mooring": 1, "merchant-guild": 0, "turbine-tower": 0, "hyperlink-branch": 0},
    rows=[("turbine-tower", .7), ("whale-mooring", .4), ("cargo-bay", .15)], cost=(15, 30))

if __name__ == "__main__":
    CH.write()
