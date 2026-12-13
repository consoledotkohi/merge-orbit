# Chapter 1 village (오빗 7호): background + 6 buildings by stage.
# Buildings: 120x120 viewBox, ground at y=96, light from top-left. Stage 0 = broken.
import math, os, random
from art_lib import R, hexmix, sparkle, star5_pts, leaf, lin, rad, facet_fan

OUT = os.path.join(R, "village", "ch1")
MAXST = {"gate": 3, "greenhouse": 3, "storage": 2, "lounge": 3, "control": 2, "attic": 2}
NAMES = {"gate": "도킹 게이트", "greenhouse": "온실", "storage": "창고", "lounge": "손님 라운지", "control": "비보의 관제실", "attic": "할머니의 다락방"}

DUST = "#6E7496"
LIT, LIT2 = "#FFE08A", "#FFC46B"

def tone(c, st):
    # stage 0 = dusty grey, stage 1 = slightly faded, 2+ = full color
    return hexmix(c, DUST, .62) if st == 0 else hexmix(c, "#8C93B8", .22) if st == 1 else c

def base_defs(p):
    return (f'<filter id="{p}blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="2.6"/></filter>'
            f'<filter id="{p}blur1" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1"/></filter>'
            f'<filter id="{p}glow" x="-80%" y="-80%" width="260%" height="260%"><feGaussianBlur stdDeviation="3"/></filter>')

def ground(p, w):
    return (f'<ellipse cx="60" cy="97" rx="{w*.5:.1f}" ry="5.5" fill="#04061A" opacity=".45" filter="url(#{p}blur)"/>'
            f'<ellipse cx="60" cy="96.5" rx="{w*.34:.1f}" ry="2.6" fill="#04061A" opacity=".5" filter="url(#{p}blur1)"/>')

def box(x, y, w, h, top, front, side, d=5):
    # extruded box: front face, right side, top face (oblique toward up-right)
    return (f'<polygon points="{x+w},{y} {x+w+d},{y-d*.6} {x+w+d},{y+h-d*.6} {x+w},{y+h}" fill="{side}"/>'
            f'<polygon points="{x},{y} {x+d},{y-d*.6} {x+w+d},{y-d*.6} {x+w},{y}" fill="{top}"/>'
            f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{front}"/>')

def window(p, x, y, w, h, st, r=2, lit_from=2):
    if st == 0:
        return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="#1E2244"/>'
                f'<path d="M{x+w*.2},{y+h*.15} L{x+w*.55},{y+h*.6} L{x+w*.4},{y+h*.95}" stroke="#4A5080" stroke-width=".8" fill="none"/>')
    if st < lit_from:
        return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="#5B5A58"/>'
                f'<rect x="{x}" y="{y}" width="{w}" height="{h*.45:.1f}" rx="{r}" fill="#8E8A6A" opacity=".55"/>')
    return (f'<rect x="{x-2}" y="{y-2}" width="{w+4}" height="{h+4}" rx="{r+2}" fill="{LIT}" opacity=".55" filter="url(#{p}glow)"/>'
            f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="url(#{p}lit)"/>'
            f'<rect x="{x+1}" y="{y+1}" width="{w*.35:.1f}" height="{h*.4:.1f}" rx="1" fill="#fff" opacity=".6"/>')

def lit_grad(p):
    return lin(p, "lit", [(0, "#FFF6C8"), (.5, LIT), (1, LIT2)], horiz=False)

def rust(x, y, r, op=.8):
    return f'<ellipse cx="{x}" cy="{y}" rx="{r}" ry="{r*.7:.1f}" fill="#B07A5A" opacity="{op}"/><ellipse cx="{x+r*.3:.1f}" cy="{y+r*.2:.1f}" rx="{r*.45:.1f}" ry="{r*.35:.1f}" fill="#8A5440" opacity="{op}"/>'

def patch(x, y, w, h, c="#C9B48A"):
    s = f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="1.2" fill="{c}"/>'
    s += "".join(f'<circle cx="{px}" cy="{py}" r=".7" fill="#6E5A3A"/>' for px, py in ((x+1.5, y+1.5), (x+w-1.5, y+1.5), (x+1.5, y+h-1.5), (x+w-1.5, y+h-1.5)))
    return s

def crack(pts, c="#3A3F6A", w=1):
    return f'<polyline points="{" ".join(f"{a},{b}" for a, b in pts)}" stroke="{c}" stroke-width="{w}" fill="none" stroke-linecap="round" stroke-linejoin="round"/>'

def deck(p, st, x0=22, x1=98, y=86):
    # small metal plate each building stands on
    top, side = tone("#C9D1F2", st), tone("#6E79AA", st)
    s = f'<path d="M{x0},{y} L{x0+5},{y-5} L{x1+5},{y-5} L{x1},{y} Z" fill="{top}"/>'
    s += f'<rect x="{x0}" y="{y}" width="{x1-x0}" height="7" fill="{side}"/><polygon points="{x1},{y} {x1+5},{y-5} {x1+5},{y+2} {x1},{y+7}" fill="{hexmix(side, "#141833", .35)}"/>'
    s += f'<path d="M{x0+6},{y-2.5} L{x1+1},{y-2.5}" stroke="#fff" stroke-width=".8" opacity=".35"/>'
    s += "".join(f'<circle cx="{x}" cy="{y+3.5}" r=".9" fill="{hexmix(side, "#FFFFFF", .35)}"/>' for x in range(x0 + 5, x1, 10))
    return s

def glyph(cx, cy, r, col, op=1, sw=1):
    # fusion-core motif: ring + dot + tilted orbit
    return (f'<g opacity="{op}"><circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="{col}" stroke-width="{sw}"/>'
            f'<circle cx="{cx}" cy="{cy}" r="{r*.32:.2f}" fill="{col}"/>'
            f'<ellipse cx="{cx}" cy="{cy}" rx="{r*1.45:.2f}" ry="{r*.5:.2f}" fill="none" stroke="{col}" stroke-width="{sw*.8:.2f}" transform="rotate(-25 {cx} {cy})"/></g>')

def arc(cx, cy, r, a0, a1):
    x0, y0 = cx + r * math.cos(math.radians(a0)), cy + r * math.sin(math.radians(a0))
    x1, y1 = cx + r * math.cos(math.radians(a1)), cy + r * math.sin(math.radians(a1))
    large = 1 if (a1 - a0) % 360 > 180 else 0
    return f"M{x0:.1f},{y0:.1f} A{r},{r} 0 {large} 1 {x1:.1f},{y1:.1f}"

def beacon(p, x, y, c="#FFC46B", r=2.4):
    return (f'<circle cx="{x}" cy="{y}" r="{r*2.6}" fill="{c}" opacity=".55" filter="url(#{p}glow)"/>'
            f'<circle cx="{x}" cy="{y}" r="{r}" fill="{c}"/><circle cx="{x-r*.35:.1f}" cy="{y-r*.35:.1f}" r="{r*.4:.1f}" fill="#fff"/>')

# ---------------------------------------------------------------- buildings
def b_gate(p, st):
    s = ground(p, 84) + deck(p, st, 18, 100)
    ring, ringD = tone("#B9C3E8", st), tone("#5F6A9B", st)
    cx, cy, r = 60, 50, 28
    # legs
    for lx in (38, 82):
        s += f'<path d="M{lx-4},84 L{lx-2},{cy+16} L{lx+2},{cy+16} L{lx+4},84Z" fill="{tone("#8E99C9", st)}"/>'
        s += f'<path d="M{lx-3},84 L{lx-1.5},{cy+16}" stroke="#fff" stroke-width="1" opacity=".35"/>'
    if st >= 1:  # portal fill
        if st == 3:
            s += f'<circle cx="{cx}" cy="{cy}" r="{r+6}" fill="#8FD3FF" opacity=".45" filter="url(#{p}glow)"/>'
            s += f'<circle cx="{cx}" cy="{cy}" r="{r-3}" fill="url(#{p}portal)"/>'
            s += "".join(f'<path d="{arc(cx, cy, rr, a, a+110)}" stroke="#fff" stroke-width="1.4" fill="none" opacity="{op}" stroke-linecap="round"/>' for rr, a, op in ((18, -150, .7), (12, 20, .55), (7, -60, .8)))
        else:
            s += f'<circle cx="{cx}" cy="{cy}" r="{r-3}" fill="#8FD3FF" opacity="{.12 if st == 1 else .3}"/>'
        a0, a1 = 0, 360
    if st == 0:
        s += f'<circle cx="{cx}" cy="{cy}" r="{r-3}" fill="#141833" opacity=".35"/>'
        s += f'<path d="{arc(cx+1.5, cy+2.5, r, 120, 385)}" stroke="{hexmix(ringD, "#141833", .3)}" stroke-width="9" fill="none" stroke-linecap="butt"/>'
        s += f'<path d="{arc(cx, cy, r, 120, 385)}" stroke="{ring}" stroke-width="9" fill="none"/>'
        s += f'<path d="{arc(cx-1, cy-1, r+2.5, 190, 265)}" stroke="#fff" stroke-width="1.4" fill="none" opacity=".35" stroke-linecap="round"/>'
        # fallen piece on the deck
        s += f'<path d="M64,84 Q72,73 84,76" stroke="{ringD}" stroke-width="7" fill="none" transform="translate(1 1.5)"/><path d="M64,84 Q72,73 84,76" stroke="{ring}" stroke-width="7" fill="none"/>'
        s += rust(40, 30, 3) + rust(83, 56, 2.4) + rust(74, 79, 2)
        s += crack([(cx - r + 2, cy + 6), (cx - r + 6, cy + 10), (cx - r + 4, cy + 15)])
        return s
    s += f'<circle cx="{cx+1.5}" cy="{cy+2.5}" r="{r}" stroke="{hexmix(ringD, "#141833", .25)}" stroke-width="9" fill="none"/>'
    s += f'<circle cx="{cx}" cy="{cy}" r="{r}" stroke="url(#{p}ring)" stroke-width="9" fill="none"/>'
    s += f'<path d="{arc(cx-1, cy-1, r+2.5, 190, 275)}" stroke="#fff" stroke-width="1.6" fill="none" opacity=".7" stroke-linecap="round"/>'
    if st == 1:
        s += f'<g transform="rotate(20 {cx} {cy})">{patch(cx+r-5, cy-6, 9, 12)}</g>' + rust(36, 64, 2)
    # segment joints
    for a in range(0, 360, 45):
        x, y = cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))
        if st >= 2:
            s += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="3.4" fill="#8FD3FF" opacity=".6" filter="url(#{p}glow)"/><circle cx="{x:.1f}" cy="{y:.1f}" r="1.8" fill="#DFF6FF"/>'
        else:
            s += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="1.3" fill="{ringD}"/>'
    if st >= 2:  # landing stripes
        s += "".join(f'<path d="M{x},83.5 L{x+3},79 L{x+6},79 L{x+3},83.5Z" fill="#F0B45C"/>' for x in (26, 88))
    if st == 3:
        s += beacon(p, 60, 17, "#F0B45C") + beacon(p, 32, 26, "#FF9AD5", 1.8) + beacon(p, 88, 26, "#FF9AD5", 1.8)
        s += sparkle(20, 22, 4, .9) + sparkle(102, 40, 3, .8) + sparkle(96, 12, 2.4, .7)
    return s

def b_greenhouse(p, st):
    s = ground(p, 80)
    base, baseS = tone("#C9D1F2", st), tone("#7E89BC", st)
    s += box(26, 74, 66, 16, tone("#E6EBFF", st), base, baseS, 6)
    s += f'<path d="M28,77 L90,77" stroke="{baseS}" stroke-width="1"/>'
    dome = "M28,74 C28,40 44,30 59,30 C74,30 90,40 90,74 Z"
    frame = tone("#E6EEFF", st)
    if st == 0:
        s += f'<path d="{dome}" fill="#141833" opacity=".35"/>'
        # broken ribs
        s += f'<path d="M28,74 C28,50 36,38 44,34" stroke="{frame}" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
        s += f'<path d="M90,74 C90,58 88,50 84,44" stroke="{frame}" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
        s += f'<path d="M48,74 L48,50 M70,74 L70,58 M28,58 L46,58" stroke="{frame}" stroke-width="1.8" fill="none" stroke-linecap="round"/>'
        s += f'<path d="M74,32 L84,38" stroke="{frame}" stroke-width="2.2" stroke-linecap="round"/>'
        # shards
        s += f'<polygon points="30,74 34,60 44,66 40,74" fill="#BFE6FF" opacity=".25"/><polygon points="74,74 78,64 86,70 88,74" fill="#BFE6FF" opacity=".2"/>'
        s += f'<polygon points="56,88 60,84 63,89" fill="#BFE6FF" opacity=".5"/><polygon points="36,88 39,85 41,89" fill="#BFE6FF" opacity=".4"/>'
        # dead plant
        s += f'<path d="M60,74 L60,62 M60,66 L55,61 M60,64 L65,59" stroke="#7A6F62" stroke-width="1.6" fill="none" stroke-linecap="round"/>'
        s += rust(34, 82, 2.2) + rust(80, 84, 1.8)
        return s
    s += f'<path d="{dome}" fill="url(#{p}glass)" opacity="{.45 if st == 1 else .7}"/>'
    if st == 1:  # only lower panes glazed, upper is open frame
        s += f'<path d="M28,74 L28,60 L90,60 L90,74Z" fill="#BFE6FF" opacity=".35"/>'
    # plants
    if st == 1:
        s += f'<path d="M60,74 L60,66" stroke="{"#55B98C"}" stroke-width="1.4"/>' + leaf(60, 67, -150, 7, 3, "#A8F0C4", "#55B98C") + leaf(60, 68, -30, 7, 3, "#A8F0C4", "#55B98C")
    else:
        for bx, ln in ((42, 14), (60, 18), (76, 13)):
            s += f'<path d="M{bx},74 L{bx},{74-ln}" stroke="#3FAE68" stroke-width="1.6"/>'
            for k, (ang, dy) in enumerate(((-145, .3), (-35, .45), (-150, .7), (-30, .85))):
                s += leaf(bx, 74 - ln * dy, ang, 9 if st == 3 else 7, 3.4, "#A8F0C4", "#55B98C")
        if st == 3:
            for tx, ty in ((40, 62), (63, 56), (58, 64), (78, 63)):
                s += f'<circle cx="{tx}" cy="{ty}" r="3.4" fill="#FF7E9A"/><circle cx="{tx-1}" cy="{ty-1.1}" r="1" fill="#fff" opacity=".8"/>'
            s += f'<ellipse cx="59" cy="58" rx="30" ry="20" fill="#A8F0C4" opacity=".18" filter="url(#{p}glow)"/>'
    # frame ribs
    s += f'<path d="{dome}" fill="none" stroke="{frame}" stroke-width="2.4" stroke-linejoin="round"/>'
    s += f'<path d="M44,74 C44,44 52,32 59,30 M74,74 C74,44 66,32 59,30 M59,30 L59,74 M28,58 L90,58" stroke="{frame}" stroke-width="1.6" fill="none"/>'
    if st == 1:
        s += patch(76, 44, 7, 8, "#C9B48A") + rust(32, 84, 1.8)
    s += f'<path d="M34,62 C34,46 42,38 50,35" stroke="#fff" stroke-width="2.2" fill="none" opacity=".75" stroke-linecap="round"/>'
    if st >= 2:  # lamps
        for lx in (44, 74):
            s += f'<path d="M{lx},{40 if lx==44 else 40} L{lx},45" stroke="{frame}" stroke-width="1"/>' + beacon(p, lx, 47, LIT, 1.8 if st == 2 else 2.2)
        s += window(p, 36, 79, 8, 6, st, 1) + window(p, 74, 79, 8, 6, st, 1)
    if st == 3:
        s += sparkle(26, 36, 3.4, .9) + sparkle(96, 48, 2.6, .8)
    return s

def b_storage(p, st):
    s = ground(p, 86)
    wall, wallS, roof, roofS = tone("#C9D1F2", st), tone("#7E89BC", st), tone("#8E99C9", st), tone("#5F6A9B", st)
    if st == 0:
        s += box(28, 64, 48, 26, tone("#E6EBFF", st), wall, wallS, 6)
        s += f'<path d="M28,64 L36,58 L42,66 L50,60 L56,66 L64,57 L76,64 L76,64" fill="#141833" opacity=".25"/>'
        # collapsed roof slab leaning
        s += f'<polygon points="22,90 30,62 72,52 84,58 70,70 34,90" fill="{roofS}"/><polygon points="22,88 30,60 72,50 80,54 34,86" fill="{roof}"/>'
        s += crack([(40, 66), (46, 72), (44, 80)], "#3A3F6A") + crack([(58, 58), (62, 63)], "#3A3F6A")
        # dark crates
        s += box(80, 78, 12, 12, tone("#F0B45C", 0), tone("#C98A3A", 0), tone("#8A5E2A", 0), 4)
        s += box(86, 68, 9, 9, tone("#8FD3FF", 0), tone("#5F9BC8", 0), tone("#3F6A99", 0), 3)
        s += rust(50, 80, 3) + rust(30, 84, 2)
        return s
    # shed
    s += box(26, 56, 54, 34, tone("#E6EBFF", st), wall, wallS, 7)
    s += f'<polygon points="22,57 53,40 84,57 91,52.8 60,36 29,52.8" fill="{roofS}"/><polygon points="22,57 53,40 84,57 80,57 53,44 26,57" fill="{roof}"/>'
    s += f'<polygon points="29,52.8 60,36 91,52.8 84,57 53,40 22,57" fill="{hexmix(roof, "#FFFFFF", .25)}"/>'
    s += f'<path d="M31,51 L60,36.5" stroke="#fff" stroke-width="1.2" opacity=".6"/>'
    # rolling door
    s += f'<rect x="38" y="66" width="30" height="24" rx="1.5" fill="{tone("#6E79AA", st)}"/>'
    s += "".join(f'<path d="M38,{y} L68,{y}" stroke="{tone("#B9C3E8", st)}" stroke-width="1"/>' for y in range(70, 90, 4))
    s += f'<polygon points="53,48 59,45 59,51 53,54" fill="#F0B45C"/>' if st == 1 else ""
    if st == 1:
        s += patch(70, 60, 7, 6) + rust(30, 84, 1.8) + beacon(p, 32, 62, "#C9B48A", 1.3)
        s += box(84, 80, 10, 10, "#FFE9B0", "#F0B45C", "#C98A3A", 3.5)
    else:
        # lit sign with box symbol
        s += f'<rect x="44" y="41" width="18" height="12" rx="2.5" fill="{LIT}" opacity=".6" filter="url(#{p}glow)"/><rect x="45" y="42" width="16" height="10" rx="2" fill="url(#{p}lit)"/>'
        s += f'<path d="M49,45 L53,43.4 L57,45 L57,49.6 L53,51 L49,49.6Z M49,45 L53,46.6 L57,45 M53,46.6 L53,51" fill="none" stroke="#8A5E2A" stroke-width=".9" stroke-linejoin="round"/>'
        s += window(p, 30, 62, 6, 8, st, 1) + beacon(p, 70, 63, LIT, 1.6)
        # stacked containers
        s += box(83, 78, 16, 12, "#FFE9B0", "#F0B45C", "#C98A3A", 4) + box(85, 66, 12, 12, "#D6F2FF", "#8FD3FF", "#4F9BD8", 3.5)
        s += box(14, 80, 12, 10, "#FFD6EE", "#FF9AD5", "#C9609E", 3.5)
        s += "".join(f'<path d="M{x},79 L{x},89" stroke="#C98A3A" stroke-width=".8"/>' for x in (87, 91, 95))
        # crane
        s += f'<path d="M78,56 L78,30 L100,30" stroke="#F0B45C" stroke-width="2.6" fill="none" stroke-linejoin="round"/>'
        s += f'<path d="M78,38 L86,30 M78,46 L94,30" stroke="#C98A3A" stroke-width="1.2"/><path d="M98,30 L98,44" stroke="#9AA3CC" stroke-width=".9"/>'
        s += f'<rect x="95" y="44" width="6" height="5" rx="1" fill="#A994FF"/>' + beacon(p, 100, 29, "#FF9AD5", 1.4)
    return s

def b_lounge(p, st):
    s = ground(p, 84)
    wall, wallS = tone("#FFF1E3", st), tone("#D9BFA8", st)
    s += box(26, 58, 64, 32, tone("#FFFDF8", st), wall, wallS, 7)
    pink, pinkD = tone("#FF9AD5", st), tone("#D9679F", st)
    # awning
    if st == 0:
        s += f'<path d="M22,58 L26,48 L40,48 L44,58 L38,55 L33,61 L28,56Z" fill="{pink}"/><path d="M60,48 L86,48 L92,58 L84,63 L80,56 L72,60 L66,55 Z" fill="{pink}"/>'
        s += f'<path d="M44,48 L60,48" stroke="{pinkD}" stroke-width="1.2"/>'
    else:
        s += f'<path d="M22,58 L28,47 L90,47 L96,58Z" fill="{pinkD}"/>'
        s += f'<path d="M22,58 L28,47 L90,47 L96,58Z" fill="url(#{p}stripe)"/>'
        s += f'<path d="M22,58 Q26.5,63 31,58 Q35.5,63 40,58 Q44.5,63 49,58 Q53.5,63 58,58 Q62.5,63 67,58 Q71.5,63 76,58 Q80.5,63 85,58 Q89.5,63 94,58" fill="{hexmix(pink, "#FFFFFF", .3)}"/>'
        if st == 1:
            s += patch(62, 49, 8, 6, "#C9B48A")
    # windows and door
    s += window(p, 32, 66, 14, 11, st, 3) + window(p, 70, 66, 14, 11, st, 3)
    s += f'<path d="M51,90 L51,72 Q58,64 65,72 L65,90Z" fill="{tone("#A9765F", st)}"/>'
    s += f'<circle cx="62" cy="81" r="1" fill="{tone("#F0B45C", st)}"/>'
    if st == 0:
        s += crack([(70, 66), (76, 71), (74, 77)], "#4A5080") + rust(30, 84, 2.2)
        s += f'<g transform="rotate(-24 98 86)"><rect x="88" y="82" width="18" height="8" rx="2" fill="{tone("#8A6CFF", 0)}"/></g>'  # fallen sign
        s += f'<path d="M80,58 L84,52 L90,56" stroke="{DUST}" stroke-width="1" fill="none"/>'
        return s
    if st >= 2:  # table + stools outside
        s += f'<ellipse cx="16" cy="84" rx="7" ry="2.4" fill="#FFF6EA"/><path d="M16,84 L16,90" stroke="#B9C3E8" stroke-width="1.6"/>'
        s += f'<path d="M16,84 L16,70" stroke="#B9C3E8" stroke-width="1"/><path d="M8,71 Q16,63 24,71Z" fill="#8FD3FF"/>'
        s += f'<circle cx="104" cy="86" r="3" fill="#F0B45C"/><path d="M104,86 L104,90" stroke="#B9C3E8" stroke-width="1.4"/>'
    if st == 3:  # neon star sign + string lights
        s += f'<rect x="52" y="34" width="14" height="13" fill="none"/><path d="M59,47 L59,40" stroke="#B9C3E8" stroke-width="1.6"/>'
        s += f'<polygon points="{star5_pts(59, 30, 11, 5)}" fill="#FF9AD5" opacity=".7" filter="url(#{p}glow)"/>'
        s += f'<polygon points="{star5_pts(59, 30, 9, 4.3)}" fill="#FFD6EE" stroke="#FF9AD5" stroke-width="1.6" stroke-linejoin="round"/>'
        s += f'<path d="M24,50 Q40,58 58,51 Q76,58 94,50" stroke="#5F6A9B" stroke-width=".7" fill="none"/>'
        for i, (x, y) in enumerate(((30, 53), (38, 55.5), (46, 55), (52, 53), (64, 53), (70, 55), (78, 55.5), (86, 53))):
            c = ("#FFE08A", "#8FD3FF", "#FF9AD5")[i % 3]
            s += f'<circle cx="{x}" cy="{y+1.6}" r="2.2" fill="{c}" opacity=".7" filter="url(#{p}glow)"/><circle cx="{x}" cy="{y+1.6}" r="1.2" fill="{c}"/>'
        s += sparkle(100, 30, 3.2, .9) + sparkle(18, 40, 2.6, .8)
    elif st == 2:
        s += beacon(p, 59, 42, LIT, 1.8)
    return s

def b_control(p, st):
    s = ground(p, 78)
    mint, mintS, mintT = tone("#9FE3D0", st), tone("#5CB39A", st), tone("#D2FFF0", st)
    s += deck(p, st, 30, 92)
    # tower
    s += f'<polygon points="46,86 50,52 70,52 74,86" fill="{mint}"/><polygon points="74,86 70,52 74,50 79,84" fill="{mintS}"/>'
    s += f'<path d="M48,84 L51.5,54" stroke="#fff" stroke-width="1.2" opacity=".45"/>'
    s += f'<path d="M52,86 L52,76 Q60,70 68,76 L68,86Z" fill="{tone("#3F7F70", st)}"/>'
    # cab
    s += box(38, 34, 44, 18, mintT, mint, mintS, 6)
    s += f'<rect x="38" y="34" width="44" height="3" fill="#fff" opacity=".35"/>'
    if st == 0:
        s += f'<rect x="42" y="39" width="36" height="9" rx="2" fill="#1E2244"/>' + crack([(50, 39), (55, 44), (53, 48)], "#4A5080") + crack([(66, 40), (70, 46)], "#4A5080")
        s += rust(44, 66, 2.6) + rust(72, 46, 2) + rust(56, 60, 1.6)
        # bent antenna
        s += f'<path d="M48,34 L48,26 L54,22" stroke="{tone("#B9C3E8", 0)}" stroke-width="1.6" fill="none" stroke-linecap="round"/>'
        # fallen dish on deck
        s += f'<g transform="rotate(-62 92 76)"><path d="M82,76 A10,6 0 0 0 102,76 Z" fill="{tone("#E6EEFF", 0)}"/><path d="M82,76 A10,6 0 0 0 102,76" stroke="{tone("#8E99C9", 0)}" stroke-width="1.2" fill="none"/></g>'
        s += f'<path d="M86,86 L96,80" stroke="{tone("#8E99C9", 0)}" stroke-width="1.6"/>'
        return s
    # screen
    s += f'<rect x="42" y="39" width="36" height="9" rx="2" fill="#141833"/>'
    if st == 1:
        s += f'<path d="M45,44 L50,44 L52,41 L55,47 L57,44 L75,44" stroke="#8FD3FF" stroke-width="1" fill="none" opacity=".75"/>' + patch(72, 60, 6, 7) + rust(46, 70, 1.6)
    else:
        s += f'<rect x="40" y="37" width="40" height="13" rx="3" fill="#8FD3FF" opacity=".35" filter="url(#{p}glow)"/><rect x="42" y="39" width="36" height="9" rx="2" fill="#16305A"/>'
        s += f'<path d="M45,44 L50,44 L52,41 L55,47 L57,44 L62,44" stroke="#BFF0FF" stroke-width="1.1" fill="none"/>'
        s += "".join(f'<rect x="{x}" y="{48-h}" width="2" height="{h}" fill="#8FD3FF"/>' for x, h in ((65, 3), (68, 5), (71, 4), (74, 7)))
        s += window(p, 56, 58, 8, 8, st, 2)
    # mast + dish
    s += f'<path d="M72,34 L80,22" stroke="{tone("#B9C3E8", st)}" stroke-width="2"/>'
    s += f'<g transform="rotate(-35 82 18)"><path d="M72,18 A10,6 0 0 0 92,18 Z" fill="{tone("#E6EEFF", st)}"/><path d="M72,18 A10,6 0 0 0 92,18" stroke="{tone("#8E99C9", st)}" stroke-width="1.2" fill="none"/><path d="M82,18 L82,11" stroke="{tone("#8E99C9", st)}" stroke-width="1"/><circle cx="82" cy="10.5" r="1.4" fill="#F0B45C"/></g>'
    s += f'<path d="M48,34 L48,24" stroke="{tone("#B9C3E8", st)}" stroke-width="1.4"/>'
    if st == 2:
        s += beacon(p, 48, 23, "#FF9AD5", 1.8)
        s += "".join(f'<path d="{arc(84, 14, rr, -80, 10)}" stroke="#8FD3FF" stroke-width="1.5" fill="none" opacity="{op}" stroke-linecap="round"/>' for rr, op in ((9, .9), (14, .6), (19, .35)))
        s += beacon(p, 36, 82, "#8FD3FF", 1.2) + beacon(p, 88, 82, "#8FD3FF", 1.2)
        s += sparkle(22, 40, 2.8, .8)
    else:
        s += f'<circle cx="48" cy="23" r="1.6" fill="#8A5A70"/>'
    return s

def b_attic(p, st):
    s = ground(p, 80)
    wall, wallS = tone("#F3E6D6", st), tone("#C9AE95", st)
    roof, roofL, roofS = tone("#8A6CFF", st), tone("#B39CFF", st), tone("#5E44C2", st)
    wood = tone("#A9765F", st)
    s += box(32, 60, 52, 30, tone("#FFF8EE", st), wall, wallS, 6)
    # planks texture
    s += "".join(f'<path d="M32,{y} L84,{y}" stroke="{wallS}" stroke-width=".6" opacity=".6"/>' for y in (68, 76, 84))
    # chimney
    s += box(70, 26, 7, 18, tone("#D9A58A", st), tone("#B9806A", st), tone("#8A5E4A", st), 3)
    # roof (peaked, with thickness)
    s += f'<polygon points="58,18 92,62 98,58.4 64,14.4" fill="{roofS}"/>'
    s += f'<polygon points="58,18 24,62 92,62" fill="{roof}"/>'
    s += f'<polygon points="58,18 24,62 34,62 58,28" fill="{roofL}"/>'
    s += f'<path d="M25,62 L92,62" stroke="{roofS}" stroke-width="2.4" stroke-linecap="round"/>'
    s += f'<path d="M56,22 L30,56" stroke="#fff" stroke-width="1.4" opacity=".45" stroke-linecap="round"/>'
    # shingles
    s += "".join(f'<path d="M{58-(y-18)*.77+3:.1f},{y} L{58+(y-18)*.77-3:.1f},{y}" stroke="{roofS}" stroke-width=".8" opacity=".5"/>' for y in (34, 44, 54))
    # round window in gable
    wx, wy = 58, 44
    s += f'<circle cx="{wx}" cy="{wy}" r="8.6" fill="{wood}"/>'
    if st == 0:
        s += f'<circle cx="{wx}" cy="{wy}" r="6.6" fill="#1E2244"/>'
        s += f'<path d="M{wx-8},{wy-4} L{wx+8},{wy+3} M{wx-8},{wy+3} L{wx+8},{wy-3}" stroke="{tone("#C99A70", 0)}" stroke-width="2.6" stroke-linecap="round"/>'
    elif st == 1:
        s += f'<circle cx="{wx}" cy="{wy}" r="6.6" fill="#B79A58"/><circle cx="{wx}" cy="{wy}" r="6.6" fill="url(#{p}lit)" opacity=".45"/>'
        s += f'<path d="M{wx},{wy-6.6} L{wx},{wy+6.6} M{wx-6.6},{wy} L{wx+6.6},{wy}" stroke="{wood}" stroke-width="1.4"/>'
    else:
        s += f'<circle cx="{wx}" cy="{wy}" r="10" fill="{LIT}" opacity=".6" filter="url(#{p}glow)"/><circle cx="{wx}" cy="{wy}" r="6.6" fill="url(#{p}lit)"/>'
        s += f'<path d="M{wx},{wy-6.6} L{wx},{wy+6.6} M{wx-6.6},{wy} L{wx+6.6},{wy}" stroke="{wood}" stroke-width="1.4"/>'
    # door + hidden fusion glyph on the door
    s += f'<path d="M50,90 L50,72 Q57,65 64,72 L64,90Z" fill="{wood}"/><path d="M52,90 L52,73 Q57,68 62,73" stroke="{hexmix(wood, "#FFFFFF", .2)}" stroke-width=".8" fill="none"/>'
    s += f'<circle cx="61.5" cy="81" r=".9" fill="{tone("#F0B45C", st)}"/>'
    gop = {0: .35, 1: .9, 2: 1}[st]
    if st == 2:
        s += f'<circle cx="57" cy="75" r="4" fill="#FFE08A" opacity=".55" filter="url(#{p}glow)"/>'
    s += glyph(57, 75, 2.2, "#C9A060" if st == 0 else "#F0B45C", gop, .8)
    # side window
    s += window(p, 38, 70, 8, 9, st, 1.5, lit_from=1) + window(p, 70, 70, 8, 9, st, 1.5, lit_from=1)
    if st == 0:
        # roof hole, cobweb, dust
        s += f'<polygon points="40,46 46,40 50,48 44,52" fill="#141833"/><path d="M40,46 L46,40 L50,48" stroke="{roofL}" stroke-width=".8" fill="none"/>'
        s += f'<path d="M32,60 L40,60 M32,60 L32,67 M32,60 L38,66 M34,60 Q34,62 32,62 M36,60 Q35.5,64.5 32,64.6" stroke="#E6E9FF" stroke-width=".5" fill="none" opacity=".7"/>'
        s += rust(78, 86, 2) + crack([(80, 66), (82, 72)], "#8A7A6A")
        return s
    if st == 1:
        s += patch(40, 44, 8, 7, "#C9A47A")
        s += f'<circle cx="74" cy="21" r="3" fill="#E6E9FF" opacity=".35"/><circle cx="77" cy="16" r="2.2" fill="#E6E9FF" opacity=".25"/>'
        return s
    # stage 2: smoke, flowers, lantern
    s += f'<circle cx="74" cy="21" r="3.4" fill="#E6E9FF" opacity=".5"/><circle cx="78" cy="15" r="2.6" fill="#E6E9FF" opacity=".38"/><circle cx="83" cy="10" r="1.8" fill="#E6E9FF" opacity=".25"/>'
    for fx, fc in ((40, "#FF9AD5"), (76, "#FFE08A")):
        s += f'<path d="M{fx-4},84 L{fx+4},84 L{fx+3},90 L{fx-3},90Z" fill="#C98A5A"/>'
        s += leaf(fx, 84, -130, 5, 2, "#A8F0C4", "#55B98C") + leaf(fx, 84, -50, 5, 2, "#A8F0C4", "#55B98C")
        s += f'<circle cx="{fx-2}" cy="80" r="2" fill="{fc}"/><circle cx="{fx+2}" cy="79" r="2" fill="{fc}"/><circle cx="{fx}" cy="78" r=".9" fill="#fff"/>'
    s += f'<path d="M28,62 L28,66" stroke="#8A5E4A" stroke-width="1"/><rect x="25.5" y="66" width="5" height="7" rx="1.5" fill="#C98538"/>'
    s += beacon(p, 28, 69.5, "#FFC46B", 1.6)
    s += sparkle(100, 40, 2.6, .8) + sparkle(18, 32, 2.2, .7)
    return s

DRAW = {"gate": b_gate, "greenhouse": b_greenhouse, "storage": b_storage, "lounge": b_lounge, "control": b_control, "attic": b_attic}

def building_body(kind, st):
    p = f"v{kind[:3]}{st}_"
    defs = base_defs(p) + lit_grad(p)
    defs += lin(p, "ring", [(0, "#F2F5FF"), (.45, "#C9D1F2"), (1, "#7E89BC")], horiz=False)
    defs += rad(p, "portal", [(0, "#FFFFFF"), (.35, "#BFF0FF"), (.75, "#8FD3FF"), (1, "#8A6CFF")], ".45", ".42", ".7")
    defs += lin(p, "glass", [(0, "#E9F7FF"), (.5, "#BFE6FF"), (1, "#7FB6E6")], horiz=True)
    pk, pw = tone("#FF9AD5", st), tone("#FFF1E3", st)
    defs += (f'<pattern id="{p}stripe" width="10" height="12" patternUnits="userSpaceOnUse"><rect width="5" height="12" fill="{pk}"/>'
             f'<rect x="5" width="5" height="12" fill="{pw}"/></pattern>')
    return f"<defs>{defs}</defs>" + DRAW[kind](p, st)

def building_svg(kind, st, w=240):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120" width="{w}" height="{w}">\n{building_body(kind, st)}\n</svg>\n'

# ---------------------------------------------------------------- background
BW, BH = 390, 320

def rock(cx, cy, r, seed, light="#9AA0C8", dark="#2E3360", n=7):
    rnd = random.Random(seed)
    pts = []
    for i in range(n):
        a = math.radians(i * 360 / n + rnd.uniform(-14, 14))
        rr = r * rnd.uniform(.72, 1.05)
        pts.append((cx + rr * math.cos(a), cy + rr * .82 * math.sin(a)))
    return facet_fan(pts, (cx - r * .15, cy - r * .2), light, dark)

def background(p="vbg_"):
    rnd = random.Random(7)
    d = (f'<linearGradient id="{p}sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1B2150"/><stop offset=".6" stop-color="#121638"/><stop offset="1" stop-color="#0B0E26"/></linearGradient>'
         f'<radialGradient id="{p}planet" cx=".35" cy=".3" r=".8"><stop offset="0" stop-color="#FFD6EE"/><stop offset=".5" stop-color="#C79BE8"/><stop offset="1" stop-color="#5E44A2"/></radialGradient>'
         f'<linearGradient id="{p}top" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#D6DCF5"/><stop offset=".55" stop-color="#AEB8E0"/><stop offset="1" stop-color="#8E99C9"/></linearGradient>'
         f'<linearGradient id="{p}side" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#5F6A9B"/><stop offset="1" stop-color="#363E70"/></linearGradient>'
         f'<radialGradient id="{p}thr" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#DFF6FF"/><stop offset=".4" stop-color="#8FD3FF" stop-opacity=".8"/><stop offset="1" stop-color="#8FD3FF" stop-opacity="0"/></radialGradient>'
         f'<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>'
         f'<filter id="{p}far" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.2"/></filter>'
         f'<filter id="{p}neb" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="22"/></filter>')
    s = f'<defs>{d}</defs><rect width="{BW}" height="{BH}" fill="url(#{p}sky)"/>'
    s += f'<ellipse cx="300" cy="60" rx="110" ry="50" fill="#8A6CFF" opacity=".22" filter="url(#{p}neb)"/><ellipse cx="70" cy="110" rx="90" ry="40" fill="#8FD3FF" opacity=".12" filter="url(#{p}neb)"/>'
    for _ in range(46):
        x, y, r = rnd.uniform(0, BW), rnd.uniform(0, BH * .8), rnd.choice((.6, .8, 1, 1.3))
        s += f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{r}" fill="#fff" opacity="{rnd.uniform(.3, .85):.2f}"/>'
    # distant planet with ring
    s += f'<ellipse cx="322" cy="56" rx="40" ry="8" fill="none" stroke="#FFD6EE" stroke-width="2.4" opacity=".35" transform="rotate(-14 322 56)"/>'
    s += f'<circle cx="322" cy="56" r="24" fill="url(#{p}planet)"/><path d="M302,50 Q322,44 344,52" stroke="#fff" stroke-width="2" opacity=".25" fill="none"/>'
    s += f'<path d="M282,56 A40,8 0 0 0 362,56" stroke="#FFD6EE" stroke-width="2.4" fill="none" opacity=".75" transform="rotate(-14 322 56)"/>'
    # far asteroid belt (diagonal band)
    for i in range(26):
        t = i / 25
        x = -10 + t * 410 + rnd.uniform(-12, 12)
        y = 150 - t * 70 + rnd.uniform(-22, 22)
        r = rnd.uniform(2, 6)
        s += f'<g opacity=".55" filter="url(#{p}far)">{rock(x, y, r, i, "#7A80AE", "#2A2F5A", 6)}</g>'
    s += sparkle(40, 40, 5, .9) + sparkle(200, 26, 3.4, .7) + sparkle(120, 80, 2.4, .6)
    # station deck
    top = [(18, 206), (40, 166), (110, 148), (200, 140), (290, 146), (352, 164), (374, 204), (350, 246), (270, 266), (190, 272), (110, 268), (44, 250)]
    pts = " ".join(f"{x},{y}" for x, y in top)
    side = top[7:] + [top[0]]
    sp = " ".join(f"{x},{y}" for x, y in side) + " " + " ".join(f"{x},{y+26}" for x, y in reversed(side))
    # under-structure: pipes, truss, thrusters
    for tx in (110, 196, 284):
        s += f'<ellipse cx="{tx}" cy="{302 if tx==196 else 296}" rx="16" ry="20" fill="url(#{p}thr)"/>'
        s += f'<path d="M{tx-8},{274 if tx==196 else 270} L{tx+8},{274 if tx==196 else 270} L{tx+5},{286 if tx==196 else 282} L{tx-5},{286 if tx==196 else 282}Z" fill="#4A5388"/>'
    s += f'<path d="M70,272 L120,290 L180,284 L230,294 L300,282" stroke="#363E70" stroke-width="3" fill="none"/><path d="M70,272 L100,282 M150,288 L170,280 M260,286 L290,274" stroke="#4A5388" stroke-width="2"/>'
    s += f'<polygon points="{sp}" fill="url(#{p}side)"/>'
    s += f'<polygon points="{pts}" fill="url(#{p}top)"/>'
    # rim highlight on lit edges (top-left)
    s += f'<polyline points="{" ".join(f"{x},{y}" for x, y in top[:5])}" stroke="#F2F5FF" stroke-width="2" fill="none" stroke-linejoin="round" opacity=".8"/>'
    # plates seams
    seams = [((30, 214), (360, 206)), ((70, 160), (100, 266)), ((160, 144), (150, 270)), ((240, 142), (236, 270)), ((318, 152), (312, 258))]
    s += "".join(f'<path d="M{a[0]},{a[1]} L{b[0]},{b[1]}" stroke="#8E99C9" stroke-width="1.2" opacity=".65"/>' for a, b in seams)
    # mismatched scrap plates (patched look)
    s += '<polygon points="252,214 300,210 306,240 258,248" fill="#C9B48A" opacity=".45"/><polygon points="64,186 98,180 102,204 70,208" fill="#A994FF" opacity=".25"/>'
    s += '<polygon points="170,226 214,222 218,252 176,256" fill="#8FD3FF" opacity=".16"/>'
    for (x, y) in ((40, 210), (80, 236), (120, 158), (180, 150), (260, 150), (330, 176), (348, 222), (290, 254), (210, 262), (130, 262)):
        s += f'<circle cx="{x}" cy="{y}" r="1.4" fill="#6E79AA"/><circle cx="{x-.4}" cy="{y-.4}" r=".6" fill="#fff" opacity=".6"/>'
    s += rust(58, 232, 6, .45) + rust(336, 196, 5, .4) + rust(206, 150, 4, .35)
    # side panel details and rivets
    s += "".join(f'<rect x="{x}" y="{y+8}" width="10" height="6" rx="1.5" fill="#2A3262"/>' for x, y in ((120, 266), (200, 270), (280, 260)))
    s += "".join(f'<circle cx="{x}" cy="{y+16}" r="1.2" fill="#8E99C9"/>' for x, y in ((60, 254), (150, 268), (240, 268), (330, 250)))
    # walkway path tiles (lighter)
    s += '<path d="M60,236 Q140,218 196,210 Q260,204 334,222" stroke="#E6EBFF" stroke-width="9" fill="none" stroke-linecap="round" opacity=".55"/>'
    s += '<path d="M196,210 L198,176" stroke="#E6EBFF" stroke-width="8" fill="none" stroke-linecap="round" opacity=".55"/>'
    # near asteroids framing the station
    s += rock(16, 120, 14, 101) + rock(372, 112, 11, 102) + rock(352, 286, 16, 103) + rock(28, 290, 12, 104) + rock(388, 250, 7, 105) + rock(6, 250, 6, 106)
    s += rock(140, 112, 5, 107) + rock(250, 104, 4, 108)
    return s

# where each building stands on the deck: ground point (x, y) and drawn size
SPOTS = {"gate": (198, 184, 142), "greenhouse": (96, 204, 124), "storage": (302, 208, 124),
         "attic": (58, 252, 112), "lounge": (160, 258, 120), "control": (262, 260, 116)}

def compose(stages, w=BW):
    s = background()
    order = sorted(SPOTS, key=lambda k: SPOTS[k][1])
    for k in order:
        gx, gy, sz = SPOTS[k]
        s += (f'<svg x="{gx - sz/2:.1f}" y="{gy - sz*96/120:.1f}" width="{sz}" height="{sz}" viewBox="0 0 120 120" overflow="visible">'
              f'{building_body(k, stages[k])}</svg>')
    return s

def bg_svg():
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {BW} {BH}" width="{BW*2}" height="{BH*2}">\n{background()}\n</svg>\n'

PREVIEW_STAGES = {"gate": 3, "greenhouse": 2, "storage": 1, "lounge": 0, "control": 0, "attic": 0}

if __name__ == "__main__":
    import subprocess
    os.makedirs(OUT, exist_ok=True)
    open(os.path.join(OUT, "background.svg"), "w").write(bg_svg())
    for k, mx in MAXST.items():
        for st in range(mx + 1):
            open(os.path.join(OUT, f"{k}-{st}.svg"), "w").write(building_svg(k, st))
    # stage sheet
    rows = ""
    for k, mx in MAXST.items():
        cells = "".join(f'<div class="t"><svg viewBox="0 0 120 120" width="150" height="150">{building_body(k, st)}</svg><div class="n">{st}단계</div></div>' for st in range(mx + 1))
        rows += f'<div class="row"><div class="lab">{NAMES[k]}</div>{cells}</div>'
    css = ("body{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}h3{font-size:14px;margin:4px 0 8px}"
           ".row{display:flex;align-items:center;gap:8px;margin-bottom:6px}.lab{width:110px;font-size:13px;font-weight:700}"
           ".t{background:linear-gradient(160deg,#2A3260,#1C2246);border-radius:14px;text-align:center;padding:2px 2px 6px}.n{font-size:11px;color:#BFD0FF}")
    sheet = f'<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>ch1 buildings</title><style>{css}</style></head><body><h3>챕터 1 오빗 7호 · 건물 단계</h3>{rows}</body></html>'
    hp = os.path.join(R, "previews", "ch1-buildings.html")
    open(hp, "w").write(sheet)
    chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
    subprocess.run([chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=820,1120", "--screenshot=" + os.path.join(R, "previews", "ch1-buildings.png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    print("wrote", OUT)
