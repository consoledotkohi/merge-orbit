from art_lib import *
items = []

def mush(p, cx, base, cw, ch, sw, sh, cap, gill="#C98AB8", spots=(), gloss=False, tilt=0):
    capy = base - sh
    x0, x1 = cx - cw/2, cx + cw/2
    s = f'<g transform="rotate({tilt} {cx} {base})">'
    s += f'<path d="M{cx-sw/2},{base} L{cx-sw*.42},{capy} L{cx+sw*.42},{capy} L{cx+sw/2},{base} Q{cx},{base+sw*.18} {cx-sw/2},{base}Z" fill="url(#{p}stem)"/>'
    s += f'<rect x="{cx-sw*.3:.1f}" y="{capy+2}" width="{sw*.14:.1f}" height="{sh-4}" rx="{sw*.07:.1f}" fill="#fff" opacity=".7"/>'
    s += f'<ellipse cx="{cx}" cy="{capy+1.5}" rx="{cw*.45:.1f}" ry="{ch*.22:.1f}" fill="{gill}"/>'
    s += f'<ellipse cx="{cx}" cy="{capy+2.5}" rx="{sw*.55:.1f}" ry="{ch*.1:.1f}" fill="#7A4A86" opacity=".35"/>'
    s += f'<path d="M{x0},{capy} C{x0},{capy-ch*1.3:.1f} {x1},{capy-ch*1.3:.1f} {x1},{capy} Q{cx},{capy+ch*.22:.1f} {x0},{capy}Z" fill="url(#{p}{cap})"/>'
    for sx, sy, sr in spots:
        s += f'<ellipse cx="{cx+sx*cw/2:.1f}" cy="{capy-sy*ch:.1f}" rx="{sr*cw:.1f}" ry="{sr*cw*.7:.1f}" fill="#FFF4E6" opacity=".95"/>'
    if gloss:
        s += f'<path d="M{x0+cw*.14:.1f},{capy-ch*.35:.1f} Q{x0+cw*.2:.1f},{capy-ch*.85:.1f} {cx-cw*.05:.1f},{capy-ch*.93:.1f}" stroke="#fff" stroke-width="{max(1.6,cw*.06):.1f}" fill="none" stroke-linecap="round" opacity=".9"/>'
    else:
        s += f'<ellipse cx="{cx-cw*.18:.1f}" cy="{capy-ch*.7:.1f}" rx="{cw*.2:.1f}" ry="{ch*.18:.1f}" fill="#fff" opacity=".4" filter="url(#{p}soft)"/>'
    s += f'<path d="M{cx+cw*.1:.1f},{capy+ch*.12:.1f} Q{x1-cw*.08:.1f},{capy+ch*.02:.1f} {x1-1:.1f},{capy-ch*.3:.1f}" stroke="#8FD3FF" stroke-width="1" fill="none" opacity=".45" stroke-linecap="round"/>'
    return s + '</g>'

STEM = lambda p: lin(p, "stem", [(0, "#FFF6EA"), (.4, "#F6E6D2"), (1, "#C9B09A")])
PINK = lambda p, n="cap": rad(p, n, [(0, "#FFE3F4"), (.5, "#FF9AD5"), (1, "#C9609E")], cy=".25")
PURP = lambda p, n="cap": rad(p, n, [(0, "#E6DEFF"), (.5, "#A994FF"), (1, "#6A4FD0")], cy=".25")
CYAN = lambda p, n="cap": rad(p, n, [(0, "#F2FCFF"), (.45, "#8FD3FF"), (1, "#3F78C7")], cy=".25")

# 1 포자
p = "s1_"
bumps = "".join(f'<circle cx="{60+15*math.cos(math.radians(a)):.1f}" cy="{80+15*math.sin(math.radians(a)):.1f}" r="2.4" fill="#C98AB8"/>' for a in range(200, 340, 35))
items.append(("01-spore", "포자", 1, f'''<defs>{defs_common(p)}
{sphere_defs(p, "s", "#FFF0FA", "#E6A8D6", "#9E5E98")}
{sphere_defs(p, "t", "#FFF0FA", "#D9A2F0", "#8A5EB0")}
</defs>
{shadow(p, 40)}
{bumps}
{sphere(p, "s", 60, 80, 15, False)}
<circle cx="56" cy="84" r="1.6" fill="#B5679F" opacity=".6"/><circle cx="66" cy="78" r="1.3" fill="#B5679F" opacity=".6"/><circle cx="62" cy="88" r="1" fill="#B5679F" opacity=".6"/>
{sphere(p, "t", 80, 62, 5, False)}
{sphere(p, "t", 42, 58, 3.5, False)}'''))

# 2 꼬마 버섯
p = "s2_"
items.append(("02-tiny-mushroom", "꼬마 버섯", 2, f'''<defs>{defs_common(p)}{STEM(p)}{PINK(p)}</defs>
{shadow(p, 44)}
{mush(p, 60, 95, 40, 20, 14, 18, "cap")}'''))

# 3 점박이 버섯
p = "s3_"
items.append(("03-spotted-mushroom", "점박이 버섯", 3, f'''<defs>{defs_common(p)}{STEM(p)}{PURP(p)}{PINK(p, "cap2")}</defs>
{shadow(p, 58)}
{mush(p, 78, 95, 22, 11, 8, 10, "cap2", tilt=12)}
{mush(p, 56, 95, 48, 24, 15, 22, "cap", gill="#B49AD9", spots=[(-.45,.55,.07),(.05,.85,.09),(.5,.45,.06),(-.1,.35,.05)])}
<path d="M38,95 Q40,88 42,86 M42,95 Q43,90 46,88" stroke="#7EDBA6" stroke-width="1.8" fill="none" stroke-linecap="round"/>'''))

# 4 빛버섯 (gloss + inner glow)
p = "s4_"
items.append(("04-glow-mushroom", "빛버섯", 4, f'''<defs>{defs_common(p)}{STEM(p)}{CYAN(p)}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter></defs>
{shadow(p, 62)}
<ellipse cx="60" cy="56" rx="26" ry="14" fill="#8FD3FF" opacity=".45" filter="url(#{p}glow)"/>
{mush(p, 60, 95, 56, 26, 16, 26, "cap", gill="#9CCDF0", spots=[(-.5,.5,.06),(0,.8,.08),(.45,.55,.065)], gloss=True)}
<circle cx="46" cy="56" r="3.2" fill="#E3FBFF" filter="url(#{p}soft)"/><circle cx="60" cy="48" r="3.6" fill="#E3FBFF" filter="url(#{p}soft)"/><circle cx="73" cy="55" r="3" fill="#E3FBFF" filter="url(#{p}soft)"/>
{sparkle(88, 40, 4.5, .9, "#E3F6FF")}'''))

# 5 버섯 묶음
p = "s5_"
items.append(("05-mushroom-bundle", "버섯 묶음", 5, f'''<defs>{defs_common(p)}{STEM(p)}{PINK(p)}{PURP(p, "cap2")}{CYAN(p, "cap3")}
{lin(p, "rib", [(0, "#FFE3A3"), (1, "#E09A48")], horiz=False)}</defs>
{shadow(p, 68)}
{mush(p, 44, 95, 34, 16, 11, 30, "cap2", gill="#B49AD9", spots=[(-.3,.6,.07),(.35,.5,.06)], gloss=True, tilt=-16)}
{mush(p, 77, 95, 32, 15, 11, 28, "cap3", gill="#9CCDF0", gloss=True, tilt=16)}
{mush(p, 60, 95, 40, 19, 13, 38, "cap", spots=[(-.4,.5,.06),(.1,.8,.07),(.45,.4,.05)], gloss=True)}
<path d="M48,80 Q60,86 72,80 L72,86 Q60,92 48,86Z" fill="url(#{p}rib)"/>
<path d="M60,84 Q50,74 46,80 Q50,88 60,84 Q70,74 74,80 Q70,88 60,84Z" fill="#F0B45C"/>
<path d="M60,84 L54,96 M60,84 L67,96" stroke="#E09A48" stroke-width="3" stroke-linecap="round"/>
<circle cx="60" cy="84" r="2.6" fill="#FFE3A3"/>
{sparkle(90, 42, 4, .85)}'''))

# 6 버섯 수프 (pink halo)
p = "s6_"
items.append(("06-mushroom-soup", "버섯 수프", 6, f'''{halo(p, "#FF9AD5")}<defs>{defs_common(p)}
{lin(p, "bowl", [(0, "#FFF0FA"), (.35, "#FFD6EE"), (.75, "#E98CC2"), (1, "#B25C92")])}
{rad(p, "soup", [(0, "#FFF4DE"), (1, "#F2C98E")], cx=".4", cy=".4", r=".7")}
{lin(p, "spoon", METAL_H)}
</defs>
{shadow(p, 80)}
<ellipse cx="60" cy="93" rx="14" ry="3.4" fill="#B25C92"/>
<ellipse cx="60" cy="58" rx="34" ry="10" fill="#B25C92"/>
<ellipse cx="60" cy="59" rx="30" ry="8" fill="url(#{p}soup)"/>
<g><ellipse cx="50" cy="58" rx="6" ry="2.6" fill="#E6DEFF"/><ellipse cx="50" cy="57.4" rx="5" ry="1.8" fill="#C9B8FF"/>
<ellipse cx="68" cy="61" rx="5.5" ry="2.3" fill="#FFE3F4"/><ellipse cx="68" cy="60.4" rx="4.6" ry="1.6" fill="#FF9AD5"/>
<ellipse cx="62" cy="55" rx="3.6" ry="1.6" fill="#7EDBA6"/><circle cx="44" cy="62" r="1.2" fill="#7EDBA6"/><circle cx="76" cy="57" r="1.2" fill="#7EDBA6"/></g>
<g transform="rotate(28 84 50)"><rect x="82" y="26" width="5" height="34" rx="2.5" fill="url(#{p}spoon)"/><rect x="83" y="28" width="1.5" height="28" rx=".8" fill="#fff"/></g>
<path d="M26,58 A34,32 0 0 0 94,58 Q60,72 26,58Z" fill="url(#{p}bowl)"/>
<path d="M26,58 Q60,72 94,58" stroke="#FFF0FA" stroke-width="3" fill="none" stroke-linecap="round"/>
<path d="M33,66 Q37,80 48,86" stroke="#fff" stroke-width="3" fill="none" opacity=".85" stroke-linecap="round"/>
<path d="M48,48 Q44,40 50,34 Q56,28 52,20" stroke="#fff" stroke-width="2.6" fill="none" opacity=".55" stroke-linecap="round"/>
<path d="M64,46 Q60,38 66,32 Q72,26 68,18" stroke="#fff" stroke-width="2.2" fill="none" opacity=".45" stroke-linecap="round"/>
<polygon points="{star5_pts(60, 78, 4.5, 2)}" fill="#fff" opacity=".7"/>
{sparkle(24, 38, 3.5, .7, "#FFE3F4")}'''))

# 7 포자 랜턴 (cyan halo)
p = "s7_"
items.append(("07-spore-lantern", "포자 랜턴", 7, f'''{halo(p, "#8FD3FF")}<defs>{defs_common(p)}{STEM(p)}{CYAN(p)}
{lin(p, "metal", [(0, "#FFE3A3"), (.3, "#FFF3D6"), (.6, "#F0B45C"), (1, "#A9672A")])}
{rad(p, "glass", [(0, "#FFFFFF"), (.5, "#CDEFFF"), (1, "#7FB6E6")], cx=".4", cy=".4", r=".7")}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="4"/></filter></defs>
{shadow(p, 70)}
<path d="M50,22 A10,10 0 0 1 70,22" stroke="#C98538" stroke-width="3.4" fill="none" stroke-linecap="round"/>
<path d="M50,22 A10,10 0 0 1 70,22" stroke="#FFE3A3" stroke-width="1.2" fill="none" stroke-linecap="round" transform="translate(-.6 -.6)"/>
<ellipse cx="60" cy="60" rx="30" ry="28" fill="#8FD3FF" opacity=".5" filter="url(#{p}glow)"/>
<ellipse cx="60" cy="60" rx="24" ry="26" fill="url(#{p}glass)" opacity=".92"/>
<circle cx="60" cy="64" r="12" fill="#E3FBFF" filter="url(#{p}glow)"/>
{mush(p, 60, 78, 22, 11, 7, 10, "cap", gill="#9CCDF0", gloss=True)}
<circle cx="48" cy="56" r="1.8" fill="#fff"/><circle cx="72" cy="50" r="1.4" fill="#fff"/><circle cx="66" cy="44" r="1.1" fill="#E3FBFF"/><circle cx="52" cy="46" r="1" fill="#E3FBFF"/>
<path d="M42,52 Q44,40 54,36" stroke="#fff" stroke-width="3" fill="none" opacity=".85" stroke-linecap="round"/>
<path d="M36,60 Q60,52 84,60" stroke="#C98538" stroke-width="2.4" fill="none" opacity=".7"/>
{cyl(42, 30, 36, 6, f"url(#{p}metal)", "#FFF3D6", 4)}
<polygon points="56,26 64,26 66,30 54,30" fill="#F0B45C"/>
{cyl(38, 84, 44, 6, f"url(#{p}metal)", "#FFF3D6", 5)}
{sparkle(96, 36, 4.5, .85, "#E3F6FF")}{sparkle(22, 70, 3, .7)}'''))

# 8 거대 버섯 나무 (strong halo)
p = "s8_"
items.append(("08-giant-mushroom-tree", "거대 버섯 나무", 8, f'''{halo(p, "#8A6CFF", strong=True)}<defs>{defs_common(p)}{STEM(p)}{PINK(p)}{PURP(p, "big")}{CYAN(p, "cap3")}
{lin(p, "trunk", [(0, "#FFF6EA"), (.35, "#F3DFC6"), (1, "#B89A80")])}
{lin(p, "door", [(0, "#F7C873"), (1, "#C98538")], horiz=False)}</defs>
{shadow(p, 104)}
<path d="M44,96 Q48,70 50,50 L70,50 Q72,70 76,96 Q60,100 44,96Z" fill="url(#{p}trunk)"/>
<path d="M40,96 Q46,92 50,86 M80,96 Q74,92 70,86" stroke="#D9C1A8" stroke-width="4" fill="none" stroke-linecap="round"/>
<path d="M54,96 L54,84 A6,6 0 0 1 66,84 L66,96Z" fill="url(#{p}door)"/>
<circle cx="63.6" cy="90" r="1" fill="#7A4A1C"/>
<circle cx="60" cy="68" r="4.2" fill="#FFE9A8"/><circle cx="60" cy="68" r="4.2" fill="none" stroke="#C98538" stroke-width="1.4"/>
<path d="M60,63.8 L60,72.2 M55.8,68 L64.2,68" stroke="#C98538" stroke-width="1"/>
<rect x="52" y="54" width="3" height="40" rx="1.5" fill="#fff" opacity=".55"/>
<ellipse cx="60" cy="50" rx="44" ry="8" fill="#B49AD9"/>
<ellipse cx="60" cy="52" rx="14" ry="3" fill="#7A4A86" opacity=".4"/>
<path d="M14,50 C14,8 106,8 106,50 Q60,60 14,50Z" fill="url(#{p}big)"/>
<ellipse cx="38" cy="34" rx="6" ry="4.2" fill="#FFF4E6"/><ellipse cx="62" cy="22" rx="7" ry="4.6" fill="#FFF4E6"/><ellipse cx="84" cy="34" rx="5" ry="3.5" fill="#FFF4E6"/><ellipse cx="54" cy="42" rx="4" ry="2.6" fill="#FFF4E6"/><ellipse cx="76" cy="44" rx="3.4" ry="2.2" fill="#FFF4E6"/>
<path d="M22,38 Q28,22 46,16" stroke="#fff" stroke-width="3.2" fill="none" opacity=".85" stroke-linecap="round"/>
<path d="M66,54 Q90,54 104,46" stroke="#8FD3FF" stroke-width="1.4" fill="none" opacity=".55" stroke-linecap="round"/>
{mush(p, 30, 96, 20, 10, 7, 9, "cap", gloss=True, tilt=-8)}
{mush(p, 90, 96, 16, 8, 6, 8, "cap3", gill="#9CCDF0", gloss=True, tilt=10)}
<circle cx="16" cy="66" r="2" fill="#E3FBFF"/><circle cx="104" cy="64" r="1.6" fill="#FFE3F4"/><circle cx="96" cy="14" r="1.4" fill="#E3FBFF"/>
{sparkle(104, 20, 6.5)}{sparkle(14, 18, 4.5, .9)}{sparkle(108, 80, 3.5, .8)}{sparkle(12, 82, 3, .7)}'''))

write("spore-farm", "포자 농장", items)
