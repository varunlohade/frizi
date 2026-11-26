"""Render round-4 boards. python3 build.py [test] [sheet] [hero] [compare]"""
import base64, os, subprocess, sys
from yeti import character, glyph, VARIANTS, FONT, INK, f

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, 'r4')
os.makedirs(OUT, exist_ok=True)

def wrap(body, W, H, bg='#FFFFFF'):
    return ('<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="%d" height="%d" viewBox="0 0 %d %d">'
            '<rect width="%d" height="%d" fill="%s"/>%s</svg>') % (W, H, W, H, W, H, bg, body)

def render(svg, name, dest=None):
    p = os.path.join(OUT, name + '.svg')
    open(p, 'w').write(svg)
    png = dest or os.path.join(OUT, name + '.png')
    subprocess.run(['rsvg-convert', p, '-o', png], check=True)
    return png

def txt(x, y, s, size, col=INK, anchor='start', w=800):
    return '<text x="%s" y="%s" font-family="%s" font-weight="%d" font-size="%s" fill="%s" text-anchor="%s">%s</text>' % (
        f(x), f(y), FONT, w, size, col, anchor, s)

MOODS = ['idle', 'think', 'cheer', 'sulk']
MLAB = {'idle': 'Idle', 'think': 'Think', 'cheer': 'Cheer', 'sulk': 'Sulk'}

def test():
    g = ''.join('<g transform="translate(%d 0)">%s</g>' % (600 * j, character('A', m, uid='t%d' % j)) for j, m in enumerate(MOODS))
    return render(wrap(g, 2400, 600), 'test')

def sheet():
    W, H = 2400, 1600
    g = [txt(80, 118, 'Tilde the yeti', 72), txt(2320, 118, 'Three colours, four moods', 34, '#8A8898', 'end', 600)]
    x0, cw = 360, 510
    for j, m in enumerate(MOODS):
        g.append(txt(x0 + cw * j + cw / 2, 206, MLAB[m], 36, '#5E5B6B', 'middle', 700))
    rh = 450
    for i, v in enumerate('ABC'):
        y = 236 + rh * i
        V = VARIANTS[v]
        g.append(txt(80, y + 250, v, 150, V['rim']))
        g.append(txt(84, y + 304, V['name'], 34, '#5E5B6B', 'start', 700))
        for j, m in enumerate(MOODS):
            sc = 0.74
            cx = x0 + cw * j + cw / 2
            g.append('<g transform="translate(%s %s) scale(%s)">%s</g>' % (
                f(cx - 300 * sc), f(y + rh - 8 - 566 * sc), sc, character(v, m, uid='%s%s' % (v, m))))
        if i < 2:
            g.append('<rect x="80" y="%s" width="2240" height="2" fill="#F1F0F5"/>' % f(y + rh))
    return render(wrap(''.join(g), W, H), 'sheet', os.path.join(HERE, 'sheet.png'))

def hero(v='A'):
    W = H = 1200
    V = VARIANTS[v]
    g = ['<g transform="translate(150 -10) scale(1.5)">%s</g>' % character(v, 'cheer', uid='h')]
    y0 = 910
    g.append('<rect x="80" y="%s" width="1040" height="2" fill="#EEEDF3"/>' % (y0 - 22))
    # app icon: head close-up, like a crop of the full character
    ic = '<g transform="translate(100 %s)"><clipPath id="icc"><rect width="230" height="230" rx="54"/></clipPath>' % (y0 + 6)
    ic += '<g clip-path="url(#icc)"><rect width="230" height="230" fill="%s"/>' % V['deep']
    ic += '<g transform="translate(-6 28) scale(2.42)">%s</g></g></g>' % glyph(v, 'ic')
    g.append(ic)
    g.append(txt(215, y0 + 272, 'App icon', 26, '#8A8898', 'middle', 600))
    # sizes
    for k, (sz, x) in enumerate(((48, 470), (32, 600), (24, 710))):
        simple = sz == 24
        g.append('<g transform="translate(%s %s) scale(%s)">%s</g>' % (f(x - sz / 2), f(y0 + 120 - sz / 2), sz / 100, glyph(v, 'c%d' % k, simple)))
        g.append(txt(x, y0 + 272, '%d px' % sz, 26, '#8A8898', 'middle', 600))
    # zoomed 24px glyph on a pixel grid tile
    g.append('<g transform="translate(860 %s)"><rect width="230" height="230" rx="40" fill="#F3F4F8"/>' % (y0 + 6))
    g.append('<g transform="translate(20 26) scale(1.9)">%s</g></g>' % glyph(v, 'z', True))
    g.append(txt(975, y0 + 272, '24 px glyph, zoomed', 26, '#8A8898', 'middle', 600))
    return render(wrap(''.join(g), W, 1200), 'hero', os.path.join(HERE, 'hero.png'))

def compare(v='A'):
    crop = os.path.join(HERE, 'r4', 'yazio1-crop.png')
    b64 = base64.b64encode(open(crop, 'rb').read()).decode()
    W, H = 2300, 1060
    k = 0.972                       # crop drawn at 680x836
    ground = 150 + 760 * k          # Yazio feet line
    fur_h = (760 - 100) * k         # Yazio fur top to feet
    sc = fur_h / (558 - 142)        # ours: fur top 142 to feet 558
    g = [txt(80, 104, 'Yazio', 44, '#8A8898', 'start', 700),
         txt(800, 104, 'Tilde, idle', 44, INK, 'start', 700),
         txt(1500, 104, 'Tilde, cheer', 44, INK, 'start', 700)]
    g.append('<image x="40" y="150" width="680" height="836" xlink:href="data:image/png;base64,%s"/>' % b64)
    for x0, m in ((760, 'idle'), (1460, 'cheer')):
        g.append('<g transform="translate(%s %s) scale(%s)">%s</g>' % (
            f(x0 + 340 - 300 * sc), f(ground - 558 * sc), f(sc), character(v, m, uid='cmp' + m, bubble_on=(m == 'cheer'))))
    g.append('<rect x="740" y="150" width="2" height="800" fill="#EEEDF3"/>')
    g.append(txt(800, 1020, 'Same build, glow, mask and grin. Ours: cobalt, tilde curl, round ears, three scallops, ñ card.', 30, '#5E5B6B', 'start', 600))
    return render(wrap(''.join(g), W, H), 'compare', os.path.join(HERE, 'compare.png'))

CW, CH, FIG_H = 680, 836, 470

if __name__ == '__main__':
    for a in sys.argv[1:] or ['test']:
        print(globals()[a]())
