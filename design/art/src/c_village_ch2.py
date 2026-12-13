# Chapter 2 village: 프로스티아 (ice planet). Icy blue/white + aurora green/pink.
import math, random
from village_kit import *

ICE, ICED, SNOW = "#CFEFFF", "#7FB8E0", "#F4FBFF"
TEAL, AUR1, AUR2 = "#7FE6E0", "#8CFFC2", "#FF9AD5"

def icicles(x0, x1, y, st, n=6, ln=6):
    # sparse, uneven icicles (thin, with gaps) so they never read as teeth
    c = tone("#E6F7FF", st)
    w = (x1 - x0) / n
    out = ""
    for i in range(n):
        if i % 2: continue
        L = ln * (.5 + .5 * ((i * 5) % 3) / 2)
        cx = x0 + i * w + w * .5
        out += f'<polygon points="{cx-1.4:.1f},{y} {cx:.1f},{y+L:.1f} {cx+1.4:.1f},{y}" fill="{c}" opacity=".85"/>'
    return out

def snowcap(x0, x1, y, st, h=4):
    c = tone(SNOW, st)
    return f'<path d="M{x0-1},{y+1} Q{x0+(x1-x0)*.25:.1f},{y-h} {(x0+x1)/2:.1f},{y-h*.4:.1f} Q{x0+(x1-x0)*.75:.1f},{y-h*1.1:.1f} {x1+1},{y+1}Z" fill="{c}"/>'

def b_dock(p, st, mx):
    s = defs_for(p, st) + ground(p, 86) + plinth(p, st, 18, 100, ICED, 86, 7)
    s += "".join(f'<rect x="{x}" y="80" width="5" height="8" rx="1.5" fill="{tone("#9AA6D0", st)}"/>' + snowcap(x, x + 5, 80, st, 2) for x in (22, 92))
    c = tone(ICE, st)
    if st == 0:
        s += f'<path d="M34,84 L34,52 Q34,40 44,34" stroke="{c}" stroke-width="9" fill="none" stroke-linecap="round"/>'
        s += f'<path d="M86,84 L86,62" stroke="{c}" stroke-width="9" stroke-linecap="round"/>'
        s += f'<g transform="rotate(28 74 80)"><rect x="60" y="76" width="22" height="8" rx="3" fill="{c}"/></g>'
        s += rubble(0, ((44, 86, 5), (90, 86, 4)), ICE) + crack([(34, 70), (37, 64), (34, 58)], "#5A6A99")
        return s
    s += f'<path d="M35.5,86 L35.5,52 Q35.5,30 61.5,30 Q87.5,30 87.5,52 L87.5,86" stroke="{darken(c, .3)}" stroke-width="9" fill="none"/>'
    s += f'<path d="M34,84 L34,52 Q34,28 60,28 Q86,28 86,52 L86,84" stroke="{c}" stroke-width="9" fill="none"/>'
    s += f'<path d="M31,70 L31,52 Q31,32 52,26" stroke="#fff" stroke-width="1.6" fill="none" opacity=".7" stroke-linecap="round"/>'
    s += "".join(f'<path d="M{x},{y} l3,-3 l3,3 l-3,3z" fill="{lighten(c, .5)}"/>' for x, y in ((28, 60), (82, 60), (57, 25)))
    s += icicles(40, 80, 33, st, 7, 6)
    if st == 1: s += patch(80, 44, 6, 9, "#C9B48A")
    if st >= 2:
        s += f'<path d="M40,84 L80,84" stroke="{tone("#9AA6D0", st)}" stroke-width="1"/>' + "".join(f'<path d="M{x},83 l3,-3 l3,0 l-3,3z" fill="{TEAL}"/>' for x in (44, 54, 64, 74))
        s += glowdot(p, 34, 24, LIT, 2.2) + glowdot(p, 86, 24, LIT, 2.2)
    if st == 3:
        # small shuttle moored
        s += f'<ellipse cx="60" cy="66" rx="16" ry="7" fill="{darken("#E6EEFF", .2)}"/><ellipse cx="60" cy="64" rx="16" ry="7" fill="#E6EEFF"/>'
        s += f'<path d="M50,62 Q60,52 70,62" fill="{TEAL}"/><path d="M53,60 Q58,55 63,56" stroke="#fff" stroke-width="1.2" fill="none"/>'
        s += f'<ellipse cx="60" cy="74" rx="10" ry="3" fill="{TEAL}" opacity=".5" filter="url(#{p}glow)"/>'
        s += finale(p, st, mx, ((20, 30, 3.4), (102, 26, 2.8), (96, 70, 2.2)))
    return s

def b_mine(p, st, mx):
    s = defs_for(p, st, rad(p, "comet", [(0, "#FFFFFF"), (.4, "#BFF6FF"), (1, "#3FA8D8")], ".4", ".35", ".7")) + ground(p, 84)
    # comet rock
    rock_c = tone("#8FA6CC", st)
    s += f'<path d="M24,90 Q22,74 36,68 Q50,60 64,66 Q78,62 90,72 Q100,80 96,90Z" fill="{rock_c}"/><path d="M24,90 Q22,74 36,68 Q46,63 54,64 Q40,72 36,90Z" fill="{lighten(rock_c, .3)}"/>'
    s += snowcap(30, 60, 68, st, 3)
    if st == 0:
        s += f'<g transform="rotate(-58 70 88)"><path d="M62,88 L70,46 L78,88" stroke="{tone("#B9C3E8", 0)}" stroke-width="3" fill="none"/><path d="M64,78 L76,78 M66,66 L74,66" stroke="{tone("#B9C3E8", 0)}" stroke-width="2"/></g>'
        s += rust(44, 80, 2.6) + rubble(0, ((80, 92, 4),))
        return s
    met = tone("#B9C3E8", st)
    s += f'<path d="M48,72 L60,22 L72,72" stroke="{darken(met, .3)}" stroke-width="3.4" fill="none" transform="translate(1.5 1)"/><path d="M48,72 L60,22 L72,72" stroke="{met}" stroke-width="3.4" fill="none"/>'
    s += f'<path d="M51,60 L69,60 M54,46 L66,46 M57,34 L63,34 M51,60 L66,46 M54,46 L63,34" stroke="{met}" stroke-width="1.6"/>'
    s += f'<rect x="56" y="18" width="8" height="6" rx="1.5" fill="{tone("#F0B45C", st)}"/><path d="M60,24 L60,{70 if st >= 2 else 50}" stroke="#5F6A9B" stroke-width="1.6"/>'
    if st == 1: s += patch(64, 62, 6, 5) + rust(36, 82, 1.8)
    if st >= 2:
        s += f'<circle cx="60" cy="74" r="6" fill="#8FE3FF" opacity=".6" filter="url(#{p}glow)"/>' + glowdot(p, 60, 17, "#FF9AD5", 1.6)
        # cart with comet ice
        s += blk(80, 80, 14, 8, "#F0B45C", st, 3) + f'<circle cx="83" cy="89" r="1.8" fill="#3A3F6A"/><circle cx="91" cy="89" r="1.8" fill="#3A3F6A"/>'
        s += f'<path d="M81,80 l3,-5 l3,3 l3,-4 l3,6z" fill="url(#{p}comet)"/>'
    if st == 3:
        for x, y, r in ((30, 60, 4), (92, 60, 3.4), (40, 50, 2.6)):
            s += f'<circle cx="{x}" cy="{y}" r="{r*2}" fill="#8FE3FF" opacity=".45" filter="url(#{p}glow)"/><path d="M{x},{y-r} L{x+r*.8},{y} L{x},{y+r} L{x-r*.8},{y}Z" fill="url(#{p}comet)"/>'
        s += finale(p, st, mx, ((22, 30, 3.2), (100, 34, 2.6)))
    return s

def b_spa(p, st, mx):
    s = defs_for(p, st, lin(p, "water", [(0, "#BFFFF4"), (.6, "#5FD6D0"), (1, "#2F9AB0")], horiz=False)) + ground(p, 90)
    rk = tone("#8E9BC8", st)
    # pool rim of rocks
    s += f'<ellipse cx="60" cy="82" rx="38" ry="12" fill="{darken(rk, .25)}"/><ellipse cx="60" cy="80" rx="38" ry="12" fill="{rk}"/>'
    if st == 0:
        s += f'<ellipse cx="60" cy="80" rx="30" ry="8" fill="#DDEBFF"/>' + crack([(40, 80), (52, 78), (58, 83), (72, 79)], "#8EA0CC") + crack([(62, 76), (66, 80)], "#8EA0CC")
    else:
        s += f'<ellipse cx="60" cy="80" rx="30" ry="8" fill="url(#{p}water)" opacity="{.7 if st == 1 else 1}"/>'
        s += f'<path d="M44,78 Q52,76 58,78" stroke="#fff" stroke-width="1.2" opacity=".7" fill="none"/>'
    s += "".join(f'<ellipse cx="{x}" cy="{y}" rx="{r}" ry="{r*.7:.1f}" fill="{lighten(rk, .2)}"/>' for x, y, r in ((24, 80, 6), (96, 80, 6), (34, 89, 5), (84, 89, 5), (60, 92, 5)))
    # little hut
    s += blk(70, 48, 22, 22, "#E9D8C8", st, 5) + gable(66, 96, 49, 34, "#7FB8E0", st, 5) + snowcap(66, 96, 49, st, 3)
    s += win(p, 76, 56, 8, 7, st, mx)
    if st == 0:
        s += rubble(0, ((30, 70, 5),)) + broken(0, rusts=((74, 64, 2),))
        return s
    if st == 1: s += patch(86, 40, 5, 5)
    if st >= 2:
        for x in (46, 58, 70):
            s += f'<path d="M{x},72 Q{x-4},64 {x},58 Q{x+4},52 {x},46" stroke="#fff" stroke-width="2.4" fill="none" opacity=".45" stroke-linecap="round"/>'
        s += f'<path d="M30,66 L30,82" stroke="#8A6A5A" stroke-width="1.2"/>' + beacon(p, 30, 64, "#FFC46B", 1.8)
    if st == 3:
        s += f'<path d="M10,30 Q34,14 58,26 Q82,38 110,18" stroke="{AUR1}" stroke-width="7" fill="none" opacity=".45" filter="url(#{p}glow)"/>'
        s += f'<path d="M10,34 Q34,20 58,30 Q82,40 110,24" stroke="{AUR2}" stroke-width="3" fill="none" opacity=".5" filter="url(#{p}glow)"/>'
        s += finale(p, st, mx, ((20, 50, 3), (104, 46, 2.6)))
    return s

def b_boiler(p, st, mx):
    s = defs_for(p, st, lin(p, "tank", [(0, "#8E99C9"), (.3, "#F2F5FF"), (.6, "#B9C3E8"), (1, "#5F6A9B")])) + ground(p, 84)
    s += blk(22, 58, 40, 32, "#C98A6A", st, 6)
    s += "".join(f'<path d="M22,{y} L62,{y}" stroke="{darken(tone("#C98A6A", st), .2)}" stroke-width=".7"/>' for y in (66, 74, 82))
    # tank
    tk = f"url(#{p}tank)" if st else tone("#8E99C9", 0)
    s += f'<rect x="64" y="52" width="26" height="38" rx="6" fill="{tk}"/><ellipse cx="77" cy="52" rx="13" ry="4" fill="{tone("#E6EEFF", st)}"/>'
    s += f'<circle cx="77" cy="66" r="5" fill="{tone("#F2F5FF", st)}"/><path d="M77,66 L{80 if st else 75},{63 if st else 69}" stroke="#C0392B" stroke-width="1.2"/>'
    # chimney pipe
    s += f'<rect x="30" y="34" width="7" height="25" fill="{tone("#9AA3CC", st)}"/><rect x="28.5" y="32" width="10" height="4" rx="1" fill="{tone("#B9C3E8", st)}"/>'
    s += f'<path d="M62,64 L64,64 M62,80 L64,80" stroke="{tone("#9AA3CC", st)}" stroke-width="3"/>'
    if st == 0:
        s += f'<rect x="40" y="70" width="12" height="10" rx="2" fill="#1E2244"/>' + rust(70, 80, 3) + rust(46, 62, 2) + crack([(26, 62), (30, 68), (28, 74)])
        s += snowcap(22, 62, 58, 0, 4) + snowcap(64, 90, 50, 0, 3)
        return s
    fire = st == 2
    s += (f'<rect x="38" y="68" width="16" height="14" rx="3" fill="#FF8A4A" opacity=".6" filter="url(#{p}glow)"/>' if fire else "") + f'<rect x="40" y="70" width="12" height="10" rx="2" fill="{"#FFB45C" if fire else "#8A5A3A"}"/>'
    s += f'<path d="M40,75 L52,75 M46,70 L46,80" stroke="#5A3A2A" stroke-width=".8"/>'
    if st == 1: s += patch(68, 74, 6, 6)
    if fire:
        s += "".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#F4FBFF" opacity="{o}"/>' for x, y, r, o in ((34, 26, 4, .6), (38, 18, 5, .45), (32, 10, 3.6, .3)))
        s += glowdot(p, 86, 48, "#FF9AD5", 1.6) + finale(p, st, mx, ((100, 36, 2.8), (16, 44, 2.6)))
    return s

def b_market(p, st, mx):
    s = defs_for(p, st, f'<pattern id="{p}stripe" width="10" height="12" patternUnits="userSpaceOnUse"><rect width="5" height="12" fill="{tone("#7FD3F5", st)}"/><rect x="5" width="5" height="12" fill="{tone("#F4FBFF", st)}"/></pattern>') + ground(p, 86)
    s += blk(26, 62, 62, 28, "#E9EEF8", st, 6)
    s += f'<rect x="30" y="76" width="54" height="5" fill="{tone("#A9765F", st)}"/>'
    if st == 0:
        s += f'<path d="M22,62 L28,52 L46,54 L42,62Z M64,52 L92,52 L96,62 L70,64Z" fill="{tone("#7FD3F5", 0)}"/>'
        s += rubble(0, ((34, 90, 5), (90, 90, 4)), "#C98A3A") + crack([(40, 66), (46, 72)]) + rust(80, 70, 2)
        s += f'<g transform="rotate(20 100 86)"><rect x="92" y="80" width="16" height="10" rx="2" fill="{tone("#F0B45C", 0)}"/></g>'
        return s
    s += f'<path d="M22,62 L28,50 L90,50 L96,62Z" fill="url(#{p}stripe)"/>'
    s += f'<path d="M22,62 Q26.5,67 31,62 Q35.5,67 40,62 Q44.5,67 49,62 Q53.5,67 58,62 Q62.5,67 67,62 Q71.5,67 76,62 Q80.5,67 85,62 Q89.5,67 94,62" fill="{tone("#F4FBFF", st)}"/>'
    # fish on counter
    for x, c in ((36, "#9FD3FF"), (50, "#FFB0C8"), (64, "#B9F0D0")):
        s += f'<path d="M{x},74 Q{x+5},70 {x+10},74 Q{x+5},78 {x},74Z M{x+10},74 l3,-2.4 l0,4.8z" fill="{tone(c, st)}"/>'
    s += win(p, 76, 66, 8, 8, st, mx)
    s += blk(90, 80, 10, 10, "#7FD3F5", st, 3) + snowcap(26, 88, 50, st, 3)
    if st == 1: s += patch(56, 52, 7, 6)
    if st >= 2:
        s += f'<rect x="48" y="38" width="22" height="11" rx="3" fill="{tone("#5F8FD0", st)}"/>'
        s += f'<path d="M53,43.5 Q58,40 63,43.5 Q58,47 53,43.5Z M63,43.5 l3,-2 l0,4z" fill="{LIT}"/>'
    if st == 3:
        # penguin mascot sign on the roof
        s += f'<ellipse cx="59" cy="28" rx="6" ry="8" fill="#2A3262"/><ellipse cx="59" cy="30" rx="4" ry="5.6" fill="#F4FBFF"/><path d="M57.4,25 L60.6,25 L59,27Z" fill="#F0B45C"/><circle cx="57.4" cy="23.6" r=".8" fill="#fff"/><circle cx="60.6" cy="23.6" r=".8" fill="#fff"/>'
        s += f'<path d="M24,52 Q40,58 58,52 Q76,58 94,52" stroke="#5F6A9B" stroke-width=".7" fill="none"/>'
        for i, (x, y) in enumerate(((30, 54), (40, 56), (50, 55.5), (66, 55.5), (76, 56), (86, 54))):
            c = (LIT, "#8FD3FF", "#FF9AD5")[i % 3]
            s += f'<circle cx="{x}" cy="{y+1.4}" r="2" fill="{c}" opacity=".7" filter="url(#{p}glow)"/><circle cx="{x}" cy="{y+1.4}" r="1.1" fill="{c}"/>'
        s += finale(p, st, mx, ((100, 30, 3), (18, 36, 2.6)))
    return s

def b_cave(p, st, mx):
    s = defs_for(p, st, rad(p, "cry", [(0, "#FFFFFF"), (.5, "#B8F4FF"), (1, "#5FB8E8")], ".4", ".3", ".8")) + ground(p, 92)
    m = tone("#A6C8EC", st)
    s += f'<path d="M14,92 Q14,60 34,46 Q52,32 72,40 Q98,48 104,92Z" fill="{darken(m, .25)}"/>'
    s += f'<path d="M14,92 Q14,60 34,46 Q52,32 72,40 Q92,46 98,92Z" fill="{m}"/><path d="M18,86 Q18,62 34,50 Q46,40 58,40 Q38,54 32,86Z" fill="{lighten(m, .3)}"/>'
    s += snowcap(30, 80, 42, st, 6)
    # cave mouth with keystone
    s += f'<path d="M42,92 L42,72 Q58,54 74,72 L74,92Z" fill="#141833"/>'
    s += f'<path d="M40,92 L40,72 Q58,52 76,72 L76,92" stroke="{tone("#D6E6F8", st)}" stroke-width="3" fill="none"/>'
    s += f'<path d="M54,58 L62,58 L61,64 L55,64Z" fill="{tone("#D6E6F8", st)}"/>'
    s += icicles(46, 70, 70, st, 6, 5)
    gop = {0: .3, 1: .9, 2: 1}[st]
    if st == 2: s += f'<circle cx="58" cy="61" r="4" fill="#FFE08A" opacity=".55" filter="url(#{p}glow)"/>'
    s += glyph(58, 61, 1.8, "#C9A060" if st == 0 else "#F0B45C", gop, .7)
    if st == 0:
        s += f'<path d="M44,92 Q46,80 54,82 Q60,76 66,82 Q74,80 74,92Z" fill="{tone("#DDEBFF", 0)}"/><path d="M52,84 L58,88 M62,82 L66,88" stroke="#8EA0CC" stroke-width="1"/>'
        s += crack([(28, 66), (32, 72), (30, 80)], "#6A80B0")
        return s
    s += f'<path d="M48,92 Q58,86 68,92" fill="{tone("#2A3262", st)}"/>'
    if st == 1:
        s += f'<path d="M36,74 L36,88" stroke="#8A6A5A" stroke-width="1.2"/>' + beacon(p, 36, 72, "#FFC46B", 1.6)
    else:
        s += f'<path d="M44,92 L44,74 Q58,58 72,74 L72,92Z" fill="#8FE3FF" opacity=".22"/>'
        for x, y, h in ((50, 90, 9), (56, 90, 13), (64, 90, 10), (88, 90, 8), (24, 90, 7)):
            s += f'<polygon points="{x-3},{y} {x},{y-h} {x+3},{y}" fill="url(#{p}cry)"/><polygon points="{x-3},{y} {x},{y-h} {x},{y}" fill="#fff" opacity=".45"/>'
        s += f'<ellipse cx="58" cy="84" rx="14" ry="6" fill="#8FE3FF" opacity=".45" filter="url(#{p}glow)"/>'
        s += beacon(p, 36, 72, "#FFC46B", 1.8) + finale(p, st, mx, ((96, 34, 2.8), (16, 44, 2.4)))
    return s

PAL = dict(sky0="#0F2A4A", sky1="#12305A", sky2="#0B1A36", neb1=AUR1, neb2=AUR2,
           top0="#F6FCFF", top1="#D4EEFF", top2="#A8D2EE", side0="#7FB2DA", side1="#3E6E9E", rim="#FFFFFF", path="#FFFFFF", stars=36)

def bg():
    p = "c2bg_"
    rnd = random.Random(21)
    far = ""
    # aurora curtains
    far += f'<path d="M-10,70 Q80,20 170,60 Q260,100 400,40" stroke="{AUR1}" stroke-width="26" fill="none" opacity=".22" filter="url(#{p}neb)"/>'
    far += f'<path d="M-10,60 Q90,24 180,52 Q270,82 400,34" stroke="{AUR1}" stroke-width="5" fill="none" opacity=".35" filter="url(#{p}glow)"/>'
    far += f'<path d="M-10,84 Q100,44 200,74 Q290,100 400,60" stroke="{AUR2}" stroke-width="3" fill="none" opacity=".35" filter="url(#{p}glow)"/>'
    # pale moon
    far += f'<circle cx="64" cy="44" r="18" fill="#E6F4FF"/><circle cx="58" cy="40" r="4" fill="#C8DEF2"/><circle cx="70" cy="50" r="3" fill="#C8DEF2"/><circle cx="64" cy="44" r="26" fill="#E6F4FF" opacity=".18" filter="url(#{p}glow)"/>'
    # floating icebergs far
    for i in range(9):
        x, y, r = rnd.uniform(10, 380), rnd.uniform(90, 140), rnd.uniform(5, 10)
        far += f'<g opacity=".6" filter="url(#{p}far)"><polygon points="{x-r},{y} {x-r*.4:.1f},{y-r*1.1:.1f} {x+r*.3:.1f},{y-r*.6:.1f} {x+r},{y}" fill="#BFE0F5"/><polygon points="{x-r},{y} {x+r},{y} {x+r*.2:.1f},{y+r*.7:.1f}" fill="#6E9CC8"/></g>'
    # icicles under the floe
    under = ""
    for x, y in ((60, 254), (90, 264), (130, 270), (170, 274), (210, 274), (250, 270), (290, 262), (330, 250)):
        h = rnd.uniform(14, 30)
        under += f'<polygon points="{x-7},{y+20} {x},{y+20+h:.0f} {x+7},{y+20}" fill="#9FD0F0"/><polygon points="{x-7},{y+20} {x},{y+20+h:.0f} {x},{y+20}" fill="#E6F7FF" opacity=".7"/>'
    on = ""
    # snow drifts and ice cracks on top
    on += '<path d="M30,214 Q60,204 90,214 Z M300,174 Q330,164 356,178 Z" fill="#FFFFFF" opacity=".8"/>'
    on += '<path d="M120,240 L140,232 L150,238 M250,236 L270,244 L284,240" stroke="#9CC6E6" stroke-width="1.2" fill="none"/>'
    on += "".join(f'<circle cx="{x}" cy="{y}" r="2" fill="#FFFFFF" opacity=".9"/>' for x, y in ((80, 180), (240, 160), (340, 220)))
    near = ""
    for x, y, r in ((16, 120, 13), (372, 112, 10), (352, 288, 15), (28, 292, 12)):
        near += f'<polygon points="{x-r},{y} {x-r*.5:.1f},{y-r:.1f} {x+r*.4:.1f},{y-r*.8:.1f} {x+r},{y}" fill="#E6F7FF"/><polygon points="{x-r*.5:.1f},{y-r:.1f} {x+r*.4:.1f},{y-r*.8:.1f} {x},{y}" fill="#FFFFFF"/><polygon points="{x-r},{y} {x+r},{y} {x+r*.1:.1f},{y+r*.8:.1f}" fill="#7FB0DA"/>'
    near += "".join(sparkle(x, y, r, .8) for x, y, r in ((40, 30, 4), (210, 20, 3), (330, 130, 2.6)))
    # falling snow
    near += "".join(f'<circle cx="{rnd.uniform(0, 390):.0f}" cy="{rnd.uniform(0, 300):.0f}" r="{rnd.choice((1, 1.4, 1.8))}" fill="#FFFFFF" opacity="{rnd.uniform(.35, .8):.2f}"/>' for _ in range(28))
    return background(PAL, p, far, under, on, near, seed=22)

CH = Chapter(2, "프로스티아", [
    ("ice-dock", "얼음 부두", 3, b_dock, "back"),
    ("comet-mine", "혜성 채굴장", 3, b_mine, "left"),
    ("aurora-spa", "오로라 온천", 3, b_spa, "right"),
    ("ice-cave", "얼음 동굴", 2, b_cave, "fl"),
    ("boiler-room", "보일러실", 2, b_boiler, "fc"),
    ("penguin-market", "펭귄 마켓", 3, b_market, "fr"),
], bg,
    preview={"ice-dock": 3, "comet-mine": 2, "aurora-spa": 1, "ice-cave": 0, "boiler-room": 0, "penguin-market": 0},
    rows=[("ice-cave", .7), ("aurora-spa", .4), ("comet-mine", .15)], cost=(8, 18))

if __name__ == "__main__":
    CH.write()
