import os, shutil
from art_lib import *

GOLD_H = [(0, "#FFE3A3"), (.35, "#FFF3D6"), (.7, "#F0B45C"), (1, "#B9772F")]
items = []

def plinth(p, w=64, top_col="#C9D1F2"):
    # shared generator base: navy-metal plinth with cyan status light
    x = 60 - w / 2
    return (f'<rect x="{x}" y="84" width="{w}" height="8" fill="url(#{p}base)"/>'
            f'<ellipse cx="60" cy="92" rx="{w/2}" ry="{w*.12:.1f}" fill="url(#{p}base)"/>'
            f'<ellipse cx="60" cy="84" rx="{w/2}" ry="{w*.12:.1f}" fill="{top_col}"/>'
            f'<circle cx="{60 + w*.32:.1f}" cy="89" r="1.8" fill="#8FD3FF"/><circle cx="{60 + w*.22:.1f}" cy="90.2" r="1.4" fill="#FF9AD5"/>')

def base_defs(p):
    return (defs_common(p) + lin(p, "base", [(0, "#4A5596"), (.35, "#8E99D6"), (1, "#2A3262")]) +
            lin(p, "metal", METAL_H) + lin(p, "gold", GOLD_H) + lin(p, "glass", GLASS_H) +
            f'<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="2.4"/></filter>')

# 1 소행성 채굴기: asteroid with a drill rig on top
p = "b1_"
rock = [(30,86),(28,72),(38,60),(56,56),(76,60),(90,72),(88,86),(60,94)]
items.append(("base-miner", "채굴기", "B", f'''<defs>{base_defs(p)}</defs>
{shadow(p, 76)}
{facet_fan(rock, (52,68), "#E9E3F8", "#5F578A")}
<polygon points="38,60 56,56 76,60 64,66 46,66" fill="#fff" opacity=".35"/>
<polygon points="36,78 40,74 45,76 44,81 39,82" fill="#FFB38A"/><polygon points="74,80 78,77 82,79 80,83" fill="#8FD3FF"/>
<rect x="52" y="28" width="16" height="22" rx="3" fill="url(#{p}gold)"/>
<polygon points="52,50 68,50 60,66" fill="url(#{p}metal)"/><path d="M55,54 L65,54 M57,58 L63,58" stroke="#6E79AA" stroke-width="1.2"/>
<path d="M44,50 L52,30 M76,50 L68,30" stroke="#8E99C9" stroke-width="3" stroke-linecap="round"/>
<rect x="46" y="22" width="28" height="8" rx="3" fill="url(#{p}metal)"/>
<circle cx="74" cy="26" r="7" fill="#E09A48"/><circle cx="74" cy="26" r="2.4" fill="#7A4A1C"/>
{"".join(f'<rect x="72.6" y="17" width="2.8" height="3.4" fill="#E09A48" transform="rotate({a} 74 26)"/>' for a in range(0, 360, 45))}
<rect x="55" y="32" width="2.4" height="15" rx="1.2" fill="#fff" opacity=".8"/>
<circle cx="56" cy="38" r="1.8" fill="#8FD3FF"/>'''))

# 2 하이드로팜: hydroponic glass dome
p = "b2_"
items.append(("base-hydrofarm", "하이드로팜", "B", f'''<defs>{base_defs(p)}{rad(p, "t", [(0, "#FFE0E4"), (.5, "#FF8FA8"), (1, "#C24A70")])}</defs>
{shadow(p, 76)}
{plinth(p, 70)}
<rect x="30" y="72" width="60" height="12" rx="3" fill="#7A6596"/><ellipse cx="60" cy="72" rx="30" ry="6" fill="#9C86B6"/>
{leaf(48, 70, -120, 18, 6, GREEN_L, GREEN_D)}{leaf(50, 70, -60, 20, 7, GREEN_L, GREEN_D)}{leaf(70, 70, -100, 16, 6, GREEN_L, GREEN_D)}
<path d="M66,70 C66,60 70,54 72,50" stroke="#5FBF92" stroke-width="2.4" fill="none"/>
<circle cx="73" cy="50" r="7" fill="url(#{p}t)"/><circle cx="70.6" cy="47.6" r="1.8" fill="#fff"/>
<path d="M30,72 C30,30 90,30 90,72" fill="url(#{p}glass)" opacity=".45"/>
<path d="M30,72 C30,30 90,30 90,72" fill="none" stroke="#E6F7FF" stroke-width="2"/>
<path d="M38,60 Q40,42 54,37" stroke="#fff" stroke-width="3.4" fill="none" stroke-linecap="round" opacity=".9"/>
<path d="M60,40 L60,72 M45,46 L48,72 M75,46 L72,72" stroke="#fff" stroke-width="1" opacity=".5"/>
<rect x="56" y="34" width="8" height="5" rx="2" fill="url(#{p}metal)"/>
<path d="M90,78 Q100,78 100,66 L100,58" stroke="#8FD3FF" stroke-width="4" fill="none" stroke-linecap="round"/>
<circle cx="100" cy="56" r="3.6" fill="#BFF0FF"/>'''))

# 3 혜성 얼음 탱크: frosty glass tank
p = "b3_"
items.append(("base-comet-tank", "혜성 얼음 탱크", "B", f'''<defs>{base_defs(p)}
{lin(p, "liq", [(0, "#BFF3FF"), (.4, "#E8FBFF"), (1, "#4F9BD8")])}</defs>
{shadow(p, 72)}
{plinth(p, 66)}
<rect x="38" y="34" width="44" height="50" fill="url(#{p}glass)" opacity=".7"/>
<rect x="38" y="52" width="44" height="32" fill="url(#{p}liq)"/>
<ellipse cx="60" cy="52" rx="22" ry="4" fill="#E8FBFF"/>
{facet_fan([(54,58),(62,54),(70,60),(66,70),(56,70)], (60,61), "#FFFFFF", "#6FAEE0")}
<circle cx="48" cy="74" r="1.6" fill="#fff"/><circle cx="72" cy="66" r="1.2" fill="#fff"/><circle cx="64" cy="78" r="1.4" fill="#fff"/>
<path d="M43,38 L43,80" stroke="#fff" stroke-width="3" stroke-linecap="round" opacity=".85"/>
{cyl(36, 26, 48, 8, f"url(#{p}metal)", "#F2F5FF", 6)}
<path d="M38,32 Q44,38 48,32 Q52,38 56,32 Q60,40 64,32 Q70,38 74,32 Q78,36 82,32" fill="#F2FCFF" stroke="#F2FCFF" stroke-width="1"/>
<path d="M82,44 L94,44 L94,38" stroke="url(#{p}metal)" stroke-width="4" fill="none" stroke-linecap="round"/>
<circle cx="94" cy="36" r="4" fill="#FF9AD5"/><path d="M91,36 L97,36" stroke="#fff" stroke-width="1.4"/>
{sparkle(26, 40, 3.4, .8, "#E3F6FF")}'''))

# 4 포자 농장: mushroom incubator
p = "b4_"
items.append(("base-spore-farm", "포자 농장", "B", f'''<defs>{base_defs(p)}
{rad(p, "cap", [(0, "#E6DEFF"), (.5, "#A994FF"), (1, "#6A4FD0")], cy=".25")}
{lin(p, "stem", [(0, "#FFF6EA"), (.4, "#F6E6D2"), (1, "#C9B09A")])}</defs>
{shadow(p, 74)}
{plinth(p, 66)}
<path d="M44,84 L46,56 L74,56 L76,84Z" fill="url(#{p}stem)"/>
<circle cx="60" cy="70" r="7" fill="url(#{p}metal)"/><circle cx="60" cy="70" r="4.6" fill="#141833"/><circle cx="60" cy="70" r="3" fill="#B49AD9" opacity=".8" filter="url(#{p}soft)"/>
<ellipse cx="60" cy="56" rx="30" ry="6" fill="#B49AD9"/>
<path d="M28,56 C28,20 92,20 92,56 Q60,64 28,56Z" fill="url(#{p}cap)"/>
<circle cx="46" cy="40" r="5" fill="#FFF4E6"/><circle cx="66" cy="32" r="6" fill="#FFF4E6"/><circle cx="80" cy="46" r="4" fill="#FFF4E6"/>
<circle cx="66" cy="32" r="3" fill="#8FD3FF" opacity=".7"/>
<path d="M34,46 Q38,30 52,26" stroke="#fff" stroke-width="3" fill="none" stroke-linecap="round" opacity=".85"/>
<circle cx="88" cy="22" r="2.6" fill="#E6A8D6"/><circle cx="96" cy="32" r="1.8" fill="#E6A8D6"/><circle cx="28" cy="24" r="2" fill="#D9A2F0"/>'''))

# 5 화물 도킹베이: crane dropping a box onto a pad
p = "b5_"
items.append(("base-cargo-dock", "화물 도킹베이", "B", f'''<defs>{base_defs(p)}</defs>
{shadow(p, 78)}
{plinth(p, 74)}
<polygon points="30,80 60,70 90,80 60,90" fill="#FFE08A" opacity=".85"/>
<path d="M38,80 L60,73 L82,80 L60,87Z" fill="none" stroke="#C98538" stroke-width="1.4" stroke-dasharray="4 3"/>
<rect x="28" y="30" width="7" height="50" rx="2" fill="url(#{p}metal)"/>
<rect x="28" y="26" width="60" height="7" rx="3" fill="url(#{p}gold)"/>
<path d="M36,33 L48,26 M48,33 L60,26 M60,33 L72,26" stroke="#C98538" stroke-width="1.4"/>
<path d="M76,33 L76,46" stroke="#5F6A9B" stroke-width="1.6"/>
<polygon points="76,46 64,52 76,58 88,52" fill="#FBE6C8"/><polygon points="64,52 76,58 76,72 64,66" fill="#E9C496"/><polygon points="76,58 88,52 88,66 76,72" fill="#B98C62"/>
<polygon points="70,49 82,55 82,57 70,51" fill="#8FD3FF"/>
<rect x="30" y="34" width="2" height="40" rx="1" fill="#fff" opacity=".8"/>
<circle cx="31.5" cy="40" r="2.4" fill="#FF9AD5"/>'''))

# 6 플라즈마 발전기: box generator with plasma orb
p = "b6_"
items.append(("base-plasma", "플라즈마 발전기", "B", f'''<defs>{base_defs(p)}
{rad(p, "orb", [(0, "#FFFFFF"), (.4, "#FFD0EC"), (.75, "#A994FF"), (1, "#6A4FD0")], cx=".5", cy=".5", r=".55")}</defs>
{shadow(p, 74)}
{plinth(p, 68)}
<rect x="36" y="58" width="48" height="26" rx="6" fill="url(#{p}metal)"/>
<rect x="42" y="64" width="22" height="12" rx="3" fill="#141833"/><path d="M44,70 L48,70 L50,66 L53,74 L56,68 L58,70 L62,70" stroke="#8FD3FF" stroke-width="1.4" fill="none"/>
<circle cx="72" cy="66" r="3" fill="#F0B45C"/><circle cx="72" cy="75" r="3" fill="#FF9AD5"/>
<rect x="38" y="60" width="2.4" height="20" rx="1.2" fill="#fff" opacity=".85"/>
<rect x="56" y="48" width="8" height="10" fill="url(#{p}gold)"/>
<circle cx="60" cy="34" r="17" fill="#C9B8FF" opacity=".6" filter="url(#{p}glow)"/>
<circle cx="60" cy="34" r="14" fill="url(#{p}orb)"/>
<path d="M60,34 L52,26 M60,34 L70,28 M60,34 L66,44 M60,34 L50,40" stroke="#fff" stroke-width="1.2" stroke-linecap="round" opacity=".9"/>
<path d="M50,27 Q53,22 58,21" stroke="#fff" stroke-width="2.2" fill="none" stroke-linecap="round"/>
<path d="M80,30 L88,26 L86,22 L94,18" stroke="#BFF3FF" stroke-width="1.8" fill="none" stroke-linecap="round" stroke-linejoin="round"/>'''))

# 7 유물 발굴기: dig site with a little drill and a relic peeking out
p = "b7_"
items.append(("base-relic", "유물 발굴기", "B", f'''<defs>{base_defs(p)}
{rad(p, "dirt", [(0, "#D9C1A8"), (.6, "#A88B76"), (1, "#6E5848")], cy=".2")}</defs>
{shadow(p, 76)}
{plinth(p, 72)}
<path d="M28,84 Q34,62 60,58 Q86,62 92,84Z" fill="url(#{p}dirt)"/>
<path d="M40,66 Q50,60 60,60" stroke="#F3E6D6" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".7"/>
<g transform="rotate(-18 52 66)"><rect x="44" y="58" width="16" height="14" rx="2" fill="#8E86B6"/><path d="M47,62 L57,62 M47,66 L55,66" stroke="url(#{p}gold)" stroke-width="1.6"/><circle cx="52" cy="62" r="0" fill="none"/></g>
<circle cx="72" cy="70" r="5" fill="url(#{p}gold)"/><polygon points="{star5_pts(72, 70, 3, 1.3)}" fill="#FFF3D6"/>
<rect x="74" y="24" width="10" height="26" rx="3" fill="url(#{p}gold)"/>
<polygon points="74,50 84,50 79,62" fill="url(#{p}metal)"/>
<rect x="70" y="20" width="18" height="6" rx="3" fill="url(#{p}metal)"/>
<path d="M88,24 Q98,24 98,40 L98,82" stroke="#8E99C9" stroke-width="3" fill="none" stroke-linecap="round"/>
<path d="M30,52 L44,40" stroke="#A9765F" stroke-width="3" stroke-linecap="round"/><path d="M42,36 L48,42 L44,46 L38,40Z" fill="#FFE08A"/>
<circle cx="64" cy="52" r="1.4" fill="#D9C1A8"/><circle cx="58" cy="48" r="1" fill="#D9C1A8"/>
{sparkle(22, 70, 3.4, .8, "#FFF3D6")}'''))

write("base-generators", "기본 생성기 7종", items)
src_dir = os.path.join(R, "items", "base-generators")
dst = os.path.join(R, "items", "generators")
for f in os.listdir(src_dir):
    shutil.move(os.path.join(src_dir, f), os.path.join(dst, f))
os.rmdir(src_dir)
