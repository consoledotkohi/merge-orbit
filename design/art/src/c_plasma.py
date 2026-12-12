from art_lib import *
items = []

def P(l): return " ".join(f"{x:.1f},{y:.1f}" for x, y in l)

def extrude(points, dx, dy, side, face, steps=4):
    s = ""
    for i in range(steps, 0, -1):
        t = i / steps
        s += f'<polygon points="{P([(x+dx*t, y+dy*t) for x, y in points])}" fill="{side}" stroke="{side}" stroke-width="2" stroke-linejoin="round"/>'
    s += f'<polygon points="{P(points)}" fill="{face}" stroke="{face}" stroke-width="2" stroke-linejoin="round"/>'
    return s

def bolt_pts(cx, cy, s):
    base = [(2,-10),(-6,1),(-0.5,1),(-3,10),(6,-2),(0.5,-2),(3,-10)]
    return [(cx + x*s, cy + y*s) for x, y in base]

def tube(d, w, base, dark, hi):
    return (f'<path d="{d}" stroke="{dark}" stroke-width="{w}" fill="none" stroke-linecap="round" stroke-linejoin="round" transform="translate(1 1.6)"/>'
            f'<path d="{d}" stroke="{base}" stroke-width="{w}" fill="none" stroke-linecap="round" stroke-linejoin="round"/>'
            f'<path d="{d}" stroke="{hi}" stroke-width="{w*.3:.1f}" fill="none" stroke-linecap="round" stroke-linejoin="round" opacity=".8" transform="translate(-{w*.18:.1f} -{w*.22:.1f})"/>')

def battery(p, x, y, w, h, body, gloss=False):
    s = cyl(x, y, w, h, f"url(#{p}{body})", "#E9EEFF", w*.2)
    s += f'<rect x="{x}" y="{y}" width="{w}" height="{h*.18:.1f}" fill="url(#{p}cap)"/>'
    s += f'<ellipse cx="{x+w/2}" cy="{y}" rx="{w/2}" ry="{w*.2:.1f}" fill="#FFF3D6"/>'
    s += f'<rect x="{x+w*.32:.1f}" y="{y-w*.3:.1f}" width="{w*.36:.1f}" height="{w*.3:.1f}" fill="url(#{p}cap)"/><ellipse cx="{x+w/2}" cy="{y-w*.3:.1f}" rx="{w*.18:.1f}" ry="{w*.07:.1f}" fill="#FFF3D6"/>'
    s += f'<polygon points="{P(bolt_pts(x+w/2, y+h*.58, w*.05))}" fill="#fff" opacity=".9"/>'
    s += f'<rect x="{x+w*.18:.1f}" y="{y+h*.24:.1f}" width="{w*.1:.1f}" height="{h*.68:.1f}" rx="{w*.05:.1f}" fill="#fff" opacity="{.9 if gloss else .5}"/>'
    return s

GOLD_H = [(0, "#FFE3A3"), (.35, "#FFF3D6"), (.7, "#F0B45C"), (1, "#B9772F")]

# 1 스파크
p = "p1_"
items.append(("01-spark", "스파크", 1, f'''<defs>{defs_common(p)}</defs>
{shadow(p, 36)}
{extrude(bolt_pts(58, 78, 1.7), 3, 3, "#C98538", "#FFD98A")}
<polygon points="{P(bolt_pts(57, 77, .7))}" fill="#FFF3D6" opacity=".7"/>
<circle cx="76" cy="66" r="1.6" fill="#FFE9A8"/><circle cx="42" cy="88" r="1.2" fill="#FFE9A8"/>'''))

# 2 전선
p = "p2_"
d = "M34,88 C24,74 44,64 56,74 C68,84 86,80 82,66"
items.append(("02-wire", "전선", 2, f'''<defs>{defs_common(p)}{lin(p, "plug", METAL_H)}</defs>
{shadow(p, 54)}
{tube(d, 6, "#FF9AD5", "#B25C92", "#FFE3F4")}
<g transform="rotate(-20 82 62)"><rect x="77" y="52" width="10" height="12" rx="3" fill="url(#{p}plug)"/><rect x="79" y="44" width="2" height="8" fill="#F0B45C"/><rect x="83" y="44" width="2" height="8" fill="#C98538"/></g>
<g transform="rotate(30 34 90)"><rect x="29" y="88" width="10" height="9" rx="3" fill="url(#{p}plug)"/></g>
<polygon points="{P(bolt_pts(48, 60, .6))}" fill="#FFD98A"/>'''))

# 3 배터리
p = "p3_"
items.append(("03-battery", "배터리", 3, f'''<defs>{defs_common(p)}
{lin(p, "b", [(0, "#B5E6FF"), (.35, "#E3F6FF"), (.75, "#6FB8EA"), (1, "#3F78C7")])}
{lin(p, "cap", GOLD_H)}</defs>
{shadow(p, 40)}
{battery(p, 48, 52, 24, 40, "b")}'''))

# 4 전지 팩
p = "p4_"
items.append(("04-battery-pack", "전지 팩", 4, f'''<defs>{defs_common(p)}
{lin(p, "b", [(0, "#B5E6FF"), (.3, "#F2FBFF"), (.7, "#6FB8EA"), (1, "#3F78C7")])}
{lin(p, "b2", [(0, "#FFD0EC"), (.3, "#FFF0FA"), (.7, "#E98CC2"), (1, "#B25C92")])}
{lin(p, "b3", [(0, "#DCD2FF"), (.3, "#F4F0FF"), (.7, "#A994FF"), (1, "#6A4FD0")])}
{lin(p, "cap", GOLD_H)}
{lin(p, "band", [(0, "#4A4F86"), (.3, "#8A8FC6"), (1, "#2A2F5E")])}</defs>
{shadow(p, 64)}
{battery(p, 30, 50, 20, 42, "b2", True)}
{battery(p, 70, 50, 20, 42, "b3", True)}
{battery(p, 48, 46, 24, 46, "b", True)}
<path d="M30,72 Q60,80 90,72 L90,80 Q60,88 30,80Z" fill="url(#{p}band)"/>
<path d="M30,72 Q60,80 90,72" stroke="#B9C3E8" stroke-width="1" fill="none"/>
<rect x="54" y="74" width="12" height="7" rx="2" fill="#F0B45C"/>
{sparkle(94, 40, 4.5, .9)}'''))

# 5 플라즈마 구슬
p = "p5_"
items.append(("05-plasma-orb", "플라즈마 구슬", 5, f'''<defs>{defs_common(p)}
{rad(p, "orb", [(0, "#F4F0FF"), (.5, "#C9B8FF"), (1, "#6A4FD0")], cx=".5", cy=".5", r=".55")}
{lin(p, "base", [(0, "#4A4F86"), (.3, "#9AA0D6"), (1, "#2A2F5E")])}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.6"/></filter></defs>
{shadow(p, 58)}
{cyl(42, 82, 36, 10, f"url(#{p}base)", "#B9C3E8", 5)}
<circle cx="60" cy="56" r="26" fill="url(#{p}orb)"/>
<g stroke="#FFFFFF" stroke-width="1.6" fill="none" stroke-linecap="round" filter="url(#{p}glow)">
<path d="M60,58 Q52,46 40,44"/><path d="M60,58 Q70,44 76,38"/><path d="M60,58 Q74,60 84,64"/><path d="M60,58 Q50,66 40,70"/><path d="M60,58 Q62,72 66,80"/></g>
<g stroke="#FF9AD5" stroke-width=".9" fill="none" stroke-linecap="round"><path d="M60,58 Q52,46 40,44"/><path d="M60,58 Q74,60 84,64"/><path d="M60,58 Q62,72 66,80"/></g>
<circle cx="60" cy="58" r="6" fill="#fff"/><circle cx="60" cy="58" r="9" fill="#FF9AD5" opacity=".4" filter="url(#{p}glow)"/>
<path d="M40,46 Q44,36 54,33" stroke="#fff" stroke-width="3.2" fill="none" stroke-linecap="round" opacity=".9"/>
<circle cx="72" cy="38" r="1.8" fill="#fff"/>
<path d="M66,81 A26,26 0 0 0 85,64" stroke="#8FD3FF" stroke-width="2" fill="none" opacity=".5" stroke-linecap="round"/>
{sparkle(92, 32, 4.5, .9)}'''))

# 6 발전 코일 (cyan halo)
p = "p6_"
coils = "".join(f'<ellipse cx="60" cy="{y}" rx="11" ry="3.2" fill="none" stroke="url(#{p}cu)" stroke-width="2.6"/>' for y in range(52, 82, 4))
items.append(("06-power-coil", "발전 코일", 6, f'''{halo(p, "#8FD3FF")}<defs>{defs_common(p)}
{lin(p, "cu", GOLD_H)}
{lin(p, "base", METAL_H)}
{lin(p, "col", [(0, "#8E99C9"), (.35, "#E6EAFB"), (1, "#5F6A9B")])}
{rad(p, "torus", [(0, "#FFFFFF"), (.6, "#C9D1F2"), (1, "#7884B8")], cx=".4", cy=".3", r=".8")}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.4"/></filter></defs>
{shadow(p, 76)}
{cyl(30, 84, 60, 8, f"url(#{p}base)", "#E6EAFB", 8)}
<rect x="52" y="46" width="16" height="38" fill="url(#{p}col)"/>
{coils}
<ellipse cx="60" cy="40" rx="22" ry="8" fill="url(#{p}torus)"/>
<ellipse cx="60" cy="38" rx="10" ry="3" fill="#8E99C9" opacity=".6"/>
<path d="M42,37 Q50,32 62,32" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round" opacity=".9"/>
<g stroke="#BFF3FF" stroke-width="1.8" fill="none" stroke-linecap="round" stroke-linejoin="round" filter="url(#{p}glow)"><path d="M82,38 L90,32 L88,26 L98,20"/><path d="M38,40 L30,36 L32,30 L22,26"/><path d="M60,32 L58,24 L63,18"/></g>
<g stroke="#fff" stroke-width=".8" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="M82,38 L90,32 L88,26 L98,20"/><path d="M38,40 L30,36 L32,30 L22,26"/><path d="M60,32 L58,24 L63,18"/></g>
<circle cx="40" cy="88" r="2" fill="#8FD3FF"/><circle cx="80" cy="88" r="2" fill="#FF9AD5"/>'''))

# 7 플라즈마 코어 (pink halo)
p = "p7_"
items.append(("07-plasma-core", "플라즈마 코어", 7, f'''{halo(p, "#FF9AD5")}<defs>{defs_common(p)}
{rad(p, "core", [(0, "#FFFFFF"), (.3, "#FFD0EC"), (.65, "#FF9AD5"), (1, "#8A3D86")])}
{lin(p, "ring", GOLD_H, horiz=False)}
{lin(p, "base", METAL_H)}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3.5"/></filter></defs>
{shadow(p, 84)}
{cyl(36, 84, 48, 8, f"url(#{p}base)", "#E6EAFB", 7)}
<path d="M50,84 L54,72 L66,72 L70,84Z" fill="#8E99C9"/>
<g transform="rotate(-30 60 50)"><path d="M26,50 A34,10 0 0 1 94,50" stroke="url(#{p}ring)" stroke-width="3.4" fill="none" opacity=".7"/></g>
<g transform="rotate(30 60 50)"><path d="M26,50 A34,10 0 0 1 94,50" stroke="url(#{p}ring)" stroke-width="3.4" fill="none" opacity=".7"/></g>
<circle cx="60" cy="50" r="24" fill="#FF9AD5" opacity=".6" filter="url(#{p}glow)"/>
<circle cx="60" cy="50" r="19" fill="url(#{p}core)"/>
<path d="M50,44 Q56,40 62,44 T72,46" stroke="#fff" stroke-width="1.4" fill="none" opacity=".7" stroke-linecap="round"/>
<path d="M48,56 Q56,52 62,58 T72,56" stroke="#fff" stroke-width="1.2" fill="none" opacity=".5" stroke-linecap="round"/>
<ellipse cx="53" cy="42" rx="4.4" ry="2.8" fill="#fff" opacity=".9" transform="rotate(-35 53 42)"/>
<g transform="rotate(-30 60 50)"><path d="M26,50 A34,10 0 0 0 94,50" stroke="url(#{p}ring)" stroke-width="3.6" fill="none" stroke-linecap="round"/></g>
<g transform="rotate(30 60 50)"><path d="M26,50 A34,10 0 0 0 94,50" stroke="url(#{p}ring)" stroke-width="3.6" fill="none" stroke-linecap="round"/></g>
<ellipse cx="60" cy="50" rx="36" ry="9" fill="none" stroke="#8FD3FF" stroke-width="2.4" opacity=".9"/>
{sparkle(98, 26, 4.5, .9, "#FFE3F4")}{sparkle(20, 76, 3, .7)}'''))

# 8 별 동력로 (strong halo)
p = "p8_"
items.append(("08-star-reactor", "별 동력로", 8, f'''{halo(p, "#8A6CFF", strong=True)}<defs>{defs_common(p)}
{lin(p, "base", METAL_H)}
{rad(p, "core", [(0, "#FFFFFF"), (.4, "#C9F6FF"), (1, "#8A6CFF")], cx=".5", cy=".5", r=".55")}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="4"/></filter></defs>
{shadow(p, 100)}
{cyl(30, 84, 60, 8, f"url(#{p}base)", "#E6EAFB", 8)}
<ellipse cx="60" cy="84" rx="20" ry="4" fill="#8A6CFF" opacity=".7" filter="url(#{p}soft)"/>
<g transform="rotate(-14 60 48)"><path d="M8,48 A52,13 0 0 1 112,48" stroke="#8FD3FF" stroke-width="2.4" fill="none" opacity=".5"/></g>
<circle cx="60" cy="48" r="32" fill="#FFD98A" opacity=".5" filter="url(#{p}glow)"/>
{star3d(60, 48, 34, "#FFD98A", "#B9772F", 4)}
<polygon points="{star5_pts(60, 48, 34, 16.3)}" fill="none" stroke="#FFF3D6" stroke-width="1.4" stroke-linejoin="round" opacity=".7"/>
<circle cx="60" cy="50" r="13" fill="url(#{p}core)"/>
<circle cx="56" cy="46" r="3" fill="#fff"/>
<g transform="rotate(-14 60 48)"><path d="M8,48 A52,13 0 0 0 112,48" stroke="#E3F6FF" stroke-width="2.8" fill="none" stroke-linecap="round"/><circle cx="20" cy="55" r="2.6" fill="#fff"/></g>
{sparkle(102, 16, 7)}{sparkle(16, 20, 4.5, .9)}{sparkle(106, 78, 3.5, .8)}{sparkle(14, 80, 3, .7)}'''))

write("plasma", "플라즈마 발전기", items)
