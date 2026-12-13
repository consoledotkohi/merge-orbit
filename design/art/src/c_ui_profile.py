# S4 profile sheet (rises from the bottom over S1): 도감 (chain tabs) / 손님 호감도 (14) / 설정.
from ui_kit import *

SHEET_Y = 92
CHAINS = [("miner", "01-stone-chip"), ("hydrofarm", "01-seed"), ("comet-tank", "01-ice-chip"), ("spore-farm", "01-spore"),
          ("cargo-dock", "01-wrapping-paper"), ("plasma", "01-spark"), ("relic", "01-dust-clump"), ("starlight", "01-starlight-dust")]
HYDRO = ["01-seed", "02-sprout", "03-space-lettuce", "04-star-tomato", "05-moonlight-berry", "06-fruit-basket", "07-starlight-salad", "08-galaxy-feast"]
HYDRO_KO = ["씨앗", "새싹", "우주 상추", "별 토마토", "달빛 베리", "과일 바구니", "별빛 샐러드", "은하 만찬"]
GUESTS = [("tinkerbot", "틴커봇"), ("porong", "뽀롱이"), ("pengla", "펭글라"), ("fros", "프로스"), ("murimuri", "무리무리"), ("kkumul", "꾸물상단"),
          ("octo", "옥토 선장"), ("lumiwhale", "루미웨일"), ("sparky", "전기 생명체"), ("lepto", "도마뱀 엔지니어"), ("echoling", "메아리족"),
          ("owlprof", "학자 부엉이"), ("oldlumen", "등대지기"), ("nova", "별의 아이")]

SIL = '<filter id="pSil"><feColorMatrix type="matrix" values="0 0 0 0 .16  0 0 0 0 .19  0 0 0 0 .38  0 0 0 1 0"/></filter>'

def base(tab):
    s = c_ui.s1() + dim(.62) + f'<defs>{SIL}</defs>'
    y = SHEET_Y
    s += f'<rect x="0" y="{y}" width="{W}" height="{H-y+30}" rx="26" fill="url(#uPanel)" stroke="#4A5596" stroke-width="1.4"/>'
    s += f'<rect x="{W/2-22}" y="{y+8}" width="44" height="5" rx="2.5" fill="#6F7CC8"/>'
    # header: Yuri + level
    s += f'<circle cx="{EDGE+30}" cy="{y+46}" r="26" fill="#2A3262" stroke="#6F7CC8" stroke-width="1.6"/>'
    s += embed("characters/yuri/yuri-face-smile.svg", EDGE + 6, y + 22, 48, 48)
    s += txt(EDGE + 66, y + 42, "유리", 17, anchor="start", stroke=None) + txt(EDGE + 108, y + 42, "Lv 12", 13, anchor="start", fill="#8FD3FF", stroke=None)
    s += f'<rect x="{EDGE+66}" y="{y+52}" width="170" height="9" rx="4.5" fill="#0A0D28"/><rect x="{EDGE+66}" y="{y+52}" width="{170*.72:.1f}" height="9" rx="4.5" fill="url(#uXp)"/>'
    s += txt(EDGE + 244, y + 61, "720 / 1,000", 10, anchor="start", fill="#9FB0E8", stroke=None, weight=600)
    s += close_btn(W - EDGE - 40, y + 26, 40)
    s += tabs(EDGE + 3, y + 84, W - 2 * EDGE - 6, ["도감", "손님", "설정"], tab)
    return s

def catalog():
    s = base(0)
    y = SHEET_Y + 132
    # chain tabs (icon buttons)
    bw = (W - 2 * EDGE - 7 * 4) / 8
    for i, (ch, first) in enumerate(CHAINS):
        x = EDGE + i * (bw + 4)
        on = ch == "hydrofarm"
        s += btn(x, y, bw, 44, 10, "url(#uCard)" if on else "#2A3262", "#8E99C9" if on else "#1A2048", depth=3, gloss=on)
        s += icon(f"{ch}/{first if ch != 'starlight' else '01-starlight-dust'}", x + bw / 2 - 18, y + 4, 36)
        if on: s += f'<rect x="{x-1}" y="{y-1}" width="{bw+2}" height="46" rx="11" fill="none" stroke="#FF9AD5" stroke-width="2.4"/>'
    y += 58
    s += txt(EDGE + 6, y + 6, "하이드로팜", 15, anchor="start", stroke=None) + txt(EDGE + 92, y + 6, "5 / 8", 13, anchor="start", fill="#8FD3FF", stroke=None)
    s += txt(W - EDGE - 6, y + 6, "전체 34 / 61", 12, anchor="end", fill="#9FB0E8", stroke=None, weight=700)
    y += 16
    cw, chh = (W - 2 * EDGE - 3 * 6) / 4, 132
    for i, (fn, ko) in enumerate(zip(HYDRO, HYDRO_KO)):
        x = EDGE + (i % 4) * (cw + 6); yy = y + (i // 4) * (chh + 8)
        known = i < 5
        s += card(x, yy, cw, chh, 12)
        s += f'<rect x="{x+5}" y="{yy+5}" width="{cw-10:.1f}" height="{chh-40}" rx="9" fill="#2A3262"/>'
        art = icon(f"hydrofarm/{fn}", x + 6, yy + 6, cw - 12)
        s += art if known else f'<g filter="url(#pSil)" opacity=".9">{art}</g>'
        s += f'<rect x="{x+6}" y="{yy+8}" width="26" height="15" rx="7.5" fill="#141833" opacity=".7"/>' + txt(x + 19, yy + 19, f"Lv{i+1}", 9, stroke=None)
        s += txt(x + cw / 2, yy + chh - 14, ko if known else "???", 11, fill="#2A2F5E" if known else "#8A90B8", stroke=None)
        if i == 4: s += f'<circle cx="{x+cw-10}" cy="{yy+12}" r="5" fill="#FF5F7A" stroke="#fff" stroke-width="1.4"/>'
    y += 2 * (chh + 8) + 8
    s += f'<rect x="{EDGE}" y="{y}" width="{W-2*EDGE}" height="58" rx="14" fill="#1C2250" stroke="#3A4488" stroke-width="1.2"/>'
    s += icon("hydrofarm/06-fruit-basket", EDGE + 8, y + 5, 48).replace("<svg ", '<svg filter="url(#pSil)" ', 1)
    s += txt(EDGE + 64, y + 25, "다음 발견", 12, anchor="start", fill="#9FB0E8", stroke=None, weight=700)
    s += txt(EDGE + 64, y + 44, "달빛 베리 두 개를 합쳐 봐", 13, anchor="start", stroke=None)
    return s + home_bar()

def guests():
    s = base(1)
    y = SHEET_Y + 132
    s += txt(EDGE + 6, y + 6, "손님 호감도", 15, anchor="start", stroke=None) + txt(W - EDGE - 6, y + 6, "입주 1 / 14", 12, anchor="end", fill="#9FB0E8", stroke=None, weight=700)
    y += 14
    cw, chh = (W - 2 * EDGE - 6) / 2, 72
    lv = [5, 4, 3, 2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0]
    for i, (key, name) in enumerate(GUESTS):
        x = EDGE + (i % 2) * (cw + 6); yy = y + (i // 2) * (chh + 6)
        met = i < 6
        s += card(x, yy, cw, chh, 12, face="url(#uCard)" if met else "#2A3262", side="#8E99C9" if met else "#1A2048", border="#FFFFFF" if met else "#3A4488")
        s += f'<circle cx="{x+34}" cy="{yy+36}" r="27" fill="#3A4488"/>'
        face = embed(f"characters/customers/{key}-face.svg", x + 7, yy + 9, 54, 54)
        s += f'<clipPath id="pc{i}"><circle cx="{x+34}" cy="{yy+36}" r="27"/></clipPath>'
        s += f'<g clip-path="url(#pc{i})">' + (face if met else f'<g filter="url(#pSil)" opacity=".8">{face}</g>') + '</g>'
        s += txt(x + 68, yy + 26, name if met else "???", 12, anchor="start", fill="#2A2F5E" if met else "#6F7CC8", stroke=None)
        if met:
            s += hearts(x + 74, yy + 42, lv[i], 5, 5)
            tag, col = (("입주", "#3FAE68") if lv[i] >= 5 else (f"사연 {lv[i]}/5", "#8E99C9"))
            s += f'<rect x="{x+68}" y="{yy+52}" width="{48 if tag == "입주" else 54}" height="15" rx="7.5" fill="{col}"/>' + txt(x + 68 + (24 if tag == "입주" else 27), yy + 63, tag, 9.5, stroke=None)
        else:
            s += txt(x + 68, yy + 46, "아직 못 만났어요", 10, anchor="start", fill="#6F7CC8", stroke=None, weight=600)
    return s + home_bar()

def toggle_sw(x, y, on):
    s = f'<rect x="{x}" y="{y}" width="48" height="28" rx="14" fill="{"#3FAE68" if on else "#4A5080"}"/>'
    return s + f'<circle cx="{x + (34 if on else 14)}" cy="{y+14}" r="11" fill="#fff"/>'

def slider(x, y, w, v):
    return (f'<rect x="{x}" y="{y-4}" width="{w}" height="8" rx="4" fill="#0A0D28"/><rect x="{x}" y="{y-4}" width="{w*v:.1f}" height="8" rx="4" fill="url(#uXp)"/>'
            f'<circle cx="{x+w*v:.1f}" cy="{y}" r="11" fill="#fff" stroke="#7FCDF5" stroke-width="2"/>')

def settings():
    s = base(2)
    y = SHEET_Y + 132
    rows = [("배경음", "slider", .7), ("효과음", "slider", .85), ("진동", "toggle", True), ("알림", "toggle", True),
            ("언어", "link", "한국어"), ("계정 연결", "link", "연결 안 됨"), ("클라우드 저장", "toggle", True)]
    rh = 58
    s += f'<rect x="{EDGE}" y="{y}" width="{W-2*EDGE}" height="{rh*len(rows)}" rx="16" fill="#1C2250" stroke="#3A4488" stroke-width="1.2"/>'
    for i, (lab, kind, v) in enumerate(rows):
        yy = y + i * rh
        if i: s += f'<path d="M{EDGE+14},{yy} L{W-EDGE-14},{yy}" stroke="#3A4488" stroke-width="1"/>'
        s += txt(EDGE + 16, yy + 34, lab, 14, anchor="start", stroke=None)
        if kind == "slider":
            s += slider(W - EDGE - 196, yy + 29, 176, v)
        elif kind == "toggle":
            s += toggle_sw(W - EDGE - 64, yy + 15, v)
            if lab == "클라우드 저장": s += txt(EDGE + 16, yy + 50, "마지막 저장 3분 전", 10, anchor="start", fill="#9FB0E8", stroke=None, weight=600)
        else:
            s += txt(W - EDGE - 34, yy + 34, v, 13, anchor="end", fill="#9FB0E8", stroke=None, weight=700)
            s += f'<path d="M{W-EDGE-24},{yy+24} l6,6 l-6,6" stroke="#9FB0E8" stroke-width="2" fill="none" stroke-linecap="round"/>'
    y += rh * len(rows) + 14
    s += txt(W / 2, y + 10, "버전 1.0.0", 11, fill="#6F7CC8", stroke=None, weight=600)
    return s + home_bar()

if __name__ == "__main__":
    shots = []
    for name, fn, lab in (("s4-profile-catalog", catalog, "도감"), ("s4-profile-guests", guests, "손님"), ("s4-profile-settings", settings, "설정")):
        body = fn(); write_svg(name, body); shots.append((f"S4 · {lab}", body))
    sheet("ui-profile", "S4 프로필 시트", shots, 3)
    print("ok")
