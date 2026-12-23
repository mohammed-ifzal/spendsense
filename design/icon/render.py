"""Draws the app icon: a coin cut on the slant, the halves slid apart, so it also reads as an S.
  python design/icon/render.py     writes icon.svg, every PNG next to this file, and the web icons
Units are Android's 108dp adaptive canvas; launchers show the middle 72dp, the middle 66dp circle is always safe.
Needs Pillow and Chrome (or CHROME=path), which turns the SVG into pixels."""
import os, subprocess, tempfile
from pathlib import Path
from PIL import Image, ImageDraw
D = Path(__file__).resolve().parent
CHROME = os.environ.get('CHROME', r'C:\Program Files\Google\Chrome\Application\chrome.exe')
R, SLIDE, GAP, TILT = 20.5, 7.8, 3.2, 14              # coin radius, slide along the cut, cut width, slant

def grad(name, a, b, flat=False):
    end = 'x2="1" y2="1"' if flat else 'x2="0" y2="1"'
    return f'<linearGradient id="{name}" {end}><stop stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>'

DEFS = ('<defs>' + grad('r0', '#FBD0D9', '#D98A9D') + grad('r1', '#F2B0BF', '#B9697E') +
        grad('f0', '#F3B2C0', '#E497A9', True) + grad('f1', '#E89FB0', '#CB7E92', True) +
        '<radialGradient id="bg" gradientUnits="userSpaceOnUse" cx="54" cy="31" r="61"><stop stop-color="#3A2230"/>'
        '<stop offset=".55" stop-color="#1A0F16"/><stop offset="1" stop-color="#0A0608"/></radialGradient></defs>')
BACK = '<rect width="108" height="108" fill="url(#bg)"/>'

def coin(mono=False):
    out = ''
    for n, side in enumerate((-1, 1)):
        half = lambda r: f'M0 {-r}A{r} {r} 0 0 {n} 0 {r}Z'
        body = (f'<path fill="#fff" fill-rule="evenodd" d="{half(R)}{half(R - 3.4)}{half(R - 5.6)}"/>' if mono else
                f'<path d="{half(R)}" fill="url(#r{n})"/><path d="{half(R - 3.6)}" fill="url(#f{n})"/>'
                f'<path d="M0 {.35 - R}A{R - .35} {R - .35} 0 0 {n} 0 {R - .35}" fill="none" stroke="#FFE9ED" stroke-opacity=".55" stroke-width=".7"/>')
        out += f'<g transform="translate(54 54) rotate({TILT}) translate({side * GAP / 2} {side * SLIDE})">{body}</g>'
    return out

def svg(body, view=108, px=None):
    """`view` = how many dp of the middle the picture spans."""
    size = f' width="{px}" height="{px}"' if px else ''
    return f'<svg xmlns="http://www.w3.org/2000/svg"{size} viewBox="{54 - view / 2:g} {54 - view / 2:g} {view} {view}">{DEFS}{body}</svg>'

def draw(body, view=108, px=1152):
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as t:
        page, shot = Path(t, 'i.html'), Path(t, 'i.png')
        page.write_text('<!doctype html><style>*{margin:0}svg{display:block}</style>' + svg(body, view, px), 'utf-8')
        subprocess.run([CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1',
                        f'--user-data-dir={t}/profile', '--default-background-color=00000000', f'--window-size={px},{px}',
                        f'--screenshot={shot}', page.as_uri()], check=True, capture_output=True)
        return Image.open(shot).convert('RGBA')

def small(im, px): return im.resize((px, px), Image.LANCZOS)

if __name__ == '__main__':
    icon = draw(BACK + coin(), 72)
    small(icon, 1024).convert('RGB').save(D / 'icon-1024.png')
    mark = draw(coin())
    small(mark, 1024).save(D / 'foreground.png')
    small(draw(coin(mono=True)), 1024).save(D / 'monochrome.png')
    small(draw(BACK), 1024).convert('RGB').save(D / 'background.png')
    mark.save(D / 'splash-android12.png')                 # 1152 canvas, mark inside the 768 circle
    small(draw(coin(), 72), 768).save(D / 'splash.png')
    rounded = Image.new('L', (1152, 1152), 0); ImageDraw.Draw(rounded).ellipse([0, 0, 1151, 1151], fill=255)
    disc = icon.copy(); disc.putalpha(rounded)            # as a round launcher shows it
    for px in (48, 192): small(disc, px).save(D / f'preview-{px}.png')
    web = D.parents[1] / 'web'                            # favicon and the installable web app
    small(disc, 192).save(web / 'favicon.png')
    wide = draw(BACK + coin(), 90)
    for px in (192, 512):
        small(icon, px).convert('RGB').save(web / 'icons' / f'Icon-{px}.png')
        small(wide, px).convert('RGB').save(web / 'icons' / f'Icon-maskable-{px}.png')
    (D / 'icon.svg').write_text(svg(BACK + coin(), 72) + '\n', 'utf-8')
