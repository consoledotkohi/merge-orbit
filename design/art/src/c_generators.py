from art_lib import *
items = []
GOLD_H = [(0, "#FFE3A3"), (.35, "#FFF3D6"), (.7, "#F0B45C"), (1, "#B9772F")]

def isobox(cx, ty, hw, hh, H, top, left, right, r=3):
    T, Rr, B, L = (cx, ty), (cx+hw, ty+hh), (cx, ty+2*hh), (cx-hw, ty+hh)
    d = lambda q: (q[0], q[1]+H)
    Pp = lambda l: " ".join(f"{x:.1f},{y:.1f}" for x, y in l)
    s = f'<polygon points="{Pp([L,B,d(B),d(L)])}" fill="{left}" stroke="{left}" stroke-width="{r}" stroke-linejoin="round"/>'
    s += f'<polygon points="{Pp([B,Rr,d(Rr),d(B)])}" fill="{right}" stroke="{right}" stroke-width="{r}" stroke-linejoin="round"/>'
    s += f'<polygon points="{Pp([T,Rr,B,L])}" fill="{top}" stroke="{top}" stroke-width="{r}" stroke-linejoin="round"/>'
    s += f'<path d="M{L[0]+1},{L[1]+.8} L{B[0]},{B[1]+.8} L{Rr[0]-1},{Rr[1]+.8}" stroke="#fff" stroke-width="1.3" fill="none" opacity=".6" stroke-linejoin="round" stroke-linecap="round"/>'
    return s

def crate(p, lv):
    # shared crate shape; level changes material, trim and glow
    hw, hh, H = 30, 15, 30
    if lv == 1:
        top, left, right = "#D9D3E8", f"url(#{p}l)", f"url(#{p}r)"
        stops_l, stops_r = [(0, "#B7AFCB"), (1, "#8A82A6")], [(0, "#7A7296"), (1, "#5E5778")]
    elif lv == 2:
        top, left, right = "#E6EEFF", f"url(#{p}l)", f"url(#{p}r)"
        stops_l, stops_r = [(0, "#C9D6F7"), (1, "#8E9FD6")], [(0, "#6F7FB8"), (1, "#525F96")]
    else:
        top, left, right = "#EFE9FF", f"url(#{p}l)", f"url(#{p}r)"
        stops_l, stops_r = [(0, "#C9B8FF"), (1, "#8A6CFF")], [(0, "#6A4FD0"), (1, "#4B3AA8")]
    s = f'<defs>{lin(p, "l", stops_l, horiz=False)}{lin(p, "r", stops_r, horiz=False)}{lin(p, "gold", GOLD_H)}</defs>'
    s += isobox(60, 38, hw, hh, H, top, left, right)
    # lid seam
    s += '<path d="M30,61 L60,76 L90,61" stroke="#000" stroke-width="1.2" fill="none" opacity=".18"/>'
    if lv == 1:
        s += '<path d="M36,66 L44,70 L41,76" stroke="#5E5778" stroke-width="1.4" fill="none" stroke-linecap="round"/>'  # dent / crack
        s += '<polygon points="66,80 76,75 76,82 66,87" fill="#C98538" opacity=".55"/>'  # rust patch
        s += '<polygon points="46,48 58,42 62,44 50,50" fill="#B7AFCB"/>'  # worn tape
        s += '<polygon points="40,72 50,77 50,83 40,78" fill="#E6E0F7" opacity=".7"/><path d="M42,75.5 L48,78.5" stroke="#8A82A6" stroke-width="1"/>'
    if lv >= 2:
        s += '<polygon points="30,70 60,85 60,90 30,75" fill="#8FD3FF"/><polygon points="60,85 90,70 90,75 60,90" fill="#5B9BE6"/>'
        s += '<polygon points="54,79 60,82 60,92 54,89" fill="url(#' + p + 'gold)"/>'
        s += '<rect x="56" y="80" width="2" height="10" fill="#fff" opacity=".0"/>'
    if lv == 3:
        s += '<polygon points="30,53 33,54.5 33,84.5 30,83" fill="url(#' + p + 'gold)"/><polygon points="87,54.5 90,53 90,83 87,84.5" fill="#C98538"/>'
        s += '<path d="M30,53 L60,38 L90,53" stroke="url(#' + p + 'gold)" stroke-width="2.6" fill="none" stroke-linejoin="round"/>'
        s += f'<polygon points="{star5_pts(60, 52, 6, 2.6)}" fill="#FFD98A" transform="scale(1 .55) translate(0 42)"/>'
        s += '<circle cx="74" cy="80" r="2.8" fill="#8FD3FF"/><circle cx="73.2" cy="79.2" r=".9" fill="#fff"/>'
    s += '<path d="M33,58 L33,82" stroke="#fff" stroke-width="2.2" stroke-linecap="round" opacity="' + ('.4' if lv == 1 else '.8') + '"/>'
    return s

for lv in (1, 2, 3):
    p = f"q{lv}_"
    extra = ""
    if lv == 2:
        extra = halo(p, "#8FD3FF", cy=62, r=50)
    if lv == 3:
        extra = halo(p, "#F0B45C", cy=60, r=54)
    tail = f'{sparkle(96, 36, 4.5, .9, "#FFF3D6")}{sparkle(24, 40, 3, .7)}' if lv == 3 else ""
    items.append((f"supply-crate-lv{lv}", f"보급 상자 Lv{lv}", "G", f'''{extra}<defs>{defs_common(p)}</defs>
{shadow(p, 66)}
{crate(p, lv)}{tail}'''))

def capsule(p, r, cy, glow):
    cx = 60
    s = f'''<defs>{rad(p, "top", [(0, "#FFFFFF"), (.45, "#FFD0EC"), (1, "#E070AE")], cx=".38", cy=".3", r=".8")}
{rad(p, "bot", [(0, "#F2F5FF"), (.5, "#B9C3E8"), (1, "#5F6A9B")], cx=".38", cy=".1", r=".9")}
{lin(p, "band", GOLD_H, horiz=False)}
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter></defs>'''
    s += f'<path d="M{cx-r},{cy} A{r},{r} 0 0 0 {cx+r},{cy}Z" fill="url(#{p}bot)"/>'
    s += f'<path d="M{cx-r},{cy} A{r},{r} 0 0 1 {cx+r},{cy}Z" fill="url(#{p}top)" opacity=".95"/>'
    if glow:
        s += f'<circle cx="{cx}" cy="{cy-r*.35:.1f}" r="{r*.35:.1f}" fill="#FFF3D6" filter="url(#{p}glow)"/>'
    s += f'<polygon points="{star5_pts(cx, cy-r*.38, r*.26, r*.11)}" fill="#FFD98A"/>'
    s += f'<rect x="{cx-r}" y="{cy-r*.09:.1f}" width="{2*r}" height="{r*.18:.1f}" rx="{r*.09:.1f}" fill="url(#{p}band)"/>'
    s += f'<circle cx="{cx}" cy="{cy}" r="{r*.14:.1f}" fill="#8FD3FF"/><circle cx="{cx-r*.04:.1f}" cy="{cy-r*.04:.1f}" r="{r*.05:.1f}" fill="#fff"/>'
    s += f'<path d="M{cx-r*.72:.1f},{cy-r*.32:.1f} Q{cx-r*.62:.1f},{cy-r*.78:.1f} {cx-r*.18:.1f},{cy-r*.88:.1f}" stroke="#fff" stroke-width="{max(1.6, r*.1):.1f}" fill="none" stroke-linecap="round" opacity=".9"/>'
    s += f'<path d="M{cx+r*.2:.1f},{cy+r*.95:.1f} A{r},{r} 0 0 0 {cx+r*.95:.1f},{cy+r*.2:.1f}" stroke="#8FD3FF" stroke-width="{max(1, r*.07):.1f}" fill="none" opacity=".45" stroke-linecap="round"/>'
    return s

for key, name, r, halo_c in (("s", "작은", 16, None), ("m", "중간", 23, "#FF9AD5"), ("l", "큰", 32, "#8A6CFF")):
    p = f"k{key}_"
    cy = 96 - r - 1
    pre = halo(p, halo_c, cy=cy, r=r + 22) if halo_c else ""
    tail = f'{sparkle(60 + r + 10, cy - r, 5, .95)}{sparkle(60 - r - 8, cy - r * .3, 3.4, .8)}' if key == "l" else (f'{sparkle(60 + r + 8, cy - r * .8, 3.6, .85)}' if key == "m" else "")
    items.append((f"bonus-capsule-{key}", f"보너스 캡슐 ({name})", "G", f'''{pre}<defs>{defs_common(p)}</defs>
{shadow(p, r * 2)}
{capsule(p, r, cy, key != "s")}{tail}'''))

# 별빛 렌즈 (lighthouse lens)
p = "kl_"
rings = "".join(f'<path d="M{60-w},{y} Q60,{y+5} {60+w},{y}" stroke="#fff" stroke-width="1.6" fill="none" opacity=".75"/><path d="M{60-w},{y+1.6} Q60,{y+6.6} {60+w},{y+1.6}" stroke="#7FA8E6" stroke-width="1" fill="none" opacity=".5"/>' for w, y in ((14, 34), (18, 42), (20, 50), (20, 58), (18, 66)))
items.append(("starlight-lens", "별빛 렌즈", "G", f'''{halo(p, "#F0B45C", strong=True)}<defs>{defs_common(p)}
{lin(p, "glass", [(0, "#BFE6FF"), (.3, "#FFFFFF"), (.65, "#DDF4FF"), (1, "#7FA8E6")])}
{lin(p, "brass", GOLD_H)}
{lin(p, "beam", [(0, "#FFF3D6"), (1, "#FFF3D600")])}<linearGradient id="{p}beamL" x1="1" y1="0" x2="0" y2="0"><stop offset="0" stop-color="#FFF3D6"/><stop offset="1" stop-color="#FFF3D6" stop-opacity="0"/></linearGradient>
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="4"/></filter></defs>
{shadow(p, 84)}
<path d="M78,42 L112,30 L112,68 L78,58Z" fill="url(#{p}beam)" opacity=".7" filter="url(#{p}soft)"/>
<path d="M42,42 L8,30 L8,68 L42,58Z" fill="url(#{p}beamL)" opacity=".7" filter="url(#{p}soft)"/>
{cyl(34, 80, 52, 8, f"url(#{p}brass)", "#FFF3D6", 7)}
<path d="M40,80 L44,72 L76,72 L80,80Z" fill="#C98538"/>
<path d="M40,72 L40,34 Q40,22 60,20 Q80,22 80,34 L80,72Z" fill="url(#{p}glass)" opacity=".95"/>
<circle cx="60" cy="50" r="12" fill="#FFD98A" opacity=".8" filter="url(#{p}glow)"/>
{rings}
{star3d(60, 50, 7, "#FFE9A8", "#E09A48", 1.4)}
<path d="M44,70 L44,36" stroke="#fff" stroke-width="2.6" stroke-linecap="round" opacity=".85"/>
<rect x="38" y="70" width="44" height="4" rx="2" fill="url(#{p}brass)"/>
<path d="M50,20 Q60,10 70,20" stroke="url(#{p}brass)" stroke-width="4" fill="none" stroke-linecap="round"/>
<circle cx="60" cy="13" r="3" fill="url(#{p}brass)"/>
{sparkle(100, 14, 6)}{sparkle(18, 86, 3.4, .8)}'''))

write("generators", "특수 생성기", items)
