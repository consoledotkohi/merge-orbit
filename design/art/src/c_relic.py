from art_lib import *
items = []
def P(l): return " ".join(f"{x:.1f},{y:.1f}" for x, y in l)
GOLD_H = [(0, "#FFE3A3"), (.35, "#FFF3D6"), (.7, "#F0B45C"), (1, "#B9772F")]

# 1 먼지 덩어리
p = "r1_"
puffs = [(50,84,10),(68,84,11),(59,74,12),(44,90,7),(76,90,7),(60,88,10)]
items.append(("01-dust-clump", "먼지 덩어리", 1, f'''<defs>{defs_common(p)}
{rad(p, "d", [(0, "#ECE8F7"), (.6, "#BDB5D8"), (1, "#857DAA")])}</defs>
{shadow(p, 44)}
{"".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="url(#{p}d)"/>' for x, y, r in puffs)}
<ellipse cx="55" cy="68" rx="5" ry="2.4" fill="#fff" opacity=".5" filter="url(#{p}soft)"/>
<circle cx="56" cy="84" r="1.4" fill="#5F5786"/><circle cx="64" cy="84" r="1.4" fill="#5F5786"/>
<path d="M57.5,88 Q60,90 62.5,88" stroke="#5F5786" stroke-width="1" fill="none" stroke-linecap="round" opacity=".7"/>
<circle cx="82" cy="72" r="1.6" fill="#BDB5D8"/><circle cx="38" cy="76" r="1.2" fill="#BDB5D8"/><circle cx="86" cy="80" r="1" fill="#BDB5D8"/>'''))

# 2 깨진 도자기
p = "r2_"
items.append(("02-broken-pottery", "깨진 도자기", 2, f'''<defs>{defs_common(p)}
{lin(p, "pot", [(0, "#BDEDE0"), (.35, "#E6FAF3"), (.75, "#7CC4B4"), (1, "#4A8E84")])}
{lin(p, "in", [(0, "#3E7A72"), (1, "#69A99C")])}</defs>
{shadow(p, 52)}
<path d="M40,66 L46,62 L52,68 L58,60 L64,66 L70,61 L76,66 L80,64 Q84,80 74,94 L46,94 Q36,80 40,66Z" fill="url(#{p}pot)"/>
<path d="M42,66 L46,63 L52,69 L58,61 L64,67 L70,62 L76,67 L78,66 Q74,72 60,72 Q46,72 42,66Z" fill="url(#{p}in)"/>
<path d="M40,78 Q60,86 81,78 L80,84 Q60,92 41,84Z" fill="#F0B45C" opacity=".85"/>
<path d="M50,82 l3,3 3,-3 3,3 3,-3 3,3 3,-3 3,3" stroke="#FFF3D6" stroke-width="1" fill="none"/>
<path d="M45,72 Q44,82 48,90" stroke="#fff" stroke-width="2.4" fill="none" opacity=".75" stroke-linecap="round"/>
<polygon points="82,90 90,86 94,92 86,96" fill="#7CC4B4"/><polygon points="82,90 90,86 88,88 83,91" fill="#E6FAF3"/>
<polygon points="30,94 34,88 38,93" fill="#4A8E84"/>'''))

# 3 고대 동전
p = "r3_"
items.append(("03-ancient-coin", "고대 동전", 3, f'''<defs>{defs_common(p)}
{rad(p, "face", [(0, "#FFF3D6"), (.6, "#F2C77A"), (1, "#D49A4C")])}
{lin(p, "edge", [(0, "#E2A04A"), (1, "#9A5E22")])}</defs>
{shadow(p, 50)}
<g transform="rotate(-12 60 72)">
<ellipse cx="64" cy="72" rx="20" ry="24" fill="url(#{p}edge)"/>
<rect x="60" y="48" width="4" height="48" fill="url(#{p}edge)"/>
<ellipse cx="60" cy="72" rx="20" ry="24" fill="url(#{p}face)"/>
<ellipse cx="60" cy="72" rx="15.5" ry="19" fill="none" stroke="#C98538" stroke-width="1.6" opacity=".7"/>
<ellipse cx="60.6" cy="72.8" rx="15.5" ry="19" fill="none" stroke="#FFF3D6" stroke-width=".8" opacity=".8"/>
<polygon points="{star5_pts(60.8, 73, 9, 4)}" fill="#C98538" opacity=".7"/>
<polygon points="{star5_pts(60, 72, 9, 4)}" fill="#FBD995"/>
<ellipse cx="52" cy="60" rx="4" ry="6" fill="#fff" opacity=".45" filter="url(#{p}soft)"/>
</g>'''))

# 4 메아리 조개 (gloss)
p = "r4_"
ribs = "".join(f'<path d="M60,90 L{60+36*math.cos(math.radians(a)):.1f},{82+34*math.sin(math.radians(a)):.1f}" stroke="#C9609E" stroke-width="1.4" opacity=".45"/>' for a in range(200, 345, 18))
items.append(("04-echo-shell", "메아리 조개", 4, f'''<defs>{defs_common(p)}
{rad(p, "sh", [(0, "#FFF6FC"), (.5, "#FFC2E4"), (1, "#D46EAE")], cx=".45", cy=".25", r=".85")}
{sphere_defs(p, "pearl", "#FFFFFF", "#EDE8FF", "#A9A0D6")}</defs>
{shadow(p, 64)}
<path d="M24,82 Q22,50 60,46 Q98,50 96,82 Q60,98 24,82Z" fill="url(#{p}sh)"/>
{ribs}
<path d="M28,76 Q32,54 56,50" stroke="#fff" stroke-width="3" fill="none" stroke-linecap="round" opacity=".9"/>
<path d="M50,86 L44,96 L76,96 L70,86Z" fill="#E98CC2"/>
<path d="M48,90 L72,90" stroke="#FFE3F4" stroke-width="1.2"/>
{sphere(p, "pearl", 82, 88, 7)}
<path d="M98,56 Q104,62 98,68 M104,50 Q114,62 104,74" stroke="#8FD3FF" stroke-width="1.6" fill="none" stroke-linecap="round" opacity=".7"/>
{sparkle(30, 42, 4, .85)}'''))

# 5 문양 석판 (polished + gold inlay)
p = "r5_"
items.append(("05-glyph-tablet", "문양 석판", 5, f'''<defs>{defs_common(p)}
{lin(p, "face", [(0, "#E6E0F7"), (.5, "#BDB5D8"), (1, "#8E86B6")], horiz=False)}
{lin(p, "side", [(0, "#7A72A6"), (1, "#554D80")], horiz=False)}
{lin(p, "gold", GOLD_H)}</defs>
{shadow(p, 60)}
<path d="M42,96 L42,46 Q42,28 62,28 Q82,28 82,46 L82,92Z" fill="url(#{p}side)" transform="translate(6 -2)"/>
<path d="M36,96 L36,46 Q36,26 58,26 Q80,26 80,46 L80,96Z" fill="url(#{p}face)"/>
<path d="M40,46 Q40,30 58,30" stroke="#fff" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".8"/>
<circle cx="58" cy="54" r="11" fill="none" stroke="url(#{p}gold)" stroke-width="2.6"/>
<circle cx="58" cy="54" r="4" fill="url(#{p}gold)"/>
<ellipse cx="58" cy="54" rx="17" ry="5" fill="none" stroke="url(#{p}gold)" stroke-width="1.8" transform="rotate(-20 58 54)"/>
<path d="M44,74 L72,74 M44,82 L66,82 M44,90 L70,90" stroke="url(#{p}gold)" stroke-width="2.4" stroke-linecap="round"/>
<path d="M44,74 L72,74 M44,82 L66,82" stroke="#fff" stroke-width=".8" stroke-linecap="round" opacity=".7" transform="translate(0 -.8)"/>
<path d="M40,48 L40,92" stroke="#fff" stroke-width="2" stroke-linecap="round" opacity=".55"/>
<polygon points="74,30 80,36 76,40" fill="#8E86B6"/>
{sparkle(88, 34, 4.5, .9, "#FFF3D6")}'''))

# 6 유물 상자 (gold halo)
p = "r6_"
items.append(("06-relic-chest", "유물 상자", 6, f'''{halo(p, "#F0B45C")}<defs>{defs_common(p)}
{lin(p, "body", [(0, "#C9B8FF"), (.35, "#A994FF"), (1, "#5E44C2")])}
{lin(p, "lid", [(0, "#E6DEFF"), (.5, "#A994FF"), (1, "#5E44C2")], horiz=False)}
{lin(p, "gold", GOLD_H)}
{lin(p, "inner", [(0, "#FFF8E0"), (1, "#F0B45C")], horiz=False)}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter></defs>
{shadow(p, 80)}
<path d="M24,56 Q24,34 60,34 Q96,34 96,56 L92,50 Q60,30 28,50Z" fill="#4B3AA8"/>
<path d="M26,54 Q26,30 60,30 Q94,30 94,54 L94,48 Q60,40 26,48Z" fill="url(#{p}lid)" transform="translate(0 -10) rotate(-6 60 50)"/>
<ellipse cx="60" cy="58" rx="34" ry="6" fill="url(#{p}inner)"/>
<ellipse cx="60" cy="56" rx="30" ry="10" fill="#FFE9A8" opacity=".8" filter="url(#{p}glow)"/>
<rect x="26" y="58" width="68" height="36" rx="4" fill="url(#{p}body)"/>
<rect x="26" y="58" width="68" height="6" fill="url(#{p}gold)"/>
<rect x="26" y="86" width="68" height="6" fill="url(#{p}gold)"/>
<rect x="34" y="58" width="5" height="36" fill="url(#{p}gold)"/><rect x="81" y="58" width="5" height="36" fill="#C98538"/>
<path d="M53,66 L67,66 L67,78 Q60,84 53,78Z" fill="url(#{p}gold)"/>
<circle cx="60" cy="72" r="2.4" fill="#4B3AA8"/><rect x="59" y="72" width="2" height="5" fill="#4B3AA8"/>
<rect x="29" y="66" width="2.4" height="18" rx="1.2" fill="#fff" opacity=".7"/>
{sparkle(60, 40, 5, .95, "#FFF8E0")}{sparkle(46, 46, 3, .8, "#FFF8E0")}{sparkle(74, 44, 3.4, .85, "#FFF8E0")}'''))

# 7 고대 나침반 (cyan halo)
p = "r7_"
ticks = "".join(f'<path d="M{60+24*math.cos(math.radians(a)):.1f},{66+12*math.sin(math.radians(a)):.1f} L{60+21*math.cos(math.radians(a)):.1f},{66+10.5*math.sin(math.radians(a)):.1f}" stroke="#C98538" stroke-width="1.2"/>' for a in range(0, 360, 30))
items.append(("07-ancient-compass", "고대 나침반", 7, f'''{halo(p, "#8FD3FF")}<defs>{defs_common(p)}
{lin(p, "rim", GOLD_H)}
{rad(p, "dial", [(0, "#FFFFFF"), (.6, "#E6F4FF"), (1, "#9CCDF0")], cx=".4", cy=".35", r=".8")}
{lin(p, "lid", [(0, "#FFF3D6"), (.5, "#F0B45C"), (1, "#B9772F")], horiz=False)}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="2.4"/></filter></defs>
{shadow(p, 84)}
<ellipse cx="60" cy="38" rx="32" ry="20" fill="url(#{p}lid)" transform="rotate(-8 60 50)"/>
<ellipse cx="60" cy="38" rx="25" ry="15" fill="#8FD3FF" opacity=".5" transform="rotate(-8 60 50)"/>
<polygon points="{star5_pts(60, 37, 7, 3)}" fill="#FFF3D6" transform="rotate(-8 60 50)"/>
<rect x="56" y="54" width="8" height="8" rx="2" fill="#C98538"/>
<ellipse cx="60" cy="76" rx="34" ry="17" fill="#9A5E22"/>
<rect x="26" y="66" width="68" height="10" fill="url(#{p}rim)"/>
<ellipse cx="60" cy="66" rx="34" ry="17" fill="url(#{p}rim)"/>
<ellipse cx="60" cy="66" rx="28" ry="14" fill="url(#{p}dial)"/>
{ticks}
<ellipse cx="60" cy="66" rx="18" ry="9" fill="#8FD3FF" opacity=".35" filter="url(#{p}glow)"/>
<polygon points="60,52 64,66 60,80 56,66" fill="#FF9AD5"/><polygon points="60,52 64,66 60,66" fill="#FFD0EC"/>
<polygon points="60,80 64,66 56,66" fill="#8FD3FF"/><polygon points="60,80 56,66 60,66" fill="#5B9BE6"/>
<circle cx="60" cy="66" r="2.4" fill="url(#{p}rim)"/>
<path d="M34,62 Q40,52 56,50" stroke="#fff" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".85"/>
<path d="M30,74 Q60,92 90,74" stroke="#FFF3D6" stroke-width="1.2" fill="none" opacity=".7"/>
{sparkle(100, 64, 4, .85, "#E3F6FF")}'''))

# 8 퓨전 코어 조각 (strong halo)
p = "r8_"
shard = [(60,18),(76,34),(80,58),(68,78),(52,80),(40,60),(44,34)]
items.append(("08-fusion-core-shard", "퓨전 코어 조각", 8, f'''{halo(p, "#8A6CFF", strong=True)}<defs>{defs_common(p)}
{lin(p, "ped", METAL_H)}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="4"/></filter></defs>
{shadow(p, 90)}
{cyl(42, 86, 36, 6, f"url(#{p}ped)", "#E6EAFB", 5)}
<path d="M50,86 L54,80 L66,80 L70,86Z" fill="#8E99C9"/>
<ellipse cx="60" cy="86" rx="14" ry="3" fill="#8A6CFF" opacity=".7" filter="url(#{p}soft)"/>
<ellipse cx="60" cy="50" rx="24" ry="32" fill="#B9A4FF" opacity=".6" filter="url(#{p}glow)"/>
{facet_fan(shard, (56,44), "#FFFFFF", "#6A4FD0")}
<polygon points="44,34 60,18 62,30 52,40" fill="#fff" opacity=".6"/>
<circle cx="60" cy="50" r="8" fill="#fff" opacity=".85" filter="url(#{p}soft)"/>
<circle cx="60" cy="50" r="4" fill="#fff"/>
<path d="M76,34 L70,46 L80,58" stroke="#FF9AD5" stroke-width="1.6" fill="none" opacity=".8" stroke-linejoin="round"/>
{facet_fan([(24,40),(30,36),(32,44),(26,46)], (28,40), "#FFFFFF", "#6A4FD0", stroke=False)}
{facet_fan([(92,62),(98,58),(100,66),(94,68)], (96,62), "#FFFFFF", "#6A4FD0", stroke=False)}
{facet_fan([(86,22),(90,20),(91,25),(87,26)], (88,23), "#FFFFFF", "#6A4FD0", stroke=False)}
<g transform="rotate(-18 60 50)"><path d="M10,50 A50,12 0 0 0 110,50" stroke="#E3F6FF" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".9"/></g>
{sparkle(102, 16, 7)}{sparkle(16, 20, 4.5, .9)}{sparkle(106, 84, 3.5, .8)}{sparkle(14, 74, 3, .7)}'''))

write("relic", "유물 발굴기", items)
