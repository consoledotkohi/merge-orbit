import os, re, subprocess, sys
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
chains = [(c, t) for c, t in (a.split("=") for a in sys.argv[2:])]
out = sys.argv[1]
rows = ""
for c, t in chains:
    d = os.path.join(R, "items", c)
    fs = sorted(f for f in os.listdir(d) if f.endswith(".svg"))
    cells = "".join('<div class="t">' + re.sub(r' width="240" height="240"', '', open(os.path.join(d, f)).read()) + '</div>' for f in fs)
    rows += f'<div class="row"><div class="lb">{t}</div>{cells}</div>'
html = f'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>Merge Orbit 아이템 전체</title><style>
body{{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}}
.board{{background:#141833;border-radius:18px;padding:12px;display:inline-block}}
.row{{display:flex;align-items:center;gap:6px;margin:4px 0}}.lb{{width:96px;font-size:12px;color:#CFD6FF}}
.t{{width:92px;height:92px;background:linear-gradient(160deg,#2A3260,#232A52 45%,#1C2246);border-radius:12px}}.t svg{{width:100%;height:100%}}
</style></head><body><div class="board">{rows}</div></body></html>'''
hp = os.path.join(R, "previews", out + ".html"); open(hp, "w").write(html)
h = 32 + len(chains) * 100 + 20
subprocess.run(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars", f"--window-size={16*2+24+96+8*98},{h}", "--screenshot=" + os.path.join(R, "previews", out + ".png"), "file://" + hp], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
print("ok")
