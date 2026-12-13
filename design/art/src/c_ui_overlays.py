# Overlays over S1. O1 energy panel (3 states), O2 cooldown, O3 level up.
import math
from ui_kit import *

def bg(op=.55):
    return c_ui.s1() + dim(op)

def gen_icon(name, x, y, size):
    return icon(f"generators/{name}", x, y, size)

# ---------------- O1 energy panel ----------------
def charge_row(x, y, w, art, title, left, btn_kind, btn_val, ok, reason=""):
    s = f'<rect x="{x}" y="{y}" width="{w}" height="58" rx="12" fill="{"#F6F7FF" if ok else "#C9CEE6"}"/>'
    s += art(x + 28, y + 29)
    s += txt(x + 54, y + 25, title, 14, anchor="start", fill="#2A2F5E" if ok else "#6A7098", stroke=None)
    if ok:
        s += txt(x + 54, y + 44, left, 10.5, anchor="start", fill="#5A6090", stroke=None, weight=700)
    else:
        # locked: remaining count chip + short reason on the second line
        s += f'<rect x="{x+54}" y="{y+33}" width="52" height="15" rx="7.5" fill="#AEB4D2"/>' + txt(x + 80, y + 44, left.replace("오늘 ", ""), 9.5, fill="#4A5080", stroke=None, weight=700)
        s += txt(x + 111, y + 44, reason, 10, anchor="start", fill="#C0506A", stroke=None, weight=700)
    bx = x + w - 104
    if btn_kind == "dm":
        s += price_btn(bx, y + 14, 94, "dm", btn_val, ok, h=30)
    elif btn_kind == "ad":
        face, side, st = ("url(#uCyan)", "#2F6FB0", "#24508A") if ok else ("url(#uGrey)", "#7A80A0", "#5A6080")
        s += btn(bx, y + 14, 94, 30, 13, face, side, depth=3)
        s += f'<rect x="{bx+10}" y="{y+22}" width="16" height="12" rx="3" fill="#fff"/><path d="M{bx+15},{y+25} L{bx+21},{y+28} L{bx+15},{y+31}Z" fill="{side}"/>'
        s += txt(bx + 58, y + 34, btn_val, 13, stroke=st, sw=2.6)
    else:
        s += price_btn(bx, y + 14, 94, "free", btn_val, ok, h=30)
    return s

def o1(energy=86):
    s = bg(.45).replace(">86</text>", f">{energy}</text>", 1)
    if energy >= 100:
        s = s.replace(">0:42</text>", "></text>", 1)  # no regen timer at/above 100
    x, y, w = EDGE, 100, 318
    over = energy >= 100
    # pointer to the energy pill
    s += f'<path d="M110,{y-8} L120,{y+2} L100,{y+2}Z" fill="#2C3570" stroke="#4A5596" stroke-width="1.4"/>'
    s += panel(x, y, w, 352, 18)
    s += f'<path d="M101,{y+1.4} L119,{y+1.4}" stroke="#2C3570" stroke-width="3"/>'
    s += circ_icon(x + 26, y + 30, 16, "uBolt", "#2F5FA8") + i_bolt(x + 26, y + 30, 1.05)
    s += txt(x + 50, y + 37, f"에너지 {energy}", 18, anchor="start", stroke=None)
    for i, (lab, cw) in enumerate((("자연 회복 100까지", 112), ("최대 보유 999", 96))):
        chx = x + 14 + i * 118
        s += f'<rect x="{chx}" y="{y+50}" width="{cw}" height="18" rx="9" fill="#1C2250" stroke="#3A4488"/>' + txt(chx + cw / 2, y + 63, lab, 10.5, fill="#BFD0FF", stroke=None, weight=700)
    # timers
    ty = y + 74
    s += f'<rect x="{x+10}" y="{ty}" width="{w-20}" height="50" rx="12" fill="#1C2250" stroke="#3A4488" stroke-width="1"/>'
    if not over:
        s += txt(x + 22, ty + 21, "다음 회복까지", 11, anchor="start", fill="#9FB0E8", stroke=None, weight=700) + txt(x + 22, ty + 40, "0:42", 15, anchor="start", stroke=None)
        s += f'<path d="M{x+w/2},{ty+10} L{x+w/2},{ty+40}" stroke="#3A4488"/>'
        s += txt(x + w / 2 + 12, ty + 21, "가득 차기까지", 11, anchor="start", fill="#9FB0E8", stroke=None, weight=700) + txt(x + w / 2 + 12, ty + 40, "20:12", 15, anchor="start", stroke=None)
    else:
        s += txt(x + 22, ty + 21, "자연 회복 멈춤", 11, anchor="start", fill="#9FB0E8", stroke=None, weight=700)
        s += txt(x + 22, ty + 40, "100 이상에서는 자연 회복이 멈춰요", 13, anchor="start", stroke=None)
    ry = ty + 62
    dm_ok, ad_ok, sup_ok = energy < 100, energy < 980, energy < 900
    s += charge_row(x + 10, ry, w - 20, lambda cx, cy: i_dm(cx, cy, 14), "+100", "오늘 남은 2/2", "dm", "20", dm_ok, "100 이상이면 잠김")
    s += charge_row(x + 10, ry + 64, w - 20, lambda cx, cy: f'<rect x="{cx-14}" y="{cy-10}" width="28" height="20" rx="5" fill="#7FCDF5"/><path d="M{cx-4},{cy-5} L{cx+6},{cy} L{cx-4},{cy+5}Z" fill="#fff"/>',
                    "+20", "오늘 남은 2/2", "ad", "광고", ad_ok, "상한 초과로 잠김")
    s += charge_row(x + 10, ry + 128, w - 20, lambda cx, cy: f'<rect x="{cx-13}" y="{cy-9}" width="26" height="20" rx="3" fill="#F0B45C"/><rect x="{cx-13}" y="{cy-9}" width="26" height="6" fill="#FFE08A"/><path d="M{cx},{cy-9} L{cx},{cy+11}" stroke="#C9862F" stroke-width="2"/>',
                    "정기 보급 +100", "오늘 남은 1/1", "free", "무료", sup_ok, "상한 초과로 잠김")
    s += txt(x + w / 2, y + 342, "횟수는 매일 현지 시간 05:00에 초기화", 10.5, fill="#9FB0E8", stroke=None, weight=600)
    return s + home_bar()

# ---------------- O2 cooldown ----------------
def o2():
    s = bg(.6)
    # highlight the tapped generator cell on the board
    cxl = c_ui.bx + c_ui.pad + 1 * (c_ui.c + c_ui.gap); cyl = c_ui.by + c_ui.pad
    s += f'<rect x="{cxl-3:.1f}" y="{cyl-3:.1f}" width="{c_ui.c+6:.1f}" height="{c_ui.c+6:.1f}" rx="9" fill="none" stroke="#8FD3FF" stroke-width="3"/>'
    x, y, w, h = 30, 290, W - 60, 300
    s += card(x, y, w, h, 22, depth=5)
    s += close_btn(x + w - 46, y + 10, 36)
    s += f'<circle cx="{x+w/2}" cy="{y+82}" r="54" fill="#2A3262"/>'
    # cooldown ring
    frac = 80 / 600
    s += f'<circle cx="{x+w/2}" cy="{y+82}" r="50" fill="none" stroke="#141833" stroke-width="7" opacity=".4"/>'
    a = -90 + 360 * (1 - frac); ex, ey = x + w / 2 + 50 * math.cos(math.radians(a)), y + 82 + 50 * math.sin(math.radians(a))
    s += f'<path d="M{x+w/2},{y+32} A50,50 0 1 1 {ex:.1f},{ey:.1f}" fill="none" stroke="url(#uXp)" stroke-width="7" stroke-linecap="round"/>'
    s += gen_icon("bonus-capsule-m", x + w / 2 - 40, y + 42, 80)
    s += txt(x + w / 2, y + 158, "보너스 캡슐 (중)", 15, fill="#2A2F5E", stroke=None)
    s += txt(x + w / 2, y + 184, "다시 충전까지 01:20", 17, fill="#3F78C7", stroke=None)
    s += price_btn(x + 16, y + 202, w - 32, "dm", "즉시 완료 · 5", h=38)
    s += txt(x + w / 2, y + 256, "남은 2분당 1 · 최소 5 · 최대 15", 10, fill="#8A90B8", stroke=None, weight=600)
    s += btn(x + 16, y + 262, w - 32, 32, 14, "url(#uCyan)", "#2F6FB0", depth=3)
    s += f'<rect x="{x+34}" y="{y+272}" width="16" height="12" rx="3" fill="#fff"/><path d="M{x+39},{y+275} L{x+45},{y+278} L{x+39},{y+281}Z" fill="#2F6FB0"/>'
    s += txt(x + w / 2 + 10, y + 283, "광고 보고 즉시 완료 · 오늘 3/3", 13, stroke="#24508A", sw=2.6)
    return s + home_bar()

# ---------------- O3 level up ----------------
def o3(lv=13, new=True):
    s = bg(.72)
    cx, cy = W / 2, 300
    # static light rays
    s += "".join(f'<path d="M{cx},{cy} L{cx+300*math.cos(math.radians(a-6)):.0f},{cy+300*math.sin(math.radians(a-6)):.0f} L{cx+300*math.cos(math.radians(a+6)):.0f},{cy+300*math.sin(math.radians(a+6)):.0f}Z" fill="#FFE08A" opacity=".07"/>' for a in range(0, 360, 30))
    s += f'<circle cx="{cx}" cy="{cy}" r="90" fill="#8FD3FF" opacity=".25" filter="url(#uGlow)"/>'
    s += circ_icon(cx, cy - 14, 54, "uLv", "#2F5FA8") + txt(cx, cy + 6, str(lv), 46)
    # ribbon
    ry = cy + 48
    s += f'<path d="M{cx-130},{ry} L{cx+130},{ry} L{cx+118},{ry+22} L{cx+130},{ry+44} L{cx-130},{ry+44} L{cx-118},{ry+22}Z" fill="#B25C92"/>'
    s += f'<rect x="{cx-110}" y="{ry-4}" width="220" height="44" rx="10" fill="url(#uPink)"/>' + txt(cx, ry + 28, "레벨 업!", 24, stroke="#7A2F66", sw=3.4)
    s += sparkle(cx - 90, cy - 70, 7) + sparkle(cx + 96, cy - 50, 5) + sparkle(cx + 70, cy - 96, 4, .8)
    # energy filled bar
    ey = ry + 62
    s += circ_icon(EDGE + 34, ey + 12, 15, "uBolt", "#2F5FA8") + i_bolt(EDGE + 34, ey + 12, 1)
    s += f'<rect x="{EDGE+56}" y="{ey+2}" width="{W-2*EDGE-70}" height="20" rx="10" fill="#0A0D28"/>'
    s += f'<rect x="{EDGE+52}" y="{ey-2}" width="{W-2*EDGE-62}" height="28" rx="14" fill="#BFF0FF" opacity=".35" filter="url(#uGlow)"/>'
    s += f'<rect x="{EDGE+56}" y="{ey+2}" width="{W-2*EDGE-70}" height="20" rx="10" fill="url(#uXp)"/>' + txt(W / 2 + 20, ey + 17, "에너지 가득! 100", 13, stroke="#24508A", sw=2.6)
    # rewards
    wy = ey + 42
    s += panel(EDGE, wy, W - 2 * EDGE, 220 if new else 136)
    s += txt(EDGE + 14, wy + 26, "보상", 14, anchor="start", stroke=None)
    rw = (W - 2 * EDGE - 28 - 12) / 3
    for i, (art, val) in enumerate(((lambda x, y: i_coin(x, y, 20), f"{lv*50:,}"), (lambda x, y: i_dm(x, y, 20), "5"),
                                    (lambda x, y: gen_icon("bonus-capsule-s", x - 40, y - 40, 80), "1"))):
        x = EDGE + 14 + i * (rw + 6)
        s += card(x, wy + 36, rw, 86, 12) + art(x + rw / 2, wy + 70) + txt(x + rw / 2, wy + 112, ("× " if i == 2 else "+") + val, 15, fill="#2A2F5E", stroke=None)
    if not new:
        s += btn(EDGE + 40, wy + 152, W - 2 * EDGE - 80, 50, 20, "url(#uGreen)", "#2F8F55", depth=5) + txt(W / 2, wy + 184, "확인", 18, stroke="#2F7A4A", sw=3)
        return s + home_bar()
    s += txt(EDGE + 14, wy + 150, "새로 열린 것", 14, anchor="start", stroke=None)
    s += f'<rect x="{EDGE+14}" y="{wy+160}" width="{W-2*EDGE-28}" height="50" rx="12" fill="#1C2250" stroke="#3A4488"/>'
    s += icon("generators/base-hydrofarm", EDGE + 20, wy + 162, 46) + txt(EDGE + 72, wy + 181, "하이드로팜 생성기 2단계", 13, anchor="start", stroke=None)
    s += txt(EDGE + 72, wy + 199, "더 높은 단계 아이템이 나와요", 10.5, anchor="start", fill="#9FB0E8", stroke=None, weight=600)
    s += btn(EDGE + 40, wy + 236, W - 2 * EDGE - 80, 50, 20, "url(#uGreen)", "#2F8F55", depth=5) + txt(W / 2, wy + 268, "확인", 18, stroke="#2F7A4A", sw=3)
    return s + home_bar()

SCREENS = [("o1-energy-panel", lambda: o1(86), "O1 에너지 패널 (86)"),
           ("o1-energy-panel-over100", lambda: o1(150), "O1 에너지 100 이상 (150)"),
           ("o1-energy-panel-near-cap", lambda: o1(985), "O1 상한 근처 (985)"),
           ("o2-cooldown", o2, "O2 쿨다운 창"),
           ("o3-level-up", o3, "O3 레벨업"),
           ("o3-level-up-plain", lambda: o3(13, False), "O3 레벨업 (새로 열린 것 없음)")]

if __name__ == "__main__":
    shots = []
    for name, fn, lab in SCREENS:
        body = fn(); write_svg(name, body); shots.append((lab, body))
    sheet("ui-overlays-1", "오버레이 O1~O3", shots, 6)
    print("ok")
