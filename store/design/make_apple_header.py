"""Builds the App Store header and search results images (5244x2950) in English and Arabic.

Run from the repo root: python store/design/make_apple_header.py
Needs Chrome, Pillow and an internet connection (Alexandria font from Google Fonts).

The App Store crops hard. In the 2622x1475 space used below, an iPhone shows about
x 610-2010, y 200-930 of the header and x 765-1860, y 205-935 of the search image.
Everything that matters stays inside those windows; check with Preview in App Store Connect.
"""
import os, subprocess, tempfile
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, '..', 'app-store')
W, H = 2622, 1475  # drawn at 2x
TMP = tempfile.mkdtemp(prefix='reco-header-').replace('\\', '/')
TEXT = {'en': ('ltr', 'Your videos, your touch'), 'ar': ('rtl', 'فيديوهاتك، بلمستك أنت')}

def page(job):
    lang, kind = job
    direction, headline = TEXT[lang]
    # The timeline is the real app screen; the search image shows it larger, without a headline.
    Image.open(f'{HERE}/captures/{lang}-editor.png').convert('RGB').crop((0, 1330, 1080, 1870)).save(f'{TMP}/{lang}-{kind}.png')
    width, top = (880, 420) if kind == 'header' else (1000, 296)
    title = f'<h1>{headline}</h1>' if kind == 'header' else ''
    turn = 3 if lang == 'ar' else -3
    html = f'''<!doctype html><html lang="{lang}"><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Alexandria:wght@800&display=block" rel="stylesheet">
<style>*{{margin:0;box-sizing:border-box}}body{{width:{W}px;height:{H}px;overflow:hidden;position:relative;font-family:Alexandria;color:#fff;
background:linear-gradient(#1c1240 8%,#35205f 22%,#8a3a6c 38%,#d8586c 50%,#ffa766 62%)}}svg{{position:absolute;left:0;top:0}}
h1{{position:absolute;left:0;right:0;top:262px;text-align:center;direction:{direction};font-size:76px;font-weight:800;line-height:1.4;letter-spacing:{0 if lang == 'ar' else -.024}em}}
.card{{position:absolute;left:{(W - width) / 2}px;top:{top}px;width:{width}px;background:#0a0a0c;border-radius:46px;padding:20px 0;overflow:hidden;transform:rotate({turn}deg);box-shadow:0 0 0 3px #57506c,0 40px 90px #14062c99}}.card img{{display:block;width:100%}}</style>
<svg width="{W}" height="{H}"><defs><radialGradient id="g"><stop offset="0" stop-color="#ffd9a0" stop-opacity=".9"/><stop offset="1" stop-color="#ffb070" stop-opacity="0"/></radialGradient></defs>
<ellipse cx="{W / 2}" cy="760" rx="950" ry="430" fill="url(#g)"/>
<path fill="#9a4771" d="M0 740C300 630 520 610 800 700S1300 850 1600 790 2000 610 2622 770V1475H0Z"/>
<path fill="#622d5e" d="M0 900C350 800 700 890 1050 880S1750 790 2050 850 2450 920 2622 860V1475H0Z"/>
<path fill="#32183f" d="M0 1130C400 1060 800 1170 1250 1120S2150 1080 2622 1150V1475H0Z"/></svg>
{title}<div class="card"><img src="{lang}-{kind}.png"></div></html>'''
    name = f'{lang}-{kind}'
    open(f'{TMP}/{name}.html', 'w', encoding='utf-8').write(html)
    subprocess.run([r'C:\Program Files\Google\Chrome\Application\chrome.exe', '--headless=new', '--disable-gpu', '--hide-scrollbars',
                    f'--user-data-dir={TMP}/prof-{name}', f'--window-size={W},{H}', '--force-device-scale-factor=2', '--virtual-time-budget=8000',
                    f'--screenshot={TMP}/{name}-shot.png', f'file:///{TMP}/{name}.html'], capture_output=True)
    image = Image.open(f'{TMP}/{name}-shot.png').convert('RGB')
    assert image.size == (5244, 2950), image.size
    os.makedirs(f'{OUT}/{lang}', exist_ok=True)
    image.save(f'{OUT}/{lang}/{kind}.png', optimize=True)

with ThreadPoolExecutor(4) as pool:
    list(pool.map(page, [(l, k) for l in TEXT for k in ('header', 'search')]))
print('Done:', os.path.normpath(OUT))
