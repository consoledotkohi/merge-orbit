import math, os, random, subprocess, sys
from art_lib import R, lin, rad, star5_pts, sparkle, hexmix, facet_fan
import c_cutscenes_ch1 as C1
import c_customers as CU

W, H = 900, 1200
yuri_cs, vivo, glyph, common, PIX = C1.yuri_cs, C1.vivo, C1.glyph, C1.common, C1.PIX
stars, dust, defs = C1.stars, C1.dust, C1.defs


# ---------------- placement helpers ----------------
def yuri_at(p, gx, gy, sc, expr="smile", **kw):
    """Yuri standing on ground point (gx, gy)."""
    return (f'<ellipse cx="{gx}" cy="{gy}" rx="{80*sc:.0f}" ry="{11*sc:.0f}" fill="#04061A" opacity=".4" filter="url(#{p}blur)"/>'
            + yuri_cs(p, gx, gy - 346 * sc, sc, expr, **kw))


def vivo_at(p, gx, gy, ysc, expr, rot=0, noise=False, dx=0):
    """Vivo hovering beside a Yuri of scale ysc standing on gy: dome top at her shoulder."""
    vs = 2.8 * ysc
    cy = gy - 280 * ysc + 46 * vs
    q = p + "v"
    s = f'<defs>{common(q)}</defs>'
    s += f'<ellipse cx="{gx}" cy="{gy}" rx="{36*vs:.0f}" ry="{5*vs:.0f}" fill="#04061A" opacity=".4" filter="url(#{p}blur)"/>'
    g = vivo(q, gx, cy, expr, vs)
    if noise:
        rnd = random.Random(7)
        n = ''.join(f'<rect x="{rnd.uniform(-27, 25):.1f}" y="{rnd.uniform(-15, 19):.1f}" width="{rnd.uniform(1.5, 6):.1f}" height="1.6" fill="{rnd.choice(["#8FD3FF", "#FFFFFF", "#FF9AD5", "#C9D1F2"])}" opacity="{rnd.uniform(.4, 1):.2f}"/>' for _ in range(70))
        n += ''.join(f'<rect x="-27" y="{y}" width="54" height="1.2" fill="#8FD3FF" opacity=".25"/>' for y in range(-14, 21, 4))
        g += f'<g transform="translate({gx} {cy}) scale({vs})"><rect x="-27" y="-15" width="54" height="36" rx="8" fill="#141833"/>{n}</g>'
    if rot:
        g = f'<g transform="rotate({rot} {gx} {cy})">{g}</g>'
    return s + g


def place(fn, p, gx, gy, sc, flip=False, noground=None):
    """a customer drawing (200x260, ground at 100,246) placed with its ground point at (gx, gy).
    noground=(w, op) strips that customer's own floor shadow (for characters drawn in the air)."""
    f = f" scale(-1 1)" if flip else ""
    body = fn(p)
    if noground:
        g = CU.ground(p, 100, 246, *noground)
        assert g in body
        body = body.replace(g, "")
    return f'<g transform="translate({gx} {gy}){f} scale({sc}) translate(-100 -246)">{body}</g>'


def shiver(x, y, h, sc=1):
    return (f'<path d="M{x},{y} q{-6*sc},{h*.15} 0,{h*.3} t0,{h*.3} M{x+10*sc},{y+h*.1} q{-5*sc},{h*.12} 0,{h*.25} t0,{h*.25}" '
            f'stroke="#E8F4FF" stroke-width="{4*sc}" fill="none" stroke-linecap="round" opacity=".8"/>')


def snowfall(seed, n, y0=0, y1=1200, op=.8):
    rnd = random.Random(seed)
    s = ""
    for _ in range(n):
        x, y, r = rnd.uniform(0, 900), rnd.uniform(y0, y1), rnd.uniform(3, 9)
        s += CU.snowflake(round(x), round(y), round(r, 1), round(rnd.uniform(.4, op), 2), sw=1.6) if r > 6 else f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{r*.45:.1f}" fill="#fff" opacity="{rnd.uniform(.4, op):.2f}"/>'
    return s


# ---------------- ch2 Frostia ----------------
def ch2_01(p="c21_"):
    s = defs(p) + '<defs>' + lin(p, "sky", [(0, "#3E3A8A"), (.5, "#6E7FD0"), (1, "#BFD8FF")], horiz=False) + \
        lin(p, "snow", [(0, "#F4F8FF"), (1, "#B9C8F0")], horiz=False) + \
        rad(p, "ice", [(0, "#FFFFFF"), (.5, "#CFEFFF"), (1, "#7FB6E6")], cx=".4", cy=".3", r=".8") + \
        lin(p, "rock", [(0, "#9AA3D6"), (1, "#4A5398")], horiz=False) + '</defs>'
    s += f'<rect width="{W}" height="{H}" fill="url(#{p}sky)"/>' + stars(3, 60, 0, 0, 900, 360)
    # aurora
    s += '<path d="M-40,160 C160,60 360,240 560,120 S860,80 960,150" stroke="#7EF0C0" stroke-width="70" fill="none" opacity=".22" stroke-linecap="round"/>'
    s += '<path d="M-40,220 C200,140 380,300 600,190 S860,170 960,230" stroke="#FF9AD5" stroke-width="40" fill="none" opacity=".16" stroke-linecap="round"/>'
    s += '<path d="M-40,130 C140,70 380,190 580,100 S840,60 960,110" stroke="#8FD3FF" stroke-width="20" fill="none" opacity=".25" stroke-linecap="round"/>'
    # hills
    s += '<path d="M0,560 C120,440 260,470 360,520 C460,430 640,420 760,500 C820,470 880,480 900,490 L900,760 L0,760Z" fill="#DDE6FF"/>'
    s += '<path d="M0,620 C160,540 320,580 460,600 C600,560 760,560 900,600 L900,780 L0,780Z" fill="#C9D6FA"/>'
    s += '<path d="M380,520 L420,470 L460,520Z M700,500 L740,440 L790,505Z" fill="#fff" opacity=".7"/>'
    s += f'<path d="M0,700 C200,680 700,670 900,700 L900,1200 L0,1200Z" fill="url(#{p}snow)"/>'
    # frozen hot spring
    s += '<ellipse cx="470" cy="770" rx="290" ry="74" fill="#9AB4E8"/>'
    s += f'<ellipse cx="470" cy="764" rx="276" ry="66" fill="url(#{p}ice)"/>'
    s += '<path d="M330,750 L400,770 L380,800 M400,770 L470,756 L520,786 M470,756 L540,744 M600,770 L560,800" stroke="#7FB6E6" stroke-width="3" fill="none" opacity=".7"/>'
    s += '<path d="M260,740 Q360,710 470,712" stroke="#fff" stroke-width="7" fill="none" opacity=".7" stroke-linecap="round"/>'
    s += '<path d="M440,760 q8,-16 0,-30 M480,756 q8,-14 0,-26" stroke="#fff" stroke-width="4" fill="none" opacity=".35" stroke-linecap="round" stroke-dasharray="4 6"/>'
    for x, y, w, h in ((180, 760, 90, 60), (740, 750, 110, 70), (640, 720, 70, 40), (300, 716, 60, 34)):
        s += f'<ellipse cx="{x}" cy="{y}" rx="{w/2}" ry="{h/2}" fill="url(#{p}rock)"/><path d="M{x-w/2+6},{y-h*.15:.0f} Q{x},{y-h*.75:.0f} {x+w/2-6},{y-h*.15:.0f} Q{x},{y-h*.3:.0f} {x-w/2+6},{y-h*.15:.0f}Z" fill="#fff"/>'
        s += ''.join(f'<path d="M{x+dx},{y-h*.05:.0f} l4,{14+abs(dx)%9} l4,{-14-abs(dx)%9}Z" fill="#E8F4FF"/>' for dx in (-w*.3, -w*.05, w*.2))
    # Yuri shivering
    s += yuri_at(p, 230, 960, 1.32, "fluster", pose="arms", arms=("hug", "hug"))
    s += shiver(110, 560, 140) + shiver(340, 560, 140)
    s += '<path d="M268,440 q20,-10 34,4 q16,-12 26,6" stroke="#fff" stroke-width="6" fill="none" opacity=".6" stroke-linecap="round"/>'
    # Pengla family
    s += place(CU.pengla, p + "pa", 610, 950, 2.1) + place(CU.pengla, p + "pb", 790, 940, 1.95, flip=True)
    s += place(CU.pengla, p + "pc", 700, 980, 1.25)
    s += shiver(520, 640, 90, .8) + shiver(880, 640, 90, .8) + shiver(760, 830, 60, .6)
    s += snowfall(12, 90, 0, 900)
    return s


def ch2_02(p="c22_"):
    s = defs(p) + '<defs>' + lin(p, "cave", [(0, "#0E1440"), (.6, "#1B2E6E"), (1, "#0B0E26")], horiz=False) + \
        rad(p, "wallglow", [(0, "#BFF4FF"), (.4, "#8FD3FF66"), (1, "#8FD3FF00")], cx=".5", cy=".5", r=".5") + \
        lin(p, "floor", [(0, "#4F7FC8"), (1, "#1B2E6E")], horiz=False) + '</defs>'
    s += f'<rect width="{W}" height="{H}" fill="url(#{p}cave)"/>'
    # crystal walls
    rnd = random.Random(4)
    for _ in range(26):
        cx, cy, r = rnd.uniform(0, 900), rnd.choice([rnd.uniform(0, 260), rnd.uniform(700, 860)]), rnd.uniform(30, 90)
        pts = [(cx + r * math.cos(math.radians(a + rnd.uniform(-12, 12))), cy + r * .8 * math.sin(math.radians(a))) for a in range(0, 360, 60)]
        s += f'<g opacity="{rnd.uniform(.35, .7):.2f}">' + facet_fan(pts, (cx - r * .15, cy - r * .2), "#BFE6FF", "#2E4F96") + '</g>'
    # icicles from ceiling
    for x in range(20, 900, 46):
        h = 40 + (x * 37) % 90
        s += f'<path d="M{x-12},0 L{x+12},0 L{x},{h}Z" fill="#8FD3FF" opacity=".5"/><path d="M{x-4},0 L{x},{h*.8:.0f}" stroke="#fff" stroke-width="2" opacity=".5"/>'
    # glowing fusion-core motif on the wall
    s += f'<circle cx="600" cy="360" r="220" fill="url(#{p}wallglow)"/>'
    s += '<ellipse cx="600" cy="360" rx="150" ry="150" fill="#1B2E6E" opacity=".5"/>'
    s += f'<g filter="url(#{p}big)" opacity=".9">{glyph(600, 360, 22, "#FFD98A")}</g>' + glyph(600, 360, 22, "#F0B45C")
    s += f'<path d="M520,300 L120,900 L560,900Z" fill="#BFF4FF" opacity=".07"/>'
    # floor
    s += f'<path d="M0,860 C200,830 700,830 900,860 L900,1200 L0,1200Z" fill="url(#{p}floor)"/>'
    s += '<path d="M0,862 C200,832 700,832 900,862" stroke="#BFE6FF" stroke-width="4" fill="none" opacity=".6"/>'
    s += '<ellipse cx="560" cy="900" rx="260" ry="26" fill="#BFF4FF" opacity=".12"/>'
    # Yuri holding up her scarf end toward the wall
    sc_end = ('<path d="M14,64 C50,58 84,62 112,66 L116,80 C84,78 52,76 18,80Z" fill="url(#' + p + 'scarf)"/>'
              + f'<g filter="url(#{p}soft)" opacity=".8">{glyph(100, 74, 2.2, "#FFD98A")}</g>' + glyph(100, 74, 2.2))
    s += yuri_at(p, 240, 930, 1.36, "surprise", pose="arms", arms=("down", "reach"), extra=sc_end)
    s += '<path d="M420,470 Q500,430 540,400" stroke="#E8FBFF" stroke-width="3" fill="none" stroke-dasharray="8 10" opacity=".6"/>'
    # Vivo with a static-noise screen
    s += vivo_at(p, 700, 930, 1.36, "silence", noise=True)
    s += '<path d="M610,600 l-14,-14 M770,590 l14,-16 M790,630 l20,-4" stroke="#E8EBFF" stroke-width="5" stroke-linecap="round" opacity=".8"/>'
    s += dust(8, 40, 0, 300, 900, 880, "#BFF4FF", (.2, .6))
    return s



# ---------------- ch3 Verdun ----------------
def mushroom(x, y, h, w, cap1, cap2, op=1):
    s = f'<g opacity="{op}"><path d="M{x-w*.12:.0f},{y} Q{x-w*.16:.0f},{y-h*.5:.0f} {x-w*.08:.0f},{y-h:.0f} L{x+w*.08:.0f},{y-h:.0f} Q{x+w*.16:.0f},{y-h*.5:.0f} {x+w*.12:.0f},{y}Z" fill="#F4ECDA"/>'
    s += f'<path d="M{x-w*.06:.0f},{y-h*.1:.0f} Q{x-w*.1:.0f},{y-h*.5:.0f} {x-w*.05:.0f},{y-h*.9:.0f}" stroke="#fff" stroke-width="{w*.03:.1f}" fill="none" opacity=".6"/>'
    s += f'<path d="M{x-w/2:.0f},{y-h:.0f} C{x-w/2:.0f},{y-h-w*.55:.0f} {x+w/2:.0f},{y-h-w*.55:.0f} {x+w/2:.0f},{y-h:.0f} Q{x},{y-h+w*.12:.0f} {x-w/2:.0f},{y-h:.0f}Z" fill="{cap2}"/>'
    s += f'<path d="M{x-w*.46:.0f},{y-h-w*.04:.0f} C{x-w*.44:.0f},{y-h-w*.5:.0f} {x+w*.4:.0f},{y-h-w*.52:.0f} {x+w*.44:.0f},{y-h-w*.08:.0f} Q{x},{y-h-w*.02:.0f} {x-w*.46:.0f},{y-h-w*.04:.0f}Z" fill="{cap1}"/>'
    for dx, dy, r in ((-.22, -.26, .07), (.05, -.34, .05), (.24, -.2, .06), (-.02, -.16, .04)):
        s += f'<circle cx="{x+w*dx:.0f}" cy="{y-h+w*dy:.0f}" r="{w*r:.1f}" fill="#FFF6FB" opacity=".85"/>'
    s += f'<path d="M{x-w*.34:.0f},{y-h-w*.22:.0f} Q{x-w*.2:.0f},{y-h-w*.38:.0f} {x:.0f},{y-h-w*.4:.0f}" stroke="#fff" stroke-width="{w*.04:.1f}" fill="none" opacity=".55" stroke-linecap="round"/>'
    return s + '</g>'


def bloom(x, y, r, c1="#FFB3E0", c2="#FF7AC0"):
    s = "".join(f'<ellipse cx="{x}" cy="{y-r*.6:.1f}" rx="{r*.42:.1f}" ry="{r*.62:.1f}" fill="{c1}" transform="rotate({a} {x} {y})"/>' for a in range(0, 360, 72))
    return s + f'<circle cx="{x}" cy="{y}" r="{r*.32:.1f}" fill="#FFE08A"/><circle cx="{x-r*.1:.1f}" cy="{y-r*.1:.1f}" r="{r*.1:.1f}" fill="#fff"/>'


def ship(x, y, sc):
    s = f'<g transform="translate({x} {y}) scale({sc})">'
    s += '<path d="M-60,40 L-80,80 M60,40 L80,80" stroke="#6E79AA" stroke-width="8" stroke-linecap="round"/><ellipse cx="-80" cy="82" rx="14" ry="4" fill="#4A5398"/><ellipse cx="80" cy="82" rx="14" ry="4" fill="#4A5398"/>'
    s += '<path d="M-120,30 C-120,-30 -40,-56 40,-50 C100,-46 130,-10 130,20 C130,46 90,56 0,56 C-90,56 -120,52 -120,30Z" fill="#E8EBFF"/>'
    s += '<path d="M-120,30 C-110,48 -60,56 0,56 C90,56 130,46 130,20 L120,30 C100,44 60,48 0,48 C-60,48 -100,44 -120,30Z" fill="#9AA3D6"/>'
    s += '<path d="M60,-40 C90,-34 112,-14 116,8 L70,8Z" fill="#8FD3FF"/><path d="M72,-30 C88,-24 98,-14 102,-4" stroke="#fff" stroke-width="4" fill="none" opacity=".8"/>'
    s += '<path d="M-100,10 L60,10" stroke="#FFA48A" stroke-width="8"/><circle cx="-60" cy="-12" r="9" fill="#8FD3FF"/><circle cx="-30" cy="-16" r="9" fill="#8FD3FF"/>'
    s += '<path d="M-90,-20 C-70,-40 -20,-48 20,-46" stroke="#fff" stroke-width="5" fill="none" opacity=".7" stroke-linecap="round"/>'
    return s + '</g>'


def ch3_01(p="c31_"):
    s = defs(p) + '<defs>' + lin(p, "sky", [(0, "#2E2A6E"), (.55, "#7A5CB8"), (1, "#E6B8E0")], horiz=False) + \
        lin(p, "moss", [(0, "#8FE0A0"), (1, "#3E8F6E")], horiz=False) + \
        rad(p, "spore", [(0, "#E8FFD8"), (1, "#E8FFD800")], cx=".5", cy=".5", r=".5") + '</defs>'
    s += f'<rect width="{W}" height="{H}" fill="url(#{p}sky)"/>' + stars(9, 40, 0, 0, 900, 300)
    s += mushroom(120, 720, 460, 340, "#C9A8FF", "#8A6CFF", .55) + mushroom(780, 700, 520, 380, "#FFB3D9", "#D96AA8", .55)
    s += mushroom(470, 660, 300, 240, "#A8F0D0", "#4FA88A", .5)
    s += ship(640, 640, 1.2)
    s += '<path d="M0,700 C200,660 700,650 900,690 L900,1200 L0,1200Z" fill="url(#' + p + 'moss)"/>'
    s += '<path d="M0,702 C200,662 700,652 900,692" stroke="#C8F7D8" stroke-width="5" fill="none" opacity=".6"/>'
    s += mushroom(60, 960, 330, 230, "#FFC9A8", "#E98A62") + mushroom(850, 960, 380, 260, "#B3E8FF", "#5A9AE0")
    s += mushroom(160, 880, 90, 80, "#FFB3D9", "#D96AA8") + mushroom(760, 870, 70, 64, "#FFE08A", "#D9A040")
    s += ''.join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="url(#{p}spore)"/>' for x, y, r in ((300, 420, 26), (520, 300, 18), (700, 460, 22), (180, 560, 16), (620, 200, 14)))
    s += yuri_at(p, 330, 940, 1.36, "smile", pose="arms", arms=("down", "wave"))
    s += place(CU.murimuri, p + "m", 620, 950, 2.2)
    for x, y, r in ((520, 900, 22), (560, 860, 16), (710, 880, 20), (760, 920, 14), (470, 930, 12), (660, 600, 18), (540, 620, 12), (720, 560, 14)):
        s += bloom(x, y, r)
    s += sparkle(600, 560, 12) + sparkle(740, 620, 8, .8) + sparkle(500, 700, 7, .7)
    return s


def photo(p):
    s = '<g transform="rotate(-6 0 120)">'
    s += '<rect x="-70" y="66" width="140" height="110" rx="5" fill="#C9A87A"/>'
    s += '<rect x="-72" y="62" width="140" height="110" rx="5" fill="#FFF3DC"/>'
    s += '<rect x="-62" y="72" width="120" height="86" rx="2" fill="#D9B88A"/>'
    s += '<rect x="-62" y="72" width="120" height="40" fill="#E8CFA0"/>'
    # old cargo ship in the background
    s += '<path d="M10,112 C10,96 40,90 56,94 L58,118 L10,118Z" fill="#B8956A"/><circle cx="26" cy="104" r="3.4" fill="#E8CFA0"/>'
    # young grandma, silhouette only, face blurred
    s += f'<g filter="url(#{p}soft)"><circle cx="-20" cy="96" r="11" fill="#B07A60"/><path d="M-31,92 C-34,104 -30,118 -24,122 L-16,122 C-10,116 -8,104 -10,92Z" fill="#6E4636" opacity=".8"/></g>'
    s += '<path d="M-34,110 Q-20,104 -6,110 L-4,150 L-36,150Z" fill="#E08A72"/>'
    s += '<path d="M-36,116 Q-20,112 -4,116 L-6,122 Q-20,118 -34,122Z" fill="#8A6CFF" opacity=".9"/>'
    s += '<path d="M-6,118 L6,104" stroke="#E08A72" stroke-width="6" stroke-linecap="round"/>'
    s += '<rect x="-62" y="72" width="120" height="86" rx="2" fill="#FFE8B8" opacity=".25"/>'
    s += '<path d="M-72,62 L-50,62 L-72,84Z M68,150 L68,172 L46,172Z" fill="#E8D4B0"/>'
    return s + '</g>'


def ch3_02(p="c32_"):
    s = defs(p) + '<defs>' + lin(p, "wall", [(0, "#8B5E4A"), (1, "#5E3B2E")], horiz=False) + \
        lin(p, "plank", [(0, "#C99A82"), (1, "#8B5E4A")], horiz=False) + \
        rad(p, "lamp", [(0, "#FFE9A8"), (.4, "#FFD06A77"), (1, "#FFD06A00")], cx=".5", cy=".5", r=".5") + \
        lin(p, "floor", [(0, "#A9765F"), (1, "#5E3B2E")], horiz=False) + \
        lin(p, "coat", [(0, "#FFC9B6"), (.4, "#FFA48A"), (1, "#D9725C")]) + '</defs>'
    s += f'<rect width="{W}" height="{H}" fill="url(#{p}wall)"/>'
    s += ''.join(f'<path d="M0,{y} L900,{y}" stroke="#4A2E26" stroke-width="3" opacity=".5"/>' for y in range(60, 820, 70))
    # window with mushroom forest outside
    s += '<rect x="560" y="150" width="260" height="240" rx="20" fill="#6E4636"/><rect x="576" y="166" width="228" height="208" rx="12" fill="#5A4AA0"/>'
    s += f'<clipPath id="{p}win"><rect x="576" y="166" width="228" height="208" rx="12"/></clipPath><g clip-path="url(#{p}win)">' + stars(2, 20, 576, 166, 804, 300)
    s += mushroom(640, 400, 120, 120, "#FFB3D9", "#D96AA8") + mushroom(760, 400, 160, 140, "#A8F0D0", "#4FA88A") + '</g>'
    s += '<path d="M690,166 L690,374 M576,270 L804,270" stroke="#6E4636" stroke-width="10"/>'
    s += f'<circle cx="300" cy="200" r="200" fill="url(#{p}lamp)"/>'
    s += '<path d="M300,0 L300,150" stroke="#4A2E26" stroke-width="4"/><path d="M262,190 L338,190 L320,150 L280,150Z" fill="#F0B45C"/><circle cx="300" cy="196" r="10" fill="#FFF3D6"/>'
    # shelf with jars and keepsakes
    s += '<rect x="40" y="330" width="260" height="14" rx="4" fill="url(#' + p + 'plank)"/>'
    for x, h, c in ((60, 50, "#8FD3FF"), (100, 40, "#FFB3D9"), (136, 56, "#A8F0C4"), (180, 36, "#FFE08A")):
        s += f'<rect x="{x}" y="{330-h}" width="30" height="{h}" rx="6" fill="{c}" opacity=".85"/><rect x="{x+4}" y="{326-h}" width="22" height="8" rx="3" fill="#8B5E4A"/>'
    s += glyph(250, 312, 2.6, "#F0B45C", .9)
    # the same coral suit hanging on a peg
    s += '<circle cx="110" cy="420" r="8" fill="#6E4636"/>'
    s += f'<path d="M110,424 L60,450 Q50,560 70,640 L150,640 Q170,560 160,450Z" fill="url(#{p}coat)" opacity=".92"/>'
    s += f'<path d="M64,452 Q40,520 46,600 L66,600 Q66,530 80,470Z M156,452 Q180,520 174,600 L154,600 Q154,530 140,470Z" fill="url(#{p}coat)"/>'
    s += '<path d="M84,436 L110,470 L136,436" stroke="#FFC9B6" stroke-width="8" fill="none" stroke-linejoin="round"/><rect x="120" y="490" width="24" height="20" rx="4" fill="#FFB9A4"/>'
    s += '<path d="M66,600 L150,600 M70,580 Q110,592 150,580" stroke="#A9765F" stroke-width="10" fill="none"/>'
    s += '<path d="M110,450 L110,620" stroke="#C4604C" stroke-width="3" opacity=".6"/><path d="M76,460 Q66,540 78,620" stroke="#fff" stroke-width="5" fill="none" opacity=".35" stroke-linecap="round"/>'
    # floor, rug, open drawer
    s += f'<path d="M0,820 L900,820 L900,1200 L0,1200Z" fill="url(#{p}floor)"/>'
    s += '<ellipse cx="420" cy="940" rx="320" ry="60" fill="#8A6CFF" opacity=".55"/><ellipse cx="420" cy="940" rx="270" ry="44" fill="none" stroke="#FFE08A" stroke-width="4" opacity=".6"/>'
    s += '<rect x="640" y="600" width="220" height="230" rx="10" fill="#8B5E4A"/><rect x="652" y="612" width="196" height="90" rx="6" fill="#A9765F"/>'
    s += '<path d="M630,720 L870,720 L880,800 L620,800Z" fill="#C99A82"/><rect x="700" y="740" width="100" height="10" rx="5" fill="#F0B45C"/>'
    s += '<rect x="660" y="690" width="70" height="40" rx="3" fill="#FFF3DC" transform="rotate(-12 695 710)"/><rect x="740" y="696" width="60" height="34" rx="3" fill="#F7E8C6" transform="rotate(10 770 713)"/>'
    s += yuri_at(p, 410, 950, 1.42, "tears", pose="hold", paper=photo(p), hx=74, hy=124)
    s += dust(5, 40, 100, 100, 800, 860, "#FFE9C8")
    return s



# ---------------- Leo Fast (Hyperlink) ----------------
TEAL = "#3FE0D0"


def leo_defs(p):
    return (lin(p, "lsuit", [(0, "#7A84A8"), (.35, "#59618A"), (1, "#2E3456")]) +
            lin(p, "lsuitD", [(0, "#4A5274"), (1, "#262B48")]) +
            lin(p, "lhair", [(0, "#5F6A9B"), (.5, "#3A4068"), (1, "#23284A")], horiz=False) +
            rad(p, "lskin", [(0, "#FFF1E6"), (.6, "#F7D2BC"), (1, "#E0A88E")], cx=".4", cy=".35", r=".75") +
            lin(p, "lshoe", [(0, "#4A5274"), (1, "#1B1F38")], horiz=False))


def _leo_smirk(p):
    # confident: level squint eyes, one raised brow, lopsided smile
    s = '<path d="M-20,4 L-7,3 M7,3 L20,2" stroke="#2A2440" stroke-width="3" stroke-linecap="round"/>'
    s += '<path d="M-22,-8 Q-14,-11 -6,-8 M6,-10 Q14,-16 22,-11" stroke="#3A4068" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
    s += '<path d="M-6,24 Q4,28 12,19" stroke="#8A4A40" stroke-width="2.4" fill="none" stroke-linecap="round"/>'
    s += f'<ellipse cx="-16" cy="16" rx="5" ry="2.6" fill="#FF9FB4" opacity=".3" filter="url(#{p}soft)"/>'
    return s


def _leo_fluster(p):
    # caught off guard: worried brows tipped down, wobbly eyes, wavy mouth, sweat, blush
    s = '<path d="M-22,-5 Q-14,-10 -6,-12 M6,-12 Q14,-10 22,-5" stroke="#3A4068" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
    s += '<path d="M-20,4 Q-17,1 -14,4 Q-11,7 -8,4 M8,4 Q11,1 14,4 Q17,7 20,4" stroke="#2A2440" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
    s += '<path d="M-8,24 Q-4,20 0,24 Q4,28 8,24" stroke="#8A4A40" stroke-width="2.4" fill="none" stroke-linecap="round"/>'
    s += f'<ellipse cx="-16" cy="15" rx="6" ry="3" fill="#FF9FB4" opacity=".5" filter="url(#{p}soft)"/><ellipse cx="16" cy="15" rx="6" ry="3" fill="#FF9FB4" opacity=".5" filter="url(#{p}soft)"/>'
    s += '<path d="M-19,14 L-17,11 M-14,14 L-12,11 M13,14 L15,11 M18,14 L20,11" stroke="#E07A8A" stroke-width="1.2" stroke-linecap="round" opacity=".7"/>'
    s += '<path d="M40,-22 Q34,-12 37,-8 Q40,-5 43,-8 Q46,-12 40,-22Z" fill="#BFEFFF" stroke="#6FB6D8" stroke-width="1.2"/><ellipse cx="39" cy="-11" rx="1.2" ry="2" fill="#fff"/>'
    return s


def _leo_serious(p):
    # a rival's acknowledgement: steady half-open eyes, level brows, closed flat mouth
    s = '<path d="M-22,-8 L-6,-7 M6,-7 L22,-8" stroke="#3A4068" stroke-width="2.8" stroke-linecap="round"/>'
    for cx in (-13, 13):
        s += f'<ellipse cx="{cx}" cy="4" rx="5" ry="3.4" fill="#2A2440"/>'
        s += f'<path d="M{cx-6},1.2 L{cx+6},1.2" stroke="#E8B49C" stroke-width="2.6" stroke-linecap="round"/>'
        s += f'<circle cx="{cx+1.6}" cy="4" r="1.1" fill="#fff"/>'
    s += '<path d="M-6,23 L7,23" stroke="#8A4A40" stroke-width="2.4" stroke-linecap="round"/>'
    s += f'<ellipse cx="-16" cy="16" rx="5" ry="2.6" fill="#FF9FB4" opacity=".2" filter="url(#{p}soft)"/>'
    return s


LEO_FACE = {"smirk": _leo_smirk, "fluster": _leo_fluster, "serious": _leo_serious}


def leo(p, x, y, sc, expr="smirk", bust=False):
    """Leo Fast, tall adult rival. (x, y) = head centre; ground = y + 438*sc.
    expr: smirk | fluster | serious. bust=True drops the salute (arm hangs down) for face crops."""
    s = f'<g transform="translate({x} {y}) scale({sc})"><g transform="scale(1.2 1)">'
    # legs + shoes
    s += f'<path d="M-30,232 L-33,420 L-8,420 L-2,244Z" fill="url(#{p}lsuitD)"/><path d="M30,232 L33,420 L8,420 L2,244Z" fill="url(#{p}lsuitD)"/>'
    s += f'<path d="M-30,244 L-32,415 M30,244 L32,415" stroke="{TEAL}" stroke-width="2.4" opacity=".85"/>'
    s += f'<path d="M-36,418 L-6,418 Q0,418 0,428 L0,438 L-50,438 Q-56,438 -54,430 Q-50,420 -36,418Z" fill="url(#{p}lshoe)"/>'
    s += f'<path d="M36,418 L6,418 Q0,418 0,428 L0,438 L50,438 Q56,438 54,430 Q50,420 36,418Z" fill="url(#{p}lshoe)"/>'
    s += f'<path d="M-52,437 L-2,437 M2,437 L52,437" stroke="{TEAL}" stroke-width="2.4"/>'
    # long jacket
    s += f'<path d="M-48,66 Q-58,160 -52,244 L52,244 Q58,160 48,66 Q0,52 -48,66Z" fill="url(#{p}lsuit)"/>'
    s += '<path d="M-14,58 L14,58 L10,120 L-10,120Z" fill="#1E2240"/>'
    s += f'<path d="M-16,60 L-2,150 M16,60 L2,150" stroke="#23284A" stroke-width="6"/><path d="M-18,62 L-2,152 L-4,240 M18,62 L2,152 L4,240" stroke="{TEAL}" stroke-width="2.4" fill="none"/>'
    s += f'<path d="M-52,240 L52,240" stroke="{TEAL}" stroke-width="2.4"/>'
    s += '<path d="M-40,80 Q-48,160 -44,240" stroke="#B9C3E8" stroke-width="4" fill="none" opacity=".35" stroke-linecap="round"/>'
    s += f'<path d="M24,96 l8,6 -8,6 M32,96 l8,6 -8,6" stroke="{TEAL}" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
    s += '<circle cx="0" cy="168" r="3.4" fill="#B9C3E8"/><circle cx="0" cy="196" r="3.4" fill="#B9C3E8"/>'
    # viewer-left arm: hand in pocket
    s += f'<path d="M-46,72 Q-66,150 -48,214" stroke="url(#{p}lsuit)" stroke-width="22" fill="none" stroke-linecap="round"/>'
    s += '<path d="M-60,100 Q-70,150 -58,200" stroke="#B9C3E8" stroke-width="3" fill="none" opacity=".5" stroke-linecap="round"/>'
    s += f'<path d="M-58,200 L-36,214" stroke="{TEAL}" stroke-width="2.4"/><path d="M-50,214 L-30,214" stroke="#23284A" stroke-width="5" stroke-linecap="round"/>'
    if bust:
        s += f'<path d="M46,72 Q66,150 48,214" stroke="url(#{p}lsuit)" stroke-width="22" fill="none" stroke-linecap="round"/>'
    else:
        # viewer-right arm: easy two-finger salute
        s += f'<path d="M46,72 Q86,76 76,10" stroke="url(#{p}lsuit)" stroke-width="22" fill="none" stroke-linecap="round"/>'
        s += f'<path d="M66,22 L88,26" stroke="{TEAL}" stroke-width="2.4"/>'
        s += f'<circle cx="74" cy="0" r="11" fill="url(#{p}lskin)"/><path d="M70,-8 L60,-30 M78,-8 L72,-32" stroke="#F7D2BC" stroke-width="6" stroke-linecap="round"/>'
    s += '</g>'
    # neck + head (slightly larger head keeps him in the game's soft style)
    s += '<rect x="-10" y="34" width="20" height="28" fill="#E8B49C"/>'
    s += '<g transform="translate(0 44) scale(1.3) translate(0 -44)">'
    s += f'<ellipse cx="-31" cy="4" rx="5" ry="8" fill="url(#{p}lskin)"/><ellipse cx="31" cy="4" rx="5" ry="8" fill="#EDB8A0"/>'
    s += f'<path d="M-30,-6 C-30,-44 30,-44 30,-6 C30,22 16,40 0,42 C-16,40 -30,22 -30,-6Z" fill="url(#{p}lskin)"/>'
    s += '<path d="M20,30 Q28,18 30,0" stroke="#E0A88E" stroke-width="2" fill="none" opacity=".5"/>'
    s += LEO_FACE[expr](p)
    # swept-back hair with a teal streak
    s += f'<path d="M-33,-4 C-40,-44 -14,-62 10,-60 C38,-58 44,-34 36,-6 C34,-18 30,-26 22,-30 C12,-24 -6,-26 -20,-30 C-26,-24 -30,-14 -33,-4Z" fill="url(#{p}lhair)"/>'
    s += f'<path d="M-20,-30 C-8,-50 20,-54 34,-40 C26,-46 10,-46 0,-38Z" fill="#6E79AA" opacity=".7"/>'
    s += f'<path d="M-6,-56 C10,-58 28,-50 34,-34" stroke="{TEAL}" stroke-width="4" fill="none" stroke-linecap="round"/>'
    s += '<path d="M-28,-30 C-22,-46 -6,-54 8,-55" stroke="#B9C3E8" stroke-width="3" fill="none" stroke-linecap="round" opacity=".5"/>'
    # earpiece
    s += f'<circle cx="34" cy="4" r="3.4" fill="{TEAL}"/>'
    return s + '</g></g>'


def render_leo_faces():
    tiles = []
    for e in ("smirk", "fluster", "serious"):
        p = f"lf{e[:3]}_"
        body = f'<defs>{leo_defs(p)}{common(p)}</defs>' + leo(p, 100, 96, 0.86, e, bust=True)
        svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 160" width="400" height="320">\n{body}\n</svg>\n'
        open(os.path.join(R, "characters", "leo", f"leo-face-{e}.svg"), "w").write(svg)
        tiles.append(e)
    labels = {"smirk": "smirk 기본", "fluster": "fluster 당황", "serious": "serious 진지"}
    html = '<html><body style="margin:0;background:#1A1F3D;font-family:sans-serif;display:flex;gap:24px;padding:24px">'
    for e in tiles:
        html += (f'<div style="text-align:center;color:#DDE3FF"><div style="background:#2C3360;border-radius:16px">'
                 f'<img src="../characters/leo/leo-face-{e}.svg" width="400" height="320"></div><p>{labels[e]}</p>'
                 f'<div style="display:inline-block;background:#2C3360;border-radius:8px"><img src="../characters/leo/leo-face-{e}.svg" width="70" height="56"></div></div>')
    html += '</body></html>'
    hp = os.path.join(R, "previews", "leo-faces.html")
    open(hp, "w").write(html)
    subprocess.run(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars",
                    "--window-size=1320,480", f"--screenshot={os.path.join(R, 'previews', 'leo-faces.png')}", "file://" + hp],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return tiles


def leo_card():
    p = "leo_"
    s = f'<defs>{leo_defs(p)}{common(p)}</defs>'
    s += f'<ellipse cx="200" cy="608" rx="90" ry="12" fill="#04061A" opacity=".45" filter="url(#{p}blur)"/>'
    s += leo(p, 200, 170, 1.0)
    return s


# ---------------- ch4 Nebula Harbor ----------------
def harbor_bg(p, seed):
    s = '<defs>' + lin(p, "neb", [(0, "#2A1E5E"), (.5, "#6E3A8A"), (1, "#E07AB0")], horiz=False) + \
        lin(p, "dock", [(0, "#5F6A9B"), (1, "#262B52")], horiz=False) + '</defs>'
    s += f'<rect width="{W}" height="{H}" fill="url(#{p}neb)"/>' + stars(seed, 80, 0, 0, 900, 600)
    s += '<ellipse cx="250" cy="200" rx="300" ry="120" fill="#FF9AD5" opacity=".18" filter="url(#' + p + 'big)"/>'
    s += '<ellipse cx="700" cy="320" rx="260" ry="100" fill="#8FD3FF" opacity=".16" filter="url(#' + p + 'big)"/>'
    # harbour towers & cranes
    for x, h in ((60, 340), (180, 260), (760, 380), (860, 300)):
        s += f'<rect x="{x-24}" y="{780-h}" width="48" height="{h}" rx="8" fill="#3A3F78" opacity=".8"/>'
        s += ''.join(f'<rect x="{x-12}" y="{780-h+20+i*36}" width="24" height="8" rx="3" fill="#FFE08A" opacity=".7"/>' for i in range(int(h/48)))
    s += '<path d="M600,780 L620,420 L640,780 M620,430 L470,450 M470,450 L470,520" stroke="#6E79AA" stroke-width="8" fill="none"/>'
    s += f'<path d="M0,780 L900,780 L900,1200 L0,1200Z" fill="url(#{p}dock)"/>'
    s += '<path d="M0,782 L900,782" stroke="#B9C3E8" stroke-width="5" opacity=".7"/>'
    s += ''.join(f'<path d="M{x},782 L{x*1.5-225:.0f},1200" stroke="#3A3F78" stroke-width="3" opacity=".7"/>' for x in range(50, 900, 100))
    s += ''.join(f'<rect x="{x-8}" y="760" width="16" height="30" rx="5" fill="#8E99C9"/><circle cx="{x}" cy="758" r="6" fill="#FFE08A"/>' for x in (40, 860))
    return s


def hyper_ship(x, y, sc):
    s = f'<g transform="translate({x} {y}) scale({sc})">'
    s += '<path d="M-200,20 C-140,-40 80,-50 200,-10 C220,0 220,20 200,28 C80,50 -140,50 -200,20Z" fill="#59618A"/>'
    s += '<path d="M-200,20 C-140,40 80,44 200,28 L200,34 C80,56 -140,52 -200,24Z" fill="#2E3456"/>'
    s += f'<path d="M-170,8 C-80,-24 80,-30 190,-4" stroke="{TEAL}" stroke-width="4" fill="none"/>'
    s += '<path d="M60,-30 C110,-28 150,-18 176,-6 L80,-6Z" fill="#8FD3FF" opacity=".8"/>'
    s += f'<path d="M-200,16 L-240,6 M-200,24 L-250,26" stroke="{TEAL}" stroke-width="6" stroke-linecap="round" opacity=".7"/>'
    s += f'<path d="M-40,8 l14,10 -14,10 M-22,8 l14,10 -14,10" stroke="{TEAL}" stroke-width="4" fill="none"/>'
    return s + '</g>'


def ch4_01(p="c41_"):
    s = defs(p) + f'<defs>{leo_defs(p)}</defs>' + harbor_bg(p, 13)
    s += hyper_ship(560, 560, 1.4)
    s += f'<path d="M700,980 L860,300 L900,300 L900,980Z" fill="{TEAL}" opacity=".06"/>'
    s += yuri_at(p, 230, 950, 1.22, "sweat", pose="arms", arms=("hip", "hip"))
    s += f'<ellipse cx="620" cy="950" rx="110" ry="14" fill="#04061A" opacity=".45" filter="url(#{p}blur)"/>'
    s += leo(p, 620, 950 - 438 * 1.22, 1.22)
    s += sparkle(726, 268, 12, .9, "#BFFFF6") + sparkle(760, 300, 6, .7, "#BFFFF6")
    return s


def branch_office(x, y):
    s = f'<g transform="translate({x} {y})">'
    s += '<path d="M-150,0 L-150,-260 Q0,-330 150,-260 L150,0Z" fill="#8A6E9E"/><path d="M-150,-260 Q0,-330 150,-260 L150,-240 Q0,-310 -150,-240Z" fill="#B39CC8"/>'
    s += '<rect x="-50" y="-150" width="100" height="150" rx="10" fill="#4A3A6E"/><rect x="-40" y="-140" width="80" height="140" rx="6" fill="#FFE08A" opacity=".55"/>'
    s += '<rect x="-130" y="-200" width="60" height="50" rx="8" fill="#FFE08A" opacity=".6"/><rect x="70" y="-200" width="60" height="50" rx="8" fill="#FFE08A" opacity=".6"/>'
    s += '<rect x="-90" y="-250" width="180" height="40" rx="10" fill="#F0B45C"/><rect x="-82" y="-244" width="164" height="28" rx="6" fill="#FFF3D6"/>'
    s += '<path d="M0,-238 L0,-222 M-8,-232 Q0,-218 8,-232 M-6,-238 L6,-238" stroke="#4A5398" stroke-width="3" fill="none" stroke-linecap="round"/>'
    s += '<path d="M120,-280 L120,-360" stroke="#B9C3E8" stroke-width="5"/><path d="M120,-360 L170,-346 L120,-330Z" fill="#FF9AD5"/>'
    s += '<path d="M-150,-60 Q-130,-80 -150,-110 M150,-70 Q170,-90 150,-120" stroke="#8FD3FF" stroke-width="3" fill="none" opacity=".4"/>'
    return s + '</g>'


def ch4_02(p="c42_"):
    s = defs(p) + harbor_bg(p, 17)
    s += branch_office(600, 780)
    s += '<rect x="490" y="840" width="200" height="110" rx="12" fill="#A9765F"/><rect x="490" y="840" width="200" height="30" rx="10" fill="#C99A82"/><path d="M510,890 L670,890 M510,915 L670,915" stroke="#6E4636" stroke-width="4"/>'
    s += yuri_at(p, 240, 950, 1.3, "sweat", pose="arms", arms=("down", "hip"))
    s += place(CU.octo, p + "o", 600, 850, 2.15)
    s += '<path d="M440,380 L470,360 M430,420 L470,416 M800,390 L770,370" stroke="#FFF3D6" stroke-width="6" stroke-linecap="round" opacity=".8"/>'
    s += sparkle(820, 300, 14) + sparkle(780, 250, 8, .8)
    return s



# ---------------- ch5 Voltara ----------------
def lightning(x, y, sc, op=1):
    return (f'<g transform="translate({x} {y}) scale({sc})" opacity="{op}"><path d="M0,0 L-30,90 L-6,90 L-40,190 L20,70 L-6,70 L20,0Z" fill="#FFF3A0"/>'
            f'<path d="M0,0 L-30,90 L-6,90 L-40,190 L20,70 L-6,70 L20,0Z" fill="#FFF3A0" opacity=".5" transform="scale(1.15)"/></g>')


def ch5_01(p="c51_"):
    s = defs(p) + '<defs>' + lin(p, "sky", [(0, "#140F38"), (.5, "#3A2A78"), (1, "#7A5CB8")], horiz=False) + \
        lin(p, "stone", [(0, "#B9AEDD"), (.5, "#8A7FB8"), (1, "#4A4078")]) + \
        lin(p, "ground", [(0, "#4A4078"), (1, "#1B1840")], horiz=False) + '</defs>'
    s += f'<rect width="{W}" height="{H}" fill="url(#{p}sky)"/>'
    s += ''.join(f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="#5A4A9A" opacity=".6"/>' for x, y, rx, ry in ((120, 120, 220, 70), (520, 80, 260, 80), (820, 160, 200, 60), (340, 200, 200, 50)))
    s += f'<g filter="url(#{p}glow)">{lightning(180, 150, 1.2)}{lightning(740, 170, 1.0)}</g>' + lightning(180, 150, 1.2) + lightning(740, 170, 1.0)
    s += '<rect width="900" height="1200" fill="#FFF3A0" opacity=".05"/>'
    # ancient archive
    s += '<path d="M180,480 L450,360 L720,480Z" fill="#8A7FB8"/><path d="M200,476 L450,372 L700,476" stroke="#E8DCFF" stroke-width="4" fill="none" opacity=".6"/>'
    s += f'<rect x="190" y="480" width="520" height="30" rx="6" fill="url(#{p}stone)"/>'
    for x in (220, 320, 420, 520, 620):
        s += f'<rect x="{x}" y="510" width="60" height="240" fill="url(#{p}stone)"/><path d="M{x+14},520 L{x+14},740" stroke="#fff" stroke-width="4" opacity=".3"/>'
        s += f'<path d="M{x+30},560 l0,40 l12,10 M{x+30},640 l-10,10 0,30" stroke="#8FD3FF" stroke-width="3" fill="none" opacity=".8"/>'
    s += '<rect x="400" y="560" width="100" height="190" rx="50" fill="#1B1840"/><path d="M420,600 Q450,580 480,600" stroke="#FFE08A" stroke-width="3" fill="none" opacity=".7"/>'
    s += glyph(450, 430, 3.4, "#FFE08A", .9)
    s += f'<rect x="170" y="750" width="560" height="40" rx="6" fill="url(#{p}stone)"/>'
    s += f'<path d="M0,780 C200,760 700,760 900,780 L900,1200 L0,1200Z" fill="url(#{p}ground)"/>'
    s += ''.join(f'<path d="M{x},{y} l{w},0" stroke="#8FD3FF" stroke-width="3" opacity=".35"/>' for x, y, w in ((60, 840, 120), (700, 860, 140), (300, 1000, 200)))
    s += yuri_at(p, 450, 960, 1.28, "surprise", pose="arms", arms=("down", "down"))
    s += f'<g transform="translate(0 -120)">{place(CU.sparky, p + "s", 200, 900, 2.2, noground=(62, .8))}</g>'
    s += place(CU.lepto, p + "l", 700, 960, 2.0)
    return s


def ch5_02(p="c52_"):
    s = defs(p) + '<defs>' + rad(p, "mem", [(0, "#FFE9C8"), (.6, "#E0B48C"), (1, "#7A5A6E")], cx=".45", cy=".4", r=".8") + \
        lin(p, "body", [(0, "#E6FBF5"), (.35, "#9FE3D0"), (.8, "#6BB8A6"), (1, "#4E9484")]) + \
        lin(p, "sleeve", [(0, "#FFC9B6"), (.5, "#FFA48A"), (1, "#D9725C")], horiz=False) + \
        rad(p, "hand", [(0, "#FFF3EA"), (.6, "#FFDCC8"), (1, "#E8AE96")], cx=".4", cy=".35", r=".75") + \
        rad(p, "vig", [(0, "#00000000"), (.7, "#00000000"), (1, "#141833cc")], cx=".5", cy=".5", r=".7") + \
        f'<filter id="{p}dream" x="-10%" y="-10%" width="120%" height="120%"><feGaussianBlur stdDeviation="2.2"/></filter>' + '</defs>'
    # Vivo's body as the frame (close-up)
    s += '<rect width="900" height="1200" fill="#0D1026"/>' + stars(52, 50, 0, 0, 900, 1200)
    s += f'<path d="M60,140 L60,1080 Q60,1160 450,1160 Q840,1160 840,1080 L840,140Z" fill="url(#{p}body)"/>'
    s += '<ellipse cx="450" cy="140" rx="390" ry="90" fill="#C9F5E8"/><path d="M160,100 Q300,60 450,60" stroke="#fff" stroke-width="14" fill="none" opacity=".7" stroke-linecap="round"/>'
    s += '<rect x="580" y="-20" width="16" height="80" rx="8" fill="#8E99C9"/><circle cx="588" cy="-20" r="24" fill="#FF9AD5"/>'
    s += '<path d="M780,980 q30,-20 50,10 q10,30 -20,40 q-40,10 -30,-50Z" fill="#C98A5A" opacity=".75"/>'
    s += f'<polygon points="{star5_pts(170, 1000, 44, 21, -100)}" fill="#fff" stroke="#fff" stroke-width="10" stroke-linejoin="round"/><polygon points="{star5_pts(170, 1000, 34, 16, -100)}" fill="#F0B45C"/>'
    s += '<rect x="120" y="200" width="660" height="660" rx="70" fill="#C9D1F2"/><rect x="138" y="218" width="624" height="624" rx="58" fill="#141833"/>'
    # the memory, seen on the screen
    s += f'<clipPath id="{p}scr"><rect x="150" y="230" width="600" height="600" rx="50"/></clipPath><g clip-path="url(#{p}scr)">'
    s += f'<g filter="url(#{p}dream)" opacity=".92"><rect x="150" y="230" width="600" height="600" fill="url(#{p}mem)"/>'
    s += '<circle cx="580" cy="300" r="120" fill="#FFF3D6" opacity=".5"/>'
    s += '<path d="M150,640 L750,600 L750,830 L150,830Z" fill="#A9765F"/><path d="M150,640 L750,600" stroke="#E2B48C" stroke-width="6"/>'
    # tools on the bench
    s += '<rect x="200" y="660" width="90" height="12" rx="6" fill="#B9C3E8" transform="rotate(-8 245 666)"/><rect x="180" y="660" width="34" height="16" rx="6" fill="#FF9AD5" transform="rotate(-8 245 666)"/>'
    s += '<path d="M600,690 l70,-10 M664,668 a12,12 0 1 1 10,22" stroke="#B9C3E8" stroke-width="10" fill="none" stroke-linecap="round"/>'
    s += '<circle cx="330" cy="700" r="6" fill="#B9C3E8"/><circle cx="350" cy="712" r="5" fill="#B9C3E8"/><circle cx="560" cy="720" r="6" fill="#F0B45C"/>'
    # tiny Vivo being assembled
    s += f'<path d="M390,520 L390,640 Q390,672 450,672 Q510,672 510,640 L510,520Z" fill="url(#{p}body)"/>'
    s += '<ellipse cx="450" cy="520" rx="60" ry="18" fill="#C9F5E8"/><rect x="408" y="540" width="84" height="64" rx="14" fill="#C9D1F2"/><rect x="414" y="546" width="72" height="52" rx="10" fill="#141833"/>'
    s += '<path d="M420,560 l10,10 M480,560 l-10,10" stroke="#3A4078" stroke-width="3"/>'
    s += '<path d="M540,640 C540,600 600,590 610,620 Q580,612 560,640Z" fill="#C9F5E8"/>'
    s += '<path d="M380,600 q-20,10 -16,30 M520,600 q20,12 14,30" stroke="#8E99C9" stroke-width="8" fill="none" stroke-linecap="round"/>'
    # grandma's hands (coral sleeves, no face)
    s += f'<path d="M150,470 Q260,500 340,570 L310,610 Q230,550 150,540Z" fill="url(#{p}sleeve)"/>'
    s += f'<rect x="300" y="560" width="40" height="22" rx="10" fill="#FFC9B6" transform="rotate(38 320 571)"/>'
    s += f'<ellipse cx="370" cy="604" rx="34" ry="24" fill="url(#{p}hand)" transform="rotate(30 370 604)"/>'
    s += '<path d="M380,584 q14,6 16,20 M372,622 q16,0 22,-8" stroke="#E8AE96" stroke-width="7" fill="none" stroke-linecap="round"/>'
    s += f'<path d="M750,420 Q640,450 580,520 L612,556 Q670,500 750,486Z" fill="url(#{p}sleeve)"/>'
    s += f'<ellipse cx="560" cy="548" rx="30" ry="22" fill="url(#{p}hand)" transform="rotate(-30 560 548)"/>'
    s += '<rect x="486" y="560" width="70" height="10" rx="5" fill="#B9C3E8" transform="rotate(-34 520 565)"/><rect x="540" y="530" width="30" height="16" rx="6" fill="#8A6CFF" transform="rotate(-34 555 538)"/>'
    s += '<path d="M150,500 Q200,470 240,500" stroke="#8A6CFF" stroke-width="16" fill="none" stroke-linecap="round" opacity=".8"/>'
    s += '</g>'
    # screen artefacts
    s += ''.join(f'<rect x="150" y="{y}" width="600" height="2" fill="#8FD3FF" opacity=".12"/>' for y in range(232, 830, 8))
    s += f'<rect x="150" y="230" width="600" height="600" fill="url(#{p}vig)"/>'
    rnd = random.Random(3)
    s += ''.join(f'<rect x="{rnd.uniform(150, 700):.0f}" y="{rnd.uniform(240, 820):.0f}" width="{rnd.uniform(20, 80):.0f}" height="4" fill="#8FD3FF" opacity="{rnd.uniform(.2, .5):.2f}"/>' for _ in range(10))
    s += '<rect x="150" y="230" width="600" height="600" fill="#8FD3FF" opacity=".06"/></g>'
    s += '<path d="M170,260 L260,260 L170,350Z" fill="#fff" opacity=".08"/>'
    s += '<circle cx="700" cy="270" r="8" fill="#FF6A7A"/><text x="664" y="276" font-family="system-ui,sans-serif" font-weight="800" font-size="16" fill="#FF6A7A" text-anchor="end" opacity=".8">●</text>'
    # side arms of Vivo
    s += '<path d="M60,520 Q0,560 -10,640" stroke="#5F6A9B" stroke-width="40" fill="none" stroke-linecap="round"/><path d="M840,520 Q900,560 910,640" stroke="#5F6A9B" stroke-width="40" fill="none" stroke-linecap="round"/>'
    return s



# ---------------- ch6 Echo ----------------
def ripples(cx, cy, n, r0, step, col="#C9C0FF", op=.5):
    return "".join(f'<ellipse cx="{cx}" cy="{cy}" rx="{r0+i*step}" ry="{(r0+i*step)*.55:.0f}" fill="none" stroke="{col}" stroke-width="{4-i*.4:.1f}" opacity="{op*(1-i/n):.2f}"/>' for i in range(n))


def echo_bg(p, seed):
    s = '<defs>' + lin(p, "sky", [(0, "#1E1A4A"), (.5, "#4A3E8A"), (1, "#9A8ED8")], horiz=False) + \
        lin(p, "ground", [(0, "#8A7FC8"), (1, "#2E2A6E")], horiz=False) + '</defs>'
    s += f'<rect width="{W}" height="{H}" fill="url(#{p}sky)"/>' + stars(seed, 70, 0, 0, 900, 700)
    s += ''.join(f'<path d="M{x},{y} q30,-40 60,0 t60,0" stroke="#E8E0FF" stroke-width="3" fill="none" opacity=".25"/>' for x, y in ((80, 260), (600, 200), (400, 120), (700, 420)))
    for x, y, w, h in ((120, 600, 80, 220), (780, 560, 100, 280), (660, 640, 60, 160)):
        s += f'<rect x="{x-w/2}" y="{y-h}" width="{w}" height="{h}" rx="{w/2}" fill="#C9C0FF" opacity=".18"/>'
    s += f'<path d="M0,800 C200,770 700,770 900,800 L900,1200 L0,1200Z" fill="url(#{p}ground)"/>'
    s += '<path d="M0,802 C200,772 700,772 900,802" stroke="#E8E0FF" stroke-width="4" fill="none" opacity=".5"/>'
    return s


def ch6_01(p="c61_"):
    s = defs(p) + echo_bg(p, 61)
    s += ripples(650, 600, 6, 80, 70)
    s += yuri_at(p, 360, 950, 1.3, "smile", pose="arms", arms=("down", "reach"))
    s += f'<g transform="translate(0 -60)">{place(CU.echoling, p + "e", 650, 900, 2.5)}</g>'
    s += place(CU.owlprof, p + "o", 150, 930, 1.75)
    # the motif being deciphered, floating above the book
    s += f'<g filter="url(#{p}glow)" opacity=".8">{glyph(190, 470, 7, "#FFD98A")}</g>' + glyph(190, 470, 7, "#F0B45C")
    pts = ((120, 400), (160, 430), (230, 420), (260, 480), (220, 530), (140, 520))
    s += '<path d="M' + " L".join(f"{x},{y}" for x, y in pts) + 'Z" stroke="#FFE08A" stroke-width="1.6" fill="none" opacity=".6" stroke-dasharray="4 6"/>'
    s += "".join(f'<polygon points="{star5_pts(x, y, 6, 2.6)}" fill="#FFE08A"/>' for x, y in pts)
    s += '<path d="M190,540 L180,700" stroke="#FFE08A" stroke-width="2" opacity=".4" stroke-dasharray="3 6"/>'
    return s


def ch6_02(p="c62_"):
    s = defs(p) + echo_bg(p, 62)
    s += ripples(560, 500, 5, 60, 60, "#FFE08A", .45)
    s += yuri_at(p, 380, 1160, 2.1, "dots", pose="arms", arms=("down", "down"))
    s += '<path d="M200,280 L170,250 M210,240 L196,200 M560,300 L600,280" stroke="#fff" stroke-width="7" stroke-linecap="round" opacity=".85"/>'
    s += place(CU.nova, p + "n", 590, 620, 1.4, noground=(40, .55))
    s += sparkle(700, 380, 14) + sparkle(470, 420, 8, .8) + sparkle(740, 560, 9, .8)
    return s



# ---------------- back views (ch7) ----------------
def yuri_back(p, gx, gy, sc):
    y = gy - 346 * sc
    s = f'<ellipse cx="{gx}" cy="{gy}" rx="{80*sc:.0f}" ry="{11*sc:.0f}" fill="#04061A" opacity=".4" filter="url(#{p}blur)"/>'
    s += f'<g transform="translate({gx} {y}) scale({sc})">'
    s += f'<rect x="-36" y="190" width="28" height="122" rx="10" fill="url(#{p}suitD)"/><rect x="8" y="190" width="28" height="122" rx="10" fill="url(#{p}suitD)"/>'
    s += f'<path d="M-40,316 Q-40,304 -28,304 L-12,304 Q-4,304 -4,316 L-4,336 Q-4,346 -14,346 L-44,346 Q-52,346 -52,338 Q-52,326 -40,316Z" fill="url(#{p}boot)"/>'
    s += f'<path d="M40,316 Q40,304 28,304 L12,304 Q4,304 4,316 L4,336 Q4,346 14,346 L44,346 Q52,346 52,338 Q52,326 40,316Z" fill="url(#{p}boot)"/>'
    for sx in (-1, 1):
        s += f'<path d="M{44*sx},66 Q{60*sx},120 {52*sx},172" stroke="url(#{p}suit)" stroke-width="22" fill="none" stroke-linecap="round"/><circle cx="{52*sx}" cy="182" r="11.5" fill="url(#{p}skin)"/>'
    s += f'<path d="M-44,56 Q-52,120 -44,200 L44,200 Q52,120 44,56 Q0,42 -44,56Z" fill="url(#{p}suit)"/>'
    s += '<path d="M-30,80 Q0,96 30,80 M0,96 L0,160" stroke="#C4604C" stroke-width="2" fill="none" opacity=".6"/>'
    s += '<path d="M-36,68 Q-42,120 -36,190" stroke="#fff" stroke-width="4" fill="none" opacity=".4" stroke-linecap="round"/>'
    s += f'<path d="M-44,164 Q0,176 44,164 L45,180 Q0,192 -45,180Z" fill="url(#{p}belt)"/>'
    s += '<rect x="-34" y="172" width="22" height="20" rx="4" fill="#A9765F"/><rect x="12" y="172" width="22" height="20" rx="4" fill="#8B5E4A"/>'
    # scarf: wrap + two tails down the back, motif on the tail
    s += f'<path d="M-46,58 Q0,40 46,58 Q48,68 44,74 Q0,58 -44,74 Q-48,68 -46,58Z" fill="url(#{p}scarf)"/>'
    s += f'<path d="M-4,66 C-10,100 -22,130 -16,160 L2,158 C0,130 8,100 8,68Z" fill="url(#{p}scarf)"/><path d="M6,66 C16,96 30,118 34,140 L20,146 C14,120 4,98 -2,70Z" fill="url(#{p}scarf)"/>'
    s += glyph(-8, 150, 1.8)
    # helmet from behind: hair bob fills it
    s += '<circle cx="0" cy="-4" r="56" fill="#8FD3FF" opacity=".08"/>'
    s += f'<path d="M-46,-4 C-50,-52 50,-52 46,-4 C48,18 42,34 32,38 L-32,38 C-42,34 -48,18 -46,-4Z" fill="url(#{p}hair)"/>'
    s += '<path d="M-30,-32 Q-6,-46 22,-38" stroke="#DDB49C" stroke-width="4" fill="none" stroke-linecap="round" opacity=".7"/>'
    s += '<path d="M-20,30 Q-22,10 -16,-10 M0,34 Q2,10 0,-14 M20,30 Q22,10 16,-10" stroke="#5E3B2E" stroke-width="1.6" fill="none" opacity=".4"/>'
    s += '<path d="M-8,-47 C-9,-58 0,-62 4,-57 C-1,-58 -4,-54 -3,-47Z" fill="#8B5E4A"/>'
    s += '<circle cx="0" cy="-4" r="57" fill="#DDF4FF" opacity=".10"/><circle cx="0" cy="-4" r="56" fill="none" stroke="#F2FAFF" stroke-width="2" opacity=".85"/>'
    s += '<path d="M-44,-30 A50,50 0 0 1 -14,-56" stroke="#fff" stroke-width="5" fill="none" stroke-linecap="round" opacity=".6"/>'
    s += '<rect x="-1.4" y="-72" width="2.8" height="12" rx="1.4" fill="#B9C3E8"/><circle cx="0" cy="-73" r="3.6" fill="#FF9AD5"/>'
    s += f'<ellipse cx="0" cy="53" rx="36" ry="10" fill="#6E79AA"/><ellipse cx="0" cy="50" rx="36" ry="10" fill="url(#{p}rim)"/>'
    return s + '</g>'


def vivo_back(p, gx, gy, ysc):
    vs = 2.8 * ysc
    cy = gy - 280 * ysc + 46 * vs
    q = p + "b"
    d = (lin(q, "body", [(0, "#E6FBF5"), (.35, "#9FE3D0"), (.8, "#6BB8A6"), (1, "#4E9484")]) +
         rad(q, "dome", [(0, "#F2FFFB"), (.6, "#A9E8D8"), (1, "#6BB8A6")], cx=".4", cy=".3", r=".8") +
         lin(q, "metal", [(0, "#8E99C9"), (.3, "#F2F5FF"), (1, "#5F6A9B")]) +
         lin(q, "flame", [(0, "#FFFFFF"), (.4, "#8FD3FF"), (1, "#8FD3FF00")], horiz=False))
    s = f'<defs>{d}{common(q)}</defs>'
    s += f'<ellipse cx="{gx}" cy="{gy}" rx="{36*vs:.0f}" ry="{5*vs:.0f}" fill="#04061A" opacity=".4" filter="url(#{p}blur)"/>'
    g = f'<g transform="translate({gx} {cy}) scale({vs})">'
    g += f'<path d="M-12,40 L12,40 L9,50 L-9,50Z" fill="url(#{q}metal)"/><path d="M-8,51 Q0,74 8,51Z" fill="url(#{q}flame)" filter="url(#{q}soft)"/>'
    g += '<path d="M-38,4 Q-52,8 -54,24 M38,4 Q52,8 54,24" stroke="#8E99C9" stroke-width="6" fill="none" stroke-linecap="round"/>'
    g += f'<path d="M-38,-22 L-38,30 Q-38,44 0,44 Q38,44 38,30 L38,-22Z" fill="url(#{q}body)"/>'
    g += f'<ellipse cx="0" cy="-22" rx="38" ry="12" fill="url(#{q}dome)"/><path d="M-30,-26 Q-30,-46 0,-46 Q30,-46 30,-26 Q0,-16 -30,-26Z" fill="url(#{q}dome)"/>'
    g += '<rect x="-9.6" y="-60" width="2.6" height="16" rx="1.3" fill="#8E99C9"/><circle cx="-8.3" cy="-61" r="4" fill="#FF9AD5"/>'
    g += '<rect x="-20" y="-6" width="40" height="30" rx="6" fill="#6BB8A6"/>' + ''.join(f'<rect x="-14" y="{y}" width="28" height="2.6" rx="1.3" fill="#4E9484"/>' for y in (0, 6, 12, 18))
    g += ''.join(f'<circle cx="{x}" cy="{y}" r="1.4" fill="#E6FBF5"/>' for x, y in ((-32, 22), (32, 22), (-32, -10), (32, -10)))
    g += '<path d="M-33,-16 L-33,28" stroke="#fff" stroke-width="3" stroke-linecap="round" opacity=".55"/>'
    g += '<path d="M20,30 q6,-4 10,2 q2,6 -4,8 q-8,2 -6,-10Z" fill="#C98A5A" opacity=".7"/>'
    return s + g + '</g>'


# ---------------- ch7 Last Light ----------------
def lighthouse(x, y, sc, lit=False):
    s = f'<g transform="translate({x} {y}) scale({sc})">'
    s += '<path d="M-50,0 L-34,-300 L34,-300 L50,0Z" fill="#F2F5FF"/><path d="M0,0 L0,-300 L34,-300 L50,0Z" fill="#B9C3E8"/>'
    s += ''.join(f'<path d="M{-50+i*5.3:.0f},{-i*100+0} L{50-i*5.3:.0f},{-i*100} L{48-i*5.3-1:.0f},{-i*100-34} L{-48+i*5.3+1:.0f},{-i*100-34}Z" fill="#FF9AD5" opacity=".85"/>' for i in range(3))
    s += '<rect x="-46" y="-318" width="92" height="18" rx="6" fill="#6E79AA"/><rect x="-28" y="-370" width="56" height="52" rx="8" fill="#FFF3D6" opacity="' + ('1' if lit else '.4') + '"/>'
    s += '<path d="M-36,-370 L36,-370 L0,-404Z" fill="#8A6CFF"/><circle cx="0" cy="-408" r="5" fill="#F0B45C"/>'
    s += '<rect x="-12" y="-60" width="24" height="60" rx="12" fill="#6E79AA"/>'
    return s + '</g>'


def ch7_01(p="c71_"):
    s = defs(p) + '<defs>' + lin(p, "sky", [(0, "#1E1A4A"), (.5, "#5A3E8A"), (1, "#F0A07A")], horiz=False) + \
        lin(p, "sea", [(0, "#3A3F8A"), (1, "#141833")], horiz=False) + \
        lin(p, "pier", [(0, "#C99A82"), (1, "#6E4636")], horiz=False) + '</defs>'
    s += f'<rect width="{W}" height="{H}" fill="url(#{p}sky)"/>' + stars(71, 70, 0, 0, 900, 420)
    s += '<circle cx="180" cy="230" r="50" fill="#FFE3C8" opacity=".8"/><circle cx="196" cy="222" r="46" fill="#5A3E8A" opacity=".5"/>'
    s += f'<path d="M0,560 L900,560 L900,1200 L0,1200Z" fill="url(#{p}sea)"/>' + stars(72, 60, 0, 570, 900, 900, 1.8, (.3, .7))
    s += '<path d="M0,562 L900,562" stroke="#F0A07A" stroke-width="3" opacity=".6"/>'
    s += '<path d="M500,562 C540,480 700,460 860,520 L900,562Z" fill="#4A5398"/><path d="M560,520 C620,490 700,486 780,500" stroke="#7EDBA6" stroke-width="10" fill="none" stroke-linecap="round" opacity=".7"/>'
    s += lighthouse(720, 520, .9)
    s += f'<path d="M0,800 L900,760 L900,820 L0,860Z" fill="url(#{p}pier)"/>'
    s += ''.join(f'<path d="M{x},{800-x*.044:.0f} L{x},{860-x*.044:.0f}" stroke="#6E4636" stroke-width="3" opacity=".6"/>' for x in range(60, 900, 70))
    s += ''.join(f'<rect x="{x-10}" y="{790-x*.044:.0f}" width="20" height="160" rx="6" fill="#5E3B2E"/>' for x in (80, 460, 840))
    s += '<path d="M60,780 L60,700 M840,744 L840,664" stroke="#8B5E4A" stroke-width="8"/><circle cx="60" cy="690" r="16" fill="#FFE08A" opacity=".9"/><circle cx="840" cy="654" r="16" fill="#FFE08A" opacity=".9"/>'
    s += yuri_at(p, 290, 920, 1.3, "smile", pose="arms", arms=("down", "wave"))
    s += place(CU.oldlumen, p + "l", 620, 930, 2.3)
    return s


def ch7_02(p="c72_"):
    s = defs(p) + '<defs>' + lin(p, "sky", [(0, "#0E1030"), (.6, "#3A2E7A"), (1, "#F0A07A")], horiz=False) + \
        lin(p, "beam", [(0, "#FFF3C4"), (1, "#FFF3C400")]) + lin(p, "rail", [(0, "#E8EBFF"), (1, "#6E79AA")], horiz=False) + \
        rad(p, "new", [(0, "#FFFFFF"), (.4, "#B9E8FF"), (1, "#8A6CFF")], cx=".35", cy=".3", r=".8") + '</defs>'
    s += f'<rect width="{W}" height="{H}" fill="url(#{p}sky)"/>' + stars(73, 120, 0, 0, 900, 700)
    s += '<ellipse cx="640" cy="260" rx="300" ry="90" fill="#FF9AD5" opacity=".14" filter="url(#' + p + 'big)"/>'
    # the beam lighting a new route into far space
    s += f'<path d="M80,470 L900,150 L900,420 Z" fill="url(#{p}beam)" opacity=".55"/>'
    s += f'<path d="M80,470 L900,230 L900,330 Z" fill="url(#{p}beam)" opacity=".6"/>'
    s += f'<circle cx="80" cy="470" r="90" fill="#FFF3C4" opacity=".8" filter="url(#{p}big)"/>'
    # the lamp room behind them at the left edge: glass housing, lit core
    s += '<path d="M-20,360 L150,360 L150,600 L-20,600Z" fill="#BFEAFF" opacity=".25"/><path d="M-20,360 L150,360 M-20,600 L150,600 M60,360 L60,600 M150,360 L150,600" stroke="#B9C3E8" stroke-width="10"/>'
    s += '<path d="M-30,360 L80,290 L160,360Z" fill="#8A6CFF"/><circle cx="80" cy="470" r="38" fill="#FFF3C4"/><circle cx="80" cy="470" r="20" fill="#fff"/>'
    route = ((300, 410), (420, 370), (540, 330), (650, 300), (750, 270))
    s += '<path d="M' + " L".join(f"{x},{y}" for x, y in route) + '" stroke="#FFE08A" stroke-width="3" stroke-dasharray="6 10" fill="none"/>'
    s += "".join(f'<polygon points="{star5_pts(x, y, 7, 3)}" fill="#FFE08A"/>' for x, y in route[:-1])
    s += f'<circle cx="820" cy="250" r="34" fill="url(#{p}new)"/><ellipse cx="820" cy="252" rx="56" ry="10" fill="none" stroke="#FFE08A" stroke-width="3" opacity=".8" transform="rotate(-14 820 252)"/>'
    s += sparkle(820, 190, 10) + sparkle(780, 220, 5, .8)
    # far horizon with the island below
    s += '<path d="M0,700 C200,680 700,680 900,700 L900,760 L0,760Z" fill="#2E2A6E"/>'
    # gallery floor + railing (we stand at the top of the lighthouse)
    s += '<path d="M0,760 L900,760 L900,1200 L0,1200Z" fill="#3A3F78"/><path d="M0,762 L900,762" stroke="#B9C3E8" stroke-width="4"/>'
    s += yuri_back(p, 330, 1000, 1.32)
    s += vivo_back(p, 570, 1000, 1.32)
    s += f'<rect x="0" y="830" width="900" height="12" rx="6" fill="url(#{p}rail)"/><rect x="0" y="890" width="900" height="8" rx="4" fill="url(#{p}rail)"/>'
    s += ''.join(f'<rect x="{x}" y="830" width="8" height="100" rx="4" fill="#9AA3D6"/>' for x in range(30, 900, 110))
    # Nova pointing the way: a twinkle trail toward the new star
    s += place(CU.nova, p + "n", 640, 520, 1.25, noground=(40, .55))
    s += '<path d="M700,400 Q740,360 770,330" stroke="#FFE08A" stroke-width="3" fill="none" stroke-dasharray="2 8" stroke-linecap="round"/>'
    s += f'<polygon points="{star5_pts(778, 322, 8, 3.4)}" fill="#FFF3C4"/>'
    return s


SCENES = {
    7: [("ch7-01-dock", "등대 섬 부두, 올드 루멘의 마중", ch7_01), ("ch7-02-lighthouse", "등대 점등, 새 항로", ch7_02)],
    6: [("ch6-01-echo", "메아리 속 에코링, 문양을 해독하는 부엉 교수", ch6_01), ("ch6-02-nova", "노바 첫 등장", ch6_02)],
    5: [("ch5-01-archive", "번개 하늘 아래 고대 기록 보관소", ch5_01), ("ch5-02-memory", "비보의 기억 조각", ch5_02)],
    4: [("ch4-01-rival", "레오 패스트 등장", ch4_01), ("ch4-02-octo", "지점을 되찾았다는 옥토 선장", ch4_02)],
    3: [("ch3-01-landing", "거대 버섯 숲 착륙, 무리무리의 환영", ch3_01), ("ch3-02-photo", "할머니 오두막의 낡은 사진", ch3_02)],
    2: [("ch2-01-hotspring", "얼어붙은 온천, 펭글라 가족", ch2_01), ("ch2-02-icecave", "얼음 동굴의 문양과 스카프", ch2_02)],
}


def render(ch):
    out = os.path.join(R, "cutscenes", f"ch{ch}")
    os.makedirs(out, exist_ok=True)
    tiles = []
    for key, label, fn in SCENES[ch]:
        open(os.path.join(out, key + ".svg"), "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}">\n{fn()}\n</svg>\n')
        pre = fn("pv" + key.replace("-", "")[:7] + "_")
        tiles.append(f'<div class="t"><div class="frame"><svg viewBox="0 0 {W} {H}">{pre}<rect x="0" y="900" width="900" height="300" fill="#0D1026" opacity=".55"/>'
                     f'<path d="M0,900 L900,900" stroke="#FF9AD5" stroke-width="4" stroke-dasharray="18 12"/></svg></div><div class="n">{key} · {label}</div></div>')
    html = f'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>Merge Orbit 챕터 {ch} 컷신</title><style>
body{{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}}
h3{{font-size:15px;margin:8px 0}} p{{font-size:12px;color:#9AA3D6;margin:0 0 10px}}
.row{{display:flex;gap:12px;flex-wrap:wrap}}
.t{{width:420px}}.frame{{border-radius:12px;overflow:hidden}}.t svg{{width:100%;height:auto;display:block}}.n{{font-size:12px;color:#CFD6FF;margin-top:6px}}
</style></head><body>
<h3>챕터 {ch} 컷신 (입체 v2, 900x1200)</h3><p>점선 아래 어두운 부분 = 대사 상자 자리 (미리보기에만 표시)</p>
<div class="row">{"".join(tiles)}</div></body></html>'''
    hp = os.path.join(R, "previews", f"cutscenes-ch{ch}.html")
    open(hp, "w").write(html)
    subprocess.run(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=900,690",
                    "--screenshot=" + os.path.join(R, "previews", f"cutscenes-ch{ch}.png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    print("ok", ch)


def render_leo():
    d = os.path.join(R, "characters", "leo")
    os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "leo.svg"), "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 660" width="400" height="660">\n{leo_card()}\n</svg>\n')


if __name__ == "__main__":
    render_leo()
    if sys.argv[1:] == ["faces"]:
        render_leo_faces(); sys.exit()
    for a in (sys.argv[1:] or SCENES):
        render(int(a))
