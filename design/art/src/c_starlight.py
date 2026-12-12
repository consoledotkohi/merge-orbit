from art_lib import *
items = []
GOLD_H = [(0, "#FFE3A3"), (.35, "#FFF3D6"), (.7, "#F0B45C"), (1, "#B9772F")]
SL, SD = "#FFFBEA", "#E9B860"

# 1 별빛 가루
p = "l1_"
specks = "".join(f'<polygon points="{star5_pts(x, y, r, r*.45)}" fill="#fff" opacity="{o}"/>' for x, y, r, o in ((52,84,2,.9),(64,80,1.6,.8),(70,88,1.8,.9),(58,90,1.3,.7),(46,90,1.2,.7)))
items.append(("01-starlight-dust", "별빛 가루", 1, f'''<defs>{defs_common(p)}
{rad(p, "pile", [(0, "#FFFBEA"), (.55, "#F9DE9E"), (1, "#C9934E")], cx=".38", cy=".2", r=".9")}</defs>
{shadow(p, 46)}
<path d="M36,94 Q42,74 60,72 Q78,74 84,94 Q60,99 36,94Z" fill="url(#{p}pile)"/>
<ellipse cx="54" cy="78" rx="7" ry="2.6" fill="#fff" opacity=".55" filter="url(#{p}soft)"/>
{specks}
<circle cx="80" cy="70" r="1.4" fill="#FFF3D6"/><circle cx="40" cy="74" r="1.1" fill="#FFF3D6"/><circle cx="72" cy="64" r="1" fill="#E3F6FF"/>'''))

# 2 별빛 조각
p = "l2_"
frag = [(60,52),(66,66),(81,67),(70,77),(73,92),(60,84),(54,74)]
items.append(("02-starlight-shard", "별빛 조각", 2, f'''<defs>{defs_common(p)}</defs>
{shadow(p, 46)}
{"".join(f'<polygon points="{" ".join(f"{x+2.4*t:.1f},{y+3*t:.1f}" for x, y in frag)}" fill="#B9842F" stroke="#B9842F" stroke-width="2" stroke-linejoin="round"/>' for t in (1, .5))}
{facet_fan(frag, (63,70), SL, SD)}
<path d="M54,74 L60,84 L73,92" stroke="#fff" stroke-width="1" fill="none" opacity=".5"/>
<path d="M60,52 L54,74" stroke="#fff" stroke-width="1.4" opacity=".7" stroke-linecap="round"/>
<circle cx="48" cy="60" r="1.6" fill="#FFF3D6"/><circle cx="84" cy="58" r="1.2" fill="#FFF3D6"/>'''))

# 3 별빛 결정 (gloss)
p = "l3_"
def prism(cx, base, w, h, tilt):
    pts = [(cx-w/2, base), (cx-w/2, base-h*.7), (cx, base-h), (cx+w/2, base-h*.7), (cx+w/2, base)]
    l = f'<polygon points="{cx-w/2},{base} {cx-w/2},{base-h*.7:.1f} {cx},{base-h} {cx},{base+2}" fill="#FFFBEA"/>'
    r = f'<polygon points="{cx},{base+2} {cx},{base-h} {cx+w/2},{base-h*.7:.1f} {cx+w/2},{base}" fill="#E9B860"/>'
    hl = f'<path d="M{cx-w/2+1.6:.1f},{base-2} L{cx-w/2+1.6:.1f},{base-h*.68:.1f}" stroke="#fff" stroke-width="1.6" stroke-linecap="round"/>'
    return f'<g transform="rotate({tilt} {cx} {base})">{l}{r}{hl}</g>'
items.append(("03-starlight-crystal", "별빛 결정", 3, f'''<defs>{defs_common(p)}
{rad(p, "rock", [(0, "#C9C1E6"), (1, "#6E6698")])}</defs>
{shadow(p, 60)}
{prism(44, 90, 12, 30, -24)}
{prism(76, 90, 12, 34, 22)}
{prism(60, 92, 16, 50, 0)}
<path d="M34,94 Q38,86 50,88 Q60,84 70,88 Q82,86 86,94 Q60,99 34,94Z" fill="url(#{p}rock)"/>
<polygon points="{star5_pts(56, 58, 3.5, 1.5)}" fill="#fff"/>
{sparkle(84, 46, 4.5, .9)}'''))

# 4 별빛 구슬 (halo)
p = "l4_"
items.append(("04-starlight-orb", "별빛 구슬", 4, f'''{halo(p, "#F0B45C")}<defs>{defs_common(p)}
{rad(p, "orb", [(0, "#FFFFFF"), (.5, "#DDF4FF"), (1, "#7FA8E6")], cx=".4", cy=".35", r=".7")}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter></defs>
{shadow(p, 60)}
<circle cx="60" cy="62" r="30" fill="url(#{p}orb)" opacity=".95"/>
<circle cx="60" cy="64" r="14" fill="#FFD98A" opacity=".7" filter="url(#{p}glow)"/>
{star3d(60, 64, 13, "#FFD98A", "#C98538", 2.4)}
<path d="M38,52 Q42,40 54,36" stroke="#fff" stroke-width="3.6" fill="none" stroke-linecap="round" opacity=".9"/>
<circle cx="72" cy="44" r="2" fill="#fff"/>
<path d="M66,91 A30,30 0 0 0 89,70" stroke="#FFE3A3" stroke-width="2.4" fill="none" opacity=".6" stroke-linecap="round"/>
{sparkle(94, 34, 4.5, .9, "#FFF3D6")}{sparkle(26, 84, 3, .7)}'''))

# 5 등대의 불씨 (strong halo)
p = "l5_"
items.append(("05-lighthouse-ember", "등대의 불씨", 5, f'''{halo(p, "#F0B45C", strong=True)}<defs>{defs_common(p)}
{lin(p, "flame", [(0, "#FFFFFF"), (.35, "#FFE9A8"), (.75, "#FFB07A"), (1, "#FF9AD5")], horiz=False)}
{lin(p, "brass", GOLD_H)}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="4"/></filter></defs>
{shadow(p, 96)}
{cyl(38, 86, 44, 6, f"url(#{p}brass)", "#FFF3D6", 5)}
<path d="M48,86 L52,74 L68,74 L72,86Z" fill="#C98538"/>
<path d="M36,62 Q36,80 60,80 Q84,80 84,62" stroke="url(#{p}brass)" stroke-width="5" fill="none" stroke-linecap="round"/>
<circle cx="60" cy="50" r="28" fill="#FFD98A" opacity=".6" filter="url(#{p}glow)"/>
<path d="M60,14 Q70,30 78,40 Q86,54 78,66 Q70,76 60,76 Q50,76 42,66 Q34,54 42,40 Q50,30 60,14Z" fill="url(#{p}flame)"/>
<path d="M60,32 Q66,42 70,50 Q74,60 68,66 Q64,70 60,70 Q56,70 52,66 Q46,60 50,50 Q54,42 60,32Z" fill="#FFFBEA"/>
{star3d(60, 58, 9, "#FFD98A", "#E09A48", 1.6)}
<path d="M46,44 Q48,34 56,28" stroke="#fff" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".8"/>
<path d="M36,62 Q36,80 60,80" stroke="#FFF3D6" stroke-width="1.4" fill="none" stroke-linecap="round" transform="translate(-.6 -1)"/>
<circle cx="80" cy="22" r="1.8" fill="#FFE9A8"/><circle cx="36" cy="30" r="1.4" fill="#FFE9A8"/>
{sparkle(100, 18, 7)}{sparkle(18, 22, 4.5, .9)}{sparkle(104, 76, 3.5, .8)}{sparkle(14, 74, 3, .7)}'''))

write("starlight", "별빛 체인", items)
