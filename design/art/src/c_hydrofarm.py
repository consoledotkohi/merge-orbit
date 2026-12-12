from art_lib import *
items = []

# 1 씨앗 (matte)
p = "h1_"
items.append(("01-seed", "씨앗", 1, f'''<defs>{defs_common(p)}
<radialGradient id="{p}s" cx=".35" cy=".3" r=".8"><stop offset="0" stop-color="#FBE6C8"/><stop offset=".6" stop-color="#E2BB8C"/><stop offset="1" stop-color="#B08360"/></radialGradient>
<radialGradient id="{p}s2" cx=".35" cy=".3" r=".8"><stop offset="0" stop-color="#F3DDBE"/><stop offset="1" stop-color="#A57A58"/></radialGradient>
</defs>
{shadow(p, 42)}
<g transform="rotate(28 72 86)"><ellipse cx="72" cy="86" rx="8" ry="5.5" fill="url(#{p}s2)"/><ellipse cx="70" cy="84" rx="3" ry="1.4" fill="#fff" opacity=".35"/></g>
<g transform="rotate(-30 54 78)">
<path d="M54,60 C66,66 66,90 54,96 C42,90 42,66 54,60Z" fill="url(#{p}s)"/>
<path d="M54,63 C58,70 58,88 54,93" stroke="#A97C58" stroke-width="1.4" fill="none" opacity=".6" stroke-linecap="round"/>
<path d="M55.4,63 C59.4,70 59.4,88 55.4,93" stroke="#FFF1DC" stroke-width=".9" fill="none" opacity=".6" stroke-linecap="round"/>
<ellipse cx="49" cy="72" rx="3.2" ry="7" fill="#fff" opacity=".4" filter="url(#{p}soft)"/>
<path d="M61,80 C61,87 58,92 54,95" stroke="#8FD3FF" stroke-width="1.1" fill="none" opacity=".35" stroke-linecap="round"/>
</g>'''))

# 2 새싹 (matte)
p = "h2_"
items.append(("02-sprout", "새싹", 2, f'''<defs>{defs_common(p)}
<linearGradient id="{p}soil" x1="0" x2="1"><stop offset="0" stop-color="#B49AC9"/><stop offset=".5" stop-color="#8E77A8"/><stop offset="1" stop-color="#5F4F7E"/></linearGradient>
<linearGradient id="{p}top" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#7A6596"/><stop offset="1" stop-color="#9C86B6"/></linearGradient>
<linearGradient id="{p}stem" x1="0" x2="1"><stop offset="0" stop-color="#C6F6D8"/><stop offset="1" stop-color="#5FBF92"/></linearGradient>
</defs>
{shadow(p, 50)}
<path d="M36,82 Q38,96 60,96 Q82,96 84,82 Z" fill="url(#{p}soil)"/>
<ellipse cx="60" cy="82" rx="24" ry="7.5" fill="url(#{p}top)"/>
<path d="M38,82 A22,6.5 0 0 1 82,82" stroke="#C7B4DB" stroke-width="1.4" fill="none" opacity=".7"/>
<circle cx="48" cy="84" r="1.6" fill="#5C4C7A"/><circle cx="70" cy="85" r="1.3" fill="#5C4C7A"/><circle cx="66" cy="80" r="1.1" fill="#B9A6CF"/>
<ellipse cx="60" cy="83" rx="5" ry="1.8" fill="#3E3260" opacity=".6"/>
<path d="M60,83 C60,74 58,68 60,58" stroke="url(#{p}stem)" stroke-width="3.6" fill="none" stroke-linecap="round"/>
{leaf(60, 60, -150, 22, 9, GREEN_L, GREEN_D)}
{leaf(60, 58, -28, 24, 10, GREEN_L, GREEN_D)}
<path d="M64,55 Q72,50 80,52" stroke="#fff" stroke-width="1.4" fill="none" opacity=".7" stroke-linecap="round"/>'''))

# 3 우주 상추 (matte)
p = "h3_"
def blob(cx, cy, rx, ry, g, rot=0):
    return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="url(#{p}{g})" transform="rotate({rot} {cx} {cy})"/>'
items.append(("03-space-lettuce", "우주 상추", 3, f'''<defs>{defs_common(p)}
<radialGradient id="{p}back" cx=".4" cy=".3" r=".8"><stop offset="0" stop-color="#8EDDB8"/><stop offset="1" stop-color="#3E8F78"/></radialGradient>
<radialGradient id="{p}mid" cx=".38" cy=".3" r=".8"><stop offset="0" stop-color="#B7F2D2"/><stop offset="1" stop-color="#55B08F"/></radialGradient>
<radialGradient id="{p}front" cx=".38" cy=".28" r=".85"><stop offset="0" stop-color="#E4FFF0"/><stop offset=".5" stop-color="#A3EBC5"/><stop offset="1" stop-color="#5CB896"/></radialGradient>
<radialGradient id="{p}heart" cx=".4" cy=".3" r=".8"><stop offset="0" stop-color="#F4FFE6"/><stop offset="1" stop-color="#B8E8A6"/></radialGradient>
</defs>
{shadow(p, 62)}
{blob(42, 74, 15, 18, "back", -25)}
{blob(78, 74, 15, 18, "back", 25)}
{blob(60, 62, 18, 16, "back")}
<ellipse cx="60" cy="62" rx="12" ry="9" fill="url(#{p}heart)"/>
<path d="M54,58 Q60,54 66,58" stroke="#fff" stroke-width="1.4" fill="none" opacity=".6" stroke-linecap="round"/>
{blob(46, 78, 16, 17, "mid", -15)}
{blob(74, 78, 16, 17, "mid", 15)}
<path d="M34,78 Q38,66 48,64 Q60,62 60,76 Q60,94 46,95 Q34,94 34,78Z" fill="url(#{p}front)"/>
<path d="M86,78 Q82,66 72,64 Q60,62 60,76 Q60,94 74,95 Q86,94 86,78Z" fill="url(#{p}mid)"/>
<path d="M60,74 Q58,86 50,94" stroke="#E4FFF0" stroke-width="1.6" fill="none" opacity=".8" stroke-linecap="round"/>
<path d="M60,74 Q62,86 70,94" stroke="#3E8F78" stroke-width="1.4" fill="none" opacity=".6" stroke-linecap="round"/>
<path d="M38,74 Q42,68 48,67" stroke="#fff" stroke-width="2" fill="none" opacity=".6" stroke-linecap="round"/>
<circle cx="44" cy="82" r="1.2" fill="#fff" opacity=".6"/><circle cx="72" cy="70" r="1" fill="#8FD3FF" opacity=".8"/><circle cx="52" cy="66" r=".9" fill="#8FD3FF" opacity=".8"/>
<path d="M84,82 Q83,90 76,94" stroke="#8FD3FF" stroke-width="1.2" fill="none" opacity=".4" stroke-linecap="round"/>'''))

# 4 별 토마토 (gloss)
p = "h4_"
items.append(("04-star-tomato", "별 토마토", 4, f'''<defs>{defs_common(p)}
<radialGradient id="{p}t" cx=".36" cy=".32" r=".78"><stop offset="0" stop-color="#FFE0E4"/><stop offset=".45" stop-color="#FF8FA8"/><stop offset="1" stop-color="#C24A70"/></radialGradient>
</defs>
{shadow(p, 66)}
<ellipse cx="60" cy="68" rx="32" ry="28" fill="url(#{p}t)"/>
<path d="M44,46 Q42,68 48,92" stroke="#E36A8C" stroke-width="1.6" fill="none" opacity=".45"/>
<path d="M76,46 Q80,68 72,92" stroke="#B5406A" stroke-width="1.6" fill="none" opacity=".45"/>
<path d="M66,95 A32,28 0 0 0 91,72" stroke="#8FD3FF" stroke-width="3" fill="none" opacity=".4" stroke-linecap="round"/>
<ellipse cx="46" cy="56" rx="9" ry="5.5" fill="#fff" opacity=".9" transform="rotate(-35 46 56)"/>
<circle cx="56" cy="50" r="1.8" fill="#fff"/>
<polygon points="{star5_pts(48, 74, 4, 1.8)}" fill="#fff" opacity=".55"/>
{calyx(60, 43, 13)}
{sparkle(84, 50, 4.5, .9)}'''))

# 5 달빛 베리 (gloss)
p = "h5_"
def moon(cx, cy, r):
    ax, ay, bx, by = cx-r*.62, cy-r*.12, cx-r*.08, cy-r*.64
    return (f'<path d="M{ax:.1f},{ay:.1f} A{r*.37:.1f},{r*.37:.1f} 0 0 1 {bx:.1f},{by:.1f} A{r*.52:.1f},{r*.52:.1f} 0 0 0 {ax:.1f},{ay:.1f}Z" fill="#fff" opacity=".92"/>'
            f'<circle cx="{cx+r*.25:.1f}" cy="{cy-r*.45:.1f}" r="{r*.07:.1f}" fill="#fff" opacity=".9"/>')
items.append(("05-moonlight-berry", "달빛 베리", 5, f'''<defs>{defs_common(p)}
{sphere_defs(p, "b", "#F1EDFF", "#A994FF", "#5E44C2")}
{sphere_defs(p, "b2", "#E3F6FF", "#8FC7FF", "#4E6FD0")}
</defs>
{shadow(p, 72)}
{leaf(56, 50, -160, 22, 8, GREEN_L, GREEN_D)}
{leaf(62, 48, -20, 24, 9, GREEN_L, GREEN_D)}
<path d="M60,50 Q58,40 62,34" stroke="#5FBF92" stroke-width="2.6" fill="none" stroke-linecap="round"/>
{sphere(p, "b2", 78, 74, 15, False)}
{sphere(p, "b", 44, 74, 16, False)}
{sphere(p, "b", 61, 62, 17, False)}{moon(78, 74, 15)}
{moon(61, 62, 17)}{moon(44, 74, 16)}

{sparkle(88, 50, 4.5, .9, "#E3F6FF")}{sparkle(32, 52, 3, .7)}'''))

# 6 과일 바구니 (soft pink halo)
p = "h6_"
weave = "".join(f'<path d="M{30+i*.0:.0f},{y} Q60,{y+9} 90,{y}" stroke="#B57A42" stroke-width="2" fill="none" opacity=".55"/>'
                f'<path d="M30,{y+1.8} Q60,{y+10.8} 90,{y+1.8}" stroke="#FFE7BE" stroke-width="1" fill="none" opacity=".6"/>'
                for i, y in enumerate((70, 78, 86)))
ribs = "".join(f'<path d="M{x},{66+abs(x-60)*-0.0:.0f} L{60+(x-60)*.82:.1f},95" stroke="#B57A42" stroke-width="1.2" opacity=".35"/>' for x in (42, 52, 62, 72, 82))
items.append(("06-fruit-basket", "과일 바구니", 6, f'''<defs>{defs_common(p)}
<radialGradient id="{p}halo" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#FF9AD5" stop-opacity=".42"/><stop offset=".6" stop-color="#FF9AD5" stop-opacity=".14"/><stop offset="1" stop-color="#FF9AD5" stop-opacity="0"/></radialGradient>
<linearGradient id="{p}body" x1="0" x2="1"><stop offset="0" stop-color="#FBE2B0"/><stop offset=".4" stop-color="#EBB772"/><stop offset="1" stop-color="#A86F3A"/></linearGradient>
<linearGradient id="{p}handle" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFE7BE"/><stop offset="1" stop-color="#C98A4C"/></linearGradient>
{sphere_defs(p, "t", "#FFE0E4", "#FF8FA8", "#C24A70")}
{sphere_defs(p, "b", "#F1EDFF", "#A994FF", "#5E44C2")}
{sphere_defs(p, "o", "#FFF3D6", "#FFC96E", "#D98A3A")}
</defs>
<circle cx="60" cy="58" r="54" fill="url(#{p}halo)"/>
{shadow(p, 84)}
<path d="M30,62 C30,26 90,26 90,62" stroke="#A86F3A" stroke-width="7" fill="none" stroke-linecap="round"/>
<path d="M30,62 C30,27 90,27 90,62" stroke="url(#{p}handle)" stroke-width="5" fill="none" stroke-linecap="round"/>
<path d="M36,46 C40,34 52,30 60,30" stroke="#fff" stroke-width="1.4" fill="none" opacity=".7" stroke-linecap="round"/>
<ellipse cx="60" cy="62" rx="31" ry="9.5" fill="#6B4A2A"/>
{leaf(64, 60, -10, 26, 8, GREEN_L, GREEN_D)}
{sphere(p, "o", 74, 54, 10)}
{sphere(p, "b", 82, 60, 6.5)}
{sphere(p, "t", 48, 54, 12)}
{calyx(48, 43.5, 6)}
{sphere(p, "b", 62, 58, 6.5)}
<path d="M28,62 L36,90 Q60,100 84,90 L92,62 Q60,74 28,62Z" fill="url(#{p}body)"/>
{weave}{ribs}
<path d="M28.5,62 Q60,74 91.5,62" stroke="#FFE7BE" stroke-width="4" fill="none" stroke-linecap="round"/>
<path d="M30,61.2 Q60,72.4 90,61.2" stroke="#fff" stroke-width="1.2" fill="none" opacity=".7" stroke-linecap="round"/>
<path d="M88,66 L83,89" stroke="#8FD3FF" stroke-width="1.2" opacity=".4" stroke-linecap="round"/>
{sparkle(24, 40, 3.5, .7, "#FFE3F4")}'''))

# 7 별빛 샐러드 (soft cyan halo)
p = "h7_"
items.append(("07-starlight-salad", "별빛 샐러드", 7, f'''<defs>{defs_common(p)}
<radialGradient id="{p}halo" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#8FD3FF" stop-opacity=".45"/><stop offset=".6" stop-color="#8FD3FF" stop-opacity=".15"/><stop offset="1" stop-color="#8FD3FF" stop-opacity="0"/></radialGradient>
<linearGradient id="{p}bowl" x1="0" x2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset=".35" stop-color="#DDF2FF"/><stop offset=".75" stop-color="#8CC3EE"/><stop offset="1" stop-color="#5A8FCF"/></linearGradient>
{sphere_defs(p, "t", "#FFE0E4", "#FF8FA8", "#C24A70")}
{sphere_defs(p, "b", "#F1EDFF", "#A994FF", "#5E44C2")}
</defs>
<circle cx="60" cy="58" r="54" fill="url(#{p}halo)"/>
{shadow(p, 90)}
<ellipse cx="60" cy="93" rx="16" ry="3.6" fill="#6F9FD6"/>
<ellipse cx="60" cy="58" rx="38" ry="11" fill="#2F5C99"/>
{leaf(40, 58, -150, 20, 8, GREEN_L, GREEN_D)}
{leaf(80, 58, -30, 20, 8, GREEN_L, GREEN_D)}
{leaf(52, 56, -110, 20, 8, "#C7F7DA", "#6FCB9E")}
{leaf(66, 56, -70, 22, 8, GREEN_L, GREEN_D)}
{leaf(60, 58, -92, 24, 9, "#D8FBE6", "#7ED7A8")}
{sphere(p, "t", 42, 52, 7.5)}
{sphere(p, "b", 76, 50, 6)}
{sphere(p, "b", 70, 56, 5)}
{star3d(52, 44, 6, "#FFD98A", "#C98538")}
{star3d(78, 38, 4.5, "#FFD98A", "#C98538")}
{star3d(36, 40, 3.8, "#FFE7B0", "#C98538")}
<path d="M22,58 A38,34 0 0 0 98,58 Q60,72 22,58Z" fill="url(#{p}bowl)"/>
<path d="M22,58 Q60,72 98,58" stroke="#FFFFFF" stroke-width="3" fill="none" stroke-linecap="round"/>
<path d="M30,66 Q34,80 46,86" stroke="#fff" stroke-width="3" fill="none" opacity=".85" stroke-linecap="round"/>
<path d="M90,70 Q84,84 70,90" stroke="#8FD3FF" stroke-width="1.4" fill="none" opacity=".6" stroke-linecap="round"/>
<polygon points="{star5_pts(60, 78, 5, 2.2)}" fill="#8FD3FF" opacity=".75"/>
{sparkle(98, 34, 4.5, .85, "#E3F6FF")}{sparkle(22, 30, 3, .7)}'''))

# 8 은하 만찬 (strong halo + sparkles)
p = "h8_"
drips = "".join(f'<path d="M{x-3},{48+abs(x-60)*-0.0:.0f} L{x+3},48 L{x+3},{48+h} A3,3 0 0 1 {x-3},{48+h} Z" fill="#F4ECFF"/>'
                for x, h in ((42, 7), (51, 11), (62, 6), (72, 10), (80, 5)))
items.append(("08-galaxy-feast", "은하 만찬", 8, f'''<defs>{defs_common(p)}
<radialGradient id="{p}halo" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#B9A4FF" stop-opacity=".85"/><stop offset=".35" stop-color="#8A6CFF" stop-opacity=".5"/><stop offset=".7" stop-color="#8FD3FF" stop-opacity=".15"/><stop offset="1" stop-color="#8FD3FF" stop-opacity="0"/></radialGradient>
<linearGradient id="{p}cake" x1="0" x2="1"><stop offset="0" stop-color="#D9CCFF"/><stop offset=".35" stop-color="#9F86FF"/><stop offset=".8" stop-color="#6A4FD0"/><stop offset="1" stop-color="#46349E"/></linearGradient>
<linearGradient id="{p}band" x1="0" x2="1"><stop offset="0" stop-color="#E3F6FF"/><stop offset=".4" stop-color="#8FD3FF"/><stop offset="1" stop-color="#4E86C9"/></linearGradient>
<radialGradient id="{p}top" cx=".4" cy=".35" r=".8"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#E2D6FF"/></radialGradient>
<linearGradient id="{p}plate" x1="0" x2="1"><stop offset="0" stop-color="#FFE7B0"/><stop offset=".5" stop-color="#F0B45C"/><stop offset="1" stop-color="#A9672A"/></linearGradient>
{sphere_defs(p, "t", "#FFE0E4", "#FF8FA8", "#C24A70")}
{sphere_defs(p, "b", "#F1EDFF", "#A994FF", "#5E44C2")}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>
</defs>
<circle cx="60" cy="52" r="52" fill="url(#{p}halo)"/>
{shadow(p, 104)}
<ellipse cx="60" cy="88" rx="48" ry="9" fill="#A9672A"/>
<ellipse cx="60" cy="85" rx="48" ry="9" fill="url(#{p}plate)"/>
<ellipse cx="60" cy="84" rx="40" ry="6.5" fill="#FFE7B0" opacity=".55"/>
<path d="M16,83 A44,7.5 0 0 1 50,76.5" stroke="#fff" stroke-width="1.6" fill="none" opacity=".8" stroke-linecap="round"/>
<rect x="36" y="48" width="48" height="30" fill="url(#{p}cake)"/>
<ellipse cx="60" cy="78" rx="24" ry="6.5" fill="url(#{p}cake)"/>
<rect x="36" y="62" width="48" height="5" fill="url(#{p}band)"/>
<path d="M36,67 A24,6.5 0 0 0 84,67" fill="none" stroke="#4E86C9" stroke-width="0" />
<circle cx="44" cy="72" r="1" fill="#fff"/><circle cx="70" cy="56" r=".9" fill="#fff"/><circle cx="56" cy="74" r=".7" fill="#fff"/><circle cx="78" cy="72" r=".8" fill="#E3F6FF"/>
{drips}
<ellipse cx="60" cy="48" rx="24" ry="6.5" fill="url(#{p}top)"/>
<path d="M60,48 m-14,0 a14,4 0 0 1 14,-4 a10,3 0 0 1 10,3 a7,2 0 0 1 -7,2 a4,1.2 0 0 1 -4,-1" stroke="#A994FF" stroke-width="1.6" fill="none" stroke-linecap="round"/>
<path d="M60,48 m14,1 a14,4 0 0 1 -14,3" stroke="#FF9AD5" stroke-width="1.4" fill="none" stroke-linecap="round" opacity=".8"/>
<rect x="40" y="52" width="2.4" height="22" rx="1.2" fill="#fff" opacity=".55"/>
<circle cx="60" cy="34" r="10" fill="#FFD98A" opacity=".55" filter="url(#{p}glow)"/>
{star3d(60, 34, 10, "#FFD98A", "#C98538", 3)}
{sphere(p, "t", 26, 80, 9)}
{calyx(26, 72, 4.5)}
{sphere(p, "b", 92, 80, 6.5)}
{sphere(p, "b", 98, 84, 5)}
{leaf(84, 86, -170, 14, 5, GREEN_L, GREEN_D)}
{sparkle(100, 18, 7)}{sparkle(18, 22, 5, .9)}{sparkle(104, 56, 3.5, .8)}{sparkle(16, 58, 3, .7)}'''))


write("hydrofarm", "하이드로팜", items)
