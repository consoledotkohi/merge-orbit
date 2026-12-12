from art_lib import *
items = []
ICE_L, ICE_D = "#F2FCFF", "#4F8FD6"

def bubbles(lst, op=.8):
    return "".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="none" stroke="#fff" stroke-width=".9" opacity="{op}"/><circle cx="{x-r*.35:.1f}" cy="{y-r*.35:.1f}" r="{r*.3:.1f}" fill="#fff" opacity="{op}"/>' for x, y, r in lst)

# 1 얼음조각
p = "c1_"
poly = [(40,84),(38,72),(46,62),(58,58),(72,62),(80,72),(78,86),(62,95),(46,92)]
items.append(("01-ice-chip", "얼음조각", 1, f'''<defs>{defs_common(p)}</defs>
{shadow(p, 44)}
{facet_fan(poly, (56,70), ICE_L, ICE_D)}
<polygon points="46,62 58,58 72,62 62,68 52,68" fill="#FFFFFF" opacity=".55"/>
<path d="M50,76 L56,86 M64,74 L67,82" stroke="#fff" stroke-width="1" opacity=".6" stroke-linecap="round"/>
<ellipse cx="54" cy="64" rx="5" ry="1.6" fill="#fff" opacity=".8" filter="url(#{p}soft)"/>'''))

# 2 물방울
p = "c2_"
drop = "M60,50 C67,62 80,71 80,80 C80,90 71,96 60,96 C49,96 40,90 40,80 C40,71 53,62 60,50Z"
items.append(("02-water-drop", "물방울", 2, f'''<defs>{defs_common(p)}
{rad(p, "d", [(0, "#F2FCFF"), (.5, "#9EDBFF"), (1, "#4F8FD6")], cx=".38", cy=".45", r=".7")}
</defs>
{shadow(p, 46)}
<path d="{drop}" fill="url(#{p}d)"/>
<path d="M50,90 Q62,96 74,86" stroke="#E6F7FF" stroke-width="2.4" fill="none" opacity=".75" stroke-linecap="round"/>
<ellipse cx="51" cy="74" rx="4" ry="7" fill="#fff" opacity=".6" filter="url(#{p}soft)" transform="rotate(25 51 74)"/>
<circle cx="54" cy="64" r="1.6" fill="#fff" opacity=".8"/>'''))

# 3 물병
p = "c3_"
items.append(("03-water-bottle", "물병", 3, f'''<defs>{defs_common(p)}
{lin(p, "glass", [(0, "#DDF1FF"), (.3, "#F6FBFF"), (.7, "#BCDDF5"), (1, "#86AEDB")])}
{lin(p, "water", [(0, "#A9E2FF"), (.35, "#D8F3FF"), (.75, "#6FB8EA"), (1, "#3F7FC6")])}
{lin(p, "cap", [(0, "#FFC6E8"), (.35, "#FFE3F4"), (1, "#C9609E")])}
</defs>
{shadow(p, 46)}
<rect x="42" y="50" width="36" height="44" rx="10" fill="url(#{p}glass)"/>
<path d="M42,68 L78,68 L78,84 Q78,94 68,94 L52,94 Q42,94 42,84Z" fill="url(#{p}water)"/>
<ellipse cx="60" cy="68" rx="18" ry="3.6" fill="#E6F7FF"/>
<path d="M50,50 L50,44 Q50,40 54,40 L66,40 Q70,40 70,44 L70,50Z" fill="url(#{p}glass)"/>
{cyl(50, 30, 20, 10, f"url(#{p}cap)", "#FFE3F4", 3)}
<rect x="47" y="56" width="3.4" height="32" rx="1.7" fill="#fff" opacity=".7"/>
<rect x="44" y="74" width="32" height="10" rx="2" fill="#fff" opacity=".85"/>
<path d="M50,79 Q55,75 60,79 T70,79" stroke="#8FD3FF" stroke-width="1.6" fill="none" stroke-linecap="round"/>'''))

# 4 혜성 주스 (gloss)
p = "c4_"
items.append(("04-comet-juice", "혜성 주스", 4, f'''<defs>{defs_common(p)}
{lin(p, "glass", [(0, "#CFE8FF"), (.25, "#FFFFFF"), (.7, "#B5D6F2"), (1, "#7FA6D6")])}
{lin(p, "juice", [(0, "#FFE9A8"), (.4, "#FFC27A"), (1, "#FF8FB8")], horiz=False)}
{rad(p, "comet", [(0, "#FFFFFF"), (.5, "#BFEAFF"), (1, "#5FA6E6")])}
{lin(p, "tail", [(0, "#8FD3FF"), (1, "#8FD3FF00")])}
</defs>
{shadow(p, 56)}
<path d="M38,46 L44,92 Q60,98 76,92 L82,46Z" fill="url(#{p}glass)" opacity=".9"/>
<path d="M40,58 L44.5,91 Q60,97 75.5,91 L80,58 Q60,64 40,58Z" fill="url(#{p}juice)"/>
<ellipse cx="60" cy="58" rx="20" ry="5" fill="#FFF0C4"/>
<rect x="64" y="22" width="4" height="40" rx="2" fill="#FF9AD5" transform="rotate(14 66 42)"/>
<rect x="64" y="22" width="1.5" height="40" rx=".8" fill="#FFE3F4" transform="rotate(14 66 42)"/>
<ellipse cx="60" cy="46" rx="22" ry="5.5" fill="none" stroke="#fff" stroke-width="2" opacity=".85"/>
<path d="M44,52 L48,88" stroke="#fff" stroke-width="3.2" stroke-linecap="round" opacity=".9"/>
<path d="M51,54 L53,70" stroke="#fff" stroke-width="1.4" stroke-linecap="round" opacity=".7"/>
{bubbles([(56,76,1.6),(64,70,1.2),(60,84,1.4)])}
<path d="M34,40 Q22,34 14,36 Q22,42 34,46Z" fill="url(#{p}tail)"/>
<circle cx="38" cy="43" r="7" fill="url(#{p}comet)"/>
<circle cx="35.6" cy="40.6" r="1.8" fill="#fff"/>
{sparkle(86, 34, 4.5, .9)}'''))

# 5 오로라 소다 (gloss can)
p = "c5_"
items.append(("05-aurora-soda", "오로라 소다", 5, f'''<defs>{defs_common(p)}
{lin(p, "can", [(0, "#7CC9F5"), (.25, "#D9F2FF"), (.5, "#A994FF"), (.8, "#FF9AD5"), (1, "#B85E9E")])}
{lin(p, "lid", METAL_H)}
{lin(p, "wave", [(0, "#9FF0D0"), (.5, "#8FD3FF"), (1, "#C9B8FF")])}
</defs>
{shadow(p, 52)}
<rect x="38" y="36" width="44" height="56" fill="url(#{p}can)"/>
<ellipse cx="60" cy="92" rx="22" ry="5" fill="#8A5C9A"/>
<path d="M38,88 L82,88 L82,92 A22,5 0 0 1 38,92Z" fill="url(#{p}lid)"/>
<path d="M38,58 Q49,50 60,58 T82,56 L82,66 Q71,72 60,64 T38,68Z" fill="url(#{p}wave)" opacity=".85"/>
<path d="M38,72 Q49,66 60,72 T82,70" stroke="#fff" stroke-width="1.2" fill="none" opacity=".6"/>
<path d="M38,36 L82,36 L82,40 A22,5 0 0 1 38,40Z" fill="url(#{p}lid)"/>
<ellipse cx="60" cy="36" rx="22" ry="5.5" fill="url(#{p}lid)"/>
<ellipse cx="60" cy="36" rx="18" ry="4.2" fill="#DDE3FB"/>
<ellipse cx="63" cy="35" rx="6" ry="2" fill="#8E99C9"/><ellipse cx="62" cy="34.6" rx="4" ry="1.2" fill="#F2F5FF"/>
<rect x="44" y="42" width="3.6" height="44" rx="1.8" fill="#fff" opacity=".9"/>
<rect x="50" y="42" width="1.4" height="44" rx=".7" fill="#fff" opacity=".5"/>
<polygon points="{star5_pts(68, 78, 5, 2.2)}" fill="#fff" opacity=".8"/>
{bubbles([(70,24,2.4),(78,16,1.6),(62,18,1.4)], .85)}
{sparkle(30, 44, 4, .85, "#E3F6FF")}'''))

# 6 연료 캡슐 (soft cyan halo)
p = "c6_"
items.append(("06-fuel-capsule", "연료 캡슐", 6, f'''{halo(p, "#8FD3FF")}<defs>{defs_common(p)}
{lin(p, "metal", [(0, "#F2F5FF"), (.35, "#C9D1F2"), (.75, "#8E99C9"), (1, "#5F6A9B")], horiz=False)}
{lin(p, "glass", [(0, "#FFFFFF"), (.3, "#DDF4FF"), (.8, "#9CCDF0"), (1, "#6F9FD6")], horiz=False)}
{lin(p, "fuel", [(0, "#DFFBFF"), (.4, "#7FE3FF"), (1, "#2F8FD0")], horiz=False)}
</defs>
{shadow(p, 80)}
<g transform="rotate(-18 60 66)">
<rect x="22" y="52" width="76" height="30" rx="15" fill="url(#{p}glass)"/>
<rect x="40" y="62" width="44" height="18" rx="6" fill="url(#{p}fuel)"/>
<ellipse cx="62" cy="64" rx="22" ry="2.4" fill="#E6FBFF" opacity=".9"/>
<circle cx="52" cy="72" r="1.6" fill="#fff" opacity=".8"/><circle cx="66" cy="75" r="1.2" fill="#fff" opacity=".8"/><circle cx="74" cy="70" r="1" fill="#fff" opacity=".8"/>
<path d="M22,67 A15,15 0 0 1 37,52 L44,52 L44,82 L37,82 A15,15 0 0 1 22,67Z" fill="url(#{p}metal)"/>
<path d="M98,67 A15,15 0 0 0 83,52 L82,52 L82,82 L83,82 A15,15 0 0 0 98,67Z" fill="url(#{p}metal)"/>
<rect x="42" y="52" width="4" height="30" fill="#F0B45C"/><rect x="80" y="52" width="4" height="30" fill="#D9963F"/>
<rect x="30" y="56" width="62" height="3" rx="1.5" fill="#fff" opacity=".9"/>
<circle cx="30" cy="70" r="2.6" fill="#8FD3FF"/><circle cx="29.3" cy="69.2" r=".8" fill="#fff"/>
<path d="M88,78 Q94,74 96,68" stroke="#8FD3FF" stroke-width="1.2" fill="none" opacity=".5" stroke-linecap="round"/>
</g>
{sparkle(24, 36, 4, .8, "#E3F6FF")}'''))

# 7 냉각 코어 (soft cyan halo)
p = "c7_"
fins = "".join(f'<ellipse cx="60" cy="{y}" rx="30" ry="6.5" fill="url(#{p}fin)"/><ellipse cx="60" cy="{y-1.4}" rx="30" ry="6" fill="#E9EEFF"/>' for y in (88,))
items.append(("07-cooling-core", "냉각 코어", 7, f'''{halo(p, "#8FD3FF")}<defs>{defs_common(p)}
{lin(p, "fin", METAL_H)}
{lin(p, "glass", [(0, "#BFE6FF"), (.25, "#FFFFFF"), (.6, "#CDEBFF"), (1, "#6F9FD6")])}
{rad(p, "core", [(0, "#FFFFFF"), (.4, "#BFF3FF"), (1, "#4FA6E6")], cx=".5", cy=".5", r=".6")}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>
</defs>
{shadow(p, 84)}
<rect x="30" y="80" width="60" height="10" fill="url(#{p}fin)"/>
<ellipse cx="60" cy="90" rx="30" ry="6.5" fill="url(#{p}fin)"/>
<ellipse cx="60" cy="80" rx="30" ry="6.5" fill="#E9EEFF"/>
<rect x="40" y="34" width="40" height="46" fill="url(#{p}glass)" opacity=".75"/>
<ellipse cx="60" cy="80" rx="20" ry="4.4" fill="#9CCDF0"/>
<ellipse cx="60" cy="57" rx="14" ry="18" fill="#8FD3FF" opacity=".7" filter="url(#{p}glow)"/>
{facet_fan([(60,38),(70,48),(70,66),(60,76),(50,66),(50,48)], (57,54), "#FFFFFF", "#4F8FD6")}
<path d="M44,38 L44,76" stroke="#fff" stroke-width="3" stroke-linecap="round" opacity=".85"/>
<path d="M76,40 L76,76" stroke="#8FD3FF" stroke-width="1.4" stroke-linecap="round" opacity=".7"/>
<rect x="34" y="26" width="52" height="8" fill="url(#{p}fin)"/>
<ellipse cx="60" cy="34" rx="26" ry="5.5" fill="url(#{p}fin)"/>
<ellipse cx="60" cy="26" rx="26" ry="5.5" fill="#F2F5FF"/>
<ellipse cx="60" cy="26" rx="10" ry="2.4" fill="#8FD3FF"/>
<path d="M30,84 Q18,84 18,70 L18,52 Q18,42 34,42" stroke="#8E99C9" stroke-width="5" fill="none" stroke-linecap="round"/>
<path d="M30,84 Q18,84 18,70 L18,52 Q18,42 34,42" stroke="#E9EEFF" stroke-width="1.6" fill="none" stroke-linecap="round" transform="translate(-1 -1)"/>
<path d="M90,84 Q102,84 102,70 L102,52 Q102,42 86,42" stroke="#5F6A9B" stroke-width="5" fill="none" stroke-linecap="round"/>
<circle cx="47" cy="84" r="2.2" fill="#FF9AD5"/><circle cx="54" cy="85.5" r="2.2" fill="#8FD3FF"/>
{sparkle(100, 26, 4, .85, "#E3F6FF")}'''))

# 8 혜성의 심장 (strong halo)
p = "c8_"
heart = [(60,40),(52,31),(41,29),(31,35),(27,48),(32,62),(46,76),(60,88),(74,76),(88,62),(93,48),(89,35),(79,29),(68,31)]
items.append(("08-comet-heart", "혜성의 심장", 8, f'''{halo(p, "#8FD3FF", strong=True)}<defs>{defs_common(p)}
{lin(p, "tail", [(0, "#FFFFFF"), (.4, "#8FD3FF"), (1, "#8A6CFF00")])}
{lin(p, "ped", METAL_H)}
<linearGradient id="{p}tail2" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#8FD3FF" stop-opacity="0"/></linearGradient>
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="4"/></filter>
</defs>
{shadow(p, 96)}
<rect x="44" y="86" width="32" height="6" fill="url(#{p}ped)"/>
<ellipse cx="60" cy="92" rx="16" ry="4" fill="url(#{p}ped)"/>
<ellipse cx="60" cy="86" rx="16" ry="4" fill="#DDE3FB"/>
<path d="M84,30 Q100,16 116,12" stroke="url(#{p}tail2)" stroke-width="7" fill="none" stroke-linecap="round" opacity=".7"/><path d="M88,40 Q104,32 114,30" stroke="url(#{p}tail2)" stroke-width="4" fill="none" stroke-linecap="round" opacity=".55"/>
<path d="M60,54 m-34,0 a34,34 0 1 0 0,0.1" fill="#8FD3FF" opacity=".45" filter="url(#{p}glow)"/>
{facet_fan(heart, (52,50), "#FFFFFF", "#7C9BF0")}
<polygon points="41,29 52,31 60,40 50,44 38,40" fill="#fff" opacity=".7"/>
<circle cx="58" cy="56" r="7" fill="#fff" opacity=".7" filter="url(#{p}soft)"/>
<path d="M74,76 L60,88 L46,76" stroke="#8A6CFF" stroke-width="1.6" fill="none" opacity=".6" stroke-linejoin="round"/>
<path d="M88,38 Q94,44 92,52" stroke="#FF9AD5" stroke-width="2" fill="none" opacity=".7" stroke-linecap="round"/>
<g transform="rotate(-16 60 56)"><path d="M10,56 A50,12 0 0 0 110,56" stroke="#E3F6FF" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".9"/><circle cx="100" cy="62" r="3" fill="#fff"/></g>
{sparkle(100, 18, 7)}{sparkle(20, 20, 4.5, .9)}{sparkle(104, 76, 3.5, .8)}{sparkle(18, 88, 3, .7)}'''))

write("comet-tank", "혜성 얼음 탱크", items)
