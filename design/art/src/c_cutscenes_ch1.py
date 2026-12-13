import math, os, random, subprocess
from art_lib import R, lin, rad, star5_pts, sparkle, hexmix

# reuse the confirmed Yuri head / Vivo drawing from c_yuri_vivo.py without running its file output
_src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "c_yuri_vivo.py")).read()
_ns = {}
exec(compile(_src.split("# ---------------- output ----------------")[0], "c_yuri_vivo.py", "exec"), _ns)
yuri_head, yuri_defs, vivo, glyph, common, PIX = (_ns[k] for k in ("yuri_head", "yuri_defs", "vivo", "glyph", "common", "PIX"))

OUT = os.path.join(R, "cutscenes", "ch1")
W, H = 900, 1200


def stars(seed, n, x0, y0, x1, y1, rmax=2.2, op=(.4, 1)):
    rnd = random.Random(seed)
    s = ""
    for _ in range(n):
        x, y, r = rnd.uniform(x0, x1), rnd.uniform(y0, y1), rnd.uniform(.6, rmax)
        s += f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{r:.1f}" fill="#fff" opacity="{rnd.uniform(*op):.2f}"/>'
    return s


def dust(seed, n, x0, y0, x1, y1, col="#FFF3D6", op=(.15, .5)):
    rnd = random.Random(seed)
    return "".join(f'<circle cx="{rnd.uniform(x0, x1):.0f}" cy="{rnd.uniform(y0, y1):.0f}" r="{rnd.uniform(1, 3.4):.1f}" fill="{col}" opacity="{rnd.uniform(*op):.2f}"/>' for _ in range(n))


def head_expr(p, expr):
    """confirmed fixed face; 'dots' swaps the flat eyes for round dot eyes (surprise)."""
    base = "surprise" if expr == "dots" else expr
    h = yuri_head(p, 0, 0, base, 1.0)
    if expr == "dots":
        D = "#3A2833"
        for x in (-19, 19):
            old = f'<path d="M{x-8},9 L{x+8},9" stroke="{D}" stroke-width="3.2" fill="none" stroke-linecap="round"/>'
            assert old in h
            h = h.replace(old, f'<circle cx="{x}" cy="9" r="4.6" fill="{D}"/><circle cx="{x-1.4}" cy="7.4" r="1.5" fill="#fff"/>')
        h = h.replace('<path d="M-5,27 L5,27"', '<ellipse cx="0" cy="28" rx="3.4" ry="4" fill="#7A4A40"/><path d="M0,0 L0,0"')
    return h


def yarm(p, sx, kind):
    """one arm in local Yuri coords. sx=-1 viewer-left arm, +1 viewer-right arm."""
    paths = {"down": (f"M{44*sx},66 Q{60*sx},120 {52*sx},172", (52*sx, 182)),
             "hug": (f"M{44*sx},66 Q{62*sx},108 {34*sx},120 Q{12*sx},126 {-16*sx},114", (-20*sx, 112)),
             "reach": (f"M{44*sx},66 Q{80*sx},76 {112*sx},70", (120*sx, 68)),
             "wave": (f"M{44*sx},66 Q{80*sx},64 {86*sx},14", (88*sx, 2)),
             "hip": (f"M{44*sx},66 Q{74*sx},100 {50*sx},150", (46*sx, 152))}
    d, (hx, hy) = paths[kind]
    s = f'<path d="{d}" stroke="url(#{p}suit)" stroke-width="22" fill="none" stroke-linecap="round"/>'
    s += f'<circle cx="{hx}" cy="{hy}" r="11.5" fill="url(#{p}skin)"/>'
    return s


def yuri_cs(p, x, y, sc, expr="smile", pose="hold", paper="", hx=40, hy=132, arms=("down", "down"), extra=""):
    """4-5 head Yuri for cutscenes. (x, y) = head centre. pose: hold (paper in both hands) | surprise."""
    s = f'<g transform="translate({x} {y}) scale({sc})">'
    # scarf tail behind, with fusion-core motif
    s += f'<path d="M24,62 C52,72 70,104 92,124 C86,132 78,132 72,128 C58,112 40,92 16,80Z" fill="url(#{p}scarf)"/>'
    s += glyph(80, 120, 2.2)
    s += '<path d="M84,130 l3,7 M76,131 l1,7 M90,126 l6,5" stroke="#F0B45C" stroke-width="1.8" stroke-linecap="round"/>'
    # legs + boots
    s += f'<rect x="-36" y="190" width="28" height="122" rx="10" fill="url(#{p}suitD)"/><rect x="8" y="190" width="28" height="122" rx="10" fill="url(#{p}suitD)"/>'
    s += '<rect x="-36" y="250" width="28" height="12" rx="5" fill="#FFC9B6"/><rect x="8" y="250" width="28" height="12" rx="5" fill="#F5B09C"/>'
    s += f'<path d="M-40,316 Q-40,304 -28,304 L-12,304 Q-4,304 -4,316 L-4,336 Q-4,346 -14,346 L-44,346 Q-52,346 -52,338 Q-52,326 -40,316Z" fill="url(#{p}boot)"/>'
    s += f'<path d="M40,316 Q40,304 28,304 L12,304 Q4,304 4,316 L4,336 Q4,346 14,346 L44,346 Q52,346 52,338 Q52,326 40,316Z" fill="url(#{p}boot)"/>'
    s += '<path d="M-46,320 Q-40,310 -26,310" stroke="#B9AEDD" stroke-width="3" fill="none" stroke-linecap="round"/>'
    # torso
    s += f'<path d="M-44,56 Q-52,120 -44,200 L44,200 Q52,120 44,56 Q0,42 -44,56Z" fill="url(#{p}suit)"/>'
    s += '<path d="M0,64 L0,164" stroke="#C4604C" stroke-width="2" opacity=".7"/>'
    s += '<rect x="10" y="80" width="22" height="18" rx="4" fill="#FFB9A4"/><path d="M10,86 L32,86" stroke="#D9725C" stroke-width="1.6"/>'
    s += '<path d="M-36,68 Q-42,120 -36,190" stroke="#fff" stroke-width="4" fill="none" opacity=".45" stroke-linecap="round"/>'
    s += f'<path d="M-44,164 Q0,176 44,164 L45,180 Q0,192 -45,180Z" fill="url(#{p}belt)"/>'
    s += f'<rect x="-9" y="168" width="18" height="15" rx="3" fill="url(#{p}gold)"/><rect x="-4" y="172" width="8" height="6" rx="1.5" fill="#8B5E4A"/>'
    s += '<rect x="-40" y="174" width="18" height="20" rx="4" fill="#A9765F"/><rect x="24" y="176" width="15" height="18" rx="4" fill="#8B5E4A"/>'
    if pose == "surprise":
        for sx in (-1, 1):
            s += f'<path d="M{44*sx},66 Q{72*sx},80 {80*sx},40" stroke="url(#{p}suit)" stroke-width="22" fill="none" stroke-linecap="round"/>'
            s += f'<rect x="{80*sx-12}" y="30" width="24" height="10" rx="5" fill="#FFC9B6" transform="rotate({-12*sx} {80*sx} 35)"/>'
            s += f'<circle cx="{82*sx}" cy="20" r="12" fill="url(#{p}skin)"/>'
            s += (f'<path d="M{74*sx},12 l{-4*sx},-12 M{82*sx},8 l0,-14 M{90*sx},12 l{4*sx},-12" stroke="#F7C6AE" stroke-width="5" stroke-linecap="round"/>')
    elif pose == "arms":
        pass
    else:
        for sx in (-1, 1):
            s += f'<path d="M{44*sx},66 Q{(56+hx*.2)*sx:.0f},104 {max(hx,52)*sx},{hy+4}" stroke="url(#{p}suit)" stroke-width="22" fill="none" stroke-linecap="round"/>'
    # neck + scarf wrap
    s += '<rect x="-10" y="44" width="20" height="14" fill="#F0B39C"/>'
    s += f'<path d="M-46,58 Q0,40 46,58 Q48,68 44,74 Q0,58 -44,74 Q-48,68 -46,58Z" fill="url(#{p}scarf)"/>'
    s += f'<path d="M14,64 Q30,70 32,96 Q24,102 16,96 Q20,80 8,70Z" fill="url(#{p}scarf)"/>'
    s += glyph(23, 88, 1.6)
    s += '<path d="M-40,58 Q0,44 40,58" stroke="#D9CCFF" stroke-width="2" fill="none" opacity=".8"/>'
    s += head_expr(p, expr)
    if pose == "arms":
        s += "".join(yarm(p, sx, k) for sx, k in zip((-1, 1), arms))
    s += extra
    if pose == "hold":
        s += paper
        for sx in (-1, 1):
            s += f'<circle cx="{hx*sx}" cy="{hy}" r="11" fill="url(#{p}skin)"/><path d="M{(hx-6)*sx},{hy-6} l{-7*sx},-3" stroke="#F7C6AE" stroke-width="5" stroke-linecap="round"/>'
    return s + '</g>'


def letter(p):
    s = '<g transform="rotate(-5 0 130)">'
    s += '<rect x="-44" y="98" width="88" height="62" rx="4" fill="#E8DCC4"/>'
    s += '<rect x="-46" y="94" width="88" height="62" rx="4" fill="#FFF8EA"/>'
    s += ''.join(f'<path d="M-36,{y} L{w},{y}" stroke="#B9A88A" stroke-width="2" stroke-linecap="round" opacity=".55"/>' for y, w in ((108, 30), (118, 26), (128, 32), (138, 14)))
    s += '<path d="M10,146 q4,-6 8,0 t8,0" stroke="#8A6CFF" stroke-width="1.8" fill="none" stroke-linecap="round"/>'
    s += '<path d="M-46,94 L-4,124 L42,94" stroke="#E8DCC4" stroke-width="1.4" fill="none" opacity=".7"/>'
    s += '</g>'
    return s


def route_map(p):
    s = '<g transform="rotate(-4 0 128)">'
    s += '<path d="M-82,74 L82,70 L86,180 L-80,186Z" fill="#D9C49A"/>'
    s += '<path d="M-84,70 L80,66 L84,176 L-82,182Z" fill="#F7E8C6"/>'
    s += '<path d="M-84,70 L-82,182 M-30,68 L-28,180 M26,67 L28,178" stroke="#D9C49A" stroke-width="1.4" opacity=".8"/>'
    s += '<path d="M-60,160 C-40,130 -30,150 -12,120 S20,110 30,96 S56,92 62,86" stroke="#8A6CFF" stroke-width="2.4" fill="none" stroke-dasharray="5 5" stroke-linecap="round"/>'
    for x, y, r, c in ((-60, 160, 7, "#8FD3FF"), (-12, 120, 6, "#FF9AD5"), (30, 96, 5, "#7EDBA6")):
        s += f'<circle cx="{x}" cy="{y}" r="{r}" fill="{c}"/><circle cx="{x-r*.3:.1f}" cy="{y-r*.3:.1f}" r="{r*.3:.1f}" fill="#fff" opacity=".8"/>'
    # next planet: circled in red pencil, sticky memo shape (no writing)
    s += '<circle cx="62" cy="86" r="6" fill="#F0B45C"/>'
    s += '<path d="M50,84 C50,72 76,72 76,86 C76,98 52,100 50,88" stroke="#E0556A" stroke-width="2" fill="none" stroke-linecap="round"/>'
    s += '<g transform="rotate(8 58 128)"><rect x="40" y="110" width="36" height="32" rx="2" fill="#FFE58A"/><path d="M40,110 L76,110 L76,116 L40,116Z" fill="#FFD45C"/>'
    s += '<path d="M46,124 q4,-3 8,0 t8,0 t8,0 M46,132 q4,-3 8,0 t8,0" stroke="#B9772F" stroke-width="1.6" fill="none" stroke-linecap="round" opacity=".7"/></g>'
    s += '<path d="M-74,80 l6,-8 6,8 M-68,72 l0,14" stroke="#B9A88A" stroke-width="1.6" fill="none"/>'
    s += '</g>'
    return s


def defs(p):
    return f'<defs>{yuri_defs(p)}{common(p)}<filter id="{p}big" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="14"/></filter></defs>'


# ---------------- ch1-01 cockpit ----------------
def cockpit(p="k_"):
    s = defs(p)
    s += '<defs>' + lin(p, "wall", [(0, "#2E3570"), (1, "#141833")], horiz=False) + \
         rad(p, "space", [(0, "#3A2E7A"), (.5, "#1B2048"), (1, "#0B0E26")], cx=".7", cy=".3", r=".9") + \
         rad(p, "planet", [(0, "#FFE0F2"), (.5, "#FF9AD5"), (1, "#8A4AB0")], cx=".35", cy=".3", r=".8") + \
         lin(p, "frame", [(0, "#8E99C9"), (.3, "#E8EBFF"), (1, "#4A5398")], horiz=False) + \
         lin(p, "console", [(0, "#4A5398"), (.4, "#2E3570"), (1, "#1B2048")], horiz=False) + \
         lin(p, "seat", [(0, "#9AA3D6"), (.5, "#6E79AA"), (1, "#3E4580")]) + '</defs>'
    s += f'<rect width="{W}" height="{H}" fill="url(#{p}wall)"/>'
    # big window
    win = "M90,90 Q450,30 810,90 L840,560 Q450,600 60,560Z"
    s += f'<path d="{win}" fill="url(#{p}space)"/>'
    s += f'<clipPath id="{p}wc"><path d="{win}"/></clipPath><g clip-path="url(#{p}wc)">'
    s += stars(11, 160, 60, 40, 840, 600)
    s += '<path d="M60,420 C240,300 520,360 840,180" stroke="#8A6CFF" stroke-width="90" fill="none" opacity=".18" stroke-linecap="round"/>'
    s += '<path d="M60,440 C260,330 520,380 840,220" stroke="#8FD3FF" stroke-width="30" fill="none" opacity=".12" stroke-linecap="round"/>'
    s += f'<circle cx="680" cy="210" r="70" fill="url(#{p}planet)"/>'
    s += '<ellipse cx="680" cy="214" rx="120" ry="22" fill="none" stroke="#FFE3A3" stroke-width="5" opacity=".7" transform="rotate(-14 680 214)"/>'
    s += '<path d="M630,170 A60,60 0 0 1 680,146" stroke="#fff" stroke-width="7" fill="none" stroke-linecap="round" opacity=".6"/>'
    s += sparkle(210, 160, 12) + sparkle(560, 120, 8, .8) + sparkle(160, 380, 7, .7) + sparkle(770, 420, 9, .8)
    s += '<circle cx="300" cy="250" r="4" fill="#8FD3FF"/><circle cx="420" cy="180" r="3" fill="#FFE08A"/>'
    s += '<path d="M120,120 L260,520" stroke="#fff" stroke-width="40" opacity=".05"/><path d="M200,110 L300,480" stroke="#fff" stroke-width="14" opacity=".06"/></g>'
    s += f'<path d="{win}" fill="none" stroke="url(#{p}frame)" stroke-width="22" stroke-linejoin="round"/>'
    s += '<path d="M450,52 L450,590" stroke="#4A5398" stroke-width="14"/><path d="M446,52 L446,590" stroke="#9AA3D6" stroke-width="3" opacity=".7"/>'
    s += ''.join(f'<circle cx="{x}" cy="{y}" r="5" fill="#E8EBFF"/>' for x, y in ((100, 100), (800, 100), (72, 552), (828, 552), (450, 70)))
    # seat back behind Yuri
    s += f'<path d="M240,470 Q240,400 310,400 L590,400 Q660,400 660,470 L670,900 L230,900Z" fill="url(#{p}seat)"/>'
    s += '<path d="M262,470 Q262,424 310,420 L390,420" stroke="#C9D1F2" stroke-width="7" fill="none" stroke-linecap="round" opacity=".7"/>'
    # Yuri reading the letter, deadpan + sweat
    s += yuri_cs(p, 450, 400, 2.25, "sweat", "hold", letter(p), hx=46, hy=128)
    # starlight rim on Yuri side
    s += '<path d="M560,440 Q640,560 610,700" stroke="#8FD3FF" stroke-width="6" fill="none" opacity=".25" stroke-linecap="round"/>'
    # console
    s += f'<path d="M0,820 Q450,770 900,820 L900,1200 L0,1200Z" fill="url(#{p}console)"/>'
    s += '<path d="M0,820 Q450,770 900,820" stroke="#9AA3D6" stroke-width="6" fill="none"/>'
    s += '<path d="M40,830 Q450,786 860,830" stroke="#fff" stroke-width="2" fill="none" opacity=".4"/>'
    s += '<g transform="translate(0 50)">'
    for x, y, c in ((90, 800, "#8FD3FF"), (130, 796, "#FF9AD5"), (170, 792, "#F0B45C"), (730, 792, "#7EDBA6"), (770, 796, "#8FD3FF"), (810, 800, "#FF9AD5")):
        s += f'<circle cx="{x}" cy="{y}" r="11" fill="{c}" opacity=".35" filter="url(#{p}soft)"/><circle cx="{x}" cy="{y}" r="8" fill="{c}"/><circle cx="{x-2.6}" cy="{y-2.6}" r="2.4" fill="#fff" opacity=".8"/>'
    s += '<rect x="230" y="782" width="120" height="64" rx="10" fill="#0B0E26"/><path d="M244,820 l20,-14 18,10 22,-18 24,8" stroke="#8FD3FF" stroke-width="3" fill="none" stroke-linejoin="round"/>'
    s += '<rect x="560" y="782" width="110" height="64" rx="10" fill="#0B0E26"/><circle cx="615" cy="814" r="20" fill="none" stroke="#7EDBA6" stroke-width="2"/><circle cx="615" cy="814" r="4" fill="#7EDBA6"/><path d="M615,814 L630,800" stroke="#7EDBA6" stroke-width="2"/>'
    # grandma's envelope + a small sprout pot on the console
    s += '<g transform="rotate(-12 150 880)"><rect x="100" y="850" width="100" height="62" rx="5" fill="#FFF8EA"/><path d="M100,850 L150,886 L200,850" stroke="#D9C49A" stroke-width="3" fill="none"/>'
    s += '<circle cx="150" cy="884" r="11" fill="#8A6CFF"/></g>' + glyph(150, 868, 1.6, "#F0B45C")
    s += '<path d="M720,890 L780,890 L772,940 L728,940Z" fill="#E98A62"/><rect x="714" y="882" width="72" height="12" rx="5" fill="#FFB894"/>'
    s += '<path d="M750,882 C750,860 740,850 730,846 M750,876 C752,858 764,850 776,850" stroke="#55B98C" stroke-width="5" fill="none" stroke-linecap="round"/>'
    s += '<ellipse cx="730" cy="846" rx="12" ry="7" fill="#A8F0C4" transform="rotate(30 730 846)"/><ellipse cx="776" cy="850" rx="12" ry="7" fill="#7EDBA6" transform="rotate(-20 776 850)"/>'
    s += '</g>'
    return s


# ---------------- ch1-02 arrival ----------------
def arrival(p="a_"):
    s = defs(p)
    s += '<defs>' + lin(p, "wall", [(0, "#252B55"), (.6, "#1B2048"), (1, "#121530")], horiz=False) + \
         lin(p, "floor", [(0, "#2A3060"), (1, "#161A38")], horiz=False) + \
         lin(p, "beam", [(0, "#FFF3D6"), (1, "#FFF3D600")]) + \
         lin(p, "crate", [(0, "#6E79AA"), (1, "#3A4078")]) + '</defs>'
    s += f'<rect width="{W}" height="{H}" fill="url(#{p}wall)"/>'
    # panelled wall, unlit
    for x in range(0, 900, 150):
        s += f'<rect x="{x+8}" y="120" width="134" height="620" rx="14" fill="#2A3060" opacity=".55"/>'
        s += f'<rect x="{x+20}" y="140" width="110" height="16" rx="8" fill="#3A4078" opacity=".6"/>'
    s += '<path d="M0,100 L900,100" stroke="#3A4078" stroke-width="20"/>'
    # dead ceiling lights, one hanging loose
    for x in (150, 450):
        s += f'<rect x="{x-60}" y="96" width="120" height="16" rx="8" fill="#4A5398"/><rect x="{x-50}" y="100" width="100" height="8" rx="4" fill="#5F6A9B"/>'
    s += '<path d="M690,106 L700,180" stroke="#5F6A9B" stroke-width="3"/><path d="M740,106 L760,150" stroke="#5F6A9B" stroke-width="3"/>'
    s += '<g transform="rotate(22 700 180)"><rect x="640" y="176" width="120" height="16" rx="8" fill="#4A5398"/><rect x="650" y="180" width="100" height="8" rx="4" fill="#5F6A9B"/></g>'
    # cobwebs
    s += '<path d="M0,112 Q40,150 0,190 M0,112 Q70,130 90,112 M0,150 Q30,140 46,112 M0,170 Q50,160 70,112" stroke="#C9D1F2" stroke-width="2" fill="none" opacity=".35"/>'
    s += '<path d="M900,112 Q860,150 900,200 M900,112 Q830,124 806,112 M900,160 Q860,150 846,112" stroke="#C9D1F2" stroke-width="2" fill="none" opacity=".3"/>'
    # open hatch on the left with light pouring in
    s += '<rect x="20" y="260" width="200" height="560" rx="24" fill="#4A5398"/><rect x="40" y="280" width="160" height="520" rx="16" fill="#FFF3D6" opacity=".85"/>'
    s += '<rect x="40" y="280" width="160" height="520" rx="16" fill="#FFE08A" opacity=".35"/>'
    s += f'<path d="M200,300 L900,620 L900,1000 L200,800Z" fill="url(#{p}beam)" opacity=".22"/>'
    s += f'<path d="M200,420 L760,760 L700,900 L200,800Z" fill="url(#{p}beam)" opacity=".14"/>'
    s += stars(5, 18, 50, 300, 190, 780, 2, (.5, .9))
    # floor
    s += f'<path d="M0,820 L900,820 L900,1200 L0,1200Z" fill="url(#{p}floor)"/>'
    s += '<path d="M0,820 L900,820" stroke="#4A5398" stroke-width="6"/>'
    s += ''.join(f'<path d="M{x},820 L{x*1.6-270:.0f},1200" stroke="#3A4078" stroke-width="3" opacity=".6"/>' for x in range(60, 900, 120))
    s += '<ellipse cx="400" cy="900" rx="300" ry="30" fill="#FFF3D6" opacity=".06"/>'
    # crates under dust sheets
    s += f'<rect x="700" y="640" width="170" height="180" rx="14" fill="url(#{p}crate)"/>'
    s += '<path d="M690,660 Q780,610 880,650 L890,830 L680,830Z" fill="#9AA3D6" opacity=".75"/>'
    s += '<path d="M700,670 Q780,630 870,662" stroke="#E8EBFF" stroke-width="4" fill="none" opacity=".5" stroke-linecap="round"/>'
    s += f'<rect x="610" y="730" width="110" height="90" rx="10" fill="url(#{p}crate)"/><path d="M610,760 L720,760" stroke="#2A3060" stroke-width="4"/>'
    s += '<rect x="620" y="726" width="90" height="10" rx="5" fill="#C9D1F2" opacity=".35"/>'
    # Yuri, startled (round dot eyes)
    s += f'<ellipse cx="260" cy="880" rx="120" ry="16" fill="#04061A" opacity=".45" filter="url(#{p}blur)"/>'
    s += yuri_cs(p, 260, 362, 1.48, "dots", "surprise")
    # Vivo clattering out, tilted, top at Yuri's shoulder height
    s += f'<ellipse cx="610" cy="880" rx="150" ry="18" fill="#04061A" opacity=".5" filter="url(#{p}blur)"/>'
    s += f'<defs>{common(p + "v")}</defs><g transform="rotate(-10 610 700)">' + vivo(p + "v", 610, 670, "grumpy", 4.0) + '</g>'
    # clatter: dust puffs, bolts, motion marks
    for x, y, r in ((470, 860, 34), (520, 880, 26), (760, 870, 30), (800, 850, 20), (430, 880, 18)):
        s += f'<circle cx="{x}" cy="{y}" r="{r}" fill="#9AA3D6" opacity=".45" filter="url(#{p}soft)"/><circle cx="{x-r*.25:.0f}" cy="{y-r*.3:.0f}" r="{r*.55:.0f}" fill="#C9D1F2" opacity=".35"/>'
    s += '<circle cx="520" cy="800" r="7" fill="#B9C3E8"/><circle cx="790" cy="780" r="5" fill="#B9C3E8"/><rect x="740" y="900" width="18" height="6" rx="3" fill="#8E99C9" transform="rotate(30 749 903)"/>'
    s += '<path d="M800,420 L840,400 M812,456 L860,452 M796,384 L820,350" stroke="#E8EBFF" stroke-width="7" stroke-linecap="round" opacity=".8"/>'
    s += dust(21, 70, 200, 300, 900, 900)
    return s


# ---------------- ch1-03 attic ----------------
def attic(p="t_"):
    s = defs(p)
    s += '<defs>' + lin(p, "wall", [(0, "#4A3A6E"), (.6, "#33295A"), (1, "#221C40")], horiz=False) + \
         lin(p, "wood", [(0, "#A9765F"), (1, "#6E4636")], horiz=False) + \
         lin(p, "woodH", [(0, "#C99A82"), (.5, "#A9765F"), (1, "#6E4636")]) + \
         lin(p, "floor", [(0, "#8B5E4A"), (1, "#4A2E26")], horiz=False) + \
         rad(p, "lamp", [(0, "#FFE9A8"), (.4, "#FFD06A88"), (1, "#FFD06A00")], cx=".5", cy=".5", r=".5") + \
         lin(p, "beam", [(0, "#FFE9C8"), (1, "#FFE9C800")], horiz=False) + \
         lin(p, "box", [(0, "#E2B48C"), (.5, "#C48E64"), (1, "#8B5E3E")]) + '</defs>'
    s += f'<rect width="{W}" height="{H}" fill="url(#{p}wall)"/>'
    # slanted roof beams
    s += '<path d="M0,0 L380,0 L0,420Z" fill="#2A2048"/><path d="M900,0 L520,0 L900,420Z" fill="#2A2048"/>'
    s += f'<path d="M0,420 L400,-10" stroke="url(#{p}woodH)" stroke-width="44"/><path d="M900,420 L500,-10" stroke="url(#{p}woodH)" stroke-width="44"/>'
    s += f'<rect x="0" y="380" width="900" height="34" fill="url(#{p}wood)"/><path d="M0,382 L900,382" stroke="#E2B48C" stroke-width="3" opacity=".6"/>'
    # round window with stars + light beam
    s += '<circle cx="450" cy="210" r="112" fill="#6E4636"/><circle cx="450" cy="210" r="96" fill="#1B2048"/>'
    s += f'<clipPath id="{p}rw"><circle cx="450" cy="210" r="96"/></clipPath><g clip-path="url(#{p}rw)">' + stars(31, 40, 354, 114, 546, 306) + \
         '<circle cx="490" cy="170" r="24" fill="#FFF3D6"/><circle cx="500" cy="164" r="22" fill="#1B2048"/>' + sparkle(410, 180, 9) + '</g>'
    s += '<path d="M354,210 L546,210 M450,114 L450,306" stroke="#6E4636" stroke-width="10"/>'
    s += '<path d="M382,150 A86,86 0 0 1 430,120" stroke="#fff" stroke-width="6" fill="none" opacity=".35" stroke-linecap="round"/>'
    s += f'<path d="M380,300 L520,300 L700,900 L200,900Z" fill="url(#{p}beam)" opacity=".16"/>'
    # hidden fusion-core motif: carved on the beam under the window
    s += glyph(450, 397, 2.6, "#E2B48C", .8)
    # shelves + old things
    s += f'<rect x="40" y="470" width="230" height="16" rx="4" fill="url(#{p}wood)"/>'
    s += '<rect x="60" y="410" width="22" height="60" rx="3" fill="#8A6CFF"/><rect x="84" y="420" width="18" height="50" rx="3" fill="#FF9AD5"/><rect x="104" y="414" width="24" height="56" rx="3" fill="#8FD3FF"/><rect x="132" y="430" width="44" height="40" rx="3" fill="#F0B45C" transform="rotate(-14 154 470)"/>'
    s += '<circle cx="226" cy="438" r="30" fill="#B9C3E8"/><ellipse cx="226" cy="438" rx="44" ry="10" fill="none" stroke="#F0B45C" stroke-width="4" transform="rotate(-18 226 438)"/><rect x="220" y="466" width="12" height="6" fill="#8B5E4A"/>'
    # warm lamp
    s += f'<circle cx="790" cy="520" r="140" fill="url(#{p}lamp)"/>'
    s += '<path d="M770,470 L810,470 L826,520 L754,520Z" fill="#FFE08A"/><path d="M790,520 L790,640" stroke="#6E4636" stroke-width="6"/><ellipse cx="790" cy="642" rx="30" ry="8" fill="#6E4636"/>'
    s += '<rect x="700" y="640" width="180" height="16" rx="5" fill="url(#{0}wood)"/><rect x="714" y="656" width="14" height="170" fill="#6E4636"/><rect x="852" y="656" width="14" height="170" fill="#6E4636"/>'.format(p)
    # floor boards
    s += f'<path d="M0,820 L900,820 L900,1200 L0,1200Z" fill="url(#{p}floor)"/>'
    s += ''.join(f'<path d="M0,{y} L900,{y}" stroke="#4A2E26" stroke-width="3" opacity=".6"/>' for y in (870, 940, 1030, 1130))
    s += '<path d="M0,822 L900,822" stroke="#C99A82" stroke-width="3" opacity=".5"/>'
    s += '<g transform="translate(-500 20)">'
    # old box tipped open, papers spilling
    s += f'<path d="M560,700 L760,700 L770,840 L550,840Z" fill="url(#{p}box)"/>'
    s += '<path d="M560,700 L520,640 L700,628 L760,700Z" fill="#E2B48C"/><path d="M560,700 L760,700" stroke="#8B5E3E" stroke-width="4"/>'
    s += '<path d="M600,770 L720,770 M600,790 L700,790" stroke="#8B5E3E" stroke-width="3" opacity=".5"/>'
    s += '<rect x="610" y="680" width="70" height="40" rx="3" fill="#FFF8EA" transform="rotate(-20 645 700)"/><rect x="660" y="690" width="60" height="34" rx="3" fill="#F7E8C6" transform="rotate(14 690 707)"/>'
    s += '<rect x="560" y="840" width="80" height="44" rx="3" fill="#FFF8EA" transform="rotate(8 600 862)"/><circle cx="700" cy="868" r="9" fill="#F0B45C"/>'
    s += '</g>'
    # Yuri reading the route map
    s += f'<ellipse cx="330" cy="900" rx="120" ry="16" fill="#04061A" opacity=".45" filter="url(#{p}blur)"/>'
    s += yuri_cs(p, 330, 404, 1.42, "smile", "hold", route_map(p), hx=80, hy=130)
    # Vivo beside her: flustered, ^_^ frame just fading out
    s += f'<ellipse cx="640" cy="900" rx="120" ry="16" fill="#04061A" opacity=".45" filter="url(#{p}blur)"/>'
    s += f'<defs>{common(p + "v")}</defs>' + vivo(p + "v", 650, 696, "fluster", 3.7)
    cell = 7
    pix = "".join(f'<rect x="{c*cell}" y="{r*cell}" width="{cell-1}" height="{cell-1}" fill="#8FD3FF"/>' for r, row in enumerate(PIX["joy"]) for c, ch in enumerate(row) if ch == "#")
    s += f'<g transform="translate(720 420) rotate(8)" opacity=".45"><rect x="-8" y="-6" width="{14*cell+16}" height="{10*cell+12}" rx="14" fill="#141833"/>{pix}</g>'
    s += '<path d="M716,520 l-20,22 M736,524 l-6,28" stroke="#C9D1F2" stroke-width="4" stroke-linecap="round" opacity=".5"/>'
    s += dust(41, 50, 200, 300, 760, 880, "#FFE9C8")
    return s


SCENES = [("ch1-01-cockpit", "조종석에서 할머니 편지", cockpit), ("ch1-02-arrival", "불 꺼진 정류장, 비보 등장", arrival), ("ch1-03-attic", "할머니의 다락방, 항로 지도", attic)]


def main():
    os.makedirs(OUT, exist_ok=True)
    tiles = []
    for key, label, fn in SCENES:
        body = fn()
        open(os.path.join(OUT, key + ".svg"), "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}">\n{body}\n</svg>\n')
        pre = fn(key[4:6] + "p_")
        tiles.append(f'<div class="t"><div class="frame"><svg viewBox="0 0 {W} {H}">{pre}<rect x="0" y="900" width="900" height="300" fill="#0D1026" opacity=".55"/>'
                     f'<path d="M0,900 L900,900" stroke="#FF9AD5" stroke-width="4" stroke-dasharray="18 12"/></svg></div><div class="n">{key} · {label}</div></div>')
    html = f'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>Merge Orbit 챕터 1 컷신</title><style>
body{{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}}
h3{{font-size:15px;margin:8px 0}} p{{font-size:12px;color:#9AA3D6;margin:0 0 10px}}
.row{{display:flex;gap:12px;flex-wrap:wrap}}
.t{{width:320px}}.frame{{border-radius:12px;overflow:hidden}}.t svg{{width:100%;height:auto;display:block}}.n{{font-size:12px;color:#CFD6FF;margin-top:6px}}
</style></head><body>
<h3>챕터 1 컷신 3장 (입체 v2, 900x1200)</h3><p>점선 아래 어두운 부분 = 대사 상자 자리 (미리보기에만 표시)</p>
<div class="row">{"".join(tiles)}</div></body></html>'''
    hp = os.path.join(R, "previews", "cutscenes-ch1.html")
    open(hp, "w").write(html)
    subprocess.run(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=1040,560",
                    "--screenshot=" + os.path.join(R, "previews", "cutscenes-ch1.png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    print("ok")


if __name__ == "__main__":
    main()
