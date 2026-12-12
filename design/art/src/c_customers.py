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
    s = f'<defs>{d}{common(p)}</defs>'
    s += f'<ellipse cx="110" cy="250" rx="100" ry="9" fill="#04061A" opacity=".4" filter="url(#{p}blur)"/>'
    # body: head enters from the right, too big to fit
    body = "M214,66 C160,56 70,58 32,116 C12,150 18,206 64,228 C104,246 170,246 214,240Z"
    s += f'<path d="{body}" fill="url(#{p}skin)"/>'
    # belly pleats
    s += f'<path d="M30,176 C40,214 86,236 140,238 C170,240 196,238 214,236 L214,244 C170,250 100,250 64,232 C40,220 30,200 30,176Z" fill="url(#{p}belly)"/>'
    s += '<path d="M44,206 C70,226 110,232 150,232 M58,220 C86,234 120,238 160,238" stroke="#B3A8E8" stroke-width="1.6" fill="none" opacity=".8"/>'
    # rim light + gloss
    s += '<path d="M40,122 C56,92 94,74 136,70" stroke="#fff" stroke-width="5" fill="none" stroke-linecap="round" opacity=".55"/>'
    s += '<circle cx="150" cy="120" r="5" fill="#E8F4FF" opacity=".4"/><circle cx="176" cy="140" r="3.4" fill="#E8F4FF" opacity=".35"/><circle cx="160" cy="98" r="2.4" fill="#E8F4FF" opacity=".45"/><circle cx="190" cy="112" r="2" fill="#fff" opacity=".5"/>'
    # flipper
    s += '<path d="M120,214 C130,230 150,236 164,232 C156,224 144,214 132,208Z" fill="#5A62C0"/>'
    s += '<path d="M126,214 C134,224 146,230 156,230" stroke="#A8C8FF" stroke-width="1.6" fill="none" stroke-linecap="round" opacity=".7"/>'
    # gentle eye + smile
    s += '<ellipse cx="66" cy="152" rx="9" ry="10" fill="#2A2A6A" opacity=".25"/>'
    s += eye(66, 150, 8.4, col="#23285A")
    s += '<path d="M54,136 Q64,130 76,134" stroke="#3E4596" stroke-width="2.2" fill="none" stroke-linecap="round" opacity=".7"/>'
    s += '<path d="M28,176 C42,196 72,198 92,186" stroke="#3E4596" stroke-width="3" fill="none" stroke-linecap="round"/>'
    s += blush(p, 86, 172, 9, 4.6, .55)
    # village on the back
    s += '<path d="M78,72 C104,60 160,58 214,64 L214,74 C170,68 120,70 82,80Z" fill="url(#{0}grass)"/>'.format(p)
    s += '<path d="M90,72 C120,63 166,61 212,65" stroke="#fff" stroke-width="1.4" fill="none" opacity=".6"/>'
    s += house(98, 72, 11, 10, "#FFE6D6", "#FF9AD5") + house(114, 69, 13, 13, "#E8EBFF", "#8A6CFF") + house(146, 66, 10, 9, "#FFF3D6", "#F0B45C", False)
    s += house(176, 67, 12, 11, "#E6FBF5", "#8FD3FF") + house(196, 67, 9, 8, "#FFE6D6", "#FF9AD5")
    s += '<rect x="134" y="54" width="2" height="14" rx="1" fill="#8B5E4A"/><circle cx="135" cy="52" r="7" fill="#7EDBA6"/><circle cx="133" cy="50" r="3" fill="#BDF5CF"/>'
    s += '<rect x="164" y="54" width="1.6" height="13" fill="#B9C3E8"/>'
    s += f'<circle cx="164.8" cy="53" r="6" fill="url(#{p}halo)"/><circle cx="164.8" cy="53" r="2" fill="#FFF3D6"/>'
    s += f'<circle cx="120" cy="60" r="12" fill="url(#{p}halo)" opacity=".5"/>'
    # tiny dome greenhouse
    s += '<path d="M156,67 A6,6 0 0 1 168,67Z" fill="#BFEAFF" opacity=".8"/>'
    # star-dust spout
    s += '<path d="M106,60 C104,44 98,34 90,28 M110,60 C112,44 120,36 128,32" stroke="#BFEAFF" stroke-width="2.2" fill="none" stroke-linecap="round" opacity=".6"/>'
    s += sparkle(88, 24, 4.4) + sparkle(130, 28, 3.6, .9) + sparkle(108, 18, 3, .8) + sparkle(76, 40, 2.4, .7)
    return s


# ---------------- output ----------------
CHARS = [
    ("tinkerbot", "틴커봇", tinkerbot, "35 100 130 104"),
    ("porong", "뽀롱이", porong, "35 134 130 104"),
    ("pengla", "펭글라", pengla, "46 52 108 86"),
    ("fros", "프로스", fros, "40 102 120 96"),
    ("murimuri", "무리무리", murimuri, "30 60 140 112"),
    ("kkumul", "꾸물 상단", kkumul, "14 90 110 88"),
    ("octo", "옥토 선장", octo, "34 64 132 106"),
    ("lumiwhale", "루미웨일", lumiwhale, "8 108 125 100"),
]


def svgdoc(vb, body, w, h):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}" width="{w}" height="{h}">\n{body}\n</svg>\n'


def main(only=None):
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
    html = f'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>Merge Orbit 손님 종족 1</title><style>
body{{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}}
h3{{font-size:15px;margin:8px 0}}
.row{{display:flex;flex-wrap:wrap;gap:10px;align-items:flex-end;background:#141833;border-radius:16px;padding:12px;max-width:1000px}}
.t{{width:228px;background:linear-gradient(160deg,#2A3260,#232A52 45%,#1C2246);border-radius:14px;padding:4px 4px 8px;text-align:center;overflow:hidden}}
.t svg{{width:100%;height:auto;display:block}}.f{{width:148px}}.n{{font-size:12px;color:#CFD6FF}}
</style></head><body>
<h3>손님 종족 1차 7종 · 전신 (입체 v2)</h3><div class="row">{"".join(tiles_full)}</div>
<h3>주문 카드용 얼굴</h3><div class="row">{"".join(tiles_face)}</div>
</body></html>'''
    hp = os.path.join(R, "previews", "customers-1.html")
    open(hp, "w").write(html)
    subprocess.run(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=1040,1000",
                    "--screenshot=" + os.path.join(R, "previews", "customers-1.png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    print("ok")


if __name__ == "__main__":
    main(sys.argv[1:] or None)
