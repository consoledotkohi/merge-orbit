from art_lib import *
items = []

def isobox(cx, ty, hw, hh, H, top, left, right, r=3):
    T, Rr, B, L = (cx, ty), (cx+hw, ty+hh), (cx, ty+2*hh), (cx-hw, ty+hh)
    d = lambda q: (q[0], q[1]+H)
    P = lambda l: " ".join(f"{x:.1f},{y:.1f}" for x, y in l)
    s = f'<polygon points="{P([L,B,d(B),d(L)])}" fill="{left}" stroke="{left}" stroke-width="{r}" stroke-linejoin="round"/>'
    s += f'<polygon points="{P([B,Rr,d(Rr),d(B)])}" fill="{right}" stroke="{right}" stroke-width="{r}" stroke-linejoin="round"/>'
    s += f'<polygon points="{P([T,Rr,B,L])}" fill="{top}" stroke="{top}" stroke-width="{r}" stroke-linejoin="round"/>'
    s += f'<path d="M{L[0]+1},{L[1]+.8} L{B[0]},{B[1]+.8} L{Rr[0]-1},{Rr[1]+.8}" stroke="#fff" stroke-width="1.3" fill="none" opacity=".6" stroke-linejoin="round" stroke-linecap="round"/>'
    return s, dict(T=T, R=Rr, B=B, L=L)

KRAFT = ("#FBE6C8", "#E9C496", "#B98C62")

# 1 포장지 (roll)
p = "g1_"
stars = "".join(f'<polygon points="{star5_pts(x, y, 2.6, 1.1)}" fill="#fff" opacity=".85"/>' for x, y in ((48,74),(60,84),(70,72),(40,86),(78,86)))
items.append(("01-wrapping-paper", "포장지", 1, f'''<defs>{defs_common(p)}
{lin(p, "roll", [(0, "#FFE3F4"), (.35, "#FFC2E4"), (.8, "#E98CC2"), (1, "#B25C92")], horiz=False)}
</defs>
{shadow(p, 50)}
<path d="M80,94 L92,96 L96,90 L84,86Z" fill="#FFC2E4"/><path d="M84,86 L96,90 L96,88 L86,84Z" fill="#FFE3F4"/>
<g transform="rotate(-14 60 80)">
<rect x="36" y="68" width="46" height="24" fill="url(#{p}roll)"/>
{stars}
<ellipse cx="82" cy="80" rx="5" ry="12" fill="url(#{p}roll)"/>
<ellipse cx="36" cy="80" rx="5" ry="12" fill="#FFE3F4"/>
<ellipse cx="36" cy="80" rx="3.2" ry="7.6" fill="none" stroke="#E98CC2" stroke-width="1"/>
<ellipse cx="36" cy="80" rx="1.6" ry="3.6" fill="#B9A08A"/>
<rect x="40" y="71" width="40" height="2.6" rx="1.3" fill="#fff" opacity=".7"/>
</g>'''))

# 2 작은 상자
p = "g2_"
box, k = isobox(60, 56, 22, 11, 20, KRAFT[0], KRAFT[1], KRAFT[2])
items.append(("02-small-box", "작은 상자", 2, f'''<defs>{defs_common(p)}</defs>
{shadow(p, 50)}
{box}
<polygon points="49,61.5 71,72.5 71,77 49,66" fill="#8FD3FF" opacity=".85" transform="translate(0 0)"/>
<polygon points="{k['B'][0]-5},{k['B'][1]-2.5} {k['B'][0]+5},{k['B'][1]-2.5}" />
<path d="M49,61.5 L71,72.5" stroke="#E3F6FF" stroke-width="1" opacity=".8"/>
<polygon points="66,81 66,99 71,96.5 71,78.5" fill="#6FB8EA"/>
<path d="M44,80 L52,84 M44,84 L50,87" stroke="#B98C62" stroke-width="1.3" stroke-linecap="round" opacity=".7"/>'''))

# 3 보급품
p = "g3_"
box, k = isobox(60, 54, 26, 13, 22, "#DDF2FF", "#9CCDF0", "#5A8FCF")
items.append(("03-supplies", "보급품", 3, f'''<defs>{defs_common(p)}
{lin(p, "can", [(0, "#FFE3A3"), (.35, "#FFF3D6"), (1, "#C98538")])}</defs>
{shadow(p, 58)}
{box}
<polygon points="40,60 60,70 60,92 40,82" fill="none"/>
<polygon points="45,64.5 49,66.5 49,88.5 45,86.5" fill="#F0B45C"/><polygon points="71,66.5 75,64.5 75,86.5 71,88.5" fill="#C98538"/>
<polygon points="51,76 58,79.5 58,88 51,84.5" fill="#fff" opacity=".92"/><path d="M54.5,79.8 L54.5,85.8 M51.8,81.4 L57.2,84.2" stroke="#FF9AD5" stroke-width="1.8" stroke-linecap="round"/>
{cyl(54, 52, 14, 10, f"url(#{p}can)", "#FFF3D6", 3)}
<ellipse cx="61" cy="52" rx="4" ry="1.2" fill="#C98538"/>
<rect x="56.5" y="54" width="2" height="9" rx="1" fill="#fff" opacity=".8"/>'''))

# 4 공구함 (gloss)
p = "g4_"
box, k = isobox(60, 50, 28, 14, 26, "#FFC2E4", f"url(#{p}l)", f"url(#{p}r)")
items.append(("04-toolbox", "공구함", 4, f'''<defs>{defs_common(p)}
{lin(p, "l", [(0, "#FFB0DC"), (1, "#E070AE")], horiz=False)}
{lin(p, "r", [(0, "#C75C9A"), (1, "#963F78")], horiz=False)}
{lin(p, "h", METAL_H)}</defs>
{shadow(p, 64)}
{box}
<path d="M48,58 C48,40 72,40 72,58" stroke="#5F6A9B" stroke-width="5" fill="none" stroke-linecap="round"/>
<path d="M48,58 C48,41 72,41 72,58" stroke="url(#{p}h)" stroke-width="3.4" fill="none" stroke-linecap="round"/>
<path d="M32,70 L60,84 L88,70" stroke="#963F78" stroke-width="1.4" fill="none" opacity=".7"/>
<polygon points="42,76 48,79 48,85 42,82" fill="url(#{p}h)"/><polygon points="72,79 78,76 78,82 72,85" fill="#8E99C9"/>
<path d="M36,74 L36,90" stroke="#fff" stroke-width="2.6" stroke-linecap="round" opacity=".9"/>
<path d="M44,61 L58,54" stroke="#fff" stroke-width="2" stroke-linecap="round" opacity=".85"/>
{sparkle(88, 50, 4.5, .9)}'''))

# 5 우주복 (gloss)
p = "g5_"
items.append(("05-space-suit", "우주복", 5, f'''<defs>{defs_common(p)}
{lin(p, "suit", [(0, "#FFFFFF"), (.4, "#E6EAFB"), (1, "#9AA5D3")])}
{rad(p, "helm", [(0, "#FFFFFF"), (.6, "#E6EAFB"), (1, "#9AA5D3")])}
{lin(p, "visor", [(0, "#8A6CFF"), (.5, "#5B9BE6"), (1, "#2A2F6E")], horiz=False)}</defs>
{shadow(p, 66)}
<path d="M34,96 Q30,76 40,66 L80,66 Q90,76 86,96Z" fill="url(#{p}suit)"/>
<path d="M30,92 Q24,80 34,68 L40,72 Q34,82 38,92Z" fill="#C9D1F2"/>
<path d="M90,92 Q96,80 86,68 L80,72 Q86,82 82,92Z" fill="#9AA5D3"/>
<rect x="50" y="74" width="20" height="14" rx="4" fill="#DDE3FB"/>
<circle cx="55" cy="81" r="2.4" fill="#FF9AD5"/><circle cx="62" cy="81" r="2.4" fill="#8FD3FF"/><rect x="66" y="78" width="2" height="6" rx="1" fill="#F0B45C"/>
<ellipse cx="60" cy="66" rx="20" ry="5" fill="#F0B45C"/><ellipse cx="60" cy="65" rx="20" ry="4.4" fill="#FFE3A3"/>
<circle cx="60" cy="44" r="22" fill="url(#{p}helm)"/>
<path d="M44,40 Q44,30 60,30 Q76,30 76,40 L76,48 Q76,56 60,56 Q44,56 44,48Z" fill="url(#{p}visor)"/>
<path d="M48,38 Q50,33 58,33" stroke="#fff" stroke-width="2.6" fill="none" stroke-linecap="round" opacity=".9"/>
<circle cx="70" cy="50" r="1.6" fill="#fff" opacity=".8"/>
<path d="M40,30 Q46,24 54,23" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round" opacity=".8"/>
<rect x="76" y="22" width="2.4" height="10" rx="1.2" fill="#9AA5D3" transform="rotate(20 77 27)"/><circle cx="80" cy="21" r="2.4" fill="#FF9AD5"/>
{sparkle(90, 40, 4.5, .9)}'''))

# 6 탐사 배낭 (cyan halo)
p = "g6_"
items.append(("06-explorer-backpack", "탐사 배낭", 6, f'''{halo(p, "#8FD3FF")}<defs>{defs_common(p)}
{lin(p, "bag", [(0, "#C9F0FF"), (.35, "#8FD3FF"), (1, "#3F78C7")])}
{lin(p, "tank", [(0, "#FFE3A3"), (.35, "#FFF3D6"), (1, "#C98538")])}
{lin(p, "pocket", [(0, "#FFE3F4"), (1, "#E98CC2")], horiz=False)}</defs>
{shadow(p, 78)}
{cyl(22, 48, 14, 42, f"url(#{p}tank)", "#FFF3D6", 3)}
{cyl(84, 48, 14, 42, f"url(#{p}tank)", "#FFF3D6", 3)}
<path d="M36,44 Q36,28 60,28 Q84,28 84,44 L84,88 Q84,96 76,96 L44,96 Q36,96 36,88Z" fill="url(#{p}bag)"/>
<path d="M36,46 Q60,38 84,46 L84,54 Q60,46 36,54Z" fill="#5B9BE6"/>
<path d="M36,46 Q60,38 84,46" stroke="#E3F6FF" stroke-width="1.6" fill="none"/>
<rect x="44" y="62" width="32" height="26" rx="7" fill="url(#{p}pocket)"/>
<rect x="44" y="62" width="32" height="6" rx="3" fill="#FFF0FA"/>
<circle cx="60" cy="70" r="2.4" fill="#F0B45C"/>
<polygon points="{star5_pts(60, 79, 4.5, 2)}" fill="#fff" opacity=".9"/>
<path d="M40,46 L40,88" stroke="#fff" stroke-width="2.6" stroke-linecap="round" opacity=".8"/>
<path d="M50,28 Q60,18 70,28" stroke="#3F78C7" stroke-width="3.6" fill="none" stroke-linecap="round"/>
<rect x="74" y="12" width="2" height="18" rx="1" fill="#9AA5D3"/><circle cx="75" cy="12" r="2.6" fill="#FF9AD5"/>
<rect x="25" y="52" width="2.4" height="34" rx="1.2" fill="#fff" opacity=".8"/>
{sparkle(100, 30, 4, .85, "#E3F6FF")}'''))

# 7 탐사 장비 세트 (gold halo)
p = "g7_"
items.append(("07-explorer-kit", "탐사 장비 세트", 7, f'''{halo(p, "#F0B45C")}<defs>{defs_common(p)}
{lin(p, "case", METAL_H)}
{lin(p, "caseR", [(0, "#8E99C9"), (1, "#5F6A9B")], horiz=False)}
{lin(p, "foam", [(0, "#3B3F7A"), (1, "#5A5FA0")], horiz=False)}
{lin(p, "scan", [(0, "#FFC2E4"), (1, "#C9609E")])}
{lin(p, "lamp", [(0, "#FFE3A3"), (.35, "#FFF3D6"), (1, "#C98538")])}</defs>
{shadow(p, 88)}
<polygon points="22,58 60,40 98,58 60,76" fill="#C9D1F2"/>
<polygon points="27,58 60,42.5 93,58 60,73.5" fill="url(#{p}foam)"/>
<g transform="rotate(-26 50 56)"><rect x="36" y="50" width="26" height="12" rx="4" fill="url(#{p}scan)"/><rect x="40" y="52.5" width="12" height="7" rx="2" fill="#8FD3FF"/><rect x="41" y="53.5" width="4" height="2" rx="1" fill="#fff"/><circle cx="57" cy="56" r="2" fill="#F0B45C"/></g>
<g transform="rotate(-26 74 60)"><rect x="64" y="56" width="22" height="8" rx="4" fill="url(#{p}lamp)"/><ellipse cx="86" cy="60" rx="2.5" ry="4" fill="#FFF8E0"/></g>
<rect x="56" y="14" width="2.4" height="46" rx="1.2" fill="#C9D1F2"/>
<path d="M58.4,16 L80,22 L58.4,30Z" fill="#FF9AD5"/><path d="M58.4,16 L80,22 L58.4,22Z" fill="#FFC2E4"/>
<polygon points="{star5_pts(66, 22.5, 3, 1.3)}" fill="#fff"/>
<polygon points="22,58 60,76 60,96 22,78" fill="url(#{p}case)" stroke="#C9D1F2" stroke-width="2" stroke-linejoin="round"/>
<polygon points="60,76 98,58 98,78 60,96" fill="url(#{p}caseR)" stroke="#7884B8" stroke-width="2" stroke-linejoin="round"/>
<path d="M23,58.8 L60,76.8 L97,58.8" stroke="#fff" stroke-width="1.6" fill="none" opacity=".9" stroke-linejoin="round"/>
<polygon points="36,72 44,76 44,82 36,78" fill="#F0B45C"/><polygon points="76,76 84,72 84,78 76,82" fill="#C98538"/>
<path d="M27,64 L27,78" stroke="#fff" stroke-width="2.4" stroke-linecap="round" opacity=".8"/>
{sparkle(98, 34, 4.5, .85, "#FFF3D6")}{sparkle(22, 36, 3, .7)}'''))

# 8 미니 셔틀 (strong halo)
p = "g8_"
items.append(("08-mini-shuttle", "미니 셔틀", 8, f'''{halo(p, "#8A6CFF", strong=True)}<defs>{defs_common(p)}
{lin(p, "body", [(0, "#FFFFFF"), (.35, "#E6EAFB"), (.75, "#A9B4E0"), (1, "#7884B8")], horiz=False)}
{lin(p, "wing", [(0, "#FFC2E4"), (1, "#C9609E")], horiz=False)}
{rad(p, "glass", [(0, "#FFFFFF"), (.4, "#BFF3FF"), (1, "#5B7FE0")])}
{lin(p, "flame", [(0, "#FFFFFF"), (.3, "#8FD3FF"), (1, "#8A6CFF00")])}
{lin(p, "leg", METAL_H)}</defs>
{shadow(p, 96)}
<path d="M40,74 L32,94 M80,74 L88,94" stroke="url(#{p}leg)" stroke-width="3.6" stroke-linecap="round"/>
<ellipse cx="32" cy="94" rx="6" ry="2" fill="#8E99C9"/><ellipse cx="88" cy="94" rx="6" ry="2" fill="#8E99C9"/>
<path d="M106,54 Q118,58 118,62 Q118,66 106,70Z" fill="url(#{p}flame)"/>
<path d="M36,70 L14,86 Q10,88 14,90 L46,82Z" fill="url(#{p}wing)"/>
<path d="M84,70 L106,86 Q110,88 106,90 L74,82Z" fill="#B25C92"/>
<path d="M18,62 Q18,40 58,38 L80,38 Q106,40 106,62 Q106,80 80,82 L42,82 Q18,80 18,62Z" fill="url(#{p}body)"/>
<rect x="96" y="52" width="10" height="20" rx="4" fill="#8E99C9"/>
<path d="M30,60 Q30,46 52,44 L60,44 Q66,44 66,52 L66,62 Q66,66 60,66 L36,66 Q30,66 30,60Z" fill="url(#{p}glass)"/>
<path d="M35,56 Q36,49 48,48" stroke="#fff" stroke-width="2.6" fill="none" stroke-linecap="round" opacity=".9"/>
<rect x="70" y="56" width="22" height="4" rx="2" fill="#F0B45C"/>
<circle cx="76" cy="68" r="3" fill="#FF9AD5"/><circle cx="85" cy="68" r="3" fill="#8FD3FF"/>
<path d="M28,46 Q40,40 56,40" stroke="#fff" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".85"/>
<path d="M56,22 L58,38 L64,38Z" fill="url(#{p}wing)"/>
{sparkle(100, 20, 7)}{sparkle(18, 24, 4.5, .9)}{sparkle(108, 84, 3.5, .8)}{sparkle(14, 100, 3, .7)}'''))

write("cargo-dock", "화물 도킹베이", items)
