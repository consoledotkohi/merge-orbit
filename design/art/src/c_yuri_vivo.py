import os, subprocess
from art_lib import R, lin, rad, star5_pts, sparkle, hexmix

CH = os.path.join(R, "characters")
GOLD_H = [(0, "#FFE3A3"), (.35, "#FFF3D6"), (.7, "#F0B45C"), (1, "#B9772F")]

def common(p):
    return (f'<filter id="{p}blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>'
            f'<filter id="{p}soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.4"/></filter>'
            f'<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.2"/></filter>')

def ground(p, cx, cy, w):
    return (f'<ellipse cx="{cx}" cy="{cy}" rx="{w*.5}" ry="{w*.09:.1f}" fill="#04061A" opacity=".45" filter="url(#{p}blur)"/>'
            f'<ellipse cx="{cx}" cy="{cy-1}" rx="{w*.32:.1f}" ry="{w*.045:.1f}" fill="#04061A" opacity=".5"/>')

def glyph(x, y, s, col="#F0B45C", op=1):
    # fusion-core motif: ring + core dot + tilted orbit
    return (f'<g opacity="{op}"><circle cx="{x}" cy="{y}" r="{3*s:.1f}" fill="none" stroke="{col}" stroke-width="{.9*s:.1f}"/>'
            f'<circle cx="{x}" cy="{y}" r="{1.1*s:.1f}" fill="{col}"/>'
            f'<ellipse cx="{x}" cy="{y}" rx="{5.4*s:.1f}" ry="{1.6*s:.1f}" fill="none" stroke="{col}" stroke-width="{.7*s:.1f}" transform="rotate(-22 {x} {y})"/></g>')

# ---------------- YURI ----------------
HAIR = [(0, "#B9846C"), (.5, "#8B5E4A"), (1, "#5E3B2E")]
SKIN_STOPS = [(0, "#FFF3EA"), (.6, "#FFDCC8"), (1, "#F0B39C")]

def yuri_defs(p):
    return (rad(p, "skin", SKIN_STOPS, cx=".4", cy=".35", r=".75") +
            lin(p, "hair", HAIR, horiz=False) +
            lin(p, "hairS", [(0, "#A97660"), (1, "#6E4636")]) +
            rad(p, "lens", [(0, "#FFFFFF"), (.45, "#BFEAFF"), (1, "#4F9BD8")], cx=".35", cy=".3", r=".8") +
            lin(p, "rim", [(0, "#F2F5FF"), (.5, "#B9C3E8"), (1, "#6E79AA")], horiz=False) +
            rad(p, "iris", [(0, "#6E5068"), (.7, "#3A2833"), (1, "#2A1E26")], cx=".5", cy=".35", r=".8") +
            lin(p, "suit", [(0, "#FFC9B6"), (.4, "#FFA48A"), (1, "#D9725C")]) +
            lin(p, "suitD", [(0, "#F08E76"), (1, "#C4604C")]) +
            lin(p, "scarf", [(0, "#B39CFF"), (.5, "#8A6CFF"), (1, "#5E44C2")], horiz=False) +
            lin(p, "belt", [(0, "#A9765F"), (1, "#5E3B2E")], horiz=False) +
            lin(p, "gold", GOLD_H) +
            lin(p, "metal", [(0, "#8E99C9"), (.3, "#F2F5FF"), (1, "#5F6A9B")]) +
            lin(p, "boot", [(0, "#8A7FB0"), (1, "#4A4068")], horiz=False))

def eye_open(p, x, y, rx=10, ry=12, look=(0, 0), sparkle_eye=False, watery=False):
    # simple round dark eyes: scaled from the old size args
    rx, ry = rx * .62, ry * .7
    lx, ly = look
    s = f'<ellipse cx="{x}" cy="{y}" rx="{rx:.1f}" ry="{ry:.1f}" fill="url(#{p}iris)"/>'
    s += f'<ellipse cx="{x+lx*.5:.1f}" cy="{y+ry*.5+ly*.5:.1f}" rx="{rx*.55:.1f}" ry="{ry*.25:.1f}" fill="#8A6A7E" opacity=".45"/>'
    if sparkle_eye:
        s += f'<polygon points="{star5_pts(x-rx*.15+lx*.4, y-ry*.2+ly*.4, rx*.7, rx*.3)}" fill="#fff"/>'
    else:
        s += f'<circle cx="{x-rx*.28+lx*.4:.1f}" cy="{y-ry*.32+ly*.4:.1f}" r="{rx*.42:.1f}" fill="#fff"/>'
        s += f'<circle cx="{x+rx*.35+lx*.4:.1f}" cy="{y+ry*.28+ly*.4:.1f}" r="{rx*.18:.1f}" fill="#fff" opacity=".9"/>'
    if watery:
        s += f'<path d="M{x-rx:.1f},{y+ry*.2:.1f} Q{x},{y+ry*1.3:.1f} {x+rx:.1f},{y+ry*.2:.1f}" fill="#9FDCFF" opacity=".75"/>'
    return s

def yuri_head(p, cx, cy, expr="smile", s=1.0):
    g = f'<g transform="translate({cx} {cy}) scale({s})">'
    g += '<circle cx="0" cy="-4" r="56" fill="#8FD3FF" opacity=".08"/>'
    # hair back: rounded bob
    g += f'<path d="M-46,-4 C-50,-50 50,-50 46,-4 C48,14 46,28 38,35 Q31,38 28,30 L-28,30 Q-31,38 -38,35 C-46,28 -48,14 -46,-4Z" fill="url(#{p}hairS)"/>'
    # face: mandu shape, narrows softly to a small chin
    g += f'<circle cx="-39" cy="8" r="6.4" fill="url(#{p}skin)"/><circle cx="39" cy="8" r="6.4" fill="#F2BBA2"/>'
    g += f'<path d="M-40,2 C-40,-28 40,-28 40,2 C40,24 22,40 0,40 C-22,40 -40,24 -40,2Z" fill="url(#{p}skin)"/>'
    g += '<path d="M26,32 Q37,22 39,6" stroke="#EDB29A" stroke-width="2" fill="none" opacity=".45" stroke-linecap="round"/>'
    # soft blush + tiny oil dot
    bl = .6 if expr in ("fluster", "moved") else .45
    g += f'<ellipse cx="-24" cy="20" rx="7.5" ry="4.2" fill="#FF9FB4" opacity="{bl}" filter="url(#{p}soft)"/><ellipse cx="24" cy="20" rx="7.5" ry="4.2" fill="#FF9FB4" opacity="{bl}" filter="url(#{p}soft)"/>'
    g += '<circle cx="29" cy="25" r="1.3" fill="#7A6A7A" opacity=".4"/>'
    L, Rx, ey = -19, 19, 9
    def brow(a1, a2, y=-7):
        return (f'<path d="M{L-5},{y+a1} Q{L},{y-1.6} {L+5},{y-a1}" stroke="#8B5E4A" stroke-width="1.7" fill="none" stroke-linecap="round"/>'
                f'<path d="M{Rx-5},{y-a2} Q{Rx},{y-1.6} {Rx+5},{y+a2}" stroke="#8B5E4A" stroke-width="1.7" fill="none" stroke-linecap="round"/>')
    D = "#3A2833"
    def dash(x, y, w=7, tilt=0, wob=False):
        if wob:
            return f'<path d="M{x-w},{y} q{w/3:.1f},-2.4 {w*2/3:.1f},0 t{w*2/3:.1f},0 t{w*2/3:.1f},0" stroke="{D}" stroke-width="2.8" fill="none" stroke-linecap="round"/>'
        return f'<path d="M{x-w},{y+tilt} Q{x},{y-.6} {x+w},{y-tilt}" stroke="{D}" stroke-width="3.2" fill="none" stroke-linecap="round"/>'
    def ss(y=26, w=5, sw=2.3, col="#7A4A40", **_):
        # plain straight mouth
        return f'<path d="M{-w},{y} L{w},{y}" stroke="{col}" stroke-width="{sw}" stroke-linecap="round"/>'
    def arc(x, y, w=7.5, h=5.5, sw=3):
        # smiling squint eye (∩)
        return f'<path d="M{x-w},{y+h*.4:.1f} Q{x},{y-h:.1f} {x+w},{y+h*.4:.1f}" stroke="{D}" stroke-width="{sw}" fill="none" stroke-linecap="round"/>'
    STYLE = globals().get("FACE_STYLE", "C")
    # one fixed face (flat squint eyes + short straight mouth); emotions are overlays only
    if expr == "heart":
        for hx in (L, Rx):
            g += (f'<path d="M{hx},{ey+5} C{hx-9},{ey-1} {hx-6},{ey-8} {hx},{ey-3.5} C{hx+6},{ey-8} {hx+9},{ey-1} {hx},{ey+5}Z" fill="#FF6F9C"/>'
                  f'<ellipse cx="{hx-3}" cy="{ey-2.6}" rx="1.8" ry="1.2" fill="#fff" opacity=".85"/>')
    elif expr == "surprise":
        g += f'<ellipse cx="{L}" cy="{ey}" rx="3.6" ry="4.6" fill="{D}"/><ellipse cx="{Rx}" cy="{ey}" rx="3.6" ry="4.6" fill="{D}"/>'
        g += f'<circle cx="{L-1.1}" cy="{ey-1.6}" r="1.3" fill="#fff"/><circle cx="{Rx-1.1}" cy="{ey-1.6}" r="1.3" fill="#fff"/>'
    elif expr == "fluster":
        g += dash(L, ey, wob=True) + dash(Rx, ey, wob=True)
    else:
        g += dash(L, ey, w=8) + dash(Rx, ey, w=8)
    g += brow(.4, .4, -9) if expr == "surprise" else brow(.6, .6, -6)
    if expr == "surprise":
        g += '<ellipse cx="0" cy="27.5" rx="2.8" ry="3.4" fill="#9A4F5C"/>'
        g += '<path d="M40,-32 L44,-39 M47,-26 L54,-29 M-40,-32 L-44,-39" stroke="#fff" stroke-width="2.2" stroke-linecap="round"/>'
    elif expr == "fluster":
        g += '<path d="M-6,27 q1.5,-2.6 3,0 t3,0 t3,0 t3,0" stroke="#7A4A40" stroke-width="2" fill="none" stroke-linecap="round"/>'
        g += '<path d="M40,-14 C43,-7 46,-4 46,0 C46,4 43,6 40,6 C37,6 34,4 34,0 C34,-4 37,-7 40,-14Z" fill="#BFEAFF"/><ellipse cx="38" cy="-.5" rx="1.6" ry="2.6" fill="#fff"/>'
    else:
        g += '<path d="M0,27 L7,26.4" stroke="#7A4A40" stroke-width="2.4" stroke-linecap="round"/>'
    if expr == "tears":
        g += f'<path d="M{L-2},{ey+3} C{L-3},{ey+10} {L-1},{ey+16} {L-3},{ey+23}" stroke="#9FDCFF" stroke-width="3.6" fill="none" stroke-linecap="round" opacity=".9"/>'
        g += f'<path d="M{Rx+2},{ey+3} C{Rx+3},{ey+10} {Rx+1},{ey+16} {Rx+3},{ey+23}" stroke="#9FDCFF" stroke-width="3.6" fill="none" stroke-linecap="round" opacity=".9"/>'
    elif expr == "sweat":
        g += '<path d="M40,-14 C43,-7 46,-4 46,0 C46,4 43,6 40,6 C37,6 34,4 34,0 C34,-4 37,-7 40,-14Z" fill="#BFEAFF"/><ellipse cx="38" cy="-.5" rx="1.6" ry="2.6" fill="#fff"/>'
    elif expr == "heart":
        g += '<path d="M44,-30 c-3,-4 -9,-1 -6,4 l6,5 6,-5 c3,-5 -3,-8 -6,-4Z" fill="#FF9AD5"/>'
    elif expr == "think":
        g += '<circle cx="-46" cy="-30" r="3" fill="#E8EBFF"/><circle cx="-54" cy="-40" r="4.4" fill="#E8EBFF"/><circle cx="-64" cy="-52" r="6" fill="#E8EBFF"/>'
    elif expr == "sleepy":
        g += '<circle cx="12" cy="21" r="4.6" fill="#DDF4FF" opacity=".75"/><circle cx="10.6" cy="19.6" r="1.3" fill="#fff"/>'
        g += '<text x="42" y="-28" font-family="system-ui,sans-serif" font-weight="800" font-size="15" fill="#C9D1F2">Z</text><text x="54" y="-42" font-family="system-ui,sans-serif" font-weight="800" font-size="10" fill="#C9D1F2" opacity=".8">z</text>'
    # side locks framing the cheeks (bob, ends curl inward)
    g += f'<path d="M-44,-10 C-49,8 -46,26 -35,35 C-33,30 -36,22 -36,14 C-36,6 -34,0 -31,-4Z" fill="url(#{p}hair)"/>'
    g += f'<path d="M44,-10 C49,8 46,26 35,35 C33,30 36,22 36,14 C36,6 34,0 31,-4Z" fill="url(#{p}hair)"/>'
    # side-swept bangs: big swoop to the left from a part on the right, short fringe to the right
    g += (f'<path d="M14,-48 C-8,-48 -36,-38 -43,-6 C-38,-12 -33,-14 -29,-12 C-26,-20 -20,-25 -12,-26 '
          f'C-8,-20 -2,-17 4,-18 C8,-24 11,-30 14,-34Z" fill="url(#{p}hair)"/>')
    g += f'<path d="M14,-48 C31,-46 45,-32 44,-8 C40,-14 36,-16 32,-14 C30,-24 24,-30 17,-31Z" fill="url(#{p}hair)"/>'
    g += '<path d="M-20,-34 C-12,-40 2,-42 10,-41" stroke="#6E4636" stroke-width="1.4" fill="none" opacity=".35" stroke-linecap="round"/>'
    # small ahoge
    g += '<path d="M10,-47 C9,-58 18,-62 22,-57 C17,-58 14,-54 15,-47Z" fill="#8B5E4A"/>'
    # one soft highlight band
    g += '<path d="M-28,-31 Q-12,-42 8,-42" stroke="#DDB49C" stroke-width="3.4" fill="none" stroke-linecap="round" opacity=".75"/>'
    g += '<path d="M22,-40 Q32,-34 36,-26" stroke="#DDB49C" stroke-width="3" fill="none" stroke-linecap="round" opacity=".6"/>'
    # astronaut bubble helmet (front glass) + collar ring
    g += '<circle cx="0" cy="-4" r="57" fill="#DDF4FF" opacity=".10"/>'
    g += '<circle cx="0" cy="-4" r="57" fill="none" stroke="#8FD3FF" stroke-width="4" opacity=".35"/>'
    g += '<circle cx="0" cy="-4" r="56" fill="none" stroke="#F2FAFF" stroke-width="2" opacity=".85"/>'
    g += '<path d="M-44,-30 A50,50 0 0 1 -14,-56" stroke="#fff" stroke-width="5" fill="none" stroke-linecap="round" opacity=".7"/>'
    g += '<path d="M-50,-8 A50,50 0 0 1 -47,-22" stroke="#fff" stroke-width="3" fill="none" stroke-linecap="round" opacity=".55"/>'
    g += '<path d="M46,14 A50,50 0 0 1 24,42" stroke="#8FD3FF" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".6"/>'
    g += '<rect x="-1.4" y="-72" width="2.8" height="12" rx="1.4" fill="#B9C3E8"/><circle cx="0" cy="-73" r="3.6" fill="#FF9AD5"/><circle cx="-1.1" cy="-74.2" r="1.1" fill="#fff"/>'
    g += f'<ellipse cx="0" cy="53" rx="36" ry="10" fill="#6E79AA"/><ellipse cx="0" cy="50" rx="36" ry="10" fill="url(#{p}rim)"/>'
    g += '<path d="M-34,52 Q0,64 34,52" stroke="#8FD3FF" stroke-width="3" fill="none"/>'
    g += '<path d="M-28,45 Q-14,42 0,42" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round" opacity=".8"/>'
    g += '<circle cx="22" cy="54" r="2.2" fill="#F0B45C"/>'
    return g + '</g>'

def yuri_full(p):
    s = f'<defs>{yuri_defs(p)}{common(p)}</defs>'
    s += ground(p, 100, 246, 96)
    # scarf tail behind
    s += f'<path d="M112,126 C132,132 142,150 156,160 C150,166 144,164 140,162 C130,152 120,144 106,140Z" fill="url(#{p}scarf)"/>'
    s += glyph(147, 157, 2.0)
    s += '<path d="M150,163 l3,6 M144,163 l1,6 M156,160 l5,4" stroke="#F0B45C" stroke-width="1.6" stroke-linecap="round"/>'
    # legs + boots
    s += f'<rect x="80" y="198" width="17" height="30" rx="5" fill="url(#{p}suitD)"/><rect x="103" y="198" width="17" height="30" rx="5" fill="url(#{p}suitD)"/>'
    s += '<rect x="80" y="220" width="17" height="5" rx="2" fill="#FFC9B6"/><rect x="103" y="220" width="17" height="5" rx="2" fill="#F5B09C"/>'
    s += f'<path d="M77,228 Q77,222 86,222 L94,222 Q99,222 99,230 L99,236 Q99,242 92,242 L76,242 Q72,242 72,238 Q72,232 77,228Z" fill="url(#{p}boot)"/>'
    s += f'<path d="M123,228 Q123,222 114,222 L106,222 Q101,222 101,230 L101,236 Q101,242 108,242 L124,242 Q128,242 128,238 Q128,232 123,228Z" fill="url(#{p}boot)"/>'
    s += '<path d="M76,229 Q80,225 88,225" stroke="#B9AEDD" stroke-width="2" fill="none" stroke-linecap="round"/>'
    # torso
    s += f'<path d="M70,128 Q64,170 72,206 L128,206 Q136,170 130,128 Q100,118 70,128Z" fill="url(#{p}suit)"/>'
    s += '<path d="M100,138 L100,184" stroke="#C4604C" stroke-width="1.6" opacity=".7"/>'
    s += '<rect x="106" y="146" width="15" height="13" rx="3" fill="#FFB9A4"/><path d="M106,150 L121,150" stroke="#D9725C" stroke-width="1.2"/><circle cx="113.5" cy="148" r="1" fill="#F0B45C"/>'
    s += '<path d="M76,136 Q72,164 77,196" stroke="#fff" stroke-width="3" fill="none" opacity=".5" stroke-linecap="round"/>'
    s += '<path d="M76,204 L124,204 L126,208 L74,208Z" fill="#C4604C" opacity=".6"/>'
    # tool belt
    s += f'<path d="M70,184 Q100,192 130,184 L131,195 Q100,203 69,195Z" fill="url(#{p}belt)"/>'
    s += f'<rect x="94" y="187" width="12" height="10" rx="2" fill="url(#{p}gold)"/><rect x="97" y="190" width="6" height="4" rx="1" fill="#8B5E4A"/>'
    s += '<rect x="74" y="189" width="13" height="14" rx="3" fill="#A9765F"/><rect x="74" y="189" width="13" height="4" rx="2" fill="#C99A82"/>'
    s += '<rect x="114" y="190" width="11" height="13" rx="3" fill="#8B5E4A"/><rect x="114" y="190" width="11" height="4" rx="2" fill="#A9765F"/>'
    s += f'<g transform="rotate(14 128 200)"><rect x="126" y="194" width="4" height="20" rx="2" fill="url(#{p}metal)"/><path d="M128,213 m-5,0 a5,5 0 1 0 10,0 l-3,0 0,3 -4,0 0,-3Z" fill="#B9C3E8"/></g>'
    # left arm (down)
    s += f'<path d="M74,130 Q60,140 60,168 L76,170 Q76,150 82,140Z" fill="url(#{p}suit)"/>'
    s += '<rect x="57" y="164" width="21" height="8" rx="4" fill="#FFC9B6"/>'
    s += f'<path d="M60,172 L74,172 L73,186 L61,186Z" fill="url(#{p}skin)"/><circle cx="67" cy="190" r="8" fill="url(#{p}skin)"/>'
    # right arm (waving)
    s += '<g transform="translate(10 16)">'
    s += f'<path d="M124,130 Q142,126 150,110 L138,102 Q132,116 118,122Z" fill="url(#{p}suitD)"/>'
    s += '<rect x="134" y="100" width="20" height="8" rx="4" fill="#FFB9A4" transform="rotate(32 144 104)"/>'
    s += f'<path d="M140,100 L150,104 L158,90 L150,86Z" fill="url(#{p}skin)"/><circle cx="156" cy="84" r="9" fill="url(#{p}skin)"/>'
    s += '<path d="M150,76 q2,-5 5,-1 M156,75 q3,-5 6,0 M161,78 q4,-3 5,2" stroke="#F0B39C" stroke-width="3.2" fill="none" stroke-linecap="round"/>'
    s += '<path d="M168,74 Q174,80 172,88 M172,68 Q182,78 178,92" stroke="#fff" stroke-width="1.8" fill="none" stroke-linecap="round" opacity=".55"/></g>'
    # neck + scarf wrap
    s += '<rect x="92" y="114" width="16" height="12" fill="#F0B39C"/>'
    s += f'<path d="M72,128 Q100,112 128,128 Q130,136 126,140 Q100,128 74,140 Q70,136 72,128Z" fill="url(#{p}scarf)"/>'
    s += f'<path d="M108,132 Q118,136 120,152 Q114,156 108,152 Q110,142 104,136Z" fill="url(#{p}scarf)"/>'
    s += glyph(113.5, 146, 1.5)
    s += '<path d="M76,128 Q100,116 124,128" stroke="#D9CCFF" stroke-width="1.6" fill="none" opacity=".8"/>'
    s += yuri_head(p, 100, 74, "smile")
    return s

# ---------------- VIVO ----------------
PIX = {
 "joy": ["..............", "..............", "...#......#...", "..#.#....#.#..", ".#...#..#...#.", "..............", "....#....#....", ".....####.....", "..............", ".............."],
 "grumpy": ["..............", "..............", "..............", ".####....####.", "..............", "..............", "..............", ".....####.....", "..............", ".............."],
 "surprise": ["..............", "..###....###..", ".#...#..#...#.", ".#...#..#...#.", ".#...#..#...#.", "..###....###..", "..............", "......##......", ".....#..#.....", "......##......"],
 "fluster": ["..............", ".#..........#.", "..#........#..", "...#......#...", "..#........#..", ".#..........#.", "..............", "...#.#..#.#...", "....#.##.#....", ".............."],
 "silence": ["..............", "..............", "..............", "..............", "..##..##..##..", "..##..##..##..", "..............", "..............", "..............", ".............."],
 "love": ["..............", "...##....##...", "..####..####..", "..##########..", "..##########..", "...########...", "....######....", ".....####.....", "......##......", ".............."],
}

def vivo(p, cx, cy, expr, s=1.0):
    # cx,cy = body center; floats above ground
    d = (lin(p, "body", [(0, "#E6FBF5"), (.35, "#9FE3D0"), (.8, "#6BB8A6"), (1, "#4E9484")]) +
         rad(p, "dome", [(0, "#F2FFFB"), (.6, "#A9E8D8"), (1, "#6BB8A6")], cx=".4", cy=".3", r=".8") +
         lin(p, "metal", [(0, "#8E99C9"), (.3, "#F2F5FF"), (1, "#5F6A9B")]) +
         lin(p, "metalV", [(0, "#F2F5FF"), (1, "#6E79AA")], horiz=False) +
         lin(p, "flame", [(0, "#FFFFFF"), (.4, "#8FD3FF"), (1, "#8FD3FF00")], horiz=False) +
         lin(p, "gold", GOLD_H))
    g = f'<defs>{d}</defs><g transform="translate({cx} {cy}) scale({s})">'
    # thruster + flame
    g += '<path d="M-12,40 L12,40 L9,50 L-9,50Z" fill="url(#' + p + 'metal)"/>'
    g += '<ellipse cx="0" cy="50" rx="9" ry="2.6" fill="#2A2F5E"/>'
    g += f'<path d="M-8,51 Q0,74 8,51Z" fill="url(#{p}flame)" filter="url(#{p}soft)"/>'
    # claw arm (left)
    g += '<path d="M-38,4 Q-52,8 -56,22" stroke="#5F6A9B" stroke-width="7" fill="none" stroke-linecap="round"/>'
    g += f'<path d="M-38,4 Q-52,8 -56,22" stroke="url(#{p}metal)" stroke-width="5" fill="none" stroke-linecap="round"/>'
    g += '<circle cx="-38" cy="4" r="5" fill="#B9C3E8"/>'
    g += '<path d="M-56,22 Q-66,26 -64,36 L-60,34 Q-60,28 -54,26Z" fill="#B9C3E8"/><path d="M-56,22 Q-50,30 -54,38 L-50,38 Q-46,30 -52,22Z" fill="#8E99C9"/>'
    # multitool arm (right): wrench up, broom down
    g += '<path d="M38,4 Q52,8 56,18" stroke="#5F6A9B" stroke-width="7" fill="none" stroke-linecap="round"/>'
    g += f'<path d="M38,4 Q52,8 56,18" stroke="url(#{p}metal)" stroke-width="5" fill="none" stroke-linecap="round"/>'
    g += '<circle cx="38" cy="4" r="5" fill="#B9C3E8"/><circle cx="56" cy="18" r="4.4" fill="#F0B45C"/>'
    g += '<rect x="54.5" y="0" width="3.4" height="18" rx="1.7" fill="#C9D1F2" transform="rotate(18 56 18)"/>'
    g += '<path d="M59,-2 m-6,0 a6,6 0 1 1 9,5 l-2,-3 -3,1Z" fill="#B9C3E8" transform="rotate(18 56 18)"/>'
    g += '<rect x="55" y="18" width="3" height="16" rx="1.5" fill="#A9765F" transform="rotate(-14 56 18)"/>'
    g += '<path d="M54,32 L68,32 L72,46 L50,46Z" fill="#F7D488" transform="rotate(-14 56 18)"/>'
    g += '<path d="M55,36 L53,46 M60,36 L60,46 M65,36 L67,46" stroke="#C9A050" stroke-width="1.2" transform="rotate(-14 56 18)"/>'
    # body can
    g += f'<path d="M-38,-22 L-38,30 Q-38,44 0,44 Q38,44 38,30 L38,-22Z" fill="url(#{p}body)"/>'
    g += f'<ellipse cx="0" cy="-22" rx="38" ry="12" fill="url(#{p}dome)"/>'
    g += f'<path d="M-30,-26 Q-30,-46 0,-46 Q30,-46 30,-26 Q0,-16 -30,-26Z" fill="url(#{p}dome)"/>'
    g += '<path d="M-22,-34 Q-14,-42 0,-42" stroke="#fff" stroke-width="3" fill="none" stroke-linecap="round" opacity=".9"/>'
    # antenna
    g += '<rect x="9" y="-60" width="2.6" height="16" rx="1.3" fill="#8E99C9"/><circle cx="10.3" cy="-61" r="4" fill="#FF9AD5"/><circle cx="9" cy="-62.4" r="1.3" fill="#fff"/>'
    # bands + rivets
    g += '<path d="M-38,30 Q0,40 38,30" stroke="#4E9484" stroke-width="2" fill="none" opacity=".6"/>'
    g += ''.join(f'<circle cx="{x}" cy="{y}" r="1.4" fill="#E6FBF5"/>' for x, y in ((-32, 22), (-20, 26), (20, 26), (32, 22)))
    # rust
    g += '<path d="M24,30 q6,-4 10,2 q2,6 -4,8 q-8,2 -6,-10Z" fill="#C98A5A" opacity=".75"/><circle cx="-30" cy="-6" r="2.4" fill="#C98A5A" opacity=".65"/><path d="M-34,34 q4,-3 7,1 q-2,4 -7,-1Z" fill="#C98A5A" opacity=".6"/>'
    # star sticker
    g += f'<polygon points="{star5_pts(-22, 30, 7.4, 3.6, -100)}" fill="#fff" stroke="#fff" stroke-width="2" stroke-linejoin="round"/>'
    g += f'<polygon points="{star5_pts(-22, 30, 5.6, 2.6, -100)}" fill="url(#{p}gold)"/>'
    # rim light
    g += '<path d="M36,-14 L36,30 Q34,40 20,42" stroke="#8FD3FF" stroke-width="1.6" fill="none" opacity=".5" stroke-linecap="round"/>'
    g += '<path d="M-33,-16 L-33,28" stroke="#fff" stroke-width="3" stroke-linecap="round" opacity=".55"/>'
    # screen
    g += '<rect x="-30" y="-18" width="60" height="42" rx="10" fill="#C9D1F2"/>'
    g += '<rect x="-27" y="-15" width="54" height="36" rx="8" fill="#141833"/>'
    cell = 3.4
    ox, oy = -7 * cell, -15 + 1.0
    pix = "".join(f'<rect x="{ox+c*cell:.1f}" y="{oy+r*cell:.1f}" width="{cell-.5:.1f}" height="{cell-.5:.1f}" fill="#8FD3FF"/>'
                  for r, row in enumerate(PIX[expr]) for c, ch in enumerate(row) if ch == "#")
    g += f'<g filter="url(#{p}glow)" opacity=".8">{pix}</g>{pix}'
    if expr == "grumpy":
        g += '<rect x="-21" y="11" width="5" height="2.6" fill="#FF9AD5" opacity=".8"/><rect x="16" y="11" width="5" height="2.6" fill="#FF9AD5" opacity=".8"/>'
    if expr == "love":
        g += '<rect x="-21" y="9" width="5" height="2.6" fill="#FF9AD5"/><rect x="16" y="9" width="5" height="2.6" fill="#FF9AD5"/>'
    if expr == "fluster":
        g += '<path d="M40,-30 C43,-24 46,-21 46,-17 C46,-13 43,-12 40,-12 C37,-12 34,-13 34,-17 C34,-21 37,-24 40,-30Z" fill="#BFEAFF"/>'
    if expr == "surprise":
        g += '<path d="M34,-40 L38,-48 M42,-34 L50,-38 M-34,-40 L-38,-48" stroke="#fff" stroke-width="2.2" stroke-linecap="round"/>'
    g += '<path d="M-24,-12 L-12,-12 L-24,6Z" fill="#fff" opacity=".12"/>'
    return g + '</g>'

# ---------------- output ----------------
def svgdoc(vb, body, w, h):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}" width="{w}" height="{h}">\n{body}\n</svg>\n'

def save(path, vb, body, w, h):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w").write(svgdoc(vb, body, w, h))

YURI_EX = [("smile", "기본"), ("tears", "눈물"), ("sweat", "땀"), ("heart", "하트 눈"), ("surprise", "놀람"), ("fluster", "당황"), ("think", "생각 중"), ("sleepy", "졸림")]
VIVO_EX = [("joy", "^_^ 기쁨"), ("grumpy", "-_- 투덜"), ("surprise", "O_O 놀람"), ("fluster", ">_< 당황"), ("silence", "… 침묵"), ("love", "♥")]

save(os.path.join(CH, "yuri", "yuri-full.svg"), "0 0 200 260", yuri_full("yf_"), 400, 520)
yface = {}
for k, n in YURI_EX:
    p = f"y{k[:3]}_"
    body = f'<defs>{yuri_defs(p)}{common(p)}</defs>' + f'<path d="M50,160 Q48,140 70,134 Q100,124 130,134 Q152,140 150,160Z" fill="url(#{p}suit)"/>' \
           + f'<path d="M66,138 Q100,122 134,138 Q136,146 132,150 Q100,138 68,150 Q64,146 66,138Z" fill="url(#{p}scarf)"/>' \
           + yuri_head(p, 100, 84, k, 1.0)
    yface[k] = body
    save(os.path.join(CH, "yuri", f"yuri-face-{k}.svg"), "0 0 200 160", body, 400, 320)

VS = 0.96  # vivo scale vs yuri (dome top at yuri shoulder height)
vfull = f'<defs>{common("vf_")}</defs>' + ground("vf_", 100, 246, 70 * VS) + vivo("vf_", 100, 174, "grumpy", VS)
save(os.path.join(CH, "vivo", "vivo-full.svg"), "0 0 200 260", vfull, 400, 520)
vface = {}
for k, n in VIVO_EX:
    p = f"v{k[:3]}_"
    body = f'<defs>{common(p)}</defs>' + vivo(p, 100, 92, k, VS * 1.12)
    vface[k] = body
    save(os.path.join(CH, "vivo", f"vivo-face-{k}.svg"), "0 0 200 170", body, 400, 340)

# lineup: vivo top at yuri waist (belt ~ y190; yuri ground 246)
line = f'<defs>{common("lu_")}</defs>' + yuri_full("lu_") + f'<g transform="translate(150 0)">' + ground("lv_", 100, 246, 70 * VS) + vivo("lv_", 100, 174, "joy", VS) + '</g>'

def tile(vb, body, label, w):
    return f'<div class="t" style="width:{w}px"><svg viewBox="{vb}">{body}</svg><div class="n">{label}</div></div>'

html = f'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>Merge Orbit 유리와 비보</title><style>
body{{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}}
h3{{font-size:15px;margin:8px 0}}
.row{{display:flex;flex-wrap:wrap;gap:10px;align-items:flex-end;background:#141833;border-radius:16px;padding:12px;max-width:1000px}}
.t{{background:linear-gradient(160deg,#2A3260,#232A52 45%,#1C2246);border-radius:14px;padding:4px 4px 8px;text-align:center}}
.t svg{{width:100%;height:auto;display:block}}.n{{font-size:12px;color:#CFD6FF}}
</style></head><body>
<h3>유리 · 비보 (입체 v2)</h3>
<div class="row">{tile("0 0 200 260", yuri_full("pyf_"), "유리 전신", 220)}{tile("0 0 200 260", f'<defs>{common("pvf_")}</defs>' + ground("pvf_", 100, 246, 70 * VS) + vivo("pvf_", 100, 174, "grumpy", VS), "비보 전신", 220)}{tile("0 0 350 260", line, "크기 비교 (비보 = 유리 어깨 높이)", 300)}</div>
<h3>유리 표정 7종</h3>
<div class="row">{"".join(tile("0 0 200 160", yface[k].replace(f'y{k[:3]}_', f'q{k[:3]}_'), n, 132) for k, n in YURI_EX)}</div>
<h3>비보 표정 6종</h3>
<div class="row">{"".join(tile("0 0 200 170", vface[k].replace(f'v{k[:3]}_', f'w{k[:3]}_'), n, 150) for k, n in VIVO_EX)}</div>
</body></html>'''
hp = os.path.join(R, "previews", "characters-yuri-vivo.html")
open(hp, "w").write(html)
subprocess.run(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=1040,900",
                "--screenshot=" + os.path.join(R, "previews", "characters-yuri-vivo.png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
print("ok")
