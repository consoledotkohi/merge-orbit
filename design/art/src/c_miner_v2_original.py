import math, os, sys

OUT = sys.argv[1]
os.makedirs(os.path.join(OUT, "svg"), exist_ok=True)

def shadow(p, w):
    # shared contact shadow: same style for every item, width follows item size
    return f'''<ellipse cx="60" cy="97" rx="{w*0.46:.1f}" ry="5" fill="#04061A" opacity=".45" filter="url(#{p}blur)"/>
<ellipse cx="60" cy="96.5" rx="{w*0.30:.1f}" ry="2.6" fill="#04061A" opacity=".55" filter="url(#{p}blur1)"/>'''

def defs_common(p):
    return f'''<filter id="{p}blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="2.6"/></filter>
<filter id="{p}blur1" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1"/></filter>
<filter id="{p}soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.4"/></filter>'''

def pts(l):
    return " ".join(f"{x},{y}" for x, y in l)

def star(cx, cy, r, op=1, fill="#fff"):
    k = r * 0.22
    return (f'<path d="M{cx},{cy-r} Q{cx+k},{cy-k} {cx+r},{cy} Q{cx+k},{cy+k} {cx},{cy+r} '
            f'Q{cx-k},{cy+k} {cx-r},{cy} Q{cx-k},{cy-k} {cx},{cy-r}Z" fill="{fill}" opacity="{op}"/>')

def gear_path(cx, cy, r_out, r_in, teeth, tw=0.42):
    d = []
    step = 2 * math.pi / teeth
    for i in range(teeth):
        a = i * step - math.pi / 2
        a1, a2 = a - step * tw / 2, a + step * tw / 2
        b1, b2 = a - step * (tw / 2 + 0.12), a + step * (tw / 2 + 0.12)
        for ang, r in ((b1, r_in), (a1, r_out), (a2, r_out), (b2, r_in)):
            d.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    return "M" + " L".join(f"{x:.2f},{y:.2f}" for x, y in d) + "Z"

items = []

# ---------- 1 돌조각 (matte) ----------
p = "a1_"
items.append(("01-stone-chip", "돌조각", 1, f'''<defs>{defs_common(p)}
<linearGradient id="{p}top" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#EEE9FB"/><stop offset="1" stop-color="#C6BEE4"/></linearGradient>
<linearGradient id="{p}front" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9A92C6"/><stop offset="1" stop-color="#7A72A8"/></linearGradient>
<linearGradient id="{p}left" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#B8B0DA"/><stop offset="1" stop-color="#9890C2"/></linearGradient>
</defs>
{shadow(p, 46)}
<polygon points="{pts([(40,90),(36,78),(44,66),(58,61),(74,66),(82,78),(78,90),(60,96)])}" fill="#655D90" stroke="#655D90" stroke-width="3" stroke-linejoin="round"/>
<polygon points="{pts([(36,78),(44,66),(50,74),(48,88),(40,90)])}" fill="url(#{p}left)" stroke="#A9A1D0" stroke-width="1.5" stroke-linejoin="round"/>
<polygon points="{pts([(50,74),(66,74),(70,88),(60,95),(48,88)])}" fill="url(#{p}front)"/>
<polygon points="{pts([(66,74),(74,66),(82,78),(78,90),(70,88)])}" fill="#6C649A"/>
<polygon points="{pts([(44,66),(58,61),(74,66),(66,74),(50,74)])}" fill="url(#{p}top)" stroke="#DCD6F2" stroke-width="2" stroke-linejoin="round"/>
<ellipse cx="54" cy="66" rx="7" ry="2.4" fill="#fff" opacity=".55" filter="url(#{p}soft)"/>
<path d="M50,74 L66,74" stroke="#fff" stroke-width="1" opacity=".35" stroke-linecap="round"/>
<circle cx="60" cy="84" r="1.8" fill="#625A8E"/><circle cx="54" cy="80" r="1.1" fill="#625A8E"/><circle cx="75" cy="80" r="1.3" fill="#544C80"/>
<path d="M80,80 L77,89 L70,90" stroke="#8FD3FF" stroke-width="1.2" fill="none" opacity=".35" stroke-linecap="round"/>'''))

# ---------- 2 철광석 (matte + ore) ----------
p = "a2_"
items.append(("02-iron-ore", "철광석", 2, f'''<defs>{defs_common(p)}
<linearGradient id="{p}top" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#E9E3F8"/><stop offset="1" stop-color="#BCB3DD"/></linearGradient>
<linearGradient id="{p}front" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9189BE"/><stop offset="1" stop-color="#736BA2"/></linearGradient>
<linearGradient id="{p}ore" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFC09E"/><stop offset="1" stop-color="#DD8466"/></linearGradient>
</defs>
{shadow(p, 56)}
<polygon points="{pts([(34,88),(32,74),(40,60),(56,52),(74,56),(86,70),(86,86),(70,96),(46,96)])}" fill="#5F578A" stroke="#5F578A" stroke-width="3" stroke-linejoin="round"/>
<polygon points="{pts([(32,74),(40,60),(48,68),(46,86),(34,88)])}" fill="#A39BCB"/>
<polygon points="{pts([(48,68),(70,66),(73,85),(60,95),(46,86)])}" fill="url(#{p}front)"/>
<polygon points="{pts([(70,66),(74,56),(86,70),(86,86),(73,85)])}" fill="#665E94"/>
<polygon points="{pts([(40,60),(56,52),(74,56),(70,66),(48,68)])}" fill="url(#{p}top)" stroke="#D6CFEF" stroke-width="2" stroke-linejoin="round"/>
<ellipse cx="52" cy="58" rx="8" ry="2.6" fill="#fff" opacity=".5" filter="url(#{p}soft)"/>
<!-- ore nugget -->
<polygon points="{pts([(51,81),(55,74),(65,74),(69,81),(65,88),(55,88)])}" fill="url(#{p}ore)"/>
<polygon points="{pts([(55,74),(65,74),(67,78),(53,78)])}" fill="#FFDCC6"/>
<polygon points="{pts([(65,74),(69,81),(65,88),(64,79)])}" fill="#C7705A" opacity=".8"/>
<circle cx="57" cy="76" r="1.2" fill="#fff" opacity=".9"/>
<polygon points="{pts([(36,80),(38,77),(42,77),(43,80),(41,83),(37,83)])}" fill="url(#{p}ore)"/>
<polygon points="{pts([(77,76),(79,73),(82,74),(82,78),(79,79)])}" fill="#C7705A"/>
<!-- crystals -->
<polygon points="{pts([(59,63),(64,44),(63.5,64.5)])}" fill="#E3F7FF"/>
<polygon points="{pts([(63.5,64.5),(64,44),(69,61)])}" fill="#6EB9EC"/>
<polygon points="{pts([(46,65),(47.5,54),(49,66.5)])}" fill="#E3F7FF"/>
<polygon points="{pts([(49,66.5),(47.5,54),(52.5,64)])}" fill="#6EB9EC"/>
<path d="M60.5,61 L63.6,48" stroke="#fff" stroke-width="1" stroke-linecap="round" opacity=".9"/>'''))

# ---------- 3 금속판 (matte metal slab) ----------
p = "a3_"
A, B, C, D = (28, 72), (64, 56), (92, 70), (56, 86)
T = 7
def down(q, t=T): return (q[0], q[1] + t)
def lerp(a, b, t): return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
ctr = (60, 71)
rv = [lerp(q, ctr, 0.2) for q in (A, B, C, D)]
mAB, mDC = lerp(A, B, .5), lerp(D, C, .5)
rivets = "".join(
    f'<ellipse cx="{x:.1f}" cy="{y+0.8:.1f}" rx="2.8" ry="1.8" fill="#6F7AAB" opacity=".7"/>'
    f'<ellipse cx="{x:.1f}" cy="{y:.1f}" rx="2.6" ry="1.7" fill="url(#{p}rv)"/>' for x, y in rv)
items.append(("03-metal-plate", "금속판", 3, f'''<defs>{defs_common(p)}
<linearGradient id="{p}top" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#F3F5FF"/><stop offset=".55" stop-color="#CBD3F0"/><stop offset="1" stop-color="#A9B4E0"/></linearGradient>
<radialGradient id="{p}rv" cx=".35" cy=".3" r=".8"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#9AA5D3"/></radialGradient>
</defs>
{shadow(p, 64)}
<polygon points="{pts([A, D, down(D), down(A)])}" fill="#8F9ACA" stroke="#8F9ACA" stroke-width="3" stroke-linejoin="round"/>
<polygon points="{pts([D, C, down(C), down(D)])}" fill="#6A75A7" stroke="#6A75A7" stroke-width="3" stroke-linejoin="round"/>
<polygon points="{pts([A, B, C, D])}" fill="url(#{p}top)" stroke="#D9DFF7" stroke-width="3" stroke-linejoin="round"/>
<polygon points="{pts([lerp(A,B,.1), lerp(A,B,.55), lerp(D,C,.45), lerp(A,D,.6)])}" fill="#fff" opacity=".28"/>
<path d="M{mAB[0]},{mAB[1]+1.2} L{mDC[0]},{mDC[1]+1.2}" stroke="#fff" stroke-width="1.2" opacity=".8"/>
<path d="M{mAB[0]},{mAB[1]} L{mDC[0]},{mDC[1]}" stroke="#8792C4" stroke-width="1.3"/>
<path d="M{A[0]},{A[1]+1.5} L{D[0]},{D[1]+1.5}" stroke="#E4E9FF" stroke-width="1.2" opacity=".7" stroke-linecap="round"/>
<path d="M{D[0]},{D[1]+8} L{C[0]},{C[1]+8}" stroke="#8FD3FF" stroke-width="1" opacity=".35" stroke-linecap="round"/>
{rivets}'''))

# ---------- 4 볼트 (gloss) ----------
p = "a4_"
hx, hy, R, r, H = 60, 30, 24, 9, 11
top = [(hx+R, hy), (hx+R/2, hy+r), (hx-R/2, hy+r), (hx-R, hy), (hx-R/2, hy-r), (hx+R/2, hy-r)]
dn = lambda q: (q[0], q[1] + H)
sock = [(hx + (x-hx)*.38, hy + (y-hy)*.38) for x, y in top]
threads = "".join(
    f'<path d="M50,{y} Q60,{y+4.6} 70,{y-1.2}" stroke="#66719F" stroke-width="2" fill="none" opacity=".75" stroke-linecap="round"/>'
    f'<path d="M50,{y+1.8} Q60,{y+6.4} 70,{y+0.6}" stroke="#fff" stroke-width="1" fill="none" opacity=".55" stroke-linecap="round"/>'
    for y in (56, 63, 70, 77, 84))
items.append(("04-bolt", "볼트", 4, f'''<defs>{defs_common(p)}
<linearGradient id="{p}shaft" x1="0" x2="1"><stop offset="0" stop-color="#7C87B8"/><stop offset=".3" stop-color="#F2F5FF"/><stop offset=".55" stop-color="#BAC4EA"/><stop offset="1" stop-color="#5F6A9B"/></linearGradient>
<linearGradient id="{p}top" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFF3CF"/><stop offset="1" stop-color="#F6C670"/></linearGradient>
<linearGradient id="{p}front" x1="0" x2="1"><stop offset="0" stop-color="#F0B45C"/><stop offset=".35" stop-color="#FFE3A3"/><stop offset=".6" stop-color="#E7A24D"/><stop offset="1" stop-color="#C98538"/></linearGradient>
<linearGradient id="{p}ao" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1A1F40" stop-opacity=".55"/><stop offset="1" stop-color="#1A1F40" stop-opacity="0"/></linearGradient>
</defs>
{shadow(p, 40)}
<rect x="50" y="44" width="20" height="48" fill="url(#{p}shaft)"/>
<ellipse cx="60" cy="92" rx="10" ry="3.6" fill="url(#{p}shaft)"/>
<rect x="50" y="44" width="20" height="12" fill="url(#{p}ao)"/>
{threads}
<rect x="54" y="58" width="2.2" height="32" rx="1.1" fill="#fff" opacity=".85"/>
<polygon points="{pts([top[3], top[2], dn(top[2]), dn(top[3])])}" fill="#F0B45C" stroke="#F0B45C" stroke-width="2" stroke-linejoin="round"/>
<polygon points="{pts([top[2], top[1], dn(top[1]), dn(top[2])])}" fill="url(#{p}front)" stroke="#E7A24D" stroke-width="2" stroke-linejoin="round"/>
<polygon points="{pts([top[1], top[0], dn(top[0]), dn(top[1])])}" fill="#B4722C" stroke="#B4722C" stroke-width="2" stroke-linejoin="round"/>
<polygon points="{pts(top)}" fill="url(#{p}top)" stroke="#FFE8B4" stroke-width="2" stroke-linejoin="round"/>
<polygon points="{pts(sock)}" fill="#C88138"/>
<polygon points="{pts([sock[0], sock[1], sock[2], sock[3], (sock[3][0], sock[3][1]+2), (sock[0][0], sock[0][1]+2)])}" fill="#F7CF83" opacity=".7"/>
<rect x="53" y="{hy+r+2}" width="3" height="{H-4}" rx="1.5" fill="#fff" opacity=".9"/>
<path d="M{top[4][0]+2},{top[4][1]+1.5} L{top[5][0]-2},{top[5][1]+1.5}" stroke="#fff" stroke-width="1.6" stroke-linecap="round" opacity=".9"/>
<path d="M{top[3][0]+1.5},{top[3][1]+1} L{top[2][0]},{top[2][1]+1}" stroke="#fff" stroke-width="1.2" stroke-linecap="round" opacity=".6"/>
{star(75, 36, 4.5, .9)}'''))

# ---------- 5 톱니바퀴 (gloss gold) ----------
p = "a5_"
g = gear_path(60, 53, 38, 30, 10)
ext = "".join(f'<path d="{g}" transform="translate({3.2*t:.2f} {4.6*t:.2f})" fill="{c}" stroke="{c}" stroke-width="3" stroke-linejoin="round"/>'
              for t, c in ((1, "#9A5E22"), (.8, "#A86827"), (.6, "#B4722C"), (.4, "#C07B31"), (.2, "#C98538")))
items.append(("05-gear", "톱니바퀴", 5, f'''<defs>{defs_common(p)}
<radialGradient id="{p}face" cx=".35" cy=".3" r=".8"><stop offset="0" stop-color="#FFF2CC"/><stop offset=".45" stop-color="#F7C873"/><stop offset="1" stop-color="#E29A44"/></radialGradient>
<radialGradient id="{p}recess" cx=".65" cy=".7" r=".8"><stop offset="0" stop-color="#FAD28A"/><stop offset="1" stop-color="#CF8838"/></radialGradient>
<radialGradient id="{p}hub" cx=".35" cy=".3" r=".8"><stop offset="0" stop-color="#FFF6DD"/><stop offset="1" stop-color="#EBAA55"/></radialGradient>
</defs>
{shadow(p, 78)}
{ext}
<path d="{g}" fill="url(#{p}face)" stroke="#F3BE68" stroke-width="3" stroke-linejoin="round"/>
<circle cx="60" cy="53" r="21" fill="url(#{p}recess)"/>
<path d="M45.2,38.2 A21,21 0 0 1 74.8,38.2" stroke="#B8742E" stroke-width="2.4" fill="none" opacity=".7"/>
<path d="M44,66 A21,21 0 0 0 76,66" stroke="#FFF1C9" stroke-width="1.6" fill="none" opacity=".8"/>
<circle cx="61.5" cy="55.5" r="12" fill="#B8742E" opacity=".6"/>
<circle cx="60" cy="53" r="12" fill="url(#{p}hub)"/>
<circle cx="60" cy="53" r="6" fill="#141833"/>
<path d="M54.2,51.4 A6,6 0 0 1 61.6,47.2 L61,50 A3.6,3.6 0 0 0 56.6,52.4Z" fill="#8C5520"/>
<path d="M30,42 A32,32 0 0 1 52,22.5" stroke="#fff" stroke-width="3.2" fill="none" stroke-linecap="round" opacity=".85"/>
<path d="M51,46 A10,10 0 0 1 57,43" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round" opacity=".9"/>
{star(37, 30, 5, .95)}'''))

# ---------- 6 부품 상자 (soft cyan halo) ----------
p = "a6_"
Tq, Rq, Bq, Lq = (60, 38), (92, 54), (60, 70), (28, 54)
Hh = 26
d2 = lambda q: (q[0], q[1] + Hh)
inner = [lerp(q, (60, 54), .12) for q in (Tq, Rq, Bq, Lq)]
mg = gear_path(70, 40, 11, 8, 8)
mg_ext = "".join(f'<path d="{mg}" transform="translate({1.6*t:.1f} {2.2*t:.1f})" fill="{c}"/>' for t, c in ((1, "#A86827"), (.5, "#C07B31")))
items.append(("06-parts-crate", "부품 상자", 6, f'''<defs>{defs_common(p)}
<radialGradient id="{p}halo" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#8FD3FF" stop-opacity=".42"/><stop offset=".6" stop-color="#8FD3FF" stop-opacity=".14"/><stop offset="1" stop-color="#8FD3FF" stop-opacity="0"/></radialGradient>
<linearGradient id="{p}left" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9AD8FF"/><stop offset="1" stop-color="#5B9BE6"/></linearGradient>
<linearGradient id="{p}right" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#4A86D4"/><stop offset="1" stop-color="#3461A8"/></linearGradient>
<linearGradient id="{p}in" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#16285A"/><stop offset="1" stop-color="#2B4C8C"/></linearGradient>
<radialGradient id="{p}gface" cx=".35" cy=".3" r=".8"><stop offset="0" stop-color="#FFF2CC"/><stop offset="1" stop-color="#E9A54E"/></radialGradient>
<linearGradient id="{p}wr" x1="0" x2="1"><stop offset="0" stop-color="#8E99C9"/><stop offset=".4" stop-color="#F4F6FF"/><stop offset="1" stop-color="#9AA5D3"/></linearGradient>
<linearGradient id="{p}gold" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#FFE3A3"/><stop offset="1" stop-color="#D9963F"/></linearGradient>
</defs>
<circle cx="60" cy="58" r="56" fill="url(#{p}halo)"/>
{shadow(p, 86)}
<polygon points="{pts([Tq, Rq, Bq, Lq])}" fill="#BFE6FF" stroke="#BFE6FF" stroke-width="3" stroke-linejoin="round"/>
<polygon points="{pts(inner)}" fill="url(#{p}in)"/>
<!-- contents -->
<g transform="rotate(-24 50 40)">
<rect x="46" y="20" width="8" height="34" rx="4" fill="url(#{p}wr)"/>
<path d="M50,8 a9,9 0 1 0 0.1,0 Z M47,10 L53,10 L53,19 L47,19Z" fill="url(#{p}wr)" fill-rule="evenodd"/>
<rect x="48" y="24" width="1.6" height="26" rx=".8" fill="#fff" opacity=".9"/>
</g>
{mg_ext}
<path d="{mg}" fill="url(#{p}gface)"/>
<circle cx="70" cy="40" r="3" fill="#7A4A1C"/>
<path d="M62.5,35 A9,9 0 0 1 67,31.5" stroke="#fff" stroke-width="1.6" fill="none" stroke-linecap="round" opacity=".9"/>
<rect x="36" y="46" width="12" height="9" rx="2.5" fill="#FF9AD5" transform="rotate(14 42 50)"/>
<rect x="36" y="46" width="12" height="3" rx="1.5" fill="#FFD0EC" transform="rotate(14 42 50)"/>
<!-- front faces -->
<polygon points="{pts([Lq, Bq, d2(Bq), d2(Lq)])}" fill="url(#{p}left)" stroke="#7DBDF7" stroke-width="3" stroke-linejoin="round"/>
<polygon points="{pts([Bq, Rq, d2(Rq), d2(Bq)])}" fill="url(#{p}right)" stroke="#3F73BE" stroke-width="3" stroke-linejoin="round"/>
<path d="M{Lq[0]+1},{Lq[1]+1} L{Bq[0]},{Bq[1]+1} L{Rq[0]-1},{Rq[1]+1}" stroke="#E4F5FF" stroke-width="2" fill="none" stroke-linejoin="round" stroke-linecap="round" opacity=".9"/>
<polygon points="{pts([(36,66),(52,74),(52,82),(36,74)])}" fill="#fff" opacity=".8" stroke="#fff" stroke-width="2" stroke-linejoin="round"/>
<path d="M39,70 L49,75 M39,73.5 L46,77" stroke="#5B9BE6" stroke-width="1.4" stroke-linecap="round"/>
<polygon points="{pts([(Bq[0]-2.5,Bq[1]+1),(Bq[0]+2.5,Bq[1]+1),(Bq[0]+2.5,Bq[1]+Hh),(Bq[0]-2.5,Bq[1]+Hh)])}" fill="url(#{p}gold)"/>
<polygon points="{pts([(Lq[0],Lq[1]+2),(Lq[0]+4,Lq[1]+4),(Lq[0]+4,Lq[1]+Hh+1),(Lq[0],Lq[1]+Hh-1)])}" fill="#F0B45C"/>
<polygon points="{pts([(Rq[0]-4,Rq[1]+4),(Rq[0],Rq[1]+2),(Rq[0],Rq[1]+Hh-1),(Rq[0]-4,Rq[1]+Hh+1)])}" fill="#B9772F"/>
<path d="M66,78 L88,67" stroke="#8FD3FF" stroke-width="1" opacity=".5" stroke-linecap="round"/>
{star(26, 30, 3.5, .7, "#CFF0FF")}'''))

# ---------- 7 엔진 (soft pink halo) ----------
p = "a7_"
items.append(("07-engine", "엔진", 7, f'''<defs>{defs_common(p)}
<radialGradient id="{p}halo" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#FF9AD5" stop-opacity=".45"/><stop offset=".6" stop-color="#FF9AD5" stop-opacity=".15"/><stop offset="1" stop-color="#FF9AD5" stop-opacity="0"/></radialGradient>
<linearGradient id="{p}body" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset=".35" stop-color="#DDE3FB"/><stop offset=".75" stop-color="#A3AEDC"/><stop offset="1" stop-color="#7884B8"/></linearGradient>
<linearGradient id="{p}band" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFEDC0"/><stop offset=".4" stop-color="#F0B45C"/><stop offset="1" stop-color="#B9772F"/></linearGradient>
<linearGradient id="{p}noz" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#C9D1F2"/><stop offset=".4" stop-color="#8E99C9"/><stop offset="1" stop-color="#55608F"/></linearGradient>
<radialGradient id="{p}cap" cx=".35" cy=".3" r=".9"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#AEB8E2"/></radialGradient>
<linearGradient id="{p}flame" x1="0" x2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset=".25" stop-color="#FFD38A"/><stop offset=".6" stop-color="#FF9AD5"/><stop offset="1" stop-color="#FF9AD5" stop-opacity="0"/></linearGradient>
<radialGradient id="{p}mouth" cx=".3" cy=".5" r=".7"><stop offset="0" stop-color="#FFE3F4"/><stop offset=".5" stop-color="#FF9AD5"/><stop offset="1" stop-color="#8A3D86"/></radialGradient>
<radialGradient id="{p}lamp" cx=".35" cy=".3" r=".8"><stop offset="0" stop-color="#FFFFFF"/><stop offset=".4" stop-color="#FF9AD5"/><stop offset="1" stop-color="#D45FA6"/></radialGradient>
<radialGradient id="{p}lampc" cx=".35" cy=".3" r=".8"><stop offset="0" stop-color="#FFFFFF"/><stop offset=".4" stop-color="#8FD3FF"/><stop offset="1" stop-color="#4E95D6"/></radialGradient>
</defs>
<circle cx="60" cy="58" r="54" fill="url(#{p}halo)"/>
{shadow(p, 90)}
<path d="M34,78 L30,94 L42,94 L42,78Z" fill="#7884B8"/><path d="M34,78 L30,94 L33,94 L36,78Z" fill="#AEB8E2"/>
<path d="M62,78 L62,94 L74,94 L70,78Z" fill="#5E6A9C"/>
<path d="M88,46 Q112,52 116,60 Q112,68 88,74Z" fill="url(#{p}flame)" filter="url(#{p}soft)"/>
<path d="M88,52 Q104,56 107,60 Q104,64 88,68Z" fill="#FFFFFF" opacity=".7" filter="url(#{p}soft)"/>
<path d="M68,48 L88,36 L88,84 L68,72Z" fill="url(#{p}noz)" stroke="#8E99C9" stroke-width="2" stroke-linejoin="round"/>
<path d="M70,49 L87,39" stroke="#fff" stroke-width="1.6" opacity=".8" stroke-linecap="round"/>
<ellipse cx="88" cy="60" rx="5" ry="24" fill="#3A3F6E"/>
<ellipse cx="89" cy="60" rx="3.6" ry="20" fill="url(#{p}mouth)"/>
<rect x="18" y="42" width="54" height="36" fill="url(#{p}body)"/>
<rect x="30" y="42" width="5" height="36" fill="url(#{p}band)"/>
<rect x="56" y="42" width="5" height="36" fill="url(#{p}band)"/>
<ellipse cx="18" cy="60" rx="8" ry="18" fill="#9AA5D3"/>
<ellipse cx="17" cy="60" rx="7" ry="17" fill="url(#{p}cap)"/>
<ellipse cx="17" cy="60" rx="3.2" ry="7.5" fill="#8FD3FF"/>
<ellipse cx="16.3" cy="57.5" rx="1.3" ry="2.6" fill="#fff"/>
<rect x="22" y="46" width="46" height="3.4" rx="1.7" fill="#fff" opacity=".9"/>
<rect x="22" y="71" width="46" height="2" rx="1" fill="#FFB8E6" opacity=".45"/>
<circle cx="43" cy="62" r="4.2" fill="url(#{p}lamp)"/>
<circle cx="50" cy="62" r="4.2" fill="url(#{p}lampc)"/>
<circle cx="41.8" cy="60.7" r="1.2" fill="#fff"/><circle cx="48.8" cy="60.7" r="1.2" fill="#fff"/>
{star(22, 28, 4.5, .85, "#FFE3F4")}'''))

# ---------- 8 워프 엔진 (strong halo + sparkles) ----------
p = "a8_"
studs = ""
for ang in (-135, -45, 45, 135):
    a = math.radians(ang)
    x, y = 60 + 32 * math.cos(a), 46 + 32 * math.sin(a)
    studs += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="4" fill="url(#{p}stud)"/><circle cx="{x-1.2:.1f}" cy="{y-1.3:.1f}" r="1.2" fill="#fff"/>'
items.append(("08-warp-engine", "워프 엔진", 8, f'''<defs>{defs_common(p)}
<radialGradient id="{p}halo" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#B9A4FF" stop-opacity=".85"/><stop offset=".35" stop-color="#8A6CFF" stop-opacity=".5"/><stop offset=".7" stop-color="#8FD3FF" stop-opacity=".15"/><stop offset="1" stop-color="#8FD3FF" stop-opacity="0"/></radialGradient>
<radialGradient id="{p}core" cx=".38" cy=".35" r=".7"><stop offset="0" stop-color="#FFFFFF"/><stop offset=".25" stop-color="#C9F6FF"/><stop offset=".5" stop-color="#8FD3FF"/><stop offset=".82" stop-color="#8A6CFF"/><stop offset="1" stop-color="#4B3AA8"/></radialGradient>
<linearGradient id="{p}ring" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFF0C8"/><stop offset=".45" stop-color="#F0B45C"/><stop offset="1" stop-color="#A9672A"/></linearGradient>
<linearGradient id="{p}orbit" x1="0" x2="1"><stop offset="0" stop-color="#8FD3FF"/><stop offset=".5" stop-color="#FFFFFF"/><stop offset="1" stop-color="#FF9AD5"/></linearGradient>
<radialGradient id="{p}stud" cx=".35" cy=".3" r=".8"><stop offset="0" stop-color="#FFFFFF"/><stop offset=".4" stop-color="#8FD3FF"/><stop offset="1" stop-color="#3F78C7"/></radialGradient>
<linearGradient id="{p}ped" x1="0" x2="1"><stop offset="0" stop-color="#8E99C9"/><stop offset=".3" stop-color="#F2F5FF"/><stop offset="1" stop-color="#5F6A9B"/></linearGradient>
<filter id="{p}glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>
</defs>
<circle cx="60" cy="52" r="52" fill="url(#{p}halo)"/>
{shadow(p, 100)}
<!-- pedestal -->
<rect x="40" y="84" width="40" height="8" fill="url(#{p}ped)"/>
<ellipse cx="60" cy="92" rx="20" ry="5" fill="url(#{p}ped)"/>
<ellipse cx="60" cy="84" rx="20" ry="5" fill="#DDE3FB"/>
<ellipse cx="60" cy="84" rx="12" ry="2.8" fill="#8A6CFF" opacity=".6" filter="url(#{p}soft)"/>
<!-- back half of orbit ring -->
<g transform="rotate(-16 60 46)"><path d="M6,46 A54,15 0 0 1 114,46" stroke="url(#{p}orbit)" stroke-width="2.6" fill="none" opacity=".45"/></g>
<!-- core -->
<circle cx="60" cy="46" r="26" fill="#8FD3FF" opacity=".55" filter="url(#{p}glow)"/>
<circle cx="60" cy="46" r="21" fill="url(#{p}core)"/>
<path d="M47,46 A13,13 0 0 1 60,33" stroke="#fff" stroke-width="2.4" fill="none" stroke-linecap="round" opacity=".85"/>
<path d="M73,46 A13,13 0 0 1 60,59" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round" opacity=".5"/>
<ellipse cx="52.5" cy="38" rx="5" ry="3.2" fill="#fff" opacity=".9" transform="rotate(-35 52.5 38)"/>
<!-- torus -->
<circle cx="61" cy="48" r="32" stroke="#7A4A1C" stroke-width="13" fill="none" opacity=".55"/>
<circle cx="60" cy="46" r="32" stroke="url(#{p}ring)" stroke-width="13" fill="none"/>
<path d="M60,46 m-36.5,0 a36.5,36.5 0 0 1 9,-24" stroke="#fff" stroke-width="2.6" fill="none" stroke-linecap="round" opacity=".9" transform="rotate(10 60 46)"/>
<path d="M30,36 A33,33 0 0 1 49,15" stroke="#FFF6DD" stroke-width="4" fill="none" stroke-linecap="round" opacity=".55"/>
<path d="M60,46 m26,0 a26,26 0 0 1 -26,26" stroke="#8FD3FF" stroke-width="2" fill="none" opacity=".7"/>
<path d="M60,46 m-26,0 a26,26 0 0 1 26,-26" stroke="#9A5E22" stroke-width="2" fill="none" opacity=".55"/>
{studs}
<!-- front half of orbit ring -->
<g transform="rotate(-16 60 46)"><path d="M6,46 A54,15 0 0 0 114,46" stroke="url(#{p}orbit)" stroke-width="3" fill="none" stroke-linecap="round"/>
<circle cx="99" cy="55" r="3" fill="#fff"/></g>
{star(100, 14, 7)}{star(16, 80, 5, .9)}{star(104, 80, 3.5, .8)}{star(20, 14, 3, .7)}'''))

def svg(body, standalone):
    ns = ' xmlns="http://www.w3.org/2000/svg"' if standalone else ''
    size = ' width="240" height="240"' if standalone else ''
    return f'<svg{ns} viewBox="0 0 120 120"{size}>\n{body}\n</svg>'

for fn, name, lv, body in items:
    with open(os.path.join(OUT, "svg", fn + ".svg"), "w") as f:
        f.write(svg(body, True) + "\n")

tiles = "\n".join(
    f'<div class="tile"><span class="lv">{lv}</span>{svg(body, False)}<div class="nm">{name}</div></div>'
    for fn, name, lv, body in items)

html = f'''<!DOCTYPE html>
<html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Merge Orbit 채굴기 입체 시안</title>
<style>
body{{margin:0;padding:16px;background:#0D1026;color:#E8EBFF;font-family:system-ui,-apple-system,sans-serif}}
h3{{font-size:15px;margin:4px 0 6px}}
.muted{{color:#9AA2D6;font-size:13px;margin:0 0 12px;line-height:1.6}}
.board{{background:radial-gradient(120% 90% at 30% 0%,#1B2048 0%,#141833 60%);border-radius:18px;padding:16px;display:grid;grid-template-columns:repeat(4,1fr);gap:12px;max-width:760px}}
.tile{{background:linear-gradient(160deg,#2A3260,#232A52 45%,#1C2246);border-radius:16px;padding:6px 6px 10px;text-align:center;position:relative;
box-shadow:inset 0 1px 0 rgba(255,255,255,.08),inset 0 -3px 6px rgba(0,0,0,.25)}}
.tile svg{{width:100%;height:auto;display:block}}
.lv{{position:absolute;top:6px;left:8px;font-size:11px;font-weight:700;color:#CFD6FF;background:rgba(255,255,255,.1);border-radius:8px;padding:1px 6px}}
.nm{{font-size:12px;margin-top:-2px}}
ul{{font-size:13px;line-height:1.7;color:#C9CFF5;padding-left:18px;max-width:760px}}
@media (max-width:520px){{.board{{grid-template-columns:repeat(2,1fr)}}}}
</style></head><body>
<h3>소행성 채굴기 체인 · 입체 시안 v2</h3>
<p class="muted">광원은 왼쪽 위 하나로 통일. 윗면 밝게, 옆면 어둡게, 두께와 하이라이트, 모든 아이템 아래 같은 접지 그림자.</p>
<div class="board">
{tiles}
</div>
<ul>
<li>1~3 무광: 로우폴리 면 분할(윗면/왼면/앞면/오른면 4단 명암), 부드러운 하이라이트만</li>
<li>4~5 금속 광택: 원통·육각 기둥 그라데이션, 선명한 흰 반사띠, 작은 반짝 하나</li>
<li>6~7 은은한 후광: 등각 상자·원통 엔진, 시안/핑크 후광</li>
<li>8 강한 후광 + 반짝이: 금빛 링 + 플라즈마 코어, 앞뒤로 도는 궤도 링, 반짝이 4개</li>
<li>외곽선 없음. 모서리는 같은 색 스트로크로 둥글게 처리</li>
</ul>
</body></html>
'''
with open(os.path.join(OUT, "merge-orbit-art-miner-02-3d.html"), "w") as f:
    f.write(html)
print("ok")
