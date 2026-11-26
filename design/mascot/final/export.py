"""Export Tilde (cobalt) for the app: python3 export.py <path to Assets.xcassets>
Four moods (floor shadow and ¡sí! bubble left out; SwiftUI draws the shadow) and the 24 pt chip glyph, as @2x/@3x PNG.
Vector PDF was tried first: iOS drew the fur's hem gradient (stop-opacity) as a solid lavender fill, so PNG it is."""
import json, os, re, subprocess, sys
from yeti import character, glyph

VIEW = (45, 50, 520, 520)   # x, y, w, h around every mood, props and think dots included
PT = 100                    # PDF page size in points

def svg(body, view, pt):
    x, y, w, h = view
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="%s %s %s %s">%s</svg>'
            % (pt, pt, x, y, w, h, body))

def imageset(cat, name, src_svg):
    d = os.path.join(cat, name + '.imageset')
    if os.path.isdir(d):
        for old in os.listdir(d): os.remove(os.path.join(d, old))
    os.makedirs(d, exist_ok=True)
    src = os.path.join(d, name + '.svg')
    open(src, 'w').write(src_svg)
    images = []
    for k in (2, 3):
        fn = '%s@%dx.png' % (name, k)
        subprocess.run(['rsvg-convert', '-z', str(k), src, '-o', os.path.join(d, fn)], check=True)
        images.append({'idiom': 'universal', 'scale': '%dx' % k, 'filename': fn})
    os.remove(src)
    json.dump({'images': [{'idiom': 'universal', 'scale': '1x'}] + images, 'info': {'author': 'xcode', 'version': 1}},
              open(os.path.join(d, 'Contents.json'), 'w'), indent=2)

if __name__ == '__main__':
    cat = sys.argv[1]
    os.makedirs(cat, exist_ok=True)
    if not os.path.exists(os.path.join(cat, 'Contents.json')):
        json.dump({'info': {'author': 'xcode', 'version': 1}}, open(os.path.join(cat, 'Contents.json'), 'w'), indent=2)
    for mood in ('idle', 'think', 'cheer', 'sulk'):
        body = character('A', mood, uid=mood, bubble_on=(mood == 'think'))
        body = re.sub(r'<ellipse cx="300" cy="560"[^>]*/>', '', body, count=1)
        imageset(cat, 'tilde.' + mood, svg(body, VIEW, PT))
    imageset(cat, 'tilde.glyph', svg(glyph('A', 'g24', True), (-6, -12, 112, 112), 24))
    print('ok')
