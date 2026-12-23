"""Draws the app icon: a coin cut in two, the halves slid apart, so it also reads as an S.
  python design/icon/render.py     writes the PNGs and icon.svg next to this file
Units are Android's 108dp adaptive canvas; launchers show the middle 72dp, the middle 66dp circle is always safe."""
from pathlib import Path
from PIL import Image, ImageDraw
D = Path(__file__).resolve().parent
R, STEP, GAP = 20, 7.5, 3.75                     # half-coin radius, slide up/down, cut width
ACCENT, TOP, BASE = '#F0A8B8', '#21141C', '#0A0608'  # DESIGN_SPEC: accent, top, base

def mark(px, view=108, colour=ACCENT):
    """The mark alone on transparent; `view` = how many dp the picture spans."""
    s, k = px * 4, px * 4 / view
    a = Image.new('L', (s, s), 0); d = ImageDraw.Draw(a)
    for side, dy, start in ((-1, -STEP, 90), (1, STEP, 270)):
        x, y = view / 2 + side * GAP / 2, view / 2 + dy
        d.pieslice([(x - R) * k, (y - R) * k, (x + R) * k, (y + R) * k], start, start + 180, fill=255)
    im = Image.new('RGBA', (px, px), colour); im.putalpha(a.resize((px, px), Image.LANCZOS)); return im

def background(px, view=108):
    """top to base, the same gradient as the screens, spanning the visible 72dp."""
    c = lambda h: [int(h[i:i + 2], 16) for i in (1, 3, 5)]
    a, b = c(TOP), c(BASE); im = Image.new('RGBA', (1, px))
    for y in range(px):
        t = min(1, max(0, ((y + .5) / px * view - (view - 72) / 2) / 72))
        im.putpixel((0, y), tuple(round(p + (q - p) * t) for p, q in zip(a, b)) + (255,))
    return im.resize((px, px))

def icon(px): return Image.alpha_composite(background(px, 72), mark(px, 72))

if __name__ == '__main__':
    icon(1024).convert('RGB').save(D / 'icon-1024.png')
    mark(1024).save(D / 'foreground.png')
    mark(1024, colour='#FFFFFF').save(D / 'monochrome.png')
    background(1024).convert('RGB').save(D / 'background.png')
    mark(1152, 108).save(D / 'splash-android12.png')      # 1152 canvas, mark inside the 768 circle
    mark(768, 72).save(D / 'splash.png')
    for px in (48, 192):                                  # as a round launcher shows it
        m = Image.new('L', (px * 4, px * 4), 0); ImageDraw.Draw(m).ellipse([0, 0, px * 4 - 1, px * 4 - 1], fill=255)
        im = icon(px); im.putalpha(m.resize((px, px), Image.LANCZOS)); im.save(D / f'preview-{px}.png')
    web = D.parents[1] / 'web'                            # favicon and the installable web app
    icon(192).save(web / 'favicon.png')
    for px in (192, 512):
        icon(px).convert('RGB').save(web / 'icons' / f'Icon-{px}.png')
        Image.alpha_composite(background(px, 90), mark(px, 90)).convert('RGB').save(web / 'icons' / f'Icon-maskable-{px}.png')
    l, r, u, v = 36 - GAP / 2, 36 + GAP / 2, 36 - STEP, 36 + STEP
    (D / 'icon.svg').write_text(f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 72 72">
<defs><linearGradient id="g" x2="0" y2="1"><stop stop-color="{TOP}"/><stop offset="1" stop-color="{BASE}"/></linearGradient></defs>
<rect width="72" height="72" fill="url(#g)"/>
<path fill="{ACCENT}" d="M{l} {u-R}A{R} {R} 0 0 0 {l} {u+R}ZM{r} {v-R}A{R} {R} 0 0 1 {r} {v+R}Z"/>
</svg>
''', 'utf-8')
