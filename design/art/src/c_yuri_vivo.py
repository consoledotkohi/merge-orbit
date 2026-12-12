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
            rad(p, "iris", [(0, "#8A6CC0"), (.6, "#4A3768"), (1, "#2A1F3E")], cx=".5", cy=".75", r=".8") +
            lin(p, "suit", [(0, "#FFC9B6"), (.4, "#FFA48A"), (1, "#D9725C")]) +
            lin(p, "suitD", [(0, "#F08E76"), (1, "#C4604C")]) +
            lin(p, "scarf", [(0, "#B39CFF"), (.5, "#8A6CFF"), (1, "#5E44C2")], horiz=False) +
            lin(p, "belt", [(0, "#A9765F"), (1, "#5E3B2E")], horiz=False) +
            lin(p, "gold", GOLD_H) +
            lin(p, "metal", [(0, "#8E99C9"), (.3, "#F2F5FF"), (1, "#5F6A9B")]) +
            lin(p, "boot", [(0, "#8A7FB0"), (1, "#4A4068")], horiz=False))

def eye_open(p, x, y, rx=8.5, ry=11, look=(0, 0), sparkle_eye=False, watery=False):
    lx, ly = look
    s = f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="url(#{p}iris)"/>'
    s += f'<ellipse cx="{x+lx}" cy="{y+ry*.35+ly:.1f}" rx="{rx*.55:.1f}" ry="{ry*.35:.1f}" fill="#B49AE6" opacity=".55"/>'
    if sparkle_eye:
        s += f'<polygon points="{star5_pts(x-rx*.25+lx, y-ry*.3+ly, rx*.62, rx*.26)}" fill="#fff"/>'
    else:
        s += f'<circle cx="{x-rx*.3+lx:.1f}" cy="{y-ry*.35+ly:.1f}" r="{rx*.42:.1f}" fill="#fff"/>'
    s += f'<circle cx="{x+rx*.38+lx:.1f}" cy="{y+ry*.25+ly:.1f}" r="{rx*.18:.1f}" fill="#fff" opacity=".9"/>'
    if watery:
        s += f'<path d="M{x-rx},{y+ry*.3:.1f} Q{x},{y+ry*1.25:.1f} {x+rx},{y+ry*.3:.1f}" fill="#8FD3FF" opacity=".75"/>'
        s += f'<circle cx="{x+rx*.1:.1f}" cy="{y-ry*.05:.1f}" r="{rx*.22:.1f}" fill="#fff"/>'
    s += f'<path d="M{x-rx-1.2},{y-ry*.55:.1f} Q{x},{y-ry-3:.1f} {x+rx+1.2},{y-ry*.55:.1f}" stroke="#3A2A3A" stroke-width="2.4" fill="none" stroke-linecap="round"/>'
    return s

def yuri_head(p, cx, cy, expr="smile", s=1.0):
    g = f'<g transform="translate({cx} {cy}) scale({s})">'
    # hair back
    g += f'<path d="M-50,0 C-54,-50 54,-50 50,0 C51,12 47,22 42,26 L-42,26 C-47,22 -51,12 -50,0Z" fill="url(#{p}hairS)"/>'
    g += '<path d="M44,24 Q58,30 62,20 Q54,22 49,12Z M-44,24 Q-58,30 -62,20 Q-54,22 -49,12Z" fill="#8B5E4A"/>'
    # ears + face
    g += f'<circle cx="-41" cy="10" r="7" fill="url(#{p}skin)"/><circle cx="41" cy="10" r="7" fill="#F2BBA2"/>'
    g += f'<ellipse cx="0" cy="6" rx="42" ry="38" fill="url(#{p}skin)"/>'
    g += '<path d="M30,34 Q40,22 41,6" stroke="#E6A68C" stroke-width="2" fill="none" opacity=".5" stroke-linecap="round"/>'
    # blush + oil smudge
    bl = .8 if expr in ("fluster", "moved") else .45
    g += f'<ellipse cx="-27" cy="20" rx="7" ry="4" fill="#FF8FA8" opacity="{bl}" filter="url(#{p}soft)"/><ellipse cx="27" cy="20" rx="7" ry="4" fill="#FF8FA8" opacity="{bl}" filter="url(#{p}soft)"/>'
    g += '<path d="M18,25 q4,-2.4 8,0.6" stroke="#6E5E70" stroke-width="3" fill="none" stroke-linecap="round" opacity=".5"/><circle cx="30" cy="31.6" r="1.1" fill="#6E5E70" opacity=".4"/>'
    # eyes / brows / mouth by expression
    L, Rx, ey = -17, 17, 10
    brow = lambda d1, d2, y=-8: (f'<path d="M{L-7},{y+d1} L{L+6},{y-d1}" stroke="#7A5040" stroke-width="2.2" stroke-linecap="round"/>'
                                 f'<path d="M{Rx-6},{y-d2} L{Rx+7},{y+d2}" stroke="#7A5040" stroke-width="2.2" stroke-linecap="round"/>')
    if expr == "smile":
        g += eye_open(p, L, ey) + eye_open(p, Rx, ey) + brow(1, 1)
        g += '<path d="M-7,24 Q0,33 7,24 Z" fill="#C2506A"/><path d="M-4,28 Q0,31 4,28" fill="#FF9AA8"/>'
    elif expr == "eager":
        g += eye_open(p, L, ey, sparkle_eye=True) + eye_open(p, Rx, ey, sparkle_eye=True) + brow(-3, -3, -9)
        g += '<path d="M-10,22 Q0,36 10,22 Z" fill="#C2506A"/><path d="M-9,22.4 L9,22.4 L8,25 L-8,25Z" fill="#fff"/><path d="M-5,30 Q0,33 5,30" fill="#FF9AA8"/>'
        g += sparkle(52, -30, 6) + sparkle(-54, -20, 4, .8)
    elif expr == "surprise":
        g += eye_open(p, L, ey, 9.5, 12.5) + eye_open(p, Rx, ey, 9.5, 12.5)
        g += '<path d="M-24,-14 Q-16,-20 -9,-15 M9,-15 Q16,-20 24,-14" stroke="#7A5040" stroke-width="2.2" fill="none" stroke-linecap="round"/>'
        g += '<ellipse cx="0" cy="28" rx="4.5" ry="5.5" fill="#C2506A"/><ellipse cx="0" cy="30" rx="2.6" ry="2.4" fill="#FF9AA8"/>'
        g += '<path d="M44,-34 L48,-42 M52,-28 L60,-32 M-44,-34 L-48,-42" stroke="#fff" stroke-width="2.4" stroke-linecap="round"/>'
    elif expr == "fluster":
        g += eye_open(p, L, ey, 8, 10, look=(1.5, 0)) + eye_open(p, Rx, ey, 8, 10, look=(1.5, 0))
        g += '<path d="M-23,-10 Q-17,-6 -9,-9 M9,-9 Q17,-6 23,-10" stroke="#7A5040" stroke-width="2.2" fill="none" stroke-linecap="round"/>'
        g += '<path d="M-9,27 q3,-3 6,0 t6,0 t6,0" stroke="#A8405C" stroke-width="2.2" fill="none" stroke-linecap="round"/>'
        g += '<path d="M46,-14 C50,-6 54,-2 54,3 C54,8 50,10 46,10 C42,10 38,8 38,3 C38,-2 42,-6 46,-14Z" fill="#BFEAFF"/><ellipse cx="43" cy="2" rx="2" ry="3" fill="#fff"/>'
        g += '<path d="M-36,-2 L-44,-6 M-36,4 L-46,4" stroke="#8FD3FF" stroke-width="2" stroke-linecap="round" opacity=".8"/>'
    elif expr == "moved":
        g += eye_open(p, L, ey, 9.5, 12, watery=True) + eye_open(p, Rx, ey, 9.5, 12, watery=True)
        g += '<path d="M-23,-10 Q-17,-15 -9,-12 M9,-12 Q17,-15 23,-10" stroke="#7A5040" stroke-width="2.2" fill="none" stroke-linecap="round"/>'
        g += '<path d="M-7,26 Q-3,23 0,26 Q3,23 7,26 Q4,31 0,30 Q-4,31 -7,26Z" fill="#C2506A"/>'
        g += '<path d="M-22,18 C-21,23 -20,26 -22,29 C-24,26 -23,23 -22,18Z" fill="#8FD3FF"/><path d="M22,18 C23,23 24,26 22,29 C20,26 21,23 22,18Z" fill="#8FD3FF"/>'
    elif expr == "think":
        g += eye_open(p, L, ey, look=(-2, -2.5)) + eye_open(p, Rx, ey, look=(-2, -2.5))
        g += '<path d="M-23,-9 L-10,-10" stroke="#7A5040" stroke-width="2.2" stroke-linecap="round"/><path d="M10,-14 Q17,-19 24,-13" stroke="#7A5040" stroke-width="2.2" fill="none" stroke-linecap="round"/>'
        g += '<path d="M-2,27 Q4,25 9,27" stroke="#A8405C" stroke-width="2.4" fill="none" stroke-linecap="round"/>'
        g += '<circle cx="-50" cy="-34" r="3" fill="#E8EBFF"/><circle cx="-58" cy="-44" r="4.4" fill="#E8EBFF"/><circle cx="-68" cy="-56" r="6" fill="#E8EBFF"/>'
    elif expr == "sleepy":
        g += f'<path d="M{L-7},{ey} Q{L},{ey+5} {L+7},{ey}" stroke="#3A2A3A" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
        g += f'<path d="M{Rx-7},{ey} Q{Rx},{ey+5} {Rx+7},{ey}" stroke="#3A2A3A" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
        g += brow(0, 0, -6)
        g += '<ellipse cx="2" cy="28" rx="3.4" ry="2.6" fill="#C2506A"/>'
        g += '<circle cx="12" cy="20" r="5" fill="#DDF4FF" opacity=".75"/><circle cx="10.4" cy="18.4" r="1.4" fill="#fff"/>'
        g += '<text x="46" y="-30" font-family="system-ui,sans-serif" font-weight="800" font-size="16" fill="#C9D1F2">Z</text><text x="58" y="-46" font-family="system-ui,sans-serif" font-weight="800" font-size="11" fill="#C9D1F2" opacity=".8">z</text>'
    # bangs + tufts
    g += (f'<path d="M-47,2 C-50,-44 50,-44 47,2 L41,0 L36,-12 L28,-2 L19,-16 L9,-4 L-2,-19 L-12,-5 L-22,-17 L-30,-2 L-37,-13 L-41,0Z" fill="url(#{p}hair)"/>')
    g += '<path d="M-4,-42 Q2,-58 12,-56 Q6,-52 6,-42Z M10,-41 Q22,-52 28,-46 Q20,-46 18,-38Z" fill="#8B5E4A"/>'
    g += '<path d="M-36,-26 Q-26,-40 -6,-41" stroke="#D4A48C" stroke-width="3.6" fill="none" stroke-linecap="round" opacity=".7"/>'
    # goggles
    g += '<path d="M-49,-18 Q0,-36 49,-18" stroke="#4A3A5A" stroke-width="5" fill="none"/>'
    for gx in (-14, 14):
        g += f'<circle cx="{gx}" cy="-27" r="12" fill="url(#{p}rim)"/><circle cx="{gx}" cy="-27" r="8.6" fill="url(#{p}lens)"/>'
        g += f'<path d="M{gx-5},-30 Q{gx-3},-34 {gx+1},-34.5" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round"/>'
    g += '<rect x="-3" y="-30" width="6" height="5" rx="2" fill="#8E99C9"/>'
    return g + '</g>'

def yuri_full(p):
    s = f'<defs>{yuri_defs(p)}{common(p)}</defs>'
    s += ground(p, 100, 246, 96)
    # scarf tail behind
    s += f'<path d="M112,126 C132,132 142,150 156,160 C150,166 144,164 140,162 C130,152 120,144 106,140Z" fill="url(#{p}scarf)"/>'
    s += glyph(146, 158, 1.3)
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
    s += glyph(86, 129, 1.1) + glyph(100, 125, 1.1) + glyph(114, 129, 1.1) + glyph(113, 146, 1)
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

YURI_EX = [("smile", "기본 웃음"), ("eager", "의욕"), ("surprise", "놀람"), ("fluster", "당황"), ("moved", "감동"), ("think", "생각 중"), ("sleepy", "졸림")]
VIVO_EX = [("joy", "^_^ 기쁨"), ("grumpy", "-_- 투덜"), ("surprise", "O_O 놀람"), ("fluster", ">_< 당황"), ("silence", "… 침묵"), ("love", "♥")]

save(os.path.join(CH, "yuri", "yuri-full.svg"), "0 0 200 260", yuri_full("yf_"), 400, 520)
yface = {}
for k, n in YURI_EX:
    p = f"y{k[:3]}_"
    body = f'<defs>{yuri_defs(p)}{common(p)}</defs>' + f'<path d="M50,160 Q48,140 70,134 Q100,124 130,134 Q152,140 150,160Z" fill="url(#{p}suit)"/>' \
           + f'<path d="M66,138 Q100,122 134,138 Q136,146 132,150 Q100,138 68,150 Q64,146 66,138Z" fill="url(#{p}scarf)"/>' + glyph(84, 140, 1.1) + glyph(100, 134, 1.1) + glyph(116, 140, 1.1) \
           + yuri_head(p, 100, 82, k, 1.12)
    yface[k] = body
    save(os.path.join(CH, "yuri", f"yuri-face-{k}.svg"), "0 0 200 160", body, 400, 320)

vfull = f'<defs>{common("vf_")}</defs>' + ground("vf_", 100, 182, 70) + vivo("vf_", 100, 100, "grumpy")
save(os.path.join(CH, "vivo", "vivo-full.svg"), "0 0 200 200", vfull, 400, 400)
vface = {}
for k, n in VIVO_EX:
    p = f"v{k[:3]}_"
    body = f'<defs>{common(p)}</defs>' + vivo(p, 100, 92, k, 1.15)
    vface[k] = body
    save(os.path.join(CH, "vivo", f"vivo-face-{k}.svg"), "0 0 200 170", body, 400, 340)

# lineup: vivo top at yuri waist (belt ~ y190; yuri ground 246)
line = f'<defs>{common("lu_")}</defs>' + yuri_full("lu_") + f'<g transform="translate(150 0)">' + ground("lv_", 100, 246, 46) + vivo("lv_", 100, 210, "joy", .42) + '</g>'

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
<div class="row">{tile("0 0 200 260", yuri_full("pyf_"), "유리 전신", 220)}{tile("0 0 200 200", f'<defs>{common("pvf_")}</defs>' + ground("pvf_", 100, 182, 70) + vivo("pvf_", 100, 100, "grumpy"), "비보 전신", 220)}{tile("0 0 350 260", line, "크기 비교 (비보 = 유리 허리 높이)", 300)}</div>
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
