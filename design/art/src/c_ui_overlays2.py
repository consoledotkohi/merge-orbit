# Overlays O4 build complete (over S2), O5 story cutscene frame, O6 affinity up / move-in (over S1).
import math
from ui_kit import *
from c_village_ch1 import building_body

def dust(cx, cy, r, op=.8):
    return (f'<g opacity="{op}"><circle cx="{cx}" cy="{cy}" r="{r}" fill="#E6E0F8"/><circle cx="{cx-r*.8:.1f}" cy="{cy+r*.3:.1f}" r="{r*.7:.1f}" fill="#D2CCE8"/>'
            f'<circle cx="{cx+r*.8:.1f}" cy="{cy+r*.25:.1f}" r="{r*.75:.1f}" fill="#F2EEFF"/></g>')

# ---------------- O4 build complete ----------------
def o4():
    s = c_ui.s2() + dim(.66)
    cx, cy = W / 2, 330
    s += f'<circle cx="{cx}" cy="{cy}" r="120" fill="#A8F0C4" opacity=".18" filter="url(#uGlow)"/>'
    s += "".join(f'<path d="M{cx},{cy} L{cx+220*math.cos(math.radians(a-5)):.0f},{cy+220*math.sin(math.radians(a-5)):.0f} L{cx+220*math.cos(math.radians(a+5)):.0f},{cy+220*math.sin(math.radians(a+5)):.0f}Z" fill="#FFE08A" opacity=".06"/>' for a in range(0, 360, 30))
    # building being repaired (greenhouse stage 2), big
    s += f'<svg x="{cx-130}" y="{cy-170}" width="260" height="260" viewBox="0 0 120 120" overflow="visible">{building_body("greenhouse", 2)}</svg>'
    # dust puffs at the base + flying bolts
    s += dust(cx - 108, cy + 40, 16) + dust(cx + 104, cy + 44, 14) + dust(cx - 60, cy + 58, 11, .7) + dust(cx + 64, cy + 60, 12, .7)
    s += "".join(f'<g transform="rotate({a} {x} {y})"><rect x="{x-4}" y="{y-1.6}" width="8" height="3.2" rx="1.2" fill="#B9C3E8"/><circle cx="{x+4}" cy="{y}" r="2" fill="#8E99C9"/></g>' for x, y, a in ((cx - 128, cy - 40, -30), (cx + 120, cy - 70, 40), (cx + 136, cy + 10, 10)))
    s += sparkle(cx - 96, cy - 120, 8) + sparkle(cx + 100, cy - 132, 6) + sparkle(cx + 130, cy - 30, 5, .9) + sparkle(cx - 130, cy, 5, .9)
    # stage counter 1 -> 2
    sy = cy + 86
    s += f'<rect x="{cx-70}" y="{sy}" width="140" height="40" rx="20" fill="#0A0D28" stroke="#4A5596" stroke-width="1.4"/>'
    s += txt(cx - 40, sy + 27, "1", 20, fill="#6F7CC8", stroke=None) + f'<path d="M{cx-18},{sy+20} L{cx+8},{sy+20} M{cx+2},{sy+13} L{cx+10},{sy+20} L{cx+2},{sy+27}" stroke="#FFE08A" stroke-width="3" fill="none" stroke-linecap="round" stroke-linejoin="round"/>'
    s += txt(cx + 40, sy + 29, "2", 26, fill="#FFE08A")
    s += txt(cx + 64, sy + 16, "단계", 10, anchor="start", fill="#9FB0E8", stroke=None, weight=700)
    # title + unlock line
    ty = sy + 58
    s += f'<rect x="{EDGE+20}" y="{ty}" width="{W-2*EDGE-40}" height="48" rx="12" fill="url(#uGreen)"/>' + txt(cx, ty + 32, "온실 2단계 완성!", 21, stroke="#2F7A4A", sw=3.4)
    s += card(EDGE, ty + 62, W - 2 * EDGE, 62, 14)
    s += icon("generators/base-hydrofarm", EDGE + 8, ty + 66, 54)
    s += txt(EDGE + 70, ty + 86, "해금", 11, anchor="start", fill="#3FAE68", stroke=None)
    s += txt(EDGE + 70, ty + 106, "하이드로팜 생성기 Lv2", 15, anchor="start", fill="#2A2F5E", stroke=None)
    s += btn(EDGE + 40, ty + 142, W - 2 * EDGE - 80, 50, 20, "url(#uGreen)", "#2F8F55", depth=5) + txt(cx, ty + 174, "확인", 18, stroke="#2F7A4A", sw=3)
    return s + home_bar()

# ---------------- O5 story cutscene frame ----------------
def o5():
    s = f'<rect width="{W}" height="{H}" fill="#000"/>'
    s += embed("cutscenes/ch1/ch1-02-arrival.svg", 0, 0, W, H, extra='preserveAspectRatio="xMidYMid slice"')
    s += f'<rect x="0" y="{H*.62:.0f}" width="{W}" height="{H*.38:.0f}" fill="url(#cDim)"/>'
    s += '<defs><linearGradient id="cDim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#04061A" stop-opacity="0"/><stop offset="1" stop-color="#04061A" stop-opacity=".7"/></linearGradient></defs>'
    s += status_bar(W)
    # skip (top right)
    s += btn(W - EDGE - 112, 54, 112, 36, 16, "#141833", "#04061A", depth=3, gloss=False)
    s += f'<rect x="{W-EDGE-112}" y="54" width="112" height="36" rx="16" fill="none" stroke="#6F7CC8" stroke-width="1.2"/>'
    s += txt(W - EDGE - 64, 77, "건너뛰기", 13, stroke=None) + f'<path d="M{W-EDGE-30},66 l6,6 l-6,6 M{W-EDGE-23},66 l6,6 l-6,6" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round"/>'
    # dialogue box (bottom 25%)
    by, bh = round(H * .75), round(H * .25) - 10
    s += f'<rect x="{EDGE}" y="{by+5}" width="{W-2*EDGE}" height="{bh}" rx="20" fill="#0A0D24"/>'
    s += f'<rect x="{EDGE}" y="{by}" width="{W-2*EDGE}" height="{bh}" rx="20" fill="url(#uCard)" stroke="#fff" stroke-width="1.6"/>'
    # name tag
    s += btn(EDGE + 14, by - 18, 86, 34, 14, "url(#uMint)", "#3E9C80", depth=3) + txt(EDGE + 57, by + 5, "비보", 16, stroke="#2F7A64", sw=3)
    s += txt(EDGE + 20, by + 50, "침입자 확인. …아, 신참 주인님이시군요.", 17, anchor="start", fill="#2A2F5E", stroke=None, weight=700)
    s += txt(EDGE + 20, by + 80, "생각보다 작으시네요.", 17, anchor="start", fill="#2A2F5E", stroke=None, weight=700)
    # next arrow
    ax, ay = W - EDGE - 30, by + bh - 28
    s += f'<path d="M{ax-10},{ay-5} L{ax+10},{ay-5} L{ax},{ay+8}Z" fill="#FF9AD5"/>'
    s += f'<rect x="{EDGE+20}" y="{by+bh-22}" width="40" height="6" rx="3" fill="#C9D1F2"/><rect x="{EDGE+20}" y="{by+bh-22}" width="16" height="6" rx="3" fill="#8E99C9"/>'
    return s + home_bar()

# ---------------- O6 affinity up / move-in ----------------
def o6(movein=False):
    s = c_ui.s1() + dim(.66)
    x, y, w, h = 24, 214, W - 48, 420 if movein else 380
    s += card(x, y, w, h, 24, depth=5)
    cx = W / 2
    # face with glow
    s += f'<circle cx="{cx}" cy="{y+4}" r="70" fill="#FF9AD5" opacity=".3" filter="url(#uGlow)"/>'
    s += f'<circle cx="{cx}" cy="{y+4}" r="62" fill="#2A3262" stroke="#fff" stroke-width="4"/>'
    s += f'<clipPath id="o6c"><circle cx="{cx}" cy="{y+4}" r="60"/></clipPath><g clip-path="url(#o6c)">' + embed("characters/customers/porong-face.svg", cx - 66, y - 62, 132, 132) + '</g>'
    s += txt(cx, y + 92, "뽀롱이", 19, fill="#2A2F5E", stroke=None)
    n = 5 if movein else 4
    title = "뽀롱이가 마을에 입주했어요!" if movein else "호감도 4단계!"
    s += txt(cx, y + 122, title, 17, fill="#E0508F", stroke=None)
    # hearts: the newest one is big and glowing, filling up
    hx0 = cx - 2 * 30
    for i in range(5):
        hx = hx0 + i * 30
        if i == n - 1:
            s += f'<circle cx="{hx}" cy="{y+156}" r="20" fill="#FF7EA8" opacity=".45" filter="url(#uGlow)"/>' + hearts(hx, y + 158, 1, 1, 13)
            s += sparkle(hx + 16, y + 138, 5) + sparkle(hx - 18, y + 142, 3.6, .9)
        else:
            s += hearts(hx, y + 158, 1 if i < n - 1 else 0, 1, 9)
    # short story (two lines)
    qy = y + 190
    s += f'<rect x="{x+16}" y="{qy}" width="{w-32}" height="86" rx="14" fill="#EEF1FF"/>'
    s += f'<path d="M{x+30},{qy+16} q-6,4 -4,12 M{x+38},{qy+16} q-6,4 -4,12" stroke="#B9C3E8" stroke-width="3" fill="none" stroke-linecap="round"/>'
    lines = (["이제 여기가 우리 집이야!", "매일 아침 젤리 인사하러 갈게."] if movein else
             ["별 토마토 정말 고마워!", "우리 행성에선 제일 귀한 선물이야."])
    s += txt(x + 48, qy + 36, lines[0], 14, anchor="start", fill="#2A2F5E", stroke=None, weight=700)
    s += txt(x + 48, qy + 62, lines[1], 14, anchor="start", fill="#2A2F5E", stroke=None, weight=700)
    by = qy + 104
    if movein:
        s += btn(x + 16, by, w - 32, 50, 20, "url(#uGold)", "#B9772F", depth=5) + i_house(x + 64, by + 26, .8) + txt(cx + 12, by + 32, "마을로 가기", 18, stroke="#8A5520", sw=3)
        s += txt(cx, by + 82, "닫기", 14, fill="#5A6090", stroke=None)
    else:
        s += btn(x + 16, by, w - 32, 50, 20, "url(#uGreen)", "#2F8F55", depth=5) + txt(cx, by + 32, "확인", 18, stroke="#2F7A4A", sw=3)
    return s + home_bar()

SCREENS = [("o4-build-complete", o4, "O4 건설 완료"), ("o5-cutscene-frame", o5, "O5 스토리 컷신 틀"),
           ("o6-affinity-up", lambda: o6(False), "O6 호감도 상승"), ("o6-move-in", lambda: o6(True), "O6 입주")]

if __name__ == "__main__":
    shots = []
    for name, fn, lab in SCREENS:
        body = fn(); write_svg(name, body); shots.append((lab, body))
    sheet("ui-overlays-2", "오버레이 O4~O6", shots, 4)
    print("ok")
