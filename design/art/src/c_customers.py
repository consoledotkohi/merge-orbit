import math, os, subprocess, sys
from art_lib import R, lin, rad, star5_pts, star3d, sparkle, hexmix, facet_fan, leaf

CH = os.path.join(R, "characters", "customers")
GOLD_H = [(0, "#FFE3A3"), (.35, "#FFF3D6"), (.7, "#F0B45C"), (1, "#B9772F")]
METAL = [(0, "#8E99C9"), (.3, "#F2F5FF"), (1, "#5F6A9B")]
INK = "#2A1E3A"


def common(p):
    return (f'<filter id="{p}blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>'
            f'<filter id="{p}soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.4"/></filter>'
            f'<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="2.4"/></filter>'
            f'<filter id="{p}fog" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="4"/></filter>')


def ground(p, cx, cy, w, op=1):
    return (f'<g opacity="{op}"><ellipse cx="{cx}" cy="{cy}" rx="{w*.5}" ry="{w*.09:.1f}" fill="#04061A" opacity=".45" filter="url(#{p}blur)"/>'
            f'<ellipse cx="{cx}" cy="{cy-1}" rx="{w*.32:.1f}" ry="{w*.045:.1f}" fill="#04061A" opacity=".5"/></g>')


def eye(x, y, r, look=(0, 0), col=INK):
    lx, ly = look
    return (f'<ellipse cx="{x}" cy="{y}" rx="{r*.82:.1f}" ry="{r:.1f}" fill="{col}"/>'
            f'<circle cx="{x-r*.25+lx:.1f}" cy="{y-r*.35+ly:.1f}" r="{r*.38:.1f}" fill="#fff"/>'
            f'<circle cx="{x+r*.32+lx*.6:.1f}" cy="{y+r*.3+ly*.6:.1f}" r="{r*.16:.1f}" fill="#fff" opacity=".9"/>')


def blush(p, x, y, rx=6, ry=3.4, op=.5, col="#FF9FB4"):
    return f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{col}" opacity="{op}" filter="url(#{p}soft)"/>'


def snowflake(cx, cy, r, op=.9, col="#F2FAFF", sw=1.3):
    s = f'<g opacity="{op}" stroke="{col}" stroke-width="{sw}" stroke-linecap="round" fill="none">'
    for i in range(6):
        a = math.radians(i * 60 - 90)
        x2, y2 = cx + r * math.cos(a), cy + r * math.sin(a)
        s += f'<path d="M{cx},{cy} L{x2:.1f},{y2:.1f}"/>'
        bx, by = cx + r * .58 * math.cos(a), cy + r * .58 * math.sin(a)
        for d in (-1, 1):
            b = a + d * math.radians(45)
            s += f'<path d="M{bx:.1f},{by:.1f} L{bx + r*.32*math.cos(b):.1f},{by + r*.32*math.sin(b):.1f}"/>'
    return s + f'</g><circle cx="{cx}" cy="{cy}" r="{sw*.9:.1f}" fill="{col}" opacity="{op}"/>'


# ---------------- 1. TINKERBOT ----------------
def tinkerbot(p):
    d = (rad(p, "pot", [(0, "#FFF6DE"), (.45, "#F7C877"), (.85, "#D08A3E"), (1, "#9C5E2A")], cx=".34", cy=".28", r=".8") +
         lin(p, "metal", METAL) + lin(p, "metalV", [(0, "#F2F5FF"), (1, "#6E79AA")], horiz=False) +
         rad(p, "lid", [(0, "#FFFFFF"), (.5, "#C9D1F2"), (1, "#6E79AA")], cx=".35", cy=".25", r=".9") +
         rad(p, "tire", [(0, "#6E79AA"), (.7, "#3A3F6E"), (1, "#23284F")], cx=".4", cy=".3", r=".7") +
         lin(p, "gold", GOLD_H) + lin(p, "tag", [(0, "#FFFFFF"), (1, "#E8DCC4")], horiz=False))
    s = f'<defs>{d}{common(p)}</defs>' + ground(p, 100, 246, 70)
    # wheel + fork
    s += f'<path d="M90,196 L94,226 L106,226 L110,196Z" fill="url(#{p}metal)"/>'
    s += f'<circle cx="100" cy="228" r="16" fill="url(#{p}tire)"/>'
    s += '<path d="M88,218 A15,15 0 0 1 104,213" stroke="#9AA3D6" stroke-width="2" fill="none" stroke-linecap="round" opacity=".7"/>'
    s += f'<circle cx="100" cy="228" r="6.5" fill="url(#{p}lid)"/><circle cx="100" cy="228" r="2.2" fill="#F0B45C"/>'
    # handle (left, behind body)
    s += '<path d="M62,150 C40,148 38,192 64,190" stroke="#9C5E2A" stroke-width="10" fill="none" stroke-linecap="round"/>'
    s += '<path d="M62,150 C42,149 40,190 64,189" stroke="#E2A458" stroke-width="6" fill="none" stroke-linecap="round"/>'
    s += '<path d="M56,153 C46,156 45,168 46,176" stroke="#FFF0CC" stroke-width="2" fill="none" stroke-linecap="round" opacity=".8"/>'
    # spout (right)
    s += f'<path d="M134,158 C150,156 154,142 164,128 L172,132 C166,150 160,178 138,186Z" fill="url(#{p}pot)"/>'
    s += '<ellipse cx="168" cy="130" rx="5.4" ry="3" fill="#9C5E2A" transform="rotate(25 168 130)"/>'
    s += '<path d="M150,154 C156,146 159,139 163,133" stroke="#FFF0CC" stroke-width="2" fill="none" stroke-linecap="round" opacity=".7"/>'
    s += '<circle cx="174" cy="118" r="4" fill="#E8EBFF" opacity=".55"/><circle cx="180" cy="108" r="5.4" fill="#E8EBFF" opacity=".4"/><circle cx="177" cy="96" r="3.4" fill="#E8EBFF" opacity=".3"/>'
    # body
    s += f'<path d="M100,128 C140,128 146,152 146,170 C146,194 128,204 100,204 C72,204 54,194 54,170 C54,152 60,128 100,128Z" fill="url(#{p}pot)"/>'
    s += '<path d="M60,160 C62,146 74,136 90,134" stroke="#FFF6DE" stroke-width="3.4" fill="none" stroke-linecap="round" opacity=".85"/>'
    s += '<path d="M142,176 C140,192 126,200 110,202" stroke="#8FD3FF" stroke-width="1.8" fill="none" stroke-linecap="round" opacity=".5"/>'
    # band with rivets
    s += '<path d="M56,184 Q100,198 144,184 L142,191 Q100,205 58,191Z" fill="#9C5E2A" opacity=".55"/>'
    s += ''.join(f'<circle cx="{x}" cy="{y}" r="1.4" fill="#FFE3A3"/>' for x, y in ((66, 190), (83, 194), (117, 194), (134, 190)))
    # lid
    s += f'<ellipse cx="100" cy="130" rx="32" ry="8" fill="url(#{p}metal)"/>'
    s += f'<path d="M74,128 C76,110 124,110 126,128 Q100,134 74,128Z" fill="url(#{p}lid)"/>'
    s += '<path d="M82,122 Q90,114 102,114" stroke="#fff" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".9"/>'
    s += f'<rect x="97" y="104" width="6" height="10" rx="2" fill="url(#{p}metal)"/>'
    s += f'<circle cx="100" cy="103" r="6" fill="url(#{p}pot)"/><circle cx="98" cy="101" r="1.8" fill="#fff" opacity=".8"/>'
    # antenna + price tag
    s += f'<path d="M114,118 Q118,98 124,80" stroke="#6E79AA" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
    s += '<circle cx="124.5" cy="78" r="3.8" fill="#FF9AD5"/><circle cx="123.4" cy="76.8" r="1.2" fill="#fff"/>'
    s += '<path d="M122,84 Q132,86 136,92" stroke="#C9D1F2" stroke-width="1" fill="none"/>'
    s += f'<g transform="rotate(16 140 100)"><path d="M132,92 L150,92 L154,98 L154,112 L132,112Z" fill="url(#{p}tag)"/>'
    s += '<circle cx="136" cy="96" r="1.6" fill="#B9C3E8"/>'
    s += '<text x="143.5" y="109" text-anchor="middle" font-family="system-ui,sans-serif" font-weight="800" font-size="9.5" fill="#D08A3E">50</text>'
    s += '<path d="M132,112 L154,112" stroke="#C9B48A" stroke-width="1.2"/></g>'
    # face plate
    s += '<ellipse cx="100" cy="162" rx="30" ry="20" fill="#141833" opacity=".14"/>'
    s += eye(88, 160, 6.6) + eye(113, 160, 6.6)
    # monocle (shrewd but honest)
    s += '<circle cx="113" cy="160" r="10" fill="#BFEAFF" opacity=".25"/>'
    s += f'<circle cx="113" cy="160" r="10" fill="none" stroke="url(#{p}gold)" stroke-width="2.6"/>'
    s += '<path d="M106,154 A9,9 0 0 1 112,151" stroke="#fff" stroke-width="1.6" fill="none" stroke-linecap="round" opacity=".9"/>'
    s += '<path d="M122,166 Q128,178 124,186" stroke="#F0B45C" stroke-width="1.1" fill="none" stroke-dasharray="1.6 1.4"/>'
    s += '<path d="M81,149 L94,150" stroke="#7A4A28" stroke-width="2" stroke-linecap="round"/><path d="M106,147 Q113,144 120,147" stroke="#7A4A28" stroke-width="2" fill="none" stroke-linecap="round"/>'
    s += '<path d="M93,175 Q101,179 108,173" stroke="#7A4A28" stroke-width="2.4" fill="none" stroke-linecap="round"/>'
    s += blush(p, 78, 171, 5.4, 3) + blush(p, 124, 171, 5.4, 3)
    # little arms: left on hip, right holding a coin
    s += f'<path d="M58,180 Q48,188 56,198" stroke="url(#{p}metal)" stroke-width="4.4" fill="none" stroke-linecap="round"/><circle cx="57" cy="199" r="4" fill="#C9D1F2"/>'
    s += f'<path d="M140,178 Q154,176 156,164" stroke="url(#{p}metal)" stroke-width="4.4" fill="none" stroke-linecap="round"/><circle cx="156" cy="163" r="3.8" fill="#C9D1F2"/>'
    s += f'<circle cx="158" cy="154" r="7" fill="url(#{p}gold)"/><circle cx="158" cy="154" r="4.4" fill="none" stroke="#B9772F" stroke-width="1"/>'
    s += f'<polygon points="{star5_pts(158, 154, 2.6, 1.1)}" fill="#B9772F"/>' + sparkle(167, 146, 3.4)
    return s


# ---------------- 2. PORONG ----------------
def porong(p):
    d = (rad(p, "jelly", [(0, "#F0FFE0"), (.4, "#A8F07E"), (.85, "#4FBF5E"), (1, "#2E8A4A")], cx=".36", cy=".28", r=".8") +
         rad(p, "iris", [(0, "#8FF0C8"), (.5, "#2E9A7A"), (1, "#123E3A")], cx=".45", cy=".4", r=".7") +
         lin(p, "stalk", [(0, "#BDF59A"), (1, "#4FBF5E")]))
    s = f'<defs>{d}{common(p)}</defs>' + ground(p, 100, 246, 104)
    # antennae
    s += f'<path d="M84,160 C80,140 70,128 66,112" stroke="url(#{p}stalk)" stroke-width="5" fill="none" stroke-linecap="round"/>'
    s += f'<path d="M116,160 C120,140 130,130 136,114" stroke="url(#{p}stalk)" stroke-width="5" fill="none" stroke-linecap="round"/>'
    s += star3d(65, 108, 9, "#FFE08A", "#C98A2E", rot=-100) + star3d(137, 110, 9, "#FFB3E0", "#C45C9C", rot=-80)
    # body
    body = "M42,242 C34,206 48,156 100,154 C152,156 166,206 158,242 Q100,252 42,242Z"
    s += f'<path d="{body}" fill="url(#{p}jelly)" opacity=".96"/>'
    s += '<path d="M44,240 C44,246 52,248 54,242 M146,242 C148,248 156,246 156,240" fill="#4FBF5E"/>'
    s += '<circle cx="64" cy="216" r="5" fill="#F0FFE0" opacity=".35"/><circle cx="138" cy="224" r="3.4" fill="#F0FFE0" opacity=".35"/><circle cx="72" cy="232" r="2.4" fill="#F0FFE0" opacity=".45"/><circle cx="130" cy="200" r="2" fill="#F0FFE0" opacity=".4"/>'
    s += '<path d="M56,196 C58,176 72,164 88,160" stroke="#fff" stroke-width="4.4" fill="none" stroke-linecap="round" opacity=".7"/>'
    s += '<circle cx="54" cy="208" r="2.2" fill="#fff" opacity=".7"/>'
    s += '<path d="M154,214 C156,228 154,236 148,242" stroke="#8FD3FF" stroke-width="2" fill="none" stroke-linecap="round" opacity=".5"/>'
    # big single eye
    s += '<ellipse cx="100" cy="192" rx="25" ry="24" fill="#2E8A4A" opacity=".35"/>'
    s += '<circle cx="100" cy="190" r="23" fill="#FFFFFF"/><path d="M80,198 A23,23 0 0 0 120,198" fill="#D8EEF5"/>'
    s += f'<circle cx="102" cy="191" r="14" fill="url(#{p}iris)"/><circle cx="102" cy="191" r="7" fill="#0E2626"/>'
    s += '<circle cx="96" cy="185" r="4.6" fill="#fff"/><circle cx="107" cy="196" r="2" fill="#fff" opacity=".9"/>'
    s += '<path d="M80,170 Q100,160 120,170" stroke="#2E8A4A" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
    # hungry mouth + drool
    s += '<path d="M86,222 Q100,236 114,222 Q100,226 86,222Z" fill="#7A2E4A"/>'
    s += '<path d="M93,228 Q100,232 107,228 Q100,226 93,228Z" fill="#FF8FB0"/>'
    s += '<path d="M110,226 C111,231 113,233 113,236 C113,239 110,240 109,238 C108,236 109,232 110,226Z" fill="#BFF0FF"/>'
    s += blush(p, 72, 214, 7, 3.6, .55) + blush(p, 128, 214, 7, 3.6, .55)
    # nub arms holding spoon
    s += '<ellipse cx="44" cy="212" rx="8" ry="6" fill="#6ED46E" transform="rotate(-30 44 212)"/>'
    s += '<ellipse cx="156" cy="206" rx="8" ry="6" fill="#4FBF5E" transform="rotate(30 156 206)"/>'
    s += f'<g transform="rotate(22 160 200)"><rect x="158.5" y="176" width="3.4" height="26" rx="1.7" fill="url(#{p}stalk)"/></g>'
    s += '<g transform="rotate(22 160 200)"><rect x="158.5" y="176" width="3.4" height="26" rx="1.7" fill="#C9D1F2"/><ellipse cx="160.2" cy="172" rx="5.4" ry="7" fill="#E8EBFF"/><ellipse cx="158.6" cy="170" rx="1.8" ry="3" fill="#fff"/></g>'
    # growl marks
    s += '<path d="M30,180 q4,-3 8,0 t8,0 M156,168 q4,-3 8,0 t8,0" stroke="#E8EBFF" stroke-width="1.8" fill="none" stroke-linecap="round" opacity=".6"/>'
    return s


# ---------------- 3. PENGLA ----------------
def pengla(p):
    d = (lin(p, "suit", [(0, "#FFFFFF"), (.45, "#DDE2FA"), (1, "#8E99C9")]) +
         lin(p, "suitD", [(0, "#C9D1F2"), (1, "#7A84B8")]) +
         rad(p, "head", [(0, "#7A86C8"), (.6, "#3F4A86"), (1, "#262E5C")], cx=".35", cy=".28", r=".8") +
         rad(p, "face", [(0, "#FFFFFF"), (.7, "#F2F4FF"), (1, "#C9D1F2")], cx=".4", cy=".3", r=".8") +
         lin(p, "beak", [(0, "#FFD48A"), (1, "#F09A3C")], horiz=False) +
         lin(p, "rim", [(0, "#F2F5FF"), (.5, "#B9C3E8"), (1, "#6E79AA")], horiz=False) +
         lin(p, "mug", [(0, "#FFC2E6"), (.4, "#FF9AD5"), (1, "#C45C9C")]))
    s = f'<defs>{d}{common(p)}</defs>' + ground(p, 100, 246, 92)
    # feet
    s += '<ellipse cx="82" cy="240" rx="14" ry="6" fill="#F09A3C"/><ellipse cx="80" cy="238" rx="9" ry="3" fill="#FFD48A"/>'
    s += '<ellipse cx="118" cy="240" rx="14" ry="6" fill="#D9802A"/><ellipse cx="116" cy="238" rx="9" ry="3" fill="#FFC27A"/>'
    # suit body (egg)
    s += f'<path d="M100,140 C134,140 146,176 144,206 C142,232 124,240 100,240 C76,240 58,232 56,206 C54,176 66,140 100,140Z" fill="url(#{p}suit)"/>'
    s += '<path d="M64,186 C64,168 72,154 84,148" stroke="#fff" stroke-width="3.4" fill="none" stroke-linecap="round" opacity=".9"/>'
    s += '<path d="M140,206 C138,226 124,236 108,238" stroke="#8FD3FF" stroke-width="2" fill="none" stroke-linecap="round" opacity=".55"/>'
    s += '<path d="M60,214 Q100,228 140,214" stroke="#8E99C9" stroke-width="2" fill="none" opacity=".6"/>'
    # chest panel
    s += '<rect x="86" y="184" width="28" height="18" rx="5" fill="#B9C3E8"/><rect x="88" y="186" width="24" height="14" rx="4" fill="#232A52"/>'
    s += '<circle cx="95" cy="193" r="2.6" fill="#8FD3FF"/><circle cx="103" cy="193" r="2.6" fill="#FF9AD5"/><rect x="108" y="190" width="2" height="6" rx="1" fill="#F0B45C"/>'
    # flipper arms holding a mug
    s += f'<path d="M62,170 C48,180 50,200 62,206 C66,196 70,186 70,176Z" fill="url(#{p}suitD)"/>'
    s += f'<path d="M138,170 C150,178 150,196 136,204 C128,198 126,186 130,176Z" fill="url(#{p}suitD)"/>'
    s += f'<rect x="114" y="192" width="22" height="22" rx="5" fill="url(#{p}mug)"/><ellipse cx="125" cy="192" rx="11" ry="3" fill="#7A3A2A"/>'
    s += '<path d="M136,197 q8,0 8,6 t-8,6" stroke="#C45C9C" stroke-width="3" fill="none"/>'
    s += f'<polygon points="{star5_pts(125, 204, 4, 1.8)}" fill="#fff" opacity=".9"/>'
    s += '<path d="M119,186 q-3,-5 0,-9 t0,-9 M127,186 q-3,-5 0,-9 t0,-9" stroke="#fff" stroke-width="1.8" fill="none" stroke-linecap="round" opacity=".55"/>'
    s += '<ellipse cx="132" cy="198" rx="6" ry="5" fill="#C9D1F2"/>'
    # collar ring
    s += f'<ellipse cx="100" cy="146" rx="34" ry="9" fill="#6E79AA"/><ellipse cx="100" cy="143" rx="34" ry="9" fill="url(#{p}rim)"/>'
    # head inside helmet
    s += f'<ellipse cx="100" cy="104" rx="34" ry="32" fill="url(#{p}head)"/>'
    s += f'<path d="M100,92 C116,84 128,96 126,110 C124,126 112,134 100,134 C88,134 76,126 74,110 C72,96 84,84 100,92Z" fill="url(#{p}face)"/>'
    # relaxed half-lid eyes
    s += f'<path d="M80,104 Q88,99 95,104" stroke="{INK}" stroke-width="3" fill="none" stroke-linecap="round"/>'
    s += f'<path d="M105,104 Q112,99 120,104" stroke="{INK}" stroke-width="3" fill="none" stroke-linecap="round"/>'
    s += f'<path d="M81,104 Q88,110 94,105Z M106,105 Q112,110 119,104Z" fill="{INK}"/>'
    s += f'<path d="M92,113 Q100,110 108,113 Q100,122 92,113Z" fill="url(#{p}beak)"/><path d="M94,113 Q100,111.5 106,113" stroke="#fff" stroke-width="1" fill="none" opacity=".7"/>'
    s += blush(p, 82, 116, 5.4, 3, .55) + blush(p, 118, 116, 5.4, 3, .55)
    # bubble helmet with fog
    s += '<circle cx="100" cy="104" r="44" fill="#DDF4FF" opacity=".12"/>'
    s += f'<ellipse cx="88" cy="128" rx="26" ry="10" fill="#FFFFFF" opacity=".55" filter="url(#{p}fog)"/>'
    s += f'<ellipse cx="122" cy="120" rx="14" ry="14" fill="#FFFFFF" opacity=".45" filter="url(#{p}fog)"/>'
    s += f'<ellipse cx="72" cy="110" rx="8" ry="14" fill="#FFFFFF" opacity=".35" filter="url(#{p}fog)"/>'
    s += '<circle cx="128" cy="126" r="1.6" fill="#fff" opacity=".8"/><circle cx="118" cy="132" r="1.1" fill="#fff" opacity=".7"/><circle cx="76" cy="124" r="1.3" fill="#fff" opacity=".7"/>'
    s += '<circle cx="100" cy="104" r="44" fill="none" stroke="#8FD3FF" stroke-width="3.4" opacity=".35"/>'
    s += '<circle cx="100" cy="104" r="43" fill="none" stroke="#F2FAFF" stroke-width="1.8" opacity=".85"/>'
    s += '<path d="M66,86 A38,38 0 0 1 90,64" stroke="#fff" stroke-width="4.4" fill="none" stroke-linecap="round" opacity=".7"/>'
    s += '<path d="M62,104 A38,38 0 0 1 63,94" stroke="#fff" stroke-width="2.6" fill="none" stroke-linecap="round" opacity=".55"/>'
    s += '<rect x="122" y="58" width="2.6" height="10" rx="1.3" fill="#B9C3E8" transform="rotate(30 123 68)"/><circle cx="128.5" cy="58" r="3.4" fill="#8FD3FF"/><circle cx="127.5" cy="57" r="1" fill="#fff"/>'
    # sleepy-calm marks
    s += '<path d="M150,84 q5,-4 10,0 M156,72 q4,-3 8,0" stroke="#E8EBFF" stroke-width="1.6" fill="none" stroke-linecap="round" opacity=".55"/>'
    return s


# ---------------- 4. FROS ----------------
def fros(p):
    d = (rad(p, "core", [(0, "#FFFFFF"), (.6, "#CFF0FF"), (1, "#8FD3FF00")], cx=".5", cy=".45", r=".5"))
    s = f'<defs>{d}{common(p)}</defs>' + ground(p, 100, 246, 64, .7)
    # snowflakes behind
    s += snowflake(44, 120, 9, .7) + snowflake(160, 98, 7, .6) + snowflake(156, 178, 10, .75) + snowflake(40, 196, 6, .55)
    s += sparkle(66, 92, 4, .8) + sparkle(146, 140, 3.4, .7) + sparkle(58, 160, 2.6, .6)
    # crown shards
    for (cx, top, w, a) in ((86, 86, 7, -18), (100, 76, 8, 0), (114, 86, 7, 18)):
        pts = [(cx, top), (cx + w, top + 18), (cx, top + 26), (cx - w, top + 18)]
        s += f'<g transform="rotate({a} {cx} {top+26})" opacity=".9">' + facet_fan(pts, (cx - 1, top + 14), "#FFFFFF", "#7FB6E6") + '</g>'
    # glow
    s += f'<circle cx="100" cy="160" r="54" fill="url(#{p}core)" opacity=".55"/>'
    # body crystal
    pts = [(100, 100), (128, 116), (142, 152), (136, 192), (114, 222), (100, 228), (86, 222), (64, 192), (58, 152), (72, 116)]
    s += '<g opacity=".88">' + facet_fan(pts, (94, 150), "#FFFFFF", "#6FA8DE") + '</g>'
    s += '<path d="M76,124 L64,154" stroke="#fff" stroke-width="3" stroke-linecap="round" opacity=".9"/><path d="M84,110 L74,118" stroke="#fff" stroke-width="2" stroke-linecap="round" opacity=".8"/>'
    s += '<path d="M138,160 L132,192 L112,220" stroke="#8FD3FF" stroke-width="1.6" fill="none" stroke-linejoin="round" opacity=".7"/>'
    # inner sparkle core
    s += f'<circle cx="100" cy="190" r="9" fill="#fff" opacity=".7" filter="url(#{p}glow)"/>' + sparkle(100, 190, 5, .95)
    # shoulder shards (arms) held shyly in front
    for pts2, c in (([(64, 170), (78, 182), (86, 198), (72, 190)], (74, 184)), ([(136, 170), (122, 182), (114, 198), (128, 190)], (126, 184))):
        s += '<g opacity=".95">' + facet_fan(pts2, c, "#FFFFFF", "#7FB6E6") + '</g>'
    # shy face (looking down-left)
    s += eye(88, 150, 5.2, look=(-1, 1)) + eye(110, 150, 5.2, look=(-1, 1))
    s += f'<path d="M83,140 Q88,138 92,141 M106,141 Q110,138 115,140" stroke="#5E7FB0" stroke-width="1.5" fill="none" stroke-linecap="round"/>'
    s += f'<path d="M95,164 q2,-2 4,0 t4,0" stroke="#4A5E8A" stroke-width="1.8" fill="none" stroke-linecap="round"/>'
    s += blush(p, 80, 160, 7, 3.8, .75) + blush(p, 118, 160, 7, 3.8, .75)
    s += '<path d="M76,159 l2,-3 M80,160 l2,-3 M114,159 l2,-3 M118,160 l2,-3" stroke="#FF8FB0" stroke-width="1" stroke-linecap="round" opacity=".8"/>'
    # front snowflakes
    s += snowflake(140, 220, 7, .8) + snowflake(62, 232, 5, .6)
    return s


# ---------------- 5. MURIMURI ----------------
def murimuri(p):
    d = (lin(p, "pot", [(0, "#FFD7BC"), (.35, "#F7A57E"), (.8, "#D9714E"), (1, "#A9553A")]) +
         lin(p, "rimP", [(0, "#FFE3CF"), (.4, "#FFB894"), (1, "#C4603E")]) +
         rad(p, "body", [(0, "#E6FFD8"), (.6, "#A8F0C4"), (1, "#55B98C")], cx=".35", cy=".3", r=".8") +
         rad(p, "petal", [(0, "#FFE6F4"), (.6, "#FF9AD5"), (1, "#D9609E")], cx=".4", cy=".3", r=".8") +
         lin(p, "gold", GOLD_H))
    s = f'<defs>{d}{common(p)}</defs>' + ground(p, 100, 246, 72)
    # legs + shoes
    s += '<rect x="86" y="216" width="10" height="20" rx="4" fill="#55B98C"/><rect x="104" y="216" width="10" height="20" rx="4" fill="#3E8F6E"/>'
    s += '<ellipse cx="89" cy="240" rx="10" ry="6" fill="#8B5E4A"/><ellipse cx="87" cy="238" rx="5" ry="2.4" fill="#C99A82"/>'
    s += '<ellipse cx="111" cy="240" rx="10" ry="6" fill="#6E4636"/><ellipse cx="109" cy="238" rx="5" ry="2.4" fill="#A9765F"/>'
    # body (leafy tunic)
    s += f'<path d="M100,174 C122,174 128,196 126,214 Q100,226 74,214 C72,196 78,174 100,174Z" fill="url(#{p}body)"/>'
    s += '<path d="M78,212 l6,8 6,-8 6,8 6,-8 6,8 6,-8 6,8 4,-6" stroke="#55B98C" stroke-width="2.4" fill="none" stroke-linejoin="round"/>'
    s += '<path d="M80,198 C80,188 86,180 94,178" stroke="#fff" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".7"/>'
    # arms: left raised (gesturing), right out
    s += '<path d="M78,186 Q62,180 58,164" stroke="#7ED3A0" stroke-width="7" fill="none" stroke-linecap="round"/><circle cx="57" cy="161" r="5.4" fill="#A8F0C4"/>'
    s += '<path d="M122,188 Q136,194 142,204" stroke="#55B98C" stroke-width="7" fill="none" stroke-linecap="round"/><circle cx="143" cy="206" r="5.4" fill="#7ED3A0"/>'
    # plant on top: leaves + flower
    s += '<path d="M100,104 C100,90 104,74 108,62" stroke="#3E8F6E" stroke-width="3.4" fill="none" stroke-linecap="round"/>'
    s += leaf(98, 104, -150, 30, 10, "#A8F0C4", "#55B98C") + leaf(102, 104, -30, 32, 11, "#A8F0C4", "#55B98C")
    s += leaf(103, 86, -40, 18, 7, "#BDF5CF", "#6ACB98") + leaf(100, 98, -110, 16, 6, "#BDF5CF", "#6ACB98")
    for i in range(6):
        a = i * 60 - 90
        s += f'<ellipse cx="108" cy="50" rx="7" ry="11" fill="url(#{p}petal)" transform="rotate({a} 108 60) "/>'
    s += f'<circle cx="108" cy="60" r="6.4" fill="url(#{p}gold)"/><circle cx="106" cy="58" r="1.8" fill="#fff" opacity=".8"/>'
    # pot head
    s += '<ellipse cx="100" cy="108" rx="42" ry="9" fill="#6E4636"/>'
    s += f'<path d="M62,112 L138,112 L128,170 Q100,180 72,170Z" fill="url(#{p}pot)"/>'
    s += f'<rect x="56" y="100" width="88" height="16" rx="6" fill="url(#{p}rimP)"/>'
    s += '<ellipse cx="100" cy="102" rx="40" ry="5" fill="#5E3B2E"/><ellipse cx="100" cy="101" rx="34" ry="3" fill="#8B5E4A"/>'
    s += '<path d="M62,104 L120,104" stroke="#fff" stroke-width="2" stroke-linecap="round" opacity=".7"/>'
    s += '<path d="M70,122 L76,164" stroke="#FFE3CF" stroke-width="3" stroke-linecap="round" opacity=".7"/>'
    s += '<path d="M134,120 L126,166" stroke="#8FD3FF" stroke-width="1.6" stroke-linecap="round" opacity=".45"/>'
    s += '<path d="M118,160 l6,-4 4,4" stroke="#A9553A" stroke-width="1.2" fill="none" opacity=".6"/>'
    # chatty face
    s += eye(86, 134, 5.4) + eye(114, 134, 5.4)
    s += '<path d="M80,124 Q86,121 92,124 M108,124 Q114,121 120,124" stroke="#7A3A2A" stroke-width="1.8" fill="none" stroke-linecap="round"/>'
    s += '<path d="M91,148 Q100,147 109,148 Q108,160 100,160 Q92,160 91,148Z" fill="#7A2E3A"/><path d="M95,156 Q100,153 105,156 Q100,159 95,156Z" fill="#FF8FA8"/>'
    s += blush(p, 76, 146, 6, 3.4, .6) + blush(p, 124, 146, 6, 3.4, .6)
    # speech bubbles
    s += '<path d="M140,86 h34 a8,8 0 0 1 8,8 v8 a8,8 0 0 1 -8,8 h-24 l-8,7 1,-7 h-3 a8,8 0 0 1 -8,-8 v-8 a8,8 0 0 1 8,-8Z" fill="#E8EBFF"/>'
    s += '<circle cx="148" cy="98" r="2.4" fill="#8A6CFF"/><circle cx="157" cy="98" r="2.4" fill="#8A6CFF"/><circle cx="166" cy="98" r="2.4" fill="#8A6CFF"/>'
    s += '<path d="M36,118 h18 a6,6 0 0 1 6,6 v4 a6,6 0 0 1 -6,6 h-10 l-6,5 1,-5 h-3 a6,6 0 0 1 -6,-6 v-4 a6,6 0 0 1 6,-6Z" fill="#E8EBFF" opacity=".85"/>'
    s += '<text x="45" y="131" text-anchor="middle" font-family="system-ui,sans-serif" font-weight="800" font-size="10" fill="#FF7AC0">♪</text>'
    return s


# ---------------- 6. KKUMUL ----------------
def kkumul(p):
    d = (rad(p, "seg", [(0, "#F2ECFF"), (.5, "#C2ADFF"), (1, "#7A5CD6")], cx=".35", cy=".28", r=".8") +
         rad(p, "head", [(0, "#FFF6E8"), (.5, "#FFD9A8"), (1, "#E09A5C")], cx=".35", cy=".3", r=".8") +
         lin(p, "bag", [(0, "#C99A82"), (.5, "#A9765F"), (1, "#6E4636")]) +
         lin(p, "sack", [(0, "#FFE8B8"), (1, "#D9A85C")]) +
         lin(p, "hat", [(0, "#FFF0C8"), (.5, "#F0C878"), (1, "#B98A3C")], horiz=False) +
         lin(p, "gold", GOLD_H) + lin(p, "rug", [(0, "#8FD3FF"), (1, "#4F86C8")], horiz=False))
    s = f'<defs>{d}{common(p)}</defs>' + ground(p, 112, 246, 150)
    segs = [(170, 226, 15), (148, 222, 18), (124, 218, 20), (98, 212, 21)]
    # legs
    for x, y, r in segs:
        s += f'<ellipse cx="{x-r*.4:.1f}" cy="{y+r*.9:.1f}" rx="3.6" ry="4.4" fill="#5E44C2"/><ellipse cx="{x+r*.4:.1f}" cy="{y+r*.9:.1f}" rx="3.6" ry="4.4" fill="#4A3699"/>'
    for x, y, r in segs:
        s += f'<circle cx="{x}" cy="{y}" r="{r}" fill="url(#{p}seg)"/>'
        s += f'<circle cx="{x-r*.15:.1f}" cy="{y+r*.1:.1f}" r="{r*.28:.1f}" fill="#FFE08A" opacity=".8"/>'
        s += f'<ellipse cx="{x-r*.38:.1f}" cy="{y-r*.5:.1f}" rx="{r*.3:.1f}" ry="{r*.16:.1f}" fill="#fff" opacity=".75" transform="rotate(-30 {x-r*.38:.1f} {y-r*.5:.1f})"/>'
    # rolled rug on tail
    s += f'<g transform="rotate(-8 172 206)"><rect x="156" y="200" width="34" height="12" rx="6" fill="url(#{p}rug)"/><ellipse cx="190" cy="206" rx="4" ry="6" fill="#2E4F86"/><circle cx="190" cy="206" r="2" fill="#8FD3FF"/>'
    s += '<path d="M164,200 v12 M174,200 v12" stroke="#FF9AD5" stroke-width="1.6"/></g>'
    # big backpack on seg 2
    s += f'<rect x="132" y="180" width="30" height="28" rx="6" fill="url(#{p}bag)"/><rect x="132" y="180" width="30" height="9" rx="4.5" fill="#C99A82"/>'
    s += f'<rect x="143" y="186" width="8" height="6" rx="1.5" fill="url(#{p}gold)"/><path d="M136,196 L158,196" stroke="#5E3B2E" stroke-width="1.2" opacity=".6"/>'
    s += '<path d="M136,183 L156,183" stroke="#fff" stroke-width="1.6" stroke-linecap="round" opacity=".5"/>'
    # sack on seg 3
    s += f'<path d="M108,196 C104,182 112,174 120,174 C128,174 136,182 132,196 Q120,202 108,196Z" fill="url(#{p}sack)"/>'
    s += '<path d="M114,176 Q120,170 126,176" stroke="#A9765F" stroke-width="2.4" fill="none" stroke-linecap="round"/>'
    s += f'<polygon points="{star5_pts(120, 188, 4.4, 2)}" fill="#F0B45C"/>'
    # pots/pans hanging on side
    s += '<path d="M150,208 v8" stroke="#B9C3E8" stroke-width="1"/><circle cx="150" cy="221" r="5" fill="#C9D1F2"/><circle cx="148.6" cy="219.6" r="1.4" fill="#fff"/>'
    # lantern on a pole
    s += '<path d="M160,182 Q164,160 178,150" stroke="#8B5E4A" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
    s += '<path d="M178,150 v6" stroke="#B9C3E8" stroke-width="1"/>'
    s += f'<circle cx="178" cy="163" r="9" fill="#FFE08A" opacity=".35" filter="url(#{p}glow)"/>'
    s += '<rect x="172.5" y="156" width="11" height="13" rx="3" fill="#FFE8A0"/><rect x="172" y="155" width="12" height="3" rx="1.5" fill="#8B5E4A"/><rect x="172" y="168" width="12" height="3" rx="1.5" fill="#8B5E4A"/>'
    # neck + head (raised)
    s += f'<circle cx="80" cy="192" r="19" fill="url(#{p}seg)"/>'
    s += '<ellipse cx="73" cy="184" rx="5" ry="3" fill="#fff" opacity=".7" transform="rotate(-30 73 184)"/>'
    s += f'<circle cx="68" cy="150" r="30" fill="url(#{p}head)"/>'
    s += '<path d="M44,140 C46,128 54,120 64,118" stroke="#fff" stroke-width="3" fill="none" stroke-linecap="round" opacity=".8"/>'
    s += '<path d="M94,158 C92,170 84,178 74,180" stroke="#8FD3FF" stroke-width="1.8" fill="none" stroke-linecap="round" opacity=".5"/>'
    # antennae
    s += '<path d="M56,124 Q48,106 40,100 M76,122 Q80,104 90,98" stroke="#7A5CD6" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
    s += '<circle cx="39" cy="99" r="4.4" fill="#FF9AD5"/><circle cx="91" cy="97" r="4.4" fill="#FF9AD5"/><circle cx="38" cy="98" r="1.3" fill="#fff"/><circle cx="90" cy="96" r="1.3" fill="#fff"/>'
    # straw merchant hat
    s += f'<ellipse cx="66" cy="126" rx="34" ry="8" fill="url(#{p}hat)"/>'
    s += f'<path d="M48,124 C48,108 84,108 84,124 Q66,128 48,124Z" fill="url(#{p}hat)"/>'
    s += '<path d="M48,121 Q66,126 84,121 L84,124 Q66,129 48,124Z" fill="#8A6CFF"/>'
    s += '<path d="M54,116 Q60,110 70,110" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round" opacity=".7"/>'
    # friendly merchant face
    s += f'<path d="M50,150 Q56,144 62,150 M74,150 Q80,144 86,150" stroke="{INK}" stroke-width="3" fill="none" stroke-linecap="round"/>'
    s += '<path d="M60,162 Q68,170 76,162" stroke="#7A3A2A" stroke-width="2.4" fill="none" stroke-linecap="round"/>'
    s += blush(p, 50, 160, 6, 3.4, .6) + blush(p, 88, 160, 6, 3.4, .6)
    # tiny arm waving a coin purse
    s += '<path d="M66,196 Q54,198 48,190" stroke="#A88CF0" stroke-width="5" fill="none" stroke-linecap="round"/>'
    s += f'<path d="M40,184 C36,178 42,174 46,176 C50,174 56,178 52,184 Q46,190 40,184Z" fill="url(#{p}gold)"/><path d="M42,178 Q46,174 50,178" stroke="#B9772F" stroke-width="1.2" fill="none"/>'
    return s


# ---------------- 7. OCTO ----------------
def octo(p):
    d = (rad(p, "skin", [(0, "#FFE6F4"), (.45, "#FFA6D6"), (.85, "#D96AA8"), (1, "#A9488A")], cx=".35", cy=".28", r=".8") +
         lin(p, "tent", [(0, "#FFB8DE"), (1, "#C45C9C")], horiz=False) +
         lin(p, "cap", [(0, "#FFFFFF"), (.6, "#E8EBFF"), (1, "#9AA3D6")], horiz=False) +
         lin(p, "band", [(0, "#4A5398"), (1, "#262E5C")], horiz=False) +
         lin(p, "gold", GOLD_H) + lin(p, "metal", METAL) +
         lin(p, "scope", [(0, "#FFE3A3"), (.4, "#F0B45C"), (1, "#8B5E2A")], horiz=False))
    s = f'<defs>{d}{common(p)}</defs>' + ground(p, 100, 246, 120)

    def tentacle(path, w, col):
        return (f'<path d="{path}" stroke="#A9488A" stroke-width="{w+2}" fill="none" stroke-linecap="round"/>'
                f'<path d="{path}" stroke="{col}" stroke-width="{w}" fill="none" stroke-linecap="round"/>')
    # back tentacles
    s += tentacle("M78,190 C60,206 50,226 62,238 C70,244 76,236 70,232", 13, f"url(#{p}tent)")
    s += tentacle("M122,190 C140,206 150,226 138,238 C130,244 124,236 130,232", 13, f"url(#{p}tent)")
    s += tentacle("M92,196 C88,216 80,234 88,240", 13, "#E07CB6")
    s += tentacle("M108,196 C112,216 120,234 112,240", 13, "#D46AAA")
    # head/mantle
    s += f'<path d="M100,96 C140,96 150,128 148,156 C146,184 128,200 100,200 C72,200 54,184 52,156 C50,128 60,96 100,96Z" fill="url(#{p}skin)"/>'
    s += '<path d="M60,150 C60,130 70,114 84,108" stroke="#FFF0F8" stroke-width="3.6" fill="none" stroke-linecap="round" opacity=".85"/>'
    s += '<path d="M144,164 C140,186 124,196 108,198" stroke="#8FD3FF" stroke-width="2" fill="none" stroke-linecap="round" opacity=".5"/>'
    s += '<circle cx="132" cy="130" r="3" fill="#FFD0E8" opacity=".8"/><circle cx="138" cy="142" r="2" fill="#FFD0E8" opacity=".7"/><circle cx="66" cy="172" r="2.4" fill="#FFD0E8" opacity=".7"/>'
    # front arm: on hip (left), telescope (right, raised)
    s += tentacle("M60,168 C42,170 38,186 50,192 C56,194 58,188 54,186", 11, f"url(#{p}tent)")
    s += ''.join(f'<circle cx="{x}" cy="{y}" r="1.8" fill="#FFE6F4"/>' for x, y in ((46, 178), (44, 186), (64, 236), (136, 236), (88, 232), (112, 232)))
    s += tentacle("M140,166 C156,162 162,148 160,136", 11, f"url(#{p}tent)")
    s += f'<g transform="rotate(-40 162 126)"><rect x="150" y="120" width="38" height="11" rx="3" fill="url(#{p}scope)"/><rect x="184" y="118" width="8" height="15" rx="2.4" fill="url(#{p}gold)"/>'
    s += '<rect x="150" y="120" width="5" height="11" rx="2" fill="#8B5E2A"/><path d="M158,122 L182,122" stroke="#FFF3D6" stroke-width="1.6" stroke-linecap="round"/></g>'
    s += sparkle(184, 92, 4)
    # medal
    s += '<path d="M84,184 L88,196 L94,184Z" fill="#8FD3FF"/><path d="M90,184 L94,196 L98,184Z" fill="#FF9AD5"/>'
    s += f'<circle cx="91" cy="199" r="5.4" fill="url(#{p}gold)"/><polygon points="{star5_pts(91, 199, 3, 1.3)}" fill="#fff" opacity=".8"/>'
    # smug face
    s += f'<path d="M76,146 Q84,140 92,146" stroke="{INK}" stroke-width="3.2" fill="none" stroke-linecap="round"/>'
    s += eye(117, 147, 6)
    s += f'<path d="M108,140 Q116,137 125,141" stroke="{INK}" stroke-width="2" fill="none" stroke-linecap="round"/>'
    s += '<path d="M74,134 Q82,128 92,132 M108,128 Q118,122 128,128" stroke="#8A3A6E" stroke-width="2.2" fill="none" stroke-linecap="round"/>'
    s += '<path d="M90,164 Q102,170 114,160" stroke="#7A2E5A" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
    s += blush(p, 72, 160, 6.4, 3.4, .55, "#FF6FA8") + blush(p, 128, 160, 6.4, 3.4, .55, "#FF6FA8")
    # captain hat
    s += f'<path d="M58,104 C54,80 70,68 100,68 C130,68 146,80 142,104 Q100,96 58,104Z" fill="url(#{p}cap)"/>'
    s += '<path d="M68,82 Q82,72 100,72" stroke="#fff" stroke-width="3" fill="none" stroke-linecap="round" opacity=".9"/>'
    s += f'<path d="M60,100 Q100,92 140,100 L140,112 Q100,104 60,112Z" fill="url(#{p}band)"/>'
    s += f'<path d="M62,110 Q100,102 138,110 Q132,122 100,120 Q68,122 62,110Z" fill="#262E5C"/>'
    s += '<path d="M66,112 Q100,106 134,112" stroke="#F0B45C" stroke-width="1.6" fill="none"/>'
    s += f'<circle cx="100" cy="98" r="7" fill="url(#{p}gold)"/>'
    s += '<path d="M100,93 L100,103 M96,96 Q100,104 104,96" stroke="#8B5E2A" stroke-width="1.3" fill="none" stroke-linecap="round"/>'
    s += leaf(93, 99, 180, 13, 4, "#FFE3A3", "#C9923E", "#fff", .3) + leaf(107, 99, 0, 13, 4, "#FFE3A3", "#C9923E", "#fff", .3)
    return s


# ---------------- 8. LUMIWHALE ----------------
def house(x, y, w, h, wall, roof, lit=True):
    s = f'<rect x="{x}" y="{y-h}" width="{w}" height="{h}" rx="1.2" fill="{wall}"/>'
    s += f'<path d="M{x-1.6},{y-h+.6} L{x+w/2},{y-h-w*.55:.1f} L{x+w+1.6},{y-h+.6}Z" fill="{roof}" stroke="{roof}" stroke-width="1.2" stroke-linejoin="round"/>'
    if lit:
        s += f'<rect x="{x+w*.3:.1f}" y="{y-h*.68:.1f}" width="{w*.4:.1f}" height="{h*.36:.1f}" rx=".6" fill="#FFE08A"/>'
    return s


def lumiwhale(p):
    d = (rad(p, "skin", [(0, "#E8F4FF"), (.35, "#A8C8FF"), (.8, "#6F7FD8"), (1, "#4A4FA8")], cx=".3", cy=".22", r=".9") +
         lin(p, "belly", [(0, "#F4F0FF"), (1, "#C9C0F2")], horiz=False) +
         lin(p, "grass", [(0, "#C8F7D8"), (1, "#55B98C")], horiz=False) +
         rad(p, "halo", [(0, "#FFE08A"), (1, "#FFE08A00")], cx=".5", cy=".5", r=".5"))
    body = ("M32,116 C60,62 140,52 178,84 C188,94 194,106 198,118 C204,104 214,92 226,88 "
            "C222,104 214,120 206,130 C216,136 224,148 226,162 C212,158 202,150 196,144 "
            "C192,192 168,236 120,240 C92,242 72,236 64,228 C18,206 12,150 32,116Z")
    s = f'<defs>{d}{common(p)}<clipPath id="{p}wb"><path d="{body}"/></clipPath></defs>'
    s += f'<ellipse cx="104" cy="248" rx="80" ry="8" fill="#04061A" opacity=".4" filter="url(#{p}blur)"/>'
    s += '<g transform="translate(9 49.2) scale(.8)">'
    s += f'<path d="{body}" fill="url(#{p}skin)"/>'
    s += f'<g clip-path="url(#{p}wb)">'
    s += f'<path d="M20,176 C40,214 86,236 140,236 C170,236 190,222 200,200 L230,200 L230,260 L10,260Z" fill="url(#{p}belly)"/>'
    s += '<path d="M44,206 C70,226 110,232 150,228 M58,220 C86,234 120,238 160,232" stroke="#B3A8E8" stroke-width="1.6" fill="none" opacity=".8"/></g>'
    s += '<path d="M40,122 C56,92 94,74 136,70" stroke="#fff" stroke-width="5" fill="none" stroke-linecap="round" opacity=".55"/>'
    s += '<path d="M200,122 C206,110 214,100 222,94" stroke="#E8F4FF" stroke-width="2" fill="none" stroke-linecap="round" opacity=".6"/>'
    s += '<circle cx="150" cy="120" r="5" fill="#E8F4FF" opacity=".4"/><circle cx="172" cy="140" r="3.4" fill="#E8F4FF" opacity=".35"/><circle cx="160" cy="98" r="2.4" fill="#E8F4FF" opacity=".45"/><circle cx="182" cy="112" r="2" fill="#fff" opacity=".5"/>'
    s += '<path d="M120,214 C130,230 150,236 164,232 C156,224 144,214 132,208Z" fill="#5A62C0"/>'
    s += '<path d="M126,214 C134,224 146,230 156,230" stroke="#A8C8FF" stroke-width="1.6" fill="none" stroke-linecap="round" opacity=".7"/>'
    s += '<ellipse cx="66" cy="152" rx="9" ry="10" fill="#2A2A6A" opacity=".25"/>'
    s += eye(66, 150, 8.4, col="#23285A")
    s += '<path d="M54,136 Q64,130 76,134" stroke="#3E4596" stroke-width="2.2" fill="none" stroke-linecap="round" opacity=".7"/>'
    s += '<path d="M28,176 C42,196 72,198 92,186" stroke="#3E4596" stroke-width="3" fill="none" stroke-linecap="round"/>'
    s += blush(p, 86, 172, 9, 4.6, .55)
    # village on the back
    s += f'<path d="M72,80 C92,64 132,56 168,72 L166,80 C132,66 96,72 76,88Z" fill="url(#{p}grass)"/>'
    s += '<path d="M80,78 C100,66 132,60 164,72" stroke="#fff" stroke-width="1.4" fill="none" opacity=".6"/>'
    s += house(86, 76, 11, 10, "#FFE6D6", "#FF9AD5") + house(102, 70, 13, 13, "#E8EBFF", "#8A6CFF") + house(138, 67, 10, 9, "#FFF3D6", "#F0B45C", False)
    s += house(152, 72, 11, 10, "#E6FBF5", "#8FD3FF")
    s += '<rect x="124" y="55" width="2" height="12" rx="1" fill="#8B5E4A"/><circle cx="125" cy="53" r="7" fill="#7EDBA6"/><circle cx="123" cy="51" r="3" fill="#BDF5CF"/>'
    s += '<rect x="168" y="62" width="1.6" height="12" fill="#B9C3E8" transform="rotate(20 168 74)"/>'
    s += f'<circle cx="166" cy="61" r="6" fill="url(#{p}halo)"/><circle cx="166" cy="61" r="2" fill="#FFF3D6"/>'
    s += f'<circle cx="108" cy="60" r="12" fill="url(#{p}halo)" opacity=".5"/>'
    # star-dust spout
    s += '<path d="M96,64 C94,48 88,38 80,32 M100,64 C102,48 110,40 118,36" stroke="#BFEAFF" stroke-width="2.2" fill="none" stroke-linecap="round" opacity=".6"/>'
    s += sparkle(78, 28, 4.4) + sparkle(120, 32, 3.6, .9) + sparkle(98, 22, 3, .8) + sparkle(66, 44, 2.4, .7)
    return s + '</g>'


# ---------------- 9. SPARKY ----------------
def bolt(x, y, sc, rot, col="#FFF3A0", op=1):
    return (f'<g transform="translate({x} {y}) rotate({rot}) scale({sc})" opacity="{op}">'
            f'<path d="M-2,-10 L5,-10 L1,-2 L6,-2 L-4,11 L-1,1 L-6,1Z" fill="{col}" stroke="{col}" stroke-width="1" stroke-linejoin="round"/></g>')


def sparky(p):
    d = (rad(p, "ball", [(0, "#FFFFFF"), (.25, "#FFF3A0"), (.55, "#FFD45C"), (.8, "#FF9AD5"), (1, "#8A6CFF")], cx=".36", cy=".3", r=".8") +
         rad(p, "aura", [(0, "#FFF3A0"), (.5, "#8FD3FF66"), (1, "#8FD3FF00")], cx=".5", cy=".5", r=".5"))
    s = f'<defs>{d}{common(p)}</defs>' + ground(p, 100, 246, 62, .8)
    s += f'<circle cx="100" cy="166" r="64" fill="url(#{p}aura)" opacity=".55"/>'
    # speed lines (in a hurry, dashing right)
    s += '<path d="M22,150 L52,150 M14,168 L46,168 M26,186 L52,186" stroke="#E8EBFF" stroke-width="2.4" stroke-linecap="round" opacity=".5"/>'
    # crackle spikes around the ball
    for i, (a, col) in enumerate(((-80, "#FFF3A0"), (-30, "#8FD3FF"), (20, "#FF9AD5"), (70, "#FFF3A0"), (130, "#8FD3FF"), (180, "#FF9AD5"), (230, "#FFF3A0"))):
        r = math.radians(a)
        s += bolt(100 + 52 * math.cos(r), 166 + 52 * math.sin(r), 1.15, a + 90, col)
    s += f'<g filter="url(#{p}glow)" opacity=".7"><circle cx="100" cy="166" r="40" fill="#FFE08A"/></g>'
    s += f'<circle cx="100" cy="166" r="38" fill="url(#{p}ball)"/>'
    # inner color swirl = mood shift
    s += '<path d="M70,176 C80,196 118,200 132,180" stroke="#8FD3FF" stroke-width="5" fill="none" stroke-linecap="round" opacity=".55"/>'
    s += '<path d="M126,142 C134,152 136,164 134,172" stroke="#FF9AD5" stroke-width="4" fill="none" stroke-linecap="round" opacity=".6"/>'
    s += '<ellipse cx="86" cy="144" rx="12" ry="7" fill="#fff" opacity=".85" transform="rotate(-35 86 144)"/><circle cx="100" cy="136" r="2.6" fill="#fff"/>'
    # hasty face: eager slanted brows, open shouting mouth, sweat
    s += eye(88, 164, 5.6, look=(1, 0)) + eye(112, 164, 5.6, look=(1, 0))
    s += '<path d="M80,152 L94,156 M120,152 L106,156" stroke="#8A4A1E" stroke-width="2.4" stroke-linecap="round"/>'
    s += '<path d="M92,176 Q100,174 108,176 Q107,188 100,188 Q93,188 92,176Z" fill="#7A2E3A"/><path d="M95,184 Q100,181 105,184 Q100,187 95,184Z" fill="#FF8FA8"/>'
    s += blush(p, 78, 176, 5.4, 3, .6) + blush(p, 122, 176, 5.4, 3, .6)
    s += '<path d="M134,128 C137,134 140,137 140,141 C140,145 137,146 134,146 C131,146 128,145 128,141 C128,137 131,134 134,128Z" fill="#BFEAFF"/>'
    # tiny bolt arms
    s += bolt(56, 172, 1.3, -60, "#FFE08A") + bolt(146, 158, 1.3, 50, "#FFE08A")
    # mood colour dots orbiting
    s += '<circle cx="150" cy="110" r="4" fill="#FFF3A0"/><circle cx="162" cy="122" r="3.4" fill="#8FD3FF"/><circle cx="168" cy="138" r="2.8" fill="#FF9AD5"/>'
    s += sparkle(48, 116, 4) + sparkle(152, 214, 3.4, .8)
    return s


# ---------------- 10. LEPTO ----------------
def lepto(p):
    d = (rad(p, "skin", [(0, "#E8FFF6"), (.45, "#8FE0C8"), (.85, "#3E9A94"), (1, "#2A6E70")], cx=".35", cy=".28", r=".8") +
         lin(p, "skinH", [(0, "#A8F0DA"), (1, "#3E9A94")]) +
         lin(p, "belly", [(0, "#FFF6DE"), (1, "#F2D6A0")]) +
         lin(p, "belt", [(0, "#A9765F"), (1, "#5E3B2E")], horiz=False) +
         lin(p, "gold", GOLD_H) + lin(p, "metal", METAL) +
         rad(p, "lens", [(0, "#FFFFFF"), (.45, "#FFE08A"), (1, "#D08A3E")], cx=".35", cy=".3", r=".8") +
         rad(p, "ore", [(0, "#F2ECFF"), (.5, "#B39CFF"), (1, "#5E44C2")], cx=".35", cy=".3", r=".8"))
    s = f'<defs>{d}{common(p)}</defs>' + ground(p, 96, 246, 96)
    # tail curling up with wrench at tip
    s += '<path d="M118,218 C150,226 170,214 168,190 C166,174 152,170 148,160" stroke="#2A6E70" stroke-width="15" fill="none" stroke-linecap="round"/>'
    s += f'<path d="M118,218 C150,226 170,214 168,190 C166,174 152,170 148,160" stroke="url(#{p}skinH)" stroke-width="12" fill="none" stroke-linecap="round"/>'
    s += '<path d="M134,222 C150,222 160,214 162,200" stroke="#E8FFF6" stroke-width="2" fill="none" stroke-linecap="round" opacity=".6"/>'
    s += f'<g transform="rotate(-20 148 150)"><rect x="145" y="132" width="6" height="26" rx="3" fill="url(#{p}metal)"/>'
    s += '<path d="M148,134 m-9,0 a9,9 0 1 1 18,0 l-5,0 0,-6 -8,0 0,6Z" fill="#C9D1F2"/><path d="M141,128 a8,8 0 0 1 6,-4" stroke="#fff" stroke-width="1.6" fill="none" stroke-linecap="round"/></g>'
    # legs
    s += '<path d="M80,214 Q76,232 72,240 L90,240 Q92,228 94,216Z" fill="#3E9A94"/><path d="M104,214 Q108,230 112,240 L128,240 Q122,226 118,214Z" fill="#2A6E70"/>'
    s += '<ellipse cx="80" cy="241" rx="11" ry="4.4" fill="#3E9A94"/><ellipse cx="120" cy="241" rx="11" ry="4.4" fill="#2A6E70"/>'
    # body
    s += f'<path d="M98,142 C124,142 130,172 128,198 C126,218 112,224 98,224 C84,224 68,218 66,198 C64,172 72,142 98,142Z" fill="url(#{p}skin)"/>'
    s += f'<path d="M98,156 C112,156 116,176 114,196 C112,212 104,216 98,216 C92,216 82,212 80,196 C78,176 84,156 98,156Z" fill="url(#{p}belly)"/>'
    s += ''.join(f'<path d="M84,{y} Q98,{y+3} 112,{y}" stroke="#E0BE80" stroke-width="1.2" fill="none" opacity=".7"/>' for y in (170, 182, 194))
    s += '<path d="M72,176 C72,162 78,152 86,148" stroke="#fff" stroke-width="2.6" fill="none" stroke-linecap="round" opacity=".7"/>'
    # tool belt
    s += f'<path d="M66,196 Q98,206 128,196 L128,206 Q98,216 66,206Z" fill="url(#{p}belt)"/>'
    s += f'<rect x="92" y="199" width="11" height="9" rx="2" fill="url(#{p}gold)"/>'
    s += '<rect x="70" y="200" width="10" height="13" rx="2.4" fill="#8B5E4A"/><rect x="71" y="194" width="2.6" height="9" rx="1" fill="#F0B45C"/><rect x="75" y="192" width="2.6" height="11" rx="1" fill="#C9D1F2"/>'
    s += '<rect x="112" y="200" width="11" height="12" rx="2.4" fill="#8B5E4A"/><path d="M117,200 L117,190 M114,190 L120,190" stroke="#C9D1F2" stroke-width="2.2" stroke-linecap="round"/>'
    # arms: one holding a glowing ore crystal, other on hip
    s += '<path d="M70,164 Q56,176 62,192" stroke="#3E9A94" stroke-width="9" fill="none" stroke-linecap="round"/><circle cx="63" cy="194" r="5" fill="#8FE0C8"/>'
    s += '<path d="M124,164 Q138,170 140,184" stroke="#2A6E70" stroke-width="9" fill="none" stroke-linecap="round"/>'
    s += f'<circle cx="142" cy="186" r="12" fill="#B39CFF" opacity=".35" filter="url(#{p}glow)"/>'
    ore = [(142, 172), (152, 182), (148, 196), (136, 196), (132, 182)]
    s += facet_fan(ore, (141, 184), "#F2ECFF", "#5E44C2")
    s += '<circle cx="140" cy="190" r="5" fill="#8FE0C8"/>'
    # head
    s += f'<path d="M62,112 C58,86 80,72 104,74 C130,76 142,92 138,110 C134,128 116,138 98,138 C78,138 64,130 62,112Z" fill="url(#{p}skin)"/>'
    s += '<path d="M70,98 C74,86 86,78 98,78" stroke="#fff" stroke-width="3" fill="none" stroke-linecap="round" opacity=".75"/>'
    s += '<circle cx="118" cy="122" r="2.4" fill="#2A6E70" opacity=".5"/><circle cx="126" cy="116" r="1.8" fill="#2A6E70" opacity=".5"/><circle cx="72" cy="124" r="2" fill="#2A6E70" opacity=".4"/>'
    # gruff craftsman face: flat half-lidded eyes, short frown
    s += eye(86, 108, 5.4) + eye(114, 108, 5.4)
    s += '<path d="M78,103 L94,103 M106,103 L122,103" stroke="#2A6E70" stroke-width="5" stroke-linecap="round"/>'
    s += '<path d="M78,100 L93,98 M107,98 L122,100" stroke="#1E4E50" stroke-width="2" stroke-linecap="round"/>'
    s += '<path d="M90,126 Q100,123 110,126" stroke="#1E4E50" stroke-width="2.4" fill="none" stroke-linecap="round"/>'
    s += '<circle cx="93" cy="118" r="1.1" fill="#1E4E50"/><circle cx="107" cy="118" r="1.1" fill="#1E4E50"/>'
    s += blush(p, 76, 120, 5, 2.8, .4) + blush(p, 124, 120, 5, 2.8, .4)
    # goggles pushed up on forehead
    s += '<path d="M64,90 Q100,76 136,90" stroke="#5E3B2E" stroke-width="5" fill="none"/>'
    for gx in (86, 114):
        s += f'<circle cx="{gx}" cy="84" r="11" fill="url(#{p}gold)"/><circle cx="{gx}" cy="84" r="7.6" fill="url(#{p}lens)"/>'
        s += f'<path d="M{gx-5},81 a6,6 0 0 1 4,-4" stroke="#fff" stroke-width="1.8" fill="none" stroke-linecap="round"/>'
    s += '<rect x="96" y="82" width="8" height="4" rx="2" fill="#B9772F"/>'
    s += sparkle(160, 120, 3.4, .8)
    return s


# ---------------- 11. ECHOLING ----------------
def echoling(p):
    d = (rad(p, "body", [(0, "#FFFFFF"), (.5, "#D8D0FF"), (1, "#8FB6FF")], cx=".38", cy=".3", r=".85") +
         lin(p, "fade", [(0, "#FFFFFF"), (.6, "#FFFFFF"), (1, "#FFFFFF00")], horiz=False) +
         lin(p, "gold", GOLD_H))
    s = f'<defs>{d}{common(p)}<mask id="{p}m"><rect x="0" y="0" width="200" height="260" fill="url(#{p}fade)"/></mask></defs>'
    s += ground(p, 100, 246, 54, .45)
    body = "M100,96 C134,96 146,124 146,154 C146,180 140,200 146,224 C134,220 128,232 118,226 C110,234 100,226 92,232 C84,226 74,234 66,224 C58,226 56,212 56,200 C58,176 54,170 54,154 C54,124 66,96 100,96Z"
    # echo copies trailing to the right
    s += f'<g opacity=".18" transform="translate(26 -6)" mask="url(#{p}m)"><path d="{body}" fill="#B39CFF"/></g>'
    s += f'<g opacity=".28" transform="translate(13 -3)" mask="url(#{p}m)"><path d="{body}" fill="#8FD3FF"/></g>'
    s += f'<g opacity=".88" mask="url(#{p}m)"><path d="{body}" fill="url(#{p}body)"/></g>'
    s += '<path d="M62,150 C62,126 74,106 92,102" stroke="#fff" stroke-width="4" fill="none" stroke-linecap="round" opacity=".7"/>'
    s += '<path d="M142,150 C142,170 138,188 140,204" stroke="#8FD3FF" stroke-width="2" fill="none" stroke-linecap="round" opacity=".5"/>'
    s += f'<circle cx="100" cy="176" r="10" fill="#fff" opacity=".45" filter="url(#{p}glow)"/>'
    # wistful face: looking up and away, small soft smile
    s += eye(86, 144, 5.2, look=(1.2, -1.2), col="#4A3E7A") + eye(112, 144, 5.2, look=(1.2, -1.2), col="#4A3E7A")
    s += '<path d="M80,133 Q86,131 92,134 M106,134 Q112,131 118,133" stroke="#6E5EB0" stroke-width="1.6" fill="none" stroke-linecap="round" transform="rotate(0)"/>'
    s += '<path d="M80,134 L92,131 M106,131 L118,134" stroke="#6E5EB0" stroke-width="1.6" stroke-linecap="round"/>'
    s += '<path d="M94,160 Q100,163 106,160" stroke="#6E5EB0" stroke-width="2" fill="none" stroke-linecap="round"/>'
    s += blush(p, 76, 156, 6, 3.2, .45, "#C9A8FF") + blush(p, 124, 156, 6, 3.2, .45, "#C9A8FF")
    # wisp arms cradling an old locket (relic)
    s += '<path d="M60,176 Q74,196 92,192" stroke="#D8D0FF" stroke-width="7" fill="none" stroke-linecap="round" opacity=".8"/>'
    s += '<path d="M140,176 Q126,196 108,192" stroke="#C2C8FF" stroke-width="7" fill="none" stroke-linecap="round" opacity=".8"/>'
    s += '<path d="M100,176 L100,184" stroke="#F0B45C" stroke-width="1.2"/>'
    s += f'<ellipse cx="100" cy="192" rx="8" ry="9" fill="url(#{p}gold)"/><ellipse cx="100" cy="192" rx="4.6" ry="5.4" fill="#FFF3D6"/>'
    s += '<path d="M98,190 q2,-3 4,0 q-2,4 -2,4 q0,0 -2,-4Z" fill="#FF9AD5"/>'
    # echo ripples
    s += '<path d="M152,124 A20,20 0 0 1 152,156 M162,116 A30,30 0 0 1 162,164 M172,110 A40,40 0 0 1 172,170" stroke="#C9C0FF" stroke-width="2" fill="none" stroke-linecap="round" opacity=".55"/>'
    s += '<text x="168" y="100" font-family="system-ui,sans-serif" font-weight="700" font-size="9" fill="#C9C0FF" opacity=".7">…요</text>'
    s += '<text x="178" y="90" font-family="system-ui,sans-serif" font-weight="700" font-size="7" fill="#C9C0FF" opacity=".45">…요</text>'
    s += sparkle(56, 104, 3.4, .7) + sparkle(46, 190, 2.6, .5)
    return s


# ---------------- 12. OWLPROF ----------------
def owlprof(p):
    d = (rad(p, "feath", [(0, "#FFF0DC"), (.45, "#D9B08C"), (.85, "#9A6E52"), (1, "#6E4A38")], cx=".35", cy=".28", r=".8") +
         lin(p, "cape", [(0, "#A890FF"), (.5, "#6E52D6"), (1, "#3E2E8A")]) +
         lin(p, "chest", [(0, "#FFFAF0"), (1, "#EED8BC")], horiz=False) +
         lin(p, "gold", GOLD_H) + lin(p, "metal", METAL))
    s = f'<defs>{d}{common(p)}</defs>' + ground(p, 100, 246, 110)
    # book stack
    books = [(64, 228, 72, 12, "#FF9AD5", "#C45C9C"), (70, 216, 62, 12, "#8FD3FF", "#4F86C8"), (66, 204, 66, 12, "#F0B45C", "#B9772F")]
    for x, y, w, h, c1, c2 in books:
        s += f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="2.4" fill="{c2}"/><rect x="{x}" y="{y}" width="{w}" height="{h*.45:.1f}" rx="2" fill="{c1}"/>'
        s += f'<rect x="{x+w-10}" y="{y+1.5}" width="7" height="{h-3}" rx="1" fill="#FFF6DE"/><path d="M{x+6},{y+h*.7:.1f} L{x+w-16},{y+h*.7:.1f}" stroke="#fff" stroke-width="1" opacity=".5"/>'
    # cape behind
    s += f'<path d="M58,124 C40,160 42,200 56,206 L144,206 C158,200 160,160 142,124 Q100,110 58,124Z" fill="url(#{p}cape)"/>'
    for (x1, y1), (x2, y2) in (((52, 160), (60, 180)), ((60, 180), (54, 196)), ((146, 150), (140, 172)), ((140, 172), (150, 190))):
        s += f'<path d="M{x1},{y1} L{x2},{y2}" stroke="#F0B45C" stroke-width=".9" opacity=".7"/>'
    for x, y, r in ((52, 160, 2), (60, 180, 2.4), (54, 196, 1.8), (146, 150, 2.2), (140, 172, 1.8), (150, 190, 2.4)):
        s += f'<polygon points="{star5_pts(x, y, r*1.6, r*.7)}" fill="#FFE08A"/>'
    # round body
    s += f'<ellipse cx="100" cy="150" rx="40" ry="50" fill="url(#{p}feath)"/>'
    s += f'<ellipse cx="100" cy="166" rx="26" ry="32" fill="url(#{p}chest)"/>'
    s += ''.join(f'<path d="M{x-4},{y} q4,4 8,0" stroke="#D9B08C" stroke-width="1.3" fill="none"/>' for x, y in ((92, 156), (108, 156), (100, 166), (92, 176), (108, 176), (100, 186)))
    # ear tufts
    s += '<path d="M66,100 L62,74 L82,92Z" fill="#9A6E52"/><path d="M134,100 L138,74 L118,92Z" fill="#6E4A38"/>'
    s += '<path d="M66,98 L64,80 L76,92Z" fill="#D9B08C"/>'
    # face disc
    s += '<path d="M100,104 C116,92 138,100 136,120 C134,138 116,140 100,132 C84,140 66,138 64,120 C62,100 84,92 100,104Z" fill="#FFF0DC"/>'
    s += '<path d="M72,108 C74,100 82,96 90,98" stroke="#fff" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".8"/>'
    # round glasses
    s += eye(84, 118, 5.6) + eye(116, 118, 5.6)
    s += f'<circle cx="84" cy="118" r="12" fill="#BFEAFF" opacity=".18"/><circle cx="116" cy="118" r="12" fill="#BFEAFF" opacity=".18"/>'
    s += f'<circle cx="84" cy="118" r="12" fill="none" stroke="url(#{p}gold)" stroke-width="2.4"/><circle cx="116" cy="118" r="12" fill="none" stroke="url(#{p}gold)" stroke-width="2.4"/>'
    s += '<path d="M96,117 Q100,114 104,117" stroke="#F0B45C" stroke-width="2" fill="none"/>'
    s += '<path d="M76,112 a9,9 0 0 1 6,-4 M108,112 a9,9 0 0 1 6,-4" stroke="#fff" stroke-width="1.6" fill="none" stroke-linecap="round" opacity=".9"/>'
    # beak (open, mid-lecture)
    s += '<path d="M94,130 L106,130 L100,140Z" fill="#F0B45C"/><path d="M95,133 L105,133 L100,138Z" fill="#9A4F3C"/>'
    s += blush(p, 72, 132, 5, 2.8, .5) + blush(p, 128, 132, 5, 2.8, .5)
    # wings: one raised pointing (lecturing), one holding an open book
    s += f'<path d="M62,140 C44,130 40,112 46,100 C54,108 62,120 70,132Z" fill="url(#{p}feath)"/>'
    s += '<path d="M46,100 L44,92" stroke="#9A6E52" stroke-width="3" stroke-linecap="round"/>'
    s += '<path d="M138,150 C152,160 150,176 136,184 L124,176Z" fill="#9A6E52"/>'
    s += '<path d="M116,180 L136,170 L150,184 L130,194Z" fill="#FFF6DE"/><path d="M130,194 L150,184 L152,188 L132,198Z" fill="#8A6CFF"/>'
    s += '<path d="M122,180 L134,174 M125,184 L137,178 M128,188 L140,182" stroke="#B9C3E8" stroke-width="1"/>'
    # cape clasp
    s += f'<circle cx="100" cy="142" r="5" fill="url(#{p}gold)"/><polygon points="{star5_pts(100, 142, 3, 1.3)}" fill="#fff" opacity=".8"/>'
    # long speech bubble
    s += '<path d="M128,62 h50 a8,8 0 0 1 8,8 v22 a8,8 0 0 1 -8,8 h-36 l-10,8 2,-8 h-6 a8,8 0 0 1 -8,-8 v-22 a8,8 0 0 1 8,-8Z" fill="#E8EBFF"/>'
    s += ''.join(f'<rect x="128" y="{y}" width="{w}" height="3" rx="1.5" fill="#9AA3D6"/>' for y, w in ((70, 48), (77, 42), (84, 48), (91, 30)))
    s += '<text x="166" y="96" font-family="system-ui,sans-serif" font-weight="800" font-size="8" fill="#8A6CFF">…</text>'
    return s


# ---------------- 13. OLDLUMEN ----------------
def oldlumen(p):
    d = (rad(p, "shell", [(0, "#E6FBF5"), (.4, "#9FD9C0"), (.85, "#4E9484"), (1, "#2E6458")], cx=".35", cy=".25", r=".85") +
         rad(p, "skin", [(0, "#F4F6E6"), (.55, "#C8D9A8"), (1, "#8AA070")], cx=".35", cy=".3", r=".8") +
         lin(p, "scarf", [(0, "#B39CFF"), (.5, "#8A6CFF"), (1, "#5E44C2")], horiz=False) +
         lin(p, "gold", GOLD_H) + lin(p, "metal", METAL) +
         rad(p, "halo", [(0, "#FFE08A"), (.4, "#FFE08A66"), (1, "#FFE08A00")], cx=".5", cy=".5", r=".5") +
         lin(p, "cane", [(0, "#C99A82"), (1, "#6E4636")]))
    s = f'<defs>{d}{common(p)}</defs>' + ground(p, 108, 246, 130)
    # lamp halo
    s += f'<circle cx="122" cy="96" r="46" fill="url(#{p}halo)"/>'
    # back legs
    s += '<ellipse cx="146" cy="232" rx="12" ry="10" fill="#8AA070"/><ellipse cx="70" cy="234" rx="11" ry="9" fill="#9AB080"/>'
    # tail
    s += '<path d="M168,214 Q182,216 184,224 Q176,224 166,222Z" fill="#8AA070"/>'
    # shell
    s += f'<path d="M58,214 C56,160 86,130 124,130 C162,130 180,166 176,214 Q118,226 58,214Z" fill="url(#{p}shell)"/>'
    hexes = [(98, 170), (124, 160), (150, 170), (86, 196), (112, 190), (138, 190), (162, 198)]
    for hx, hy in hexes:
        pts = " ".join(f"{hx + 11*math.cos(math.radians(a)):.1f},{hy + 9*math.sin(math.radians(a)):.1f}" for a in range(0, 360, 60))
        s += f'<polygon points="{pts}" fill="#2E6458" opacity=".22" stroke="#E6FBF5" stroke-width="1.2" stroke-opacity=".4"/>'
    s += '<path d="M56,214 Q118,230 178,214 L176,222 Q118,238 58,222Z" fill="#C8D9A8"/>'
    s += '<path d="M72,176 C80,154 98,140 118,136" stroke="#fff" stroke-width="3.4" fill="none" stroke-linecap="round" opacity=".7"/>'
    # lighthouse lamp on shell
    s += f'<rect x="114" y="112" width="16" height="22" rx="2" fill="url(#{p}metal)"/>'
    s += '<path d="M114,118 L130,118 M114,126 L130,126" stroke="#FF9AD5" stroke-width="3"/>'
    s += f'<rect x="112" y="86" width="20" height="24" rx="4" fill="#FFF3D6" opacity=".9"/>'
    s += f'<circle cx="122" cy="98" r="7" fill="#FFE08A"/><circle cx="122" cy="98" r="11" fill="#FFE08A" opacity=".55" filter="url(#{p}glow)"/>'
    s += '<path d="M114,88 L114,108 M130,88 L130,108" stroke="#B9C3E8" stroke-width="2"/>'
    s += f'<path d="M108,88 L136,88 L122,74Z" fill="url(#{p}gold)" stroke="#F0B45C" stroke-width="1.6" stroke-linejoin="round"/><circle cx="122" cy="72" r="2.4" fill="#F0B45C"/>'
    s += '<rect x="108" y="108" width="28" height="4" rx="2" fill="#6E79AA"/>'
    s += '<path d="M136,94 L170,84 L170,104Z M108,94 L74,84 L74,104Z" fill="#FFE08A" opacity=".18"/>'
    # front legs
    s += '<rect x="72" y="214" width="16" height="26" rx="7" fill="url(#{0}skin)"/><rect x="124" y="214" width="16" height="26" rx="7" fill="#9AB080"/>'.format(p)
    # neck + head (front left)
    s += f'<path d="M66,196 C60,176 56,164 52,150 L76,146 C80,162 84,176 86,194Z" fill="url(#{p}skin)"/>'
    s += f'<ellipse cx="60" cy="134" rx="30" ry="25" fill="url(#{p}skin)"/>'
    s += '<path d="M38,124 C42,114 52,108 62,108" stroke="#fff" stroke-width="2.6" fill="none" stroke-linecap="round" opacity=".75"/>'
    s += '<path d="M48,154 q4,2 8,0 M44,148 q3,2 6,0" stroke="#8AA070" stroke-width="1.2" fill="none"/>'
    # kind closed eyes, bushy white brows, little beard
    s += f'<path d="M42,132 Q48,137 54,132 M66,132 Q72,137 78,132" stroke="{INK}" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
    s += '<path d="M38,126 Q46,118 56,124 M64,124 Q74,118 82,126" stroke="#FFFFFF" stroke-width="4" fill="none" stroke-linecap="round"/>'
    s += '<path d="M54,146 Q60,149 66,146" stroke="#5E6A40" stroke-width="2" fill="none" stroke-linecap="round"/>'
    s += '<path d="M54,152 Q60,166 66,152 Q60,156 54,152Z" fill="#F2F5FF"/>'
    s += blush(p, 40, 142, 5, 2.8, .5) + blush(p, 80, 142, 5, 2.8, .5)
    # purple scarf (like Yuri's grandma keepsake)
    s += f'<path d="M48,166 Q66,178 86,168 L88,178 Q66,190 46,176Z" fill="url(#{p}scarf)"/>'
    s += f'<path d="M80,174 Q86,190 82,202 L74,198 Q78,188 72,178Z" fill="url(#{p}scarf)"/>'
    # walking cane
    s += f'<rect x="32" y="166" width="5" height="74" rx="2.5" fill="url(#{p}cane)"/><path d="M34.5,168 C34,156 46,154 46,164" stroke="#A9765F" stroke-width="5" fill="none" stroke-linecap="round"/>'
    s += '<ellipse cx="40" cy="190" rx="9" ry="6" fill="#B8CC98"/>'
    return s


# ---------------- 14. NOVA ----------------
def nova(p):
    d = (rad(p, "star", [(0, "#FFFFFF"), (.4, "#FFF3C4"), (.8, "#FFD06A"), (1, "#F0A04C")], cx=".38", cy=".32", r=".75") +
         rad(p, "halo", [(0, "#FFF3C4"), (.35, "#FFD06A88"), (.7, "#B39CFF33"), (1, "#8FD3FF00")], cx=".5", cy=".5", r=".5"))
    s = f'<defs>{d}{common(p)}</defs>' + ground(p, 100, 246, 40, .55)
    cx, cy = 100, 166
    s += f'<circle cx="{cx}" cy="{cy}" r="70" fill="url(#{p}halo)"/>'
    # faint fusion-core orbit (mystery link)
    s += f'<ellipse cx="{cx}" cy="{cy}" rx="58" ry="16" fill="none" stroke="#B39CFF" stroke-width="1.4" opacity=".55" transform="rotate(-22 {cx} {cy})"/>'
    s += f'<circle cx="{cx+50}" cy="{cy-26}" r="3" fill="#8FD3FF"/>'
    # star body (rounded 5-point)
    s += f'<polygon points="{star5_pts(cx+1.6, cy+3, 34, 19)}" fill="#C9792E" stroke="#C9792E" stroke-width="10" stroke-linejoin="round"/>'
    s += f'<polygon points="{star5_pts(cx, cy, 34, 19)}" fill="url(#{p}star)" stroke="#FFE08A" stroke-width="10" stroke-linejoin="round"/>'
    s += f'<polygon points="{star5_pts(cx, cy, 30, 17)}" fill="url(#{p}star)"/>'
    s += f'<ellipse cx="{cx-12}" cy="{cy-18}" rx="6" ry="3.4" fill="#fff" opacity=".9" transform="rotate(-40 {cx-12} {cy-18})"/>'
    # gentle face
    s += eye(cx - 9, cy + 1, 3.6, col="#5A3A2A") + eye(cx + 9, cy + 1, 3.6, col="#5A3A2A")
    s += f'<path d="M{cx-3},{cy+10} Q{cx},{cy+12.6} {cx+3},{cy+10}" stroke="#8A4A2A" stroke-width="1.6" fill="none" stroke-linecap="round"/>'
    s += blush(p, cx - 16, cy + 9, 4, 2.4, .6) + blush(p, cx + 16, cy + 9, 4, 2.4, .6)
    # talking in twinkles
    s += sparkle(cx + 40, cy - 40, 7) + sparkle(cx + 56, cy - 58, 4.4, .85) + sparkle(cx + 30, cy - 62, 3, .7)
    s += sparkle(cx - 46, cy - 30, 3.4, .7) + sparkle(cx - 38, cy + 40, 2.6, .6) + sparkle(cx + 44, cy + 34, 3, .6)
    s += f'<polygon points="{star5_pts(cx-52, cy+6, 3.4, 1.5)}" fill="#FFE08A" opacity=".8"/><polygon points="{star5_pts(cx+62, cy-8, 2.6, 1.1)}" fill="#FFB3E0" opacity=".8"/>'
    return s


# ---------------- output ----------------
CHARS = [
    ("tinkerbot", "틴커봇", tinkerbot, "40 114 120 96"),
    ("porong", "뽀롱이", porong, "35 134 130 104"),
    ("pengla", "펭글라", pengla, "46 52 108 86"),
    ("fros", "프로스", fros, "40 102 120 96"),
    ("murimuri", "무리무리", murimuri, "40 92 120 96"),
    ("kkumul", "꾸물 상단", kkumul, "13 108 110 88"),
    ("octo", "옥토 선장", octo, "40 100 120 96"),
    ("lumiwhale", "루미웨일", lumiwhale, "13 129 100 80"),
    ("sparky", "스파키", sparky, "45 124 110 88"),
    ("lepto", "렙토", lepto, "40 66 120 96"),
    ("echoling", "에코링", echoling, "36 94 128 102"),
    ("owlprof", "부엉 교수", owlprof, "45 76 110 88"),
    ("oldlumen", "올드 루멘", oldlumen, "5 96 110 88"),
    ("nova", "노바", nova, "50 126 100 80"),
]


def svgdoc(vb, body, w, h):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}" width="{w}" height="{h}">\n{body}\n</svg>\n'


def main(only=None, out="customers-all", title="손님 종족 14종"):
    os.makedirs(CH, exist_ok=True)
    tiles_full, tiles_face = [], []
    for key, name, fn, face_vb in CHARS:
        if only and key not in only:
            continue
        a = key[:3]
        open(os.path.join(CH, f"{key}.svg"), "w").write(svgdoc("0 0 200 260", fn(f"c{a}_"), 400, 520))
        open(os.path.join(CH, f"{key}-face.svg"), "w").write(svgdoc(face_vb, fn(f"f{a}_"), 400, 320))
        tiles_full.append(f'<div class="t"><svg viewBox="0 0 200 260">{fn(f"pc{a}_")}</svg><div class="n">{name} · {key}</div></div>')
        tiles_face.append(f'<div class="t f"><svg viewBox="{face_vb}">{fn(f"pf{a}_")}</svg><div class="n">{name} 얼굴</div></div>')
    html = f'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>Merge Orbit {title}</title><style>
body{{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}}
h3{{font-size:15px;margin:8px 0}}
.row{{display:flex;flex-wrap:wrap;gap:10px;align-items:flex-end;background:#141833;border-radius:16px;padding:12px;max-width:1000px}}
.t{{width:228px;background:linear-gradient(160deg,#2A3260,#232A52 45%,#1C2246);border-radius:14px;padding:4px 4px 8px;text-align:center;overflow:hidden}}
.t svg{{width:100%;height:auto;display:block}}.f{{width:148px}}.n{{font-size:12px;color:#CFD6FF}}
</style></head><body>
<h3>{title} · 전신 (입체 v2)</h3><div class="row">{"".join(tiles_full)}</div>
<h3>주문 카드용 얼굴</h3><div class="row">{"".join(tiles_face)}</div>
</body></html>'''
    hp = os.path.join(R, "previews", out + ".html")
    open(hp, "w").write(html)
    subprocess.run(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars", f"--window-size=1040,{170 + ((len(tiles_full)+3)//4)*335 + ((len(tiles_face)+5)//6)*142}",
                    "--screenshot=" + os.path.join(R, "previews", out + ".png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    print("ok")


if __name__ == "__main__":
    main(sys.argv[1:] or None)
