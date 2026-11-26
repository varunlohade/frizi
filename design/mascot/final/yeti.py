"""Tilde the yeti, round 4. Parametric flat SVG character, built close to the
Yazio yeti language: pear body, two-hue inner glow, hanging fur tufts, short
thick legs, chunky arms, a big white face mask with a scalloped fringe.

character(variant, mood, uid) returns an SVG <g> in a 600x600 box.
Ground line y=560, centre x=300. Every mood is a set of numbers.
"""
import math

FONT = "Arial Rounded MT Bold"

def hx(c):
    c = c.lstrip('#'); return tuple(int(c[i:i+2], 16) for i in (0, 2, 4))

def mix(a, b, t):
    a, b = hx(a), hx(b)
    return '#%02X%02X%02X' % tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))

def f(v): return ('%.1f' % v).rstrip('0').rstrip('.')

# rim = fur edge, glow = inner light, hem = warm third note at the hem,
# tilde tip and claws, limb = arms and legs, deep = props and icon ground
VARIANTS = {
    'A': dict(name='Cobalt', rim='#2B57EE', glow='#4ED8FF', hem='#ABA4FF', limb='#2F5FF2', deep='#1C2F9C'),
    'B': dict(name='Violet', rim='#7438EC', glow='#E07CFF', hem='#FF8FD6', limb='#7A40F0', deep='#3F1D96'),
    'C': dict(name='Tangerine', rim='#FF6414', glow='#FFC93A', hem='#FFE36A', limb='#FF6C1E', deep='#B23C06'),
}
INK = '#141218'
TONGUE = '#FF86CF'
TOOTH = '#F1F1F4'
CARD_INK = '#FFFFFF'

CX, GROUND = 300, 560

# ---------------------------------------------------------------- body
BODY = dict(cy=312, rx=174, ry=170)

def base_pt(th, cy, rx, ry):
    """Pear contour. th in degrees, 0 = top, clockwise."""
    t = math.radians(th)
    s, c = math.sin(t), math.cos(t)
    w = 0.80 + 0.20 * ((1 - c) / 2) ** 0.6           # narrow crown, full belly
    sx = math.copysign(abs(s) ** 0.82, s)            # fuller flanks
    y = cy - ry * c * (0.93 if c < 0 else 1.0)       # slightly flat hem
    return (CX + rx * w * sx, y)

def normal(th, cy, rx, ry):
    a = base_pt(th - 1, cy, rx, ry); b = base_pt(th + 1, cy, rx, ry)
    dx, dy = b[0] - a[0], b[1] - a[1]
    l = math.hypot(dx, dy); return (dy / l, -dx / l)

# right-side tufts: (centre angle, span, length, gravity)
TUFTS = [(40, 16, 7, 0.5), (62, 17, 14, 0.7), (82, 19, 28, 0.95), (104, 19, 32, 1.1),
         (126, 18, 28, 1.3), (148, 16, 20, 2.2), (168, 13, 15, 3.0)]

def body_path(cy, rx, ry, tuft=1.0, tufts=TUFTS):
    segs = []                      # (p0, ctrl, p1)
    def contour(a0, a1):
        n = max(2, int(abs(a1 - a0) / 3))
        for i in range(n):
            p = base_pt(a0 + (a1 - a0) * i / n, cy, rx, ry)
            q = base_pt(a0 + (a1 - a0) * (i + 1) / n, cy, rx, ry)
            segs.append((p, ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2), q))
    th = 0
    for (c, span, L, g) in tufts:
        a0, a1 = c - span * 0.55, c + span * 0.45
        contour(th, a0)
        A = base_pt(a0, cy, rx, ry); B = base_pt(a1, cy, rx, ry)
        nx, ny = normal(c, cy, rx, ry)
        dx, dy = nx, ny + g
        l = math.hypot(dx, dy); dx, dy = dx / l, dy / l
        L *= tuft
        T = (A[0] + (B[0] - A[0]) * 0.9 + dx * L, A[1] + (B[1] - A[1]) * 0.9 + dy * L)
        c1 = ((A[0] + T[0]) / 2 + nx * L * 0.45, (A[1] + T[1]) / 2 + ny * L * 0.45)
        c2 = ((T[0] + B[0]) / 2 - nx * L * 0.1, (T[1] + B[1]) / 2 - ny * L * 0.1)
        segs.append((A, c1, T)); segs.append((T, c2, B))
        th = a1
    contour(th, 180)
    m = lambda p: (2 * CX - p[0], p[1])
    left = [(m(p1), m(c), m(p0)) for (p0, c, p1) in reversed(segs)]
    allseg = segs + left
    d = ['M%s %s' % (f(allseg[0][0][0]), f(allseg[0][0][1]))]
    for p0, c, p1 in allseg:
        d.append('Q%s %s %s %s' % (f(c[0]), f(c[1]), f(p1[0]), f(p1[1])))
    return ''.join(d) + 'Z'

def width_at(y, cy, rx, ry):
    best = 0
    for th in range(0, 181, 2):
        x, yy = base_pt(th, cy, rx, ry)
        if abs(yy - y) < 6: best = max(best, x - CX)
    return best

def fur_strokes(cy, rx, ry, fx, fy, V):
    out = []
    dark = mix(V['rim'], '#000000', 0.18)
    row = 0
    y = fy + 108
    while y < cy + ry * 0.88:
        w = width_at(y, cy, rx, ry) * 0.84
        off = 17 * (row % 2)
        x = CX - w + off + ((row * 7) % 11)
        while x < CX + w:
            u = (x - CX) / max(w, 1)
            jx = math.sin(x * 12.9 + y * 7.1) * 5
            jy = math.cos(x * 4.3 + y * 9.7) * 5
            ln = 15 + 7 * (0.5 + 0.5 * math.sin(x * 3.1 + y))
            ax, ay = x + jx, y + jy
            ang = u * 0.35
            bx, by = ax + math.sin(ang) * ln, ay + math.cos(ang) * ln
            out.append('<path d="M%s %sL%s %s"/>' % (f(ax), f(ay), f(bx), f(by)))
            x += 60
        y += 44; row += 1
    # flank strokes beside the mask
    for sgn in (-1, 1):
        for (dx, dy, ang) in ((128, 60, 0.25), (140, 100, 0.32), (110, 36, 0.18)):
            ax, ay = CX + sgn * dx, fy + dy - 20
            out.append('<path d="M%s %sL%s %s"/>' % (f(ax), f(ay), f(ax + sgn * math.sin(ang) * 18), f(ay + 18)))
    s = '<g stroke="%s" stroke-width="3.2" stroke-linecap="round" opacity=".3">%s</g>' % (dark, ''.join(out))
    # light strands on the crown
    lt = []
    for (dx, dy, a) in ((-62, 0, -0.5), (-24, -12, -0.15), (24, -12, 0.15), (62, 0, 0.5), (-96, 22, -0.75), (96, 22, 0.75)):
        ax, ay = CX + dx, cy - ry + 34 + dy
        lt.append('<path d="M%s %sL%s %s"/>' % (f(ax), f(ay), f(ax + math.sin(a) * 16), f(ay + math.cos(a) * 16)))
    s += '<g stroke="%s" stroke-width="3.6" stroke-linecap="round" opacity=".45">%s</g>' % (mix(V['glow'], '#FFFFFF', .3), ''.join(lt))
    return s

# ---------------------------------------------------------------- face
def mask_path(fx, fy, k=1.0):
    W, top, bot = 106 * k, 60 * k, 86 * k
    sideY = fy - 26 * k
    L, R = (fx - W, sideY), (fx + W, sideY)
    c1, c2 = (fx + 34 * k, fy - top), (fx - 34 * k, fy - top)
    return ('M%s %s' % (f(L[0]), f(L[1])) +
            'C%s %s %s %s %s %s' % (f(fx - W * 1.12), f(fy + 34 * k), f(fx - W * 0.74), f(fy + bot), f(fx), f(fy + bot)) +
            'C%s %s %s %s %s %s' % (f(fx + W * 0.74), f(fy + bot), f(fx + W * 1.12), f(fy + 34 * k), f(R[0]), f(R[1])) +
            # three hanging locks, two upward cusps
            'Q%s %s %s %s' % (f(fx + 74 * k), f(fy - 6 * k), f(c1[0]), f(c1[1])) +
            'Q%s %s %s %s' % (f(fx), f(fy - 18 * k), f(c2[0]), f(c2[1])) +
            'Q%s %s %s %s' % (f(fx - 74 * k), f(fy - 6 * k), f(L[0]), f(L[1])) + 'Z')

def eyes(fx, fy, kind, look=(0, 0)):
    lx, ly = look
    if kind == 'sad':
        s = ''
        for sgn in (-1, 1):
            ex, ey = fx + sgn * 44, fy + 4
            # drooping lid: flat cut that falls to the outside
            s += ('<path d="M%s %s Q%s %s %s %s Q%s %s %s %s Z" fill="%s"/>' %
                  (f(ex - 12), f(ey - (2 if sgn > 0 else -5)),
                   f(ex - 13), f(ey + 15), f(ex), f(ey + 14),
                   f(ex + 13), f(ey + 15), f(ex + 12), f(ey - (-5 if sgn > 0 else 2)), INK))
        return s
    return ''.join('<ellipse cx="%s" cy="%s" rx="11.5" ry="14.5" fill="%s"/>' % (f(fx + sgn * 44 + lx), f(fy - 6 + ly), INK)
                   for sgn in (-1, 1))

def mouth(fx, fy, kind, uid):
    if kind in ('grin', 'smile'):
        w, d = (42, 46) if kind == 'grin' else (34, 34)
        top = fy + 22
        p = ('M%s %s Q%s %s %s %s C%s %s %s %s %s %s C%s %s %s %s %s %sZ' %
             (f(fx - w), f(top), f(fx), f(top - 4), f(fx + w), f(top),
              f(fx + w), f(top + d * 0.62), f(fx + w * 0.55), f(top + d), f(fx), f(top + d),
              f(fx - w * 0.55), f(top + d), f(fx - w), f(top + d * 0.62), f(fx - w), f(top)))
        n = 4
        r = w / 5.2
        teeth = ''.join('<circle cx="%s" cy="%s" r="%s" fill="%s"/>' % (f(fx - w * 0.6 + i * (w * 1.2 / (n - 1))), f(top - 1), f(r), TOOTH)
                        for i in range(n))
        tongue = '<ellipse cx="%s" cy="%s" rx="%s" ry="%s" fill="%s"/>' % (f(fx), f(top + d + 2), f(w * 0.66), f(d * 0.38), TONGUE)
        return ('<clipPath id="m%s"><path d="%s"/></clipPath><path d="%s" fill="%s"/><g clip-path="url(#m%s)">%s%s</g>' %
                (uid, p, p, INK, uid, teeth, tongue))
    if kind == 'o':
        return '<ellipse cx="%s" cy="%s" rx="10" ry="12" fill="%s"/><ellipse cx="%s" cy="%s" rx="6" ry="4" fill="%s"/>' % (
            f(fx + 14), f(fy + 40), INK, f(fx + 14), f(fy + 48), TONGUE)
    if kind == 'frown':
        return '<path d="M%s %s Q%s %s %s %s" fill="none" stroke="%s" stroke-width="7" stroke-linecap="round"/>' % (
            f(fx - 20), f(fy + 46), f(fx), f(fy + 30), f(fx + 20), f(fy + 46), INK)
    return ''

# ---------------------------------------------------------------- parts
def legs(V, spread=0):
    s = ''
    for sgn in (-1, 1):
        xi, xo = CX + sgn * (10 + spread), CX + sgn * (88 + spread)
        o = lambda d: f(xo + sgn * d)
        i = lambda d: f(xi + sgn * d)
        d = ('M%s 420 L%s 420 L%s 518 C%s 518 %s 532 %s 545 Q%s 558 %s 558 L%s 558 Q%s 558 %s 548 Z' %
             (f(xi), f(xo), f(xo), o(18), o(26), o(24), o(22), o(4), i(10), f(xi), f(xi)))
        s += '<path d="%s" fill="%s"/>' % (d, V['limb'])
    return s

def claws(x, y, ang, V):
    s = ''
    for i, k in enumerate((-1, 0, 1)):
        a = math.radians(ang + k * 34)
        bx, by = x + math.sin(a) * 26, y - math.cos(a) * 26
        tx, ty = x + math.sin(a) * 52, y - math.cos(a) * 52
        px, py = math.cos(a) * 11, math.sin(a) * 11
        s += '<path d="M%s %s Q%s %s %s %s Q%s %s %s %s Z" fill="%s"/>' % (
            f(bx - px), f(by - py), f(bx - px * 0.4 + (tx - bx) * 0.6), f(by - py * 0.4 + (ty - by) * 0.6), f(tx), f(ty),
            f(bx + px * 0.2), f(by + py * 0.2), f(bx + px), f(by + py), V['hem'])
    return s

def arm(V, pts, hand=36, claw=None):
    """pts: shoulder, ctrl, hand centre. Chunky capsule arm with a mitten."""
    (ax, ay), (cx_, cy_), (hx_, hy_) = pts
    s = ''
    if claw is not None: s += claws(hx_, hy_, claw, V)
    s += '<path d="M%s %s Q%s %s %s %s" fill="none" stroke="%s" stroke-width="%s" stroke-linecap="round"/>' % (
        f(ax), f(ay), f(cx_), f(cy_), f(hx_), f(hy_), V['limb'], f(hand * 2 - 4))
    s += '<circle cx="%s" cy="%s" r="%s" fill="%s"/>' % (f(hx_), f(hy_), hand, V['limb'])
    return s

def tilde(V, uid, x, y, amp=1.0, rot=0, k=1.0):
    d = 'M-44 6 C-36 %s -12 %s 0 -10 C12 %s 36 %s 44 %s' % (f(-30 * amp), f(-34 * amp), f(14 * amp), f(10 * amp), f(-24 * amp))
    return ('<linearGradient id="t%s" x1="-44" y1="0" x2="44" y2="0" gradientUnits="userSpaceOnUse">'
            '<stop offset="0" stop-color="%s"/><stop offset=".55" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>'
            '<g transform="translate(%s %s) rotate(%s) scale(%s)"><path d="%s" fill="none" stroke="url(#t%s)" stroke-width="27" stroke-linecap="round"/></g>' %
            (uid, V['glow'], mix(V['glow'], V['hem'], .5), V['hem'], f(x), f(y), f(rot), f(k), d, uid))

def ears(V, cy, rx, ry, drop=0):
    s = ''
    for sgn in (-1, 1):
        th = 64
        x, y = base_pt(th, cy, rx, ry)
        x = CX + sgn * (x - CX + 6); y += 6 + drop
        s += '<circle cx="%s" cy="%s" r="30" fill="%s"/>' % (f(x), f(y), V['limb'])
        s += '<circle cx="%s" cy="%s" r="15" fill="%s"/>' % (f(x + sgn * 3), f(y + 2), V['hem'])
    return s

# ---------------------------------------------------------------- props
def flashcard(V, x, y, rot, s=1.0):
    return ('<g transform="translate(%s %s) rotate(%s) scale(%s)">'
            '<rect x="-62" y="-80" width="124" height="160" rx="18" fill="%s"/>'
            '<rect x="-62" y="-80" width="124" height="160" rx="18" fill="none" stroke="#000" stroke-opacity=".06" stroke-width="2"/>'
            '<path d="M30 -80 h14 a18 18 0 0 1 18 18 v14 Z" fill="%s"/>'
            '<text x="0" y="40" font-family="%s" font-weight="800" font-size="124" fill="%s" text-anchor="middle">ñ</text></g>') % (
        f(x), f(y), f(rot), f(s), V['deep'], V['hem'], FONT, CARD_INK)

def phone(V, x, y, rot):
    return ('<g transform="translate(%s %s) rotate(%s)">'
            '<rect x="-44" y="-78" width="88" height="156" rx="20" fill="%s"/>'
            '<rect x="-36" y="-68" width="72" height="136" rx="13" fill="#FFFFFF"/>'
            '<rect x="-26" y="-52" width="52" height="10" rx="5" fill="%s"/>'
            '<rect x="-26" y="-34" width="34" height="8" rx="4" fill="#E3E6EE"/>'
            '<rect x="-26" y="-6" width="52" height="24" rx="8" fill="#EEF0F5"/>'
            '<rect x="-26" y="24" width="52" height="24" rx="8" fill="%s"/>'
            '</g>') % (f(x), f(y), f(rot), V['deep'], V['hem'], V['rim'])

def bubble(x, y, text, w=170, h=104, tail='left'):
    tx = x - w / 2 + 34 if tail == 'left' else x + w / 2 - 34
    tdir = -1 if tail == 'left' else 1
    return ('<rect x="%s" y="%s" width="%s" height="%s" rx="34" fill="#E5E8EE"/>'
            '<path d="M%s %s Q%s %s %s %s Q%s %s %s %s Z" fill="#E5E8EE"/>'
            '<text x="%s" y="%s" font-family="%s" font-weight="800" font-size="62" fill="%s" text-anchor="middle">%s</text>') % (
        f(x - w / 2), f(y - h / 2), f(w), f(h),
        f(tx - 14 * tdir), f(y + h / 2 - 4), f(tx - 6 * tdir), f(y + h / 2 + 26), f(tx + 22 * tdir), f(y + h / 2 + 34),
        f(tx + 4 * tdir), f(y + h / 2 + 14), f(tx + 26 * tdir), f(y + h / 2 - 4),
        f(x), f(y + 21), FONT, INK, text)

def think_dots(x, y):
    return ''.join('<circle cx="%s" cy="%s" r="%s" fill="#E5E8EE"/>' % (f(x + i * 30), f(y - i * 26), r)
                   for i, r in enumerate((9, 14, 21)))

# ---------------------------------------------------------------- moods
MOODS = {
    'idle':  dict(sx=1.0, sy=1.0, face_dy=0, eyes='open', mouth='smile', look=(0, 0), amp=1.0, trot=0),
    'think': dict(sx=1.0, sy=1.0, face_dy=0, eyes='open', mouth='o', look=(6, -6), amp=0.8, trot=-8),
    'cheer': dict(sx=0.98, sy=1.03, face_dy=-4, eyes='open', mouth='grin', look=(0, 0), amp=1.25, trot=0),
    'sulk':  dict(sx=1.07, sy=0.9, face_dy=14, eyes='sad', mouth='frown', look=(0, 0), amp=0.35, trot=-26),
}

def character(v, mood, uid='x', bubble_on=True):
    V, M = VARIANTS[v], MOODS[mood]
    cy, rx, ry = BODY['cy'], BODY['rx'], BODY['ry']
    fx, fy = CX, 258 + M['face_dy']
    g = []
    g.append('<defs><radialGradient id="b%s" cx="%s" cy="%s" r="%s" gradientUnits="userSpaceOnUse">'
             '<stop offset="0" stop-color="%s"/><stop offset=".4" stop-color="%s"/><stop offset=".8" stop-color="%s"/><stop offset="1" stop-color="%s"/></radialGradient>'
             '<linearGradient id="h%s" x1="0" y1="%s" x2="0" y2="%s" gradientUnits="userSpaceOnUse">'
             '<stop offset="0" stop-color="%s" stop-opacity="0"/><stop offset="1" stop-color="%s" stop-opacity=".85"/></linearGradient></defs>' %
             (uid, CX, f(fy + 36), f(ry * 1.36), V['glow'], V['glow'], mix(V['glow'], V['rim'], .6), V['rim'],
              uid, f(cy + ry * 0.45), f(cy + ry * 1.12), V['hem'], V['hem']))
    # floor shadow (not squashed)
    g.append('<ellipse cx="300" cy="560" rx="%s" ry="13" fill="#E9EBF1"/>' % f(180 * M['sx']))
    body = []
    # back arms
    if mood == 'cheer':
        body.append(arm(V, ((206, 330), (146, 280), (136, 150)), claw=-18))
        body.append(arm(V, ((394, 330), (454, 280), (464, 150)), claw=18))
    if mood == 'sulk':
        body.append(arm(V, ((200, 330), (156, 400), (160, 470)), hand=32))
        body.append(arm(V, ((400, 330), (444, 400), (440, 470)), hand=32))
    body.append(legs(V))
    body.append(ears(V, cy, rx, ry, drop=10 if mood == 'sulk' else 0))
    bp = body_path(cy, rx, ry)
    body.append('<path d="%s" fill="url(#b%s)"/><path d="%s" fill="url(#h%s)"/>' % (bp, uid, bp, uid))
    body.append(fur_strokes(cy, rx, ry, fx, fy, V))
    body.append(tilde(V, uid, CX + (6 if mood == 'sulk' else 0), cy - ry - 4 + (10 if mood == 'sulk' else 0), M['amp'], M['trot']))
    body.append('<path d="%s" fill="#FFFFFF"/>' % mask_path(fx, fy))
    body.append(eyes(fx, fy, M['eyes'], M['look']))
    body.append(mouth(fx, fy, M['mouth'], uid))
    # front arms and props
    if mood == 'idle':
        body.append(arm(V, ((432, 322), (470, 400), (420, 430)), hand=34))
        body.append(flashcard(V, 478, 380, 9))
        body.append('<circle cx="424" cy="404" r="19" fill="%s"/>' % V['limb'])
    if mood == 'think':
        body.append(arm(V, ((168, 322), (130, 400), (178, 430)), hand=34))
        body.append(phone(V, 130, 372, -9))
        body.append('<circle cx="170" cy="398" r="18" fill="%s"/>' % V['limb'])
    g.append('<g transform="translate(300 560) scale(%s %s) translate(-300 -560)">%s</g>' % (M['sx'], M['sy'], ''.join(body)))
    if bubble_on and mood == 'cheer':
        g.append(bubble(566, 226, '¡sí!', w=150, h=94))
    if bubble_on and mood == 'think':
        g.append(think_dots(420, 120))
    return '<g>%s</g>' % ''.join(g)

def glyph(v, uid, simple=False):
    """Head chip in a 100x100 box. simple=True is the 24 px version."""
    V = VARIANTS[v]
    k = 0.30
    s = ('<defs><radialGradient id="g%s" cx="300" cy="320" r="220" gradientUnits="userSpaceOnUse">'
         '<stop offset="0" stop-color="%s"/><stop offset=".35" stop-color="%s"/><stop offset="1" stop-color="%s"/></radialGradient></defs>') % (
        uid, V['glow'], V['glow'], V['rim'])
    few = [(40, 18, 12, 0.6), (80, 22, 20, 1.0), (118, 20, 18, 1.5), (156, 18, 12, 2.6)]
    bp = body_path(312, 166, 170, tufts=few if simple else TUFTS)
    s += '<g transform="translate(50 54) scale(%s) translate(-300 -300)">' % k
    if not simple:
        s += ears(V, 312, 166, 170)
    s += '<path d="%s" fill="%s"/>' % (bp, V['rim'] if simple else 'url(#g%s)' % uid)
    s += '<g transform="translate(0 0)">%s</g>' % tilde(V, uid, CX, 150 if simple else 142, 1.2 if simple else 1.0, 0, 1.2 if simple else 1.0)
    s += '<path d="%s" fill="#FFFFFF"/>' % mask_path(CX, 286, 1.18)
    if simple:
        s += ''.join('<ellipse cx="%s" cy="282" rx="17" ry="20" fill="%s"/>' % (CX + sg * 56, INK) for sg in (-1, 1))
        s += '<path d="M248 316 Q300 312 352 316 C352 360 326 372 300 372 C274 372 248 360 248 316Z" fill="%s"/>' % INK
    else:
        s += eyes(CX, 286, 'open') + mouth(CX, 286, 'grin', uid + 'm')
    s += '</g>'
    return s
