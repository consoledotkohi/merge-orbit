# S3 shop: 4 tabs (꾸미기 / 시즌 패스 / 편의 / 다크 매터). Big close button top-left, no discount popups.
# Prices shown are placeholders for layout only.
from ui_kit import *

TABS = ["꾸미기", "시즌 패스", "편의", "다크 매터"]

def frame(tab):
    s = space_bg(W, H, 5) + status_bar(W)
    s += close_btn(EDGE, 52) + txt(64, 82, "상점", 18, anchor="start", stroke=None)
    s += topbar_currency(57)
    s += tabs(EDGE + 3, 106, W - 2 * EDGE - 6, TABS, tab)
    return s

# ---- cosmetic item art (simple generic shapes) ----
def a_scarf(cx, cy, c, c2):
    return (f'<path d="M{cx-18},{cy-6} Q{cx},{cy+4} {cx+18},{cy-6} L{cx+16},{cy+2} Q{cx},{cy+12} {cx-16},{cy+2}Z" fill="{c}"/>'
            f'<path d="M{cx+6},{cy+4} L{cx+12},{cy+20} L{cx+4},{cy+18} L{cx},{cy+6}Z" fill="{c2}"/>'
            f'<path d="M{cx-14},{cy-4} Q{cx},{cy+4} {cx+14},{cy-4}" stroke="#fff" stroke-width="1.6" fill="none" opacity=".6"/>')

def a_suit(cx, cy):
    # basic mechanic coverall
    return (f'<path d="M{cx-14},{cy-14} L{cx-6},{cy-18} Q{cx},{cy-14} {cx+6},{cy-18} L{cx+14},{cy-14} L{cx+18},{cy} L{cx+12},{cy+2} L{cx+11},{cy-6} L{cx+10},{cy+20} L{cx+2},{cy+20} L{cx},{cy+6} L{cx-2},{cy+20} L{cx-10},{cy+20} L{cx-11},{cy-6} L{cx-12},{cy+2} L{cx-18},{cy}Z" fill="#7FA8E0"/>'
            f'<path d="M{cx},{cy-15} L{cx},{cy+6}" stroke="#4F78B0" stroke-width="1.4"/><rect x="{cx-9}" y="{cy-3}" width="18" height="3" fill="#F0B45C"/>'
            f'<rect x="{cx+3}" y="{cy-11}" width="6" height="5" rx="1" fill="#C9DCF5"/><path d="M{cx-12},{cy-12} L{cx-6},{cy-16}" stroke="#fff" stroke-width="1.4" opacity=".6"/>')

def a_paint(cx, cy, c):
    return (f'<rect x="{cx-13}" y="{cy-8}" width="26" height="24" rx="4" fill="#C9D1F2"/><rect x="{cx-13}" y="{cy-2}" width="26" height="10" fill="{c}"/>'
            f'<ellipse cx="{cx}" cy="{cy-8}" rx="13" ry="4" fill="#E6EBFF"/><ellipse cx="{cx}" cy="{cy-8}" rx="10" ry="2.6" fill="{c}"/>'
            f'<path d="M{cx-13},{cy-8} Q{cx},{cy-24} {cx+13},{cy-8}" stroke="#8E99C9" stroke-width="1.6" fill="none"/>'
            f'<path d="M{cx+6},{cy-6} q2,6 0,10" stroke="{c}" stroke-width="3" stroke-linecap="round" fill="none"/>')

def a_board(cx, cy, c1, c2):
    return "".join(f'<rect x="{cx-17+i*12}" y="{cy-17+j*12}" width="10.5" height="10.5" rx="2.4" fill="{c1 if (i+j)%2 else c2}"/>' for i in range(3) for j in range(3))

def a_deco(cx, cy, kind):
    if kind == "lantern":
        return (f'<path d="M{cx},{cy-20} L{cx},{cy-12}" stroke="#8A6A5A" stroke-width="1.4"/><rect x="{cx-9}" y="{cy-12}" width="18" height="24" rx="6" fill="#F7C46A"/>'
                f'<rect x="{cx-6}" y="{cy-8}" width="12" height="16" rx="4" fill="#FFF3C8"/><circle cx="{cx}" cy="{cy}" r="14" fill="#FFE08A" opacity=".35" filter="url(#uGlow)"/>')
    if kind == "planter":
        return (f'<path d="M{cx-12},{cy+2} L{cx+12},{cy+2} L{cx+9},{cy+16} L{cx-9},{cy+16}Z" fill="#C98A5A"/>'
                + "".join(f'<circle cx="{cx+dx}" cy="{cy+dy}" r="5" fill="{c}"/>' for dx, dy, c in ((-7, -3, "#FF9AD5"), (0, -8, "#FFE08A"), (7, -3, "#8FD3FF"))))
    return (f'<path d="M{cx-10},{cy+16} L{cx-10},{cy-18}" stroke="#B9C3E8" stroke-width="2.4"/>'
            f'<path d="M{cx-9},{cy-18} L{cx+14},{cy-12} L{cx-9},{cy-4}Z" fill="#FF9AD5"/><polygon points="{star5_pts(cx-2, cy-11, 3.6, 1.6)}" fill="#FFF3D6"/>')

def prod(x, y, w, h, art, name, kind, val, owned=False):
    s = card(x, y, w, h) + f'<rect x="{x+5}" y="{y+5}" width="{w-10}" height="{h-52}" rx="9" fill="#2A3262"/>'
    s += art + txt(x + w / 2, y + h - 34, name, 11, fill="#2A2F5E", stroke=None)
    if owned:
        s += f'<rect x="{x+8}" y="{y+h-26}" width="{w-16}" height="22" rx="11" fill="#C9D1F2"/>' + txt(x + w / 2, y + h - 11, "보유 중", 11, fill="#5A6090", stroke=None)
    else:
        s += price_btn(x + 8, y + h - 28, w - 16, kind, val, h=24)
    return s

def section(y, title):
    return txt(EDGE + 6, y, title, 13, anchor="start", stroke=None) + f'<path d="M{EDGE+6+len(title)*13+8},{y-4} L{W-EDGE-6},{y-4}" stroke="#3A4488" stroke-width="1"/>'

def tab_cosmetic():
    s = frame(0)
    cw, ch, gx = (W - 2 * EDGE - 8) / 3, 118, 4
    rows = [("유리 의상", [(lambda x, y: a_suit(x, y), "기본 정비복", "dm", "", True),
                         (lambda x, y: embed("characters/yuri/outfits/picnic-thumb.svg", x - 34, y - 34, 68, 68), "별빛 소풍", "dm", "300", False),
                         (None, "새 의상 준비 중", "", "", False)]),
            ("비보 페인트", [(lambda x, y: a_paint(x, y, "#8FD3FF"), "하늘색", "dm", "80", False),
                          (lambda x, y: a_paint(x, y, "#A994FF"), "보라색", "dm", "80", False),
                          (lambda x, y: embed("characters/vivo/paints/picnic-thumb.svg", x - 34, y - 34, 68, 68), "별빛 소풍", "dm", "200", False)]),
            ("보드 테마", [(lambda x, y: a_board(x, y, "#4A5596", "#6F7CC8"), "기본", "dm", "", True),
                         (lambda x, y: a_board(x, y, "#7FB8E0", "#CFEFFF"), "얼음", "dm", "150", False),
                         (lambda x, y: a_board(x, y, "#4E9E6A", "#8FD69A"), "버섯 숲", "dm", "150", False)]),
            ("마을 장식", [(lambda x, y: a_deco(x, y, "lantern"), "별 등불", "coin", "1,500", False),
                         (lambda x, y: a_deco(x, y, "planter"), "꽃 화분", "coin", "500", False),
                         (lambda x, y: a_deco(x, y, "flag"), "별 깃발", "dm", "120", False)])]
    y = 166
    for title, items in rows:
        s += section(y, title)
        for i, (art, name, kind, val, owned) in enumerate(items):
            x = EDGE + i * (cw + gx)
            if art is None:  # empty slot
                s += f'<rect x="{x}" y="{y+8}" width="{cw:.1f}" height="{ch}" rx="12" fill="none" stroke="#4A5596" stroke-width="1.6" stroke-dasharray="6 5"/>' + txt(x + cw / 2, y + 8 + ch / 2 + 4, name, 11, fill="#6F7CC8", stroke=None, weight=700)
                continue
            s += prod(x, y + 8, cw, ch, art(x + cw / 2, y + 8 + 36), name, kind, val, owned)
        y += ch + 32
    return s + home_bar()

def tab_pass():
    s = frame(1)
    y = 154
    s += card(EDGE, y, W - 2 * EDGE, 64, face="url(#uPurple)", side="#5E44C2", border="#DCD2FF")
    s += txt(EDGE + 14, y + 26, "시즌 1 별빛 소풍", 16, anchor="start", stroke="#3B2A8F", sw=3)
    s += txt(EDGE + 14, y + 48, "남은 기간 18일", 12, anchor="start", fill="#F0EAFF", stroke=None, weight=700)
    s += f'<rect x="{W-EDGE-150}" y="{y+18}" width="136" height="12" rx="6" fill="#2A1E6A"/><rect x="{W-EDGE-150}" y="{y+18}" width="{136*12/30:.1f}" height="12" rx="6" fill="url(#uProg)"/>'
    s += txt(W - EDGE - 82, y + 50, "12 / 30단계", 12, stroke="#3B2A8F", sw=2.6)
    # two-row track
    ty = y + 82
    s += panel(EDGE, ty, W - 2 * EDGE, 384)
    s += txt(EDGE + 12, ty + 26, "무료", 13, anchor="start", stroke=None) + txt(EDGE + 12, ty + 206, "프리미엄", 13, anchor="start", fill="#FFE08A", stroke=None)
    cols, cw = 5, (W - 2 * EDGE - 24 - 4 * 6) / 5
    rew_free = [("coin", "200"), ("bolt", "30"), ("dm", "3"), ("coin", "300"), ("bolt", "50")]
    rew_prem = [("deco", ""), ("dm", "10"), ("scarf", ""), ("coin", "800"), ("paint", "")]
    for i in range(cols):
        lv = 10 + i
        x = EDGE + 12 + i * (cw + 6)
        state = "done" if lv < 12 else ("now" if lv == 12 else "lock")
        # stage chip in the middle lane
        mid = ty + 186
        s += f'<circle cx="{x+cw/2:.1f}" cy="{mid-14}" r="13" fill="{"url(#uGold)" if state != "lock" else "#2A3262"}" stroke="#141833" stroke-width="1.4"/>' + txt(x + cw / 2, mid - 9, str(lv), 12, stroke=None if state == "lock" else "#8A5520", sw=2.4)
        for row, (rk, rv), top in ((0, rew_free[i], ty + 38), (1, rew_prem[i], ty + 218)):
            prem = row == 1
            face = "url(#uCardDaily)" if prem else "url(#uCard)"
            s += card(x, top, cw, 112, 10, face=face, side="#C9A050" if prem else "#8E99C9", border="url(#uGold)" if prem else "#FFFFFF", bw=2 if prem else 1.2)
            ax, ay = x + cw / 2, top + 46
            if rk == "coin": s += i_coin(ax, ay, 16)
            elif rk == "dm": s += i_dm(ax, ay, 16)
            elif rk == "bolt": s += circ_icon(ax, ay, 16, "uBolt", "#2F5FA8") + i_bolt(ax, ay, 1.05)
            elif rk == "deco": s += a_deco(ax, ay, "lantern")
            elif rk == "scarf": s += a_scarf(ax, ay - 4, "#A994FF", "#7A5EE6")
            elif rk == "paint": s += a_paint(ax, ay + 2, "#FFE08A")
            if rv: s += txt(ax, top + 92, rv, 13, fill="#2A2F5E", stroke=None)
            if state == "done" and not prem:
                s += f'<rect x="{x}" y="{top}" width="{cw}" height="112" rx="10" fill="#141833" opacity=".25"/>' + i_check(x + cw - 12, top + 12, 9)
            if prem:
                s += f'<rect x="{x}" y="{top}" width="{cw}" height="112" rx="10" fill="#141833" opacity=".35"/>' + lock(x + cw - 13, top + 14, .9, "#FFE08A")
            if state == "now" and not prem:
                s += f'<rect x="{x-2}" y="{top-2}" width="{cw+4}" height="116" rx="11" fill="none" stroke="#8FD3FF" stroke-width="3"/>' + price_btn(x + 4, top + 80, cw - 8, "free", "받기", h=24)
    # scroll hint arrows
    s += f'<path d="M{W-EDGE-4},{ty+190} l-6,-6 m6,6 l-6,6" stroke="#9FB0E8" stroke-width="2" stroke-linecap="round" fill="none"/>'
    s += btn(EDGE, ty + 398, W - 2 * EDGE, 52, 18, "url(#uGold)", "#B9772F", depth=5) + txt(W / 2, ty + 431, "프리미엄 열기 · ₩9,900", 17, stroke="#8A5520", sw=3)
    s += txt(W / 2, ty + 474, "프리미엄 보상은 꾸미기 위주예요", 11, fill="#9FB0E8", stroke=None, weight=600)
    return s + home_bar()

def pkg(y, h, title, sub, price, tag, items, gold=True):
    s = card(EDGE, y, W - 2 * EDGE, h, face="url(#uCardDaily)" if gold else "url(#uCard)", side="#C9A050" if gold else "#8E99C9", border="url(#uGold)" if gold else "#FFFFFF", bw=2.2 if gold else 1.2)
    s += f'<path d="M{W-EDGE-74},{y} L{W-EDGE-14},{y} Q{W-EDGE},{y} {W-EDGE},{y+14} L{W-EDGE},{y+30}Z" fill="#F0B45C"/>' + txt(W - EDGE - 18, y + 14, tag, 10, stroke="#A9672A", sw=2)
    s += txt(EDGE + 12, y + 26, title, 15, anchor="start", fill="#5A3A1A", stroke=None) + txt(EDGE + 12, y + 44, sub, 11, anchor="start", fill="#8A6A3A", stroke=None, weight=600)
    iw = (W - 2 * EDGE - 24 - 116) / len(items)
    for i, (lab, art) in enumerate(items):
        cx = EDGE + 12 + i * iw
        s += f'<rect x="{cx}" y="{y+52}" width="{iw-4:.1f}" height="{h-60}" rx="9" fill="#FFF3D6"/>' + art(cx + (iw - 4) / 2, y + 52 + (h - 60) * .38)
        s += txt(cx + (iw - 4) / 2, y + h - 14, lab, 9.5, fill="#5A3A1A", stroke=None)
    s += price_btn(W - EDGE - 110, y + h / 2 + 2, 98, "krw", price, h=34)
    return s

def sticker(cx, cy, c):
    return f'<circle cx="{cx}" cy="{cy}" r="12" fill="#fff"/><circle cx="{cx}" cy="{cy}" r="10" fill="{c}"/><polygon points="{star5_pts(cx, cy, 6, 2.6)}" fill="#fff"/>'

def capsule(cx, cy):
    return f'<rect x="{cx-9}" y="{cy-12}" width="18" height="24" rx="9" fill="url(#uPurple)"/><rect x="{cx-9}" y="{cy-1}" width="18" height="3" fill="#FFE08A"/>'

def tab_convenience():
    s = frame(2)
    y = 156
    s += card(EDGE, y, W - 2 * EDGE, 104)
    s += f'<rect x="{EDGE+8}" y="{y+8}" width="88" height="88" rx="12" fill="url(#uCyan)"/>' + i_locker(EDGE + 52, y + 52, 1.4)
    s += txt(EDGE + 108, y + 28, "창고 칸 확장", 16, anchor="start", fill="#2A2F5E", stroke=None)
    s += txt(EDGE + 108, y + 48, "4/4 → 5칸", 12, anchor="start", fill="#5A6090", stroke=None, weight=600)
    s += txt(EDGE + 108, y + 64, "5~8칸 크레딧 · 9~10칸 다크 매터 100", 9.5, anchor="start", fill="#8A90B8", stroke=None, weight=600)
    s += price_btn(EDGE + 108, y + 70, 120, "coin", "1,000")
    y += 116
    s += pkg(y, 150, "광고 제거 + 서포터 팩", "한 번 결제하면 계속 유지돼요", "₩4,900", "한 번만", [
        ("광고 없이 보상", lambda x, yy: f'<rect x="{x-12}" y="{yy-9}" width="24" height="18" rx="4" fill="#8E99C9"/><path d="M{x-14},{yy+11} L{x+14},{yy-11}" stroke="#FF5F7A" stroke-width="3" stroke-linecap="round"/>'),
        ("서포터 배지", lambda x, yy: f'<polygon points="{star5_pts(x, yy, 13, 6)}" fill="url(#uGold)"/>'),
        ("비보 골드 스티커", lambda x, yy: sticker(x, yy, "#F0B45C"))])
    y += 162
    s += pkg(y, 150, "오빗 정기 보급", "30일 동안 매일 받아요", "₩5,900", "30일", [
        ("즉시 300", lambda x, yy: i_dm(x, yy, 13)),
        ("매일 20", lambda x, yy: i_dm(x - 5, yy + 3, 9) + i_dm(x + 6, yy - 3, 9)),
        ("매일 에너지 충전", lambda x, yy: circ_icon(x, yy, 13, "uBolt", "#2F5FA8") + i_bolt(x, yy, .85))], gold=False)
    y += 162
    s += pkg(y, 150, "신참 운송업자 팩", "한 번만 살 수 있어요", "₩2,900", "1회", [
        ("다크 매터 200", lambda x, yy: i_dm(x, yy, 13)),
        ("큰 캡슐 2", lambda x, yy: capsule(x - 7, yy) + capsule(x + 7, yy + 2)),
        ("비보 별 스티커", lambda x, yy: sticker(x, yy, "#8FD3FF"))], gold=False)
    return s + home_bar()

def tab_dm():
    s = frame(3)
    packs = [("60", "₩1,200", 1), ("320", "₩5,900", 2), ("680", "₩12,000", 3), ("2,000", "₩33,000", 5), ("4,200", "₩65,000", 6)]
    cw, ch = (W - 2 * EDGE - 6) / 2, 196
    for i, (amt, price, n) in enumerate(packs):
        big = i == 4
        x = EDGE if big else EDGE + (i % 2) * (cw + 6)
        y = 156 + (i // 2) * (ch + 10)
        w = W - 2 * EDGE if big else cw
        s += card(x, y, w, ch)
        s += f'<rect x="{x+6}" y="{y+6}" width="{w-12}" height="110" rx="10" fill="#2A1E6A"/>'
        pts = [(0, 0), (-16, 6), (16, 6), (-8, -10), (10, -10), (0, -22), (-26, 14), (26, 14)][:n + 1 + (1 if big else 0)]
        if n >= 5: s += f'<circle cx="{x+w/2}" cy="{y+62}" r="44" fill="#A994FF" opacity=".25" filter="url(#uGlow)"/>'
        for dx, dy in sorted(pts, key=lambda t: t[1]):
            s += i_dm(x + w / 2 + dx, y + 70 + dy, 14)
        # first-purchase ribbon
        s += f'<rect x="{x+w-74}" y="{y+8}" width="66" height="18" rx="9" fill="#FF5F7A" stroke="#fff" stroke-width="1.2"/>' + txt(x + w - 41, y + 21, "첫 구매 2배", 10, stroke="#A02F4A", sw=2)
        s += txt(x + w / 2, y + 140, amt, 20, fill="#2A2F5E", stroke=None)
        s += price_btn(x + 10, y + ch - 40, w - 20, "krw", price, h=32)
    return s + home_bar()

if __name__ == "__main__":
    shots = []
    for name, fn, lab in (("s3-shop-cosmetic", tab_cosmetic, "꾸미기"), ("s3-shop-season-pass", tab_pass, "시즌 패스"),
                          ("s3-shop-convenience", tab_convenience, "편의"), ("s3-shop-darkmatter", tab_dm, "다크 매터")):
        body = fn(); write_svg(name, body); shots.append((f"S3 · {lab}", body))
    sheet("ui-shop", "S3 상점 · 탭 4개", shots, 4)
    print("ok")
