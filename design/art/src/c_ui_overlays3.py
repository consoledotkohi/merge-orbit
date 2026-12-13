# Overlays O7 Vivo tip bubble, O8 warp map, O9 new item banner.
import math, random
from ui_kit import *

# ---------------- O7 Vivo bubble (does not block the screen) ----------------
def o7():
    s = c_ui.s1()
    y = c_ui.by + 6
    x0 = EDGE + 4
    # small Vivo face badge
    s += f'<circle cx="{x0+24}" cy="{y+24}" r="24" fill="#04061A" opacity=".4" transform="translate(0 2)"/>'
    s += f'<circle cx="{x0+24}" cy="{y+24}" r="23" fill="#2A3262" stroke="#9FE3D0" stroke-width="2.4"/>'
    s += f'<clipPath id="o7c"><circle cx="{x0+24}" cy="{y+24}" r="21"/></clipPath><g clip-path="url(#o7c)">' + embed("characters/vivo/vivo-face-joy.svg", x0 + 1, y + 1, 46, 46) + '</g>'
    # one-line bubble
    bx, bw, bh = x0 + 54, 262, 38
    s += f'<rect x="{bx}" y="{y+7}" width="{bw}" height="{bh}" rx="19" fill="#04061A" opacity=".35"/>'
    s += f'<path d="M{bx+6},{y+20} L{bx-8},{y+26} L{bx+8},{y+30}Z" fill="#F6F7FF"/>'
    s += f'<rect x="{bx}" y="{y+5}" width="{bw}" height="{bh}" rx="19" fill="#F6F7FF" stroke="#9FE3D0" stroke-width="1.6"/>'
    s += txt(bx + 16, y + 29, "고철 옆에서 합치면 칸이 열려요", 13.5, anchor="start", fill="#2A2F5E", stroke=None, weight=700)
    s += txt(bx + bw - 12, y + 29, "탭", 9.5, anchor="end", fill="#8A90B8", stroke=None, weight=700)
    return s

# ---------------- O8 warp map ----------------
PLANETS = [  # name, base, light, dark, deco
    ("오빗 7호", "#9AA6D0", "#E6EBFF", "#4A5596", "station"),
    ("프로스티아", "#BFE6FF", "#FFFFFF", "#5C8DB8", "ice"),
    ("버던", "#7ED39A", "#D2FFDC", "#3E7E5A", "shroom"),
    ("네불라 하버", "#C9B8F0", "#FFF0FA", "#7A5AA8", "cloud"),
    ("볼타라", "#7A70B8", "#B9A4FF", "#2E2660", "bolt"),
    ("에코", "#E2C9A0", "#FFF4DC", "#A88A66", "ring"),
    ("라스트 라이트", "#4F86BE", "#BFE6FF", "#24477A", "light"),
]
CUR = 2  # 버던: chapters 1~2 cleared

def planet(i, cx, cy, r, state):
    name, base, li, dk, deco = PLANETS[i]
    p = f"wp{i}"
    s = f'<defs><radialGradient id="{p}" cx=".36" cy=".32" r=".8"><stop offset="0" stop-color="{li}"/><stop offset=".55" stop-color="{base}"/><stop offset="1" stop-color="{dk}"/></radialGradient></defs>'
    g = ""
    if state != "lock":
        g += f'<circle cx="{cx}" cy="{cy}" r="{r*1.5:.0f}" fill="{base}" opacity="{.35 if state == "cur" else .2}" filter="url(#uGlow)"/>'
    if deco in ("station", "ring"):
        g += f'<ellipse cx="{cx}" cy="{cy}" rx="{r*1.55:.0f}" ry="{r*.38:.0f}" fill="none" stroke="{li if deco == "station" else "#5FD6B4"}" stroke-width="3" opacity=".8" transform="rotate(-14 {cx} {cy})"/>'
    g += f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#{p})"/>'
    if deco == "ice":
        g += f'<path d="M{cx-r*.7:.0f},{cy-r*.2:.0f} Q{cx},{cy-r*.5:.0f} {cx+r*.7:.0f},{cy-r*.15:.0f}" stroke="#fff" stroke-width="3" fill="none" opacity=".7"/>'
    elif deco == "shroom":
        g += "".join(f'<path d="M{cx+dx-5},{cy+dy} Q{cx+dx},{cy+dy-7} {cx+dx+5},{cy+dy}Z" fill="#FF7E7E"/>' for dx, dy in ((-10, -6), (8, 4), (-2, 12)))
    elif deco == "cloud":
        g += f'<path d="M{cx-r},{cy+2} Q{cx},{cy-8} {cx+r},{cy+2}" stroke="#FFF0FA" stroke-width="5" fill="none" opacity=".75"/>'
    elif deco == "bolt":
        g += f'<path d="M{cx+2},{cy-14} l-7,12 l6,0 l-6,12" stroke="#FFE45C" stroke-width="2.6" fill="none" stroke-linejoin="round"/>'
    elif deco == "light":
        g += f'<rect x="{cx+4}" y="{cy-14}" width="4" height="10" fill="#F6F2EA"/><circle cx="{cx+6}" cy="{cy-16}" r="3" fill="#FFD27A"/><circle cx="{cx+6}" cy="{cy-16}" r="7" fill="#FFD27A" opacity=".4" filter="url(#uGlow)"/>'
    g += f'<ellipse cx="{cx-r*.35:.0f}" cy="{cy-r*.45:.0f}" rx="{r*.35:.0f}" ry="{r*.18:.0f}" fill="#fff" opacity=".45"/>'
    if state == "lock":
        g = f'<g opacity=".38" filter="url(#wpBlur)">{g}</g>' + f'<circle cx="{cx}" cy="{cy}" r="15" fill="#141833" opacity=".85"/>' + lock(cx, cy + 1, 1, "#BFD0FF")
    s += g
    # label
    lw = len(name) * 13 + 22
    face = "url(#uGold)" if state == "cur" else ("#2A3262" if state == "lock" else "url(#uCard)")
    tcol = "#8A5520" if state == "cur" else ("#6F7CC8" if state == "lock" else "#2A2F5E")
    s += f'<rect x="{cx-lw/2}" y="{cy+r+8}" width="{lw}" height="22" rx="11" fill="{face}"/>' + txt(cx, cy + r + 24, name, 12, fill=tcol, stroke=None)
    if state == "done":
        s += i_check(cx + r * .8, cy - r * .8, 8)
    return s

def ship(cx, cy, s=1, rot=0):
    # Yuri's cargo ship (no character drawn)
    return (f'<g transform="translate({cx} {cy}) rotate({rot}) scale({s})">'
            f'<ellipse cx="0" cy="16" rx="9" ry="5" fill="#8FD3FF" opacity=".6" filter="url(#uGlow)"/>'
            f'<path d="M-14,8 L-20,16 L-8,12Z M14,8 L20,16 L8,12Z" fill="#E070AE"/>'
            f'<path d="M0,-18 Q12,-6 11,10 L-11,10 Q-12,-6 0,-18Z" fill="#FFF0FA"/><path d="M0,-18 Q12,-6 11,10 L4,10 Q6,-6 0,-18Z" fill="#E6D2EA"/>'
            f'<rect x="-9" y="2" width="18" height="8" rx="2" fill="#F0B45C"/><path d="M-9,6 L9,6" stroke="#C9862F" stroke-width="1"/>'
            f'<circle cx="0" cy="-6" r="4.4" fill="#8FD3FF"/><circle cx="-1.4" cy="-7.4" r="1.4" fill="#fff"/></g>')

def o8():
    s = space_bg(W, H, 8) + '<defs><filter id="wpBlur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.4"/></filter></defs>' + status_bar(W)
    s += close_btn(EDGE, 52) + txt(64, 82, "워프 지도", 18, anchor="start", stroke=None)
    pts = [(110, 712), (280, 626), (120, 540), (270, 454), (110, 368), (270, 282), (150, 196)]
    # route
    for i in range(6):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        mx, my = (x0 + x1) / 2 + (30 if i % 2 else -30), (y0 + y1) / 2
        done = i < CUR
        s += f'<path d="M{x0},{y0} Q{mx},{my} {x1},{y1}" stroke="{"#FFE08A" if done else "#6F7CC8"}" stroke-width="{3 if done else 2.4}" fill="none" stroke-dasharray="{"7 6" if done else "4 7"}" stroke-linecap="round" opacity="{1 if done else .7}"/>'
    # faint new route beyond Last Light, running off the top edge
    x7, y7 = pts[-1]
    s += f'<path d="M{x7},{y7} Q{x7+120},{y7-60} {W+20},{y7-130}" stroke="#FFD27A" stroke-width="2.4" fill="none" stroke-dasharray="3 8" stroke-linecap="round" opacity=".35"/>'
    s += sparkle(W - 30, y7 - 108, 3, .5, "#FFF4D0") + sparkle(W - 70, y7 - 84, 2.4, .4, "#FFF4D0")
    for i, (x, y) in enumerate(pts):
        st = "done" if i < CUR else ("cur" if i == CUR else "lock")
        s += planet(i, x, y, 34 if st != "lock" else 28, st)
    # current: cargo ship parked by Verdun
    cx, cy = pts[CUR]
    s += ship(cx + 54, cy - 18, 1.15, 20)
    s += f'<rect x="{cx+30}" y="{cy-62}" width="62" height="20" rx="10" fill="#FF9AD5"/>' + txt(cx + 61, cy - 48, "지금 여기", 10.5, stroke="#7A2F66", sw=2)
    # legend
    ly = H - 54
    s += f'<rect x="{EDGE}" y="{ly}" width="{W-2*EDGE}" height="36" rx="18" fill="#0A0D28" stroke="#3A4488"/>'
    s += txt(W / 2, ly + 23, "클리어한 행성만 이동할 수 있어요", 12, fill="#9FB0E8", stroke=None, weight=700)
    return s

# ---------------- O9 new item banner ----------------
def o9():
    s = c_ui.s1()
    x, y, w, h = EDGE + 30, 98, W - 2 * EDGE - 60, 64
    s += f'<rect x="{x}" y="{y+4}" width="{w}" height="{h}" rx="20" fill="#04061A" opacity=".45"/>'
    s += f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="20" fill="url(#uPurple)" stroke="#fff" stroke-width="1.6"/>'
    s += f'<circle cx="{x+34}" cy="{y+32}" r="26" fill="#2A1E6A"/><circle cx="{x+34}" cy="{y+32}" r="30" fill="#FFE08A" opacity=".3" filter="url(#uGlow)"/>'
    s += icon("hydrofarm/05-moonlight-berry", x + 8, y + 6, 52)
    s += txt(x + 72, y + 26, "도감에 추가!", 12, anchor="start", fill="#FFE08A", stroke="#3B2A8F", sw=2.4)
    s += txt(x + 72, y + 48, "달빛 베리", 18, anchor="start", stroke="#3B2A8F", sw=3)
    s += f'<rect x="{x+w-56}" y="{y+22}" width="40" height="20" rx="10" fill="#3B2A8F"/>' + txt(x + w - 36, y + 36, "Lv5", 11, stroke=None)
    s += sparkle(x + 10, y + 6, 5) + sparkle(x + w - 8, y + 4, 4, .9) + sparkle(x + w - 70, y + 62, 3, .8)
    # 2s auto-hide progress line
    s += f'<rect x="{x+20}" y="{y+h-6}" width="{w-40}" height="3" rx="1.5" fill="#fff" opacity=".3"/><rect x="{x+20}" y="{y+h-6}" width="{(w-40)*.6:.0f}" height="3" rx="1.5" fill="#fff" opacity=".85"/>'
    return s

SCREENS = [("o7-vivo-tip", o7, "O7 비보 말풍선"), ("o8-warp-map", o8, "O8 워프 지도"), ("o9-new-item", o9, "O9 새 아이템 발견")]

if __name__ == "__main__":
    shots = []
    for name, fn, lab in SCREENS:
        body = fn(); write_svg(name, body); shots.append((lab, body))
    sheet("ui-overlays-3", "오버레이 O7~O9", shots, 3)
    print("ok")
