"""Render RECO MOTION App Store screenshots (mockups drawn from the app's real UI layout)."""
import math, os, random, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

FONT_DIR = sys.argv[1]   # IBM Plex Sans Arabic woff folder
OUT = sys.argv[2]

INTER = '/usr/share/fonts/opentype/inter/'
RAQM = ImageFont.Layout.RAQM

C = dict(
    bg=(10, 10, 12), surface=(27, 27, 31), sheet=(21, 21, 24), line=(39, 39, 44), lane=(20, 20, 23),
    accent=(185, 166, 255), onAccent=(10, 10, 12), text=(242, 242, 244), text2=(154, 154, 162), muted=(110, 110, 118),
    voiceFill=(27, 51, 84), voiceStroke=(125, 184, 255), voiceLabel=(214, 232, 255),
    musicFill=(18, 48, 31), musicStroke=(61, 220, 151), musicLabel=(207, 247, 227),
    textTrack=(245, 165, 36), onTextTrack=(26, 18, 6), white=(255, 255, 255), black=(0, 0, 0),
)

_fc = {}
def font(size, weight='bold', ar=False, display=False):
    key = (round(size), weight, ar, display)
    if key not in _fc:
        if ar:
            w = {'regular': 400, 'medium': 500, 'semibold': 600, 'bold': 700}[weight]
            path = os.path.join(FONT_DIR, f'ibm-plex-sans-arabic-arabic-{w}-normal.woff')
        else:
            name = {'regular': 'Regular', 'medium': 'Medium', 'semibold': 'SemiBold', 'bold': 'Bold'}[weight]
            path = INTER + ('InterDisplay-' if display else 'Inter-') + name + '.otf'
        _fc[key] = ImageFont.truetype(path, max(1, round(size)), layout_engine=RAQM)
    return _fc[key]

def draw_text(d, xy, s, f, fill, anchor='la', ar=False):
    if ar:
        d.text(xy, s, font=f, fill=fill, anchor=anchor, direction='rtl', language='ar')
    else:
        d.text(xy, s, font=f, fill=fill, anchor=anchor)

def draw_mixed_center(d, cx, cy, s, size, weight, fill, align="center"):
    """Arabic sentence that may hold Latin words: lay runs out right-to-left, each in its own font."""
    import re
    runs = [r for r in re.findall(r'[A-Za-z0-9][A-Za-z0-9 .+#-]*[A-Za-z0-9+#]?|[^A-Za-z0-9]+', s) if r.strip()]
    parts = []
    for r in runs:
        r = r.strip()
        lat = bool(re.match(r'[A-Za-z0-9]', r))
        f = font(size, weight, ar=not lat)
        parts.append((r, f, lat, text_w(d, r, f, not lat)))
    gap = size * 0.3
    total = sum(p[3] for p in parts) + gap * (len(parts) - 1)
    x = cx + total / 2 if align == 'center' else cx  # start at the right edge
    for r, f, lat, w in parts:
        draw_text(d, (x, cy), r, f, fill, 'rm', not lat)
        x -= w + gap


def text_w(d, s, f, ar=False):
    kw = dict(direction='rtl', language='ar') if ar else {}
    b = d.textbbox((0, 0), s, font=f, **kw)
    return b[2] - b[0]

# ---------------------------------------------------------------- scenes
SCENES = {
    'sunset': [(44, 22, 84), (232, 110, 92), (255, 196, 120), (58, 30, 70), (30, 16, 42)],
    'night':  [(8, 12, 36), (36, 44, 110), (120, 140, 255), (18, 20, 44), (10, 10, 24)],
    'beach':  [(70, 170, 220), (160, 220, 240), (255, 240, 200), (20, 110, 140), (230, 210, 160)],
    'forest': [(30, 60, 50), (110, 170, 120), (240, 230, 170), (20, 70, 40), (12, 40, 24)],
    'desert': [(120, 70, 140), (240, 150, 90), (255, 220, 150), (180, 100, 60), (120, 60, 40)],
}

PHOTO_DIR = os.environ.get('RECO_PHOTOS')
_ph = {}
FOCUS_X = {}  # key -> horizontal focus (0 left .. 1 right) for cover crops
def photo(w, h, key, fy=0.5):
    """Cover-crop a real photo (by key) to w x h; None if not provided."""
    if not PHOTO_DIR:
        return None
    path = os.path.join(PHOTO_DIR, key + '.png')
    if not os.path.exists(path):
        return None
    if key not in _ph:
        _ph[key] = Image.open(path).convert('RGB')
    src = _ph[key]
    w, h = max(2, int(w)), max(2, int(h))
    sc = max(w / src.width, h / src.height)
    rw, rh = round(src.width * sc), round(src.height * sc)
    im = src.resize((rw, rh), Image.LANCZOS)
    x0 = int((rw - w) * FOCUS_X.get(key, 0.5))
    y0 = int((rh - h) * fy)
    return im.crop((x0, y0, x0 + w, y0 + h))


def scene(w, h, kind, seed=1):
    ph = photo(w, h, kind) if kind.startswith('reco-') else None
    if ph is not None:
        return ph
    if kind not in SCENES:
        kind = 'desert'
    w, h = max(2, int(w)), max(2, int(h))
    top, mid, sun, hill, ground = SCENES[kind]
    im = Image.new('RGB', (w, h))
    px = im.load()
    for y in range(h):
        t = y / (h - 1)
        a, b, tt = (top, mid, t / 0.62) if t < 0.62 else (mid, sun, (t - 0.62) / 0.38)
        col = tuple(int(a[i] + (b[i] - a[i]) * min(1, tt)) for i in range(3))
        for x in range(w):
            px[x, y] = col
    d = ImageDraw.Draw(im)
    r = min(w, h) * 0.13
    cx, cy = w * (0.62 if seed % 2 else 0.35), h * 0.52
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=sun)
    rnd = random.Random(seed)
    pts = [(0, h)]
    for i in range(9):
        pts.append((w * i / 8, h * (0.55 + rnd.random() * 0.12)))
    pts.append((w, h))
    d.polygon(pts, fill=hill)
    pts = [(0, h)]
    for i in range(7):
        pts.append((w * i / 6, h * (0.70 + rnd.random() * 0.08)))
    pts.append((w, h))
    d.polygon(pts, fill=ground)
    if kind == 'night':
        for i in range(40):
            x, y = rnd.random() * w, rnd.random() * h * 0.45
            s = max(1, w / 200)
            d.ellipse([x, y, x + s, y + s], fill=(230, 230, 255))
        for i in range(12):
            bx = rnd.random() * w; bw = w * (0.05 + rnd.random() * 0.07); bh = h * (0.12 + rnd.random() * 0.2)
            d.rectangle([bx, h * 0.74 - bh, bx + bw, h], fill=(16, 18, 40))
            for j in range(6):
                wx = bx + rnd.random() * bw * 0.8; wy = h * 0.74 - bh + rnd.random() * bh
                s = max(1, w / 120)
                d.rectangle([wx, wy, wx + s, wy + s], fill=(255, 214, 120))
    return im

# ---------------------------------------------------------------- icons
def icon(d, kind, cx, cy, s, col, width=None):
    lw = width or max(2, round(s * 0.11))
    if kind == 'play':
        d.polygon([(cx - s * 0.28, cy - s * 0.36), (cx - s * 0.28, cy + s * 0.36), (cx + s * 0.38, cy)], fill=col)
    elif kind == 'close':
        r = s * 0.32
        d.line([cx - r, cy - r, cx + r, cy + r], fill=col, width=lw)
        d.line([cx - r, cy + r, cx + r, cy - r], fill=col, width=lw)
    elif kind in ('undo', 'redo'):
        sign = -1 if kind == 'undo' else 1
        r = s * 0.30
        d.arc([cx - r, cy - r * 0.6, cx + r, cy + r * 1.2], 180, 360, fill=col, width=lw)
        ax = cx + sign * r
        d.line([ax, cy + r * 0.3, ax, cy - r * 0.3 + r * 0.1], fill=col, width=lw)
        d.polygon([(ax - s * 0.14, cy + r * 0.05), (ax + s * 0.14, cy + r * 0.05), (ax, cy + r * 0.45)], fill=col)
    elif kind == 'scissors':
        r = s * 0.13
        for dy in (-1, 1):
            d.ellipse([cx - s * 0.36 - r, cy + dy * s * 0.18 - r, cx - s * 0.36 + r, cy + dy * s * 0.18 + r], outline=col, width=lw)
        d.line([cx - s * 0.24, cy - s * 0.12, cx + s * 0.38, cy + s * 0.22], fill=col, width=lw)
        d.line([cx - s * 0.24, cy + s * 0.12, cx + s * 0.38, cy - s * 0.22], fill=col, width=lw)
    elif kind == 'text':
        d.line([cx - s * 0.32, cy - s * 0.30, cx + s * 0.32, cy - s * 0.30], fill=col, width=lw)
        d.line([cx, cy - s * 0.30, cx, cy + s * 0.34], fill=col, width=lw)
    elif kind == 'music':
        r = s * 0.13
        d.ellipse([cx - s * 0.30 - r, cy + s * 0.22 - r, cx - s * 0.30 + r, cy + s * 0.22 + r], fill=col)
        d.ellipse([cx + s * 0.18 - r, cy + s * 0.12 - r, cx + s * 0.18 + r, cy + s * 0.12 + r], fill=col)
        d.line([cx - s * 0.30 + r * 0.8, cy + s * 0.22, cx - s * 0.30 + r * 0.8, cy - s * 0.30], fill=col, width=lw)
        d.line([cx + s * 0.18 + r * 0.8, cy + s * 0.12, cx + s * 0.18 + r * 0.8, cy - s * 0.40], fill=col, width=lw)
        d.line([cx - s * 0.30 + r * 0.8, cy - s * 0.30, cx + s * 0.18 + r * 0.8, cy - s * 0.40], fill=col, width=lw)
    elif kind == 'mic':
        d.rounded_rectangle([cx - s * 0.13, cy - s * 0.40, cx + s * 0.13, cy + s * 0.08], radius=s * 0.13, fill=col)
        d.arc([cx - s * 0.26, cy - s * 0.20, cx + s * 0.26, cy + s * 0.22], 0, 180, fill=col, width=lw)
        d.line([cx, cy + s * 0.22, cx, cy + s * 0.38], fill=col, width=lw)
    elif kind == 'video':
        d.rounded_rectangle([cx - s * 0.36, cy - s * 0.24, cx + s * 0.16, cy + s * 0.24], radius=s * 0.06, outline=col, width=lw)
        d.polygon([(cx + s * 0.16, cy - s * 0.02), (cx + s * 0.38, cy - s * 0.18), (cx + s * 0.38, cy + s * 0.18), (cx + s * 0.16, cy + s * 0.02)], fill=col)
    elif kind == 'edit':
        d.rounded_rectangle([cx - s * 0.34, cy - s * 0.30, cx + s * 0.34, cy + s * 0.30], radius=s * 0.08, outline=col, width=lw)
        d.line([cx - s * 0.10, cy - s * 0.30, cx - s * 0.10, cy + s * 0.30], fill=col, width=lw)
    elif kind == 'plus':
        d.line([cx - s * 0.32, cy, cx + s * 0.32, cy], fill=col, width=lw)
        d.line([cx, cy - s * 0.32, cx, cy + s * 0.32], fill=col, width=lw)
    elif kind == 'gear':
        r = s * 0.30
        for i in range(8):
            a = i * math.pi / 4
            d.line([cx + math.cos(a) * r * 0.7, cy + math.sin(a) * r * 0.7, cx + math.cos(a) * r * 1.25, cy + math.sin(a) * r * 1.25], fill=col, width=lw * 2)
        d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=col, width=lw)
        d.ellipse([cx - r * 0.35, cy - r * 0.35, cx + r * 0.35, cy + r * 0.35], fill=col)

def wave(d, x0, x1, ym, amp, col, seed, step):
    rnd = random.Random(seed)
    x = x0 + step
    while x < x1 - step:
        a = amp * (0.25 + 0.75 * abs(math.sin(x * 0.031 + seed) * math.sin(x * 0.007)) * (0.6 + 0.4 * rnd.random()))
        d.line([x, ym - a, x, ym + a], fill=col, width=max(1, int(step * 0.5)))
        x += step

# ---------------------------------------------------------------- app screens
T = {
    'en': dict(project='Countryside sunset', time='00:07', total='00:24', tools=['Edit', 'Split', 'Text', 'Music', 'Voiceover'],
               overlay='Golden hour', voice='Voiceover', music='Music', newp='New project', projects='Projects',
               cards=[('Countryside sunset', '00:24', 'reco-01'), ('Tea with friends', '00:41', 'reco-03'), ('By the canal', '01:12', 'reco-04'), ('Between the fields', '00:33', 'reco-02'),
                      ('Forest walk', '00:36', 'forest'), ('Sunset', '00:18', 'sunset'), ('City lights', '00:52', 'night'), ('Morning run', '00:29', 'beach'), ('Coffee time', '00:15', 'desert'), ('Road trip', '02:04', 'sunset'), ('Mountain view', '00:47', 'forest'), ('Family day', '01:33', 'beach'), ('Rainy night', '00:38', 'night')]),
    'ar': dict(project='غروب الريف', time='00:07', total='00:24', tools=['تعديل', 'تقسيم', 'نص', 'موسيقى', 'تعليق صوتي'],
               overlay='الساعة الذهبية', voice='تعليق صوتي', music='موسيقى', newp='مشروع جديد', projects='المشاريع',
               cards=[('غروب الريف', '00:24', 'reco-01'), ('شاي مع الأصحاب', '00:41', 'reco-03'), ('على الترعة', '01:12', 'reco-04'), ('بين الحقول', '00:33', 'reco-02'),
                      ('نزهة في الغابة', '00:36', 'forest'), ('الغروب', '00:18', 'sunset'), ('أضواء المدينة', '00:52', 'night'), ('جري الصباح', '00:29', 'beach'), ('وقت القهوة', '00:15', 'desert'), ('رحلة بالسيارة', '02:04', 'sunset'), ('إطلالة الجبل', '00:47', 'forest'), ('يوم العائلة', '01:33', 'beach'), ('ليلة ممطرة', '00:38', 'night')]),
}


def editor(lw, lh, lang, mode, k, island):
    ar = lang == 'ar'
    t = T[lang]
    W, H = round(lw * k), round(lh * k)
    im = Image.new('RGB', (W, H), C['bg'])
    d = ImageDraw.Draw(im)
    P = lambda v: v * k
    wide = lw / lh > 0.6
    top = 54 if island else 24
    # top bar
    icon(d, 'close', P(26), P(top + 20), P(22), C['text'])
    if ar and any('a' <= ch.lower() <= 'z' for ch in t['project']):
        draw_mixed_center(d, P(lw / 2), P(top + 20), t['project'], P(16), 'semibold', C['text'])
    else:
        draw_text(d, (P(lw / 2), P(top + 20)), t['project'], font(P(16), 'semibold', ar), C['text'], 'mm', ar)
    icon(d, 'undo', P(lw - 68), P(top + 20), P(22), C['text2'])
    icon(d, 'redo', P(lw - 30), P(top + 20), P(22), C['text2'])
    # preview
    py0 = top + 44
    ph = min(lh * (0.44 if wide else 0.40), lh - py0 - 370)
    d.rectangle([0, P(py0), W, P(py0 + ph)], fill=C['black'])
    if wide and not PREVIEW_PORTRAIT:
        vw = min(lw - 48, ph * 16 / 9)
        vh = vw * 9 / 16
    else:
        vh = ph
        vw = vh * 9 / 16
    vx, vy = (lw - vw) / 2, py0 + (ph - vh) / 2
    im.paste(scene(P(vw), P(vh), PREVIEW_KEY or ('reco-02' if wide else 'reco-01'), 3), (round(P(vx)), round(P(vy))))
    if mode == 'text' and OVERLAY_BOX:
        bx, by, bw, bh = OVERLAY_BOX
        d.rounded_rectangle([P(vx + vw * (bx - bw / 2)), P(vy + vh * (by - bh / 2)), P(vx + vw * (bx + bw / 2)), P(vy + vh * (by + bh / 2))], radius=P(4), outline=C['accent'], width=max(2, round(P(1.5))))
    elif mode == 'text':
        f = font(P(vw * (0.075 if wide else 0.12)), 'bold', ar)
        cx, cy = P(vx + vw / 2), P(vy + vh * 0.30)
        tw = text_w(d, t['overlay'], f, ar)
        pad = P(8)
        d.rounded_rectangle([cx - tw / 2 - pad, cy - f.size * 0.75, cx + tw / 2 + pad, cy + f.size * 0.75], radius=P(4), outline=C['accent'], width=max(2, round(P(1.5))))
        draw_text(d, (cx + P(1.5), cy + P(1.5)), t['overlay'], f, (0, 0, 0), 'mm', ar)
        draw_text(d, (cx, cy), t['overlay'], f, C['white'], 'mm', ar)
    # playback row
    ry = py0 + ph + 26
    tf = font(P(13), 'medium')
    if ar:
        draw_text(d, (P(lw - 18), P(ry)), t['time'] + ' / ' + t['total'], tf, C['text2'], 'rm')
    else:
        draw_text(d, (P(18), P(ry)), t['time'] + ' / ' + t['total'], tf, C['text2'], 'lm')
    d.ellipse([P(lw / 2 - 17), P(ry - 17), P(lw / 2 + 17), P(ry + 17)], fill=C['surface'])
    icon(d, 'play', P(lw / 2 + 1), P(ry), P(18), C['text'])
    # timeline
    ty = ry + 30
    tool_h = 84
    bottom = lh - tool_h - (22 if island else 8)
    hw = 44  # header column
    pps = (lw - hw) / (9 if not wide else 14)
    cur = 7.0 if mode != 'split' else 9.5
    X = lambda s: lw / 2 + (s - cur) * pps
    # ruler
    rf = font(P(10), 'medium')
    for s in range(0, 25):
        x = X(s)
        if hw < x < lw:
            if s % 2 == 0:
                draw_text(d, (P(x), P(ty + 8)), f'00:{s:02d}', rf, C['muted'], 'mm')
            else:
                d.ellipse([P(x - 1.2), P(ty + 7), P(x + 1.2), P(ty + 9.4)], fill=C['muted'])
    lanes_y = ty + 22
    tl = Image.new('RGB', (W, H), C['bg'])
    td = ImageDraw.Draw(tl)
    big_audio = mode == 'audio'
    vid_h = 56
    rows = [('video', vid_h), ('text', 26), ('music', 36 if big_audio else 28), ('voice', 36 if big_audio else 28)]
    need = sum(h for _, h in rows) + 8 * len(rows)
    grow = max(1.0, min(2.2, (bottom - lanes_y - 14) * 0.92 / need))
    y = lanes_y
    layout = {}
    for name, hgt in rows:
        hgt = hgt * grow
        layout[name] = (y, hgt)
        y += hgt + 8 * grow
    # video clips
    clips = [(0, 6, 'reco-03'), (6, 13, 'reco-01'), (13, 24, 'reco-04')]
    if CLIP_KEYS:
        clips = [(a, b, k2) for (a, b, _), k2 in zip(clips, CLIP_KEYS)]
    y0, hgt = layout['video']
    for i, (a, b, sc) in enumerate(clips):
        x0, x1 = X(a) + 1, X(b) - 1
        clip = Image.new('RGB', (round(P(x1 - x0)), round(P(hgt))), C['lane'])
        tile = scene(P(hgt * 0.62), P(hgt), sc, i + 2)
        xx = 0
        while xx < clip.width:
            clip.paste(tile, (xx, 0))
            xx += tile.width
        mask = Image.new('L', clip.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, clip.width - 1, clip.height - 1], radius=P(6), fill=255)
        tl.paste(clip, (round(P(x0)), round(P(y0))), mask)
        if mode == 'split' and i == 1:
            td.rounded_rectangle([P(x0), P(y0), P(x1), P(y0 + hgt)], radius=P(6), outline=C['accent'], width=round(P(2.5)))
            for hx in (x0, x1):
                td.rounded_rectangle([P(hx - 5), P(y0), P(hx + 5), P(y0 + hgt)], radius=P(3), fill=C['accent'])
    # text track
    y0, hgt = layout['text']
    a, b = 2, 9
    td.rounded_rectangle([P(X(a)), P(y0), P(X(b)), P(y0 + hgt)], radius=P(6), fill=C['textTrack'])
    if mode == 'text':
        td.rounded_rectangle([P(X(a)), P(y0), P(X(b)), P(y0 + hgt)], radius=P(6), outline=C['white'], width=round(P(2)))
    lf = font(P(12), 'semibold', ar)
    if ar:
        draw_text(td, (P(min(X(b), lw) - 8), P(y0 + hgt / 2)), t['overlay'], lf, C['onTextTrack'], 'rm', True)
    else:
        draw_text(td, (P(max(X(a), hw) + 8), P(y0 + hgt / 2)), t['overlay'], lf, C['onTextTrack'], 'lm')
    # audio tracks
    for name, (a, b), fill, stroke, label, seed in [('music', (0, 24), C['musicFill'], C['musicStroke'], C['musicLabel'], 4),
                                                   ('voice', (4, 15), C['voiceFill'], C['voiceStroke'], C['voiceLabel'], 9)]:
        y0, hgt = layout[name]
        td.rounded_rectangle([P(X(a)), P(y0), P(X(b)), P(y0 + hgt)], radius=P(6), fill=fill)
        wave(td, P(X(a)), P(X(b)), P(y0 + hgt / 2), P(hgt * 0.32), stroke, seed, P(3))
        if big_audio and name == 'music':
            td.rounded_rectangle([P(X(a)), P(y0), P(X(b)), P(y0 + hgt)], radius=P(6), outline=C['white'], width=round(P(2)))
    # paste timeline area (clip to area right of header)
    region = (round(P(hw)), round(P(lanes_y - 2)), W, round(P(bottom)))
    im.paste(tl.crop(region), region[:2])
    # header column
    for name, (y0, hgt) in layout.items():
        kind = {'video': 'video', 'text': 'text', 'music': 'music', 'voice': 'mic'}[name]
        col = {'video': C['text2'], 'text': C['textTrack'], 'music': C['musicStroke'], 'voice': C['voiceStroke']}[name]
        d.rounded_rectangle([P(8), P(y0 + hgt / 2 - 13), P(34), P(y0 + hgt / 2 + 13)], radius=P(7), fill=C['surface'])
        icon(d, kind, P(21), P(y0 + hgt / 2), P(16), col)
    # playhead
    d.line([P(lw / 2), P(ty + 16), P(lw / 2), P(y - 4)], fill=C['white'], width=max(2, round(P(2))))
    d.ellipse([P(lw / 2 - 4), P(ty + 13), P(lw / 2 + 4), P(ty + 21)], fill=C['white'])
    # toolbar
    d.line([0, P(bottom), W, P(bottom)], fill=C['line'], width=max(1, round(P(0.7))))
    tools = list(zip(['edit', 'scissors', 'text', 'music', 'mic'], t['tools']))
    sel = {'split': 1, 'text': 2, 'audio': 3}.get(mode)
    if ar:
        tools = tools[::-1]
        sel = None if sel is None else 4 - sel
    n = len(tools)
    span = min(lw, 120 * n)
    x0 = (lw - span) / 2
    for i, (ic, lab) in enumerate(tools):
        cx = x0 + span * (i + 0.5) / n
        cy = bottom + 30
        col = C['accent'] if i == sel else C['text']
        if i == sel:
            d.rounded_rectangle([P(cx - 26), P(cy - 18), P(cx + 26), P(cy + 18)], radius=P(12), fill=(40, 36, 60))
        icon(d, ic, P(cx), P(cy), P(24), col)
        draw_text(d, (P(cx), P(cy + 32)), lab, font(P(11), 'medium', ar), col if i == sel else C['text2'], 'mm', ar)
    return im


def home(lw, lh, lang, k, island):
    ar = lang == 'ar'
    t = T[lang]
    W, H = round(lw * k), round(lh * k)
    im = Image.new('RGB', (W, H), C['bg'])
    d = ImageDraw.Draw(im)
    P = lambda v: v * k
    top = 54 if island else 24
    m = 18 if lw < 600 else 32
    # wordmark (always Latin)
    f = font(P(22), 'bold', display=True)
    wx = m if not ar else lw - m
    reco_w = text_w(d, 'RECO ', f)
    mot_w = text_w(d, 'MOTION', f)
    start = P(wx) if not ar else P(wx) - reco_w - mot_w
    draw_text(d, (start, P(top + 22)), 'RECO ', f, C['text'], 'lm')
    draw_text(d, (start + reco_w, P(top + 22)), 'MOTION', f, C['accent'], 'lm')
    gx = lw - m - 12 if not ar else m + 12
    icon(d, 'gear', P(gx), P(top + 22), P(24), C['text2'])
    # new project card
    cy0 = top + 56
    ch = 118 if lw < 600 else 150
    d.rounded_rectangle([P(m), P(cy0), P(lw - m), P(cy0 + ch)], radius=P(18), fill=C['accent'])
    d.ellipse([P(lw / 2 - 24), P(cy0 + ch / 2 - 36), P(lw / 2 + 24), P(cy0 + ch / 2 + 12)], fill=C['onAccent'])
    icon(d, 'plus', P(lw / 2), P(cy0 + ch / 2 - 12), P(26), C['accent'], width=max(2, round(P(3))))
    draw_text(d, (P(lw / 2), P(cy0 + ch / 2 + 32)), t['newp'], font(P(16), 'bold', ar), C['onAccent'], 'mm', ar)
    # projects grid
    sy = cy0 + ch + 30
    draw_text(d, (P(lw - m) if ar else P(m), P(sy)), t['projects'], font(P(18), 'bold', ar), C['text'], 'rm' if ar else 'lm', ar)
    cols = 2 if lw < 600 else (3 if lw < 900 else 4)
    gap = 12 if lw < 600 else 18
    cw = (lw - 2 * m - gap * (cols - 1)) / cols
    thumb_h = cw * 4 / 3
    gy = sy + 22
    for i, (name, dur, sc) in enumerate(t['cards']):
        r, c = divmod(i, cols)
        if ar:
            c = cols - 1 - c
        x = m + c * (cw + gap)
        y = gy + r * (thumb_h + 58)
        if y + thumb_h + 40 > lh:
            break
        th = scene(P(cw), P(thumb_h), sc, i + 5)
        mask = Image.new('L', th.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, th.width - 1, th.height - 1], radius=P(14), fill=255)
        im.paste(th, (round(P(x)), round(P(y))), mask)
        # duration chip (Latin digits)
        df = font(P(11), 'semibold')
        dw = text_w(d, dur, df)
        chx = P(x + cw - 8) - dw - P(12) if not ar else P(x + 8)
        d.rounded_rectangle([chx, P(y + 8), chx + dw + P(12), P(y + 28)], radius=P(10), fill=(0, 0, 0))
        draw_text(d, (chx + P(6), P(y + 18)), dur, df, C['white'], 'lm')
        if ar and any('a' <= ch.lower() <= 'z' for ch in name):
            draw_mixed_center(d, P(x + cw), P(y + thumb_h + 20), name, P(14), 'semibold', C['text'], align='right')
        else:
            draw_text(d, (P(x + cw) if ar else P(x), P(y + thumb_h + 20)), name, font(P(14), 'semibold', ar), C['text'], 'rm' if ar else 'lm', ar)
    return im

# ---------------------------------------------------------------- composition
CAPS = {
    'en': [
        ('Edit on a clear timeline', 'Every layer has its own track'),
        ('Split clips in one tap', 'Place the playhead and cut'),
        ('Add text to your video', 'Titles that sit right on the scene'),
        ('Music and voiceover', 'Side by side, each on its own lane'),
        ('Your projects stay on your device', 'In English or Arabic. No ads, no tracking.'),
    ],
    'ar': [
        ('حرّر على خط زمني واضح', 'لكل طبقة مسارها الخاص'),
        ('قسّم المقاطع بلمسة واحدة', 'ضع المؤشر واقطع'),
        ('أضف نصًا إلى الفيديو', 'عناوين تظهر فوق المشهد مباشرة'),
        ('موسيقى وتعليق صوتي', 'كلٌّ في مساره، جنبًا إلى جنب'),
        ('مشاريعك تبقى على جهازك', 'بالعربية أو الإنجليزية، بلا إعلانات أو تتبّع'),
    ],
}
PREVIEW_KEY = None   # override preview photo key
CLIP_KEYS = None     # override timeline clip photo keys
PREVIEW_PORTRAIT = False  # force a 9:16 video in the preview on wide screens
OVERLAY_BOX = None   # (cx, cy, w, h) fractions: select text already in the frame instead of drawing it
MODES = ['overview', 'split', 'text', 'audio', 'home']

DEVICES = {
    # name: (canvas W, H, logical screen w, h, island, crease)
    'iphone-6.9': (1320, 2868, 390, 844, True, False),
    'iphone-6.3': (1206, 2622, 390, 844, True, False),
    'ipad-13': (2064, 2752, 820, 1093, False, False),
    'iphone-duo-outer': (1398, 2034, 480, 698, True, False),
    'iphone-duo-inner': (2007, 2853, 700, 995, False, True),
}


def wrap(d, s, f, maxw, ar):
    words = s.split(' ')
    lines, cur = [], ''
    for w in words:
        trial = (cur + ' ' + w).strip()
        if text_w(d, trial, f, ar) <= maxw or not cur:
            cur = trial
        else:
            lines.append(cur); cur = w
    lines.append(cur)
    return lines


def compose(dev, lang, idx):
    Wc, Hc, lw, lh, island, crease = DEVICES[dev]
    ar = lang == 'ar'
    canvas = Image.new('RGB', (Wc, Hc), C['bg'])
    # soft lavender glow behind the device
    glow = Image.new('RGB', (Wc, Hc), C['bg'])
    gd = ImageDraw.Draw(glow)
    gd.ellipse([Wc * 0.05, Hc * 0.38, Wc * 0.95, Hc * 1.05], fill=(46, 38, 82))
    glow = glow.filter(ImageFilter.GaussianBlur(Wc * 0.12))
    canvas.paste(glow)
    d = ImageDraw.Draw(canvas)
    base = min(Wc, Hc * 0.70)
    title, sub = CAPS[lang][idx]
    tf = font(base * 0.068, 'bold', ar, display=not ar)
    sf = font(base * 0.034, 'medium', ar)
    bf = font(base * 0.022, 'bold', display=True)
    maxw = Wc * 0.86
    y = Hc * 0.055
    ax = Wc - Wc * 0.07 if ar else Wc * 0.07
    anc = 'ra' if ar else 'la'
    draw_text(d, (ax, y), 'RECO MOTION', bf, C['accent'], anc)
    y += bf.size * 1.9
    for line in wrap(d, title, tf, maxw, ar):
        draw_text(d, (ax, y), line, tf, C['text'], anc, ar)
        y += tf.size * (1.32 if ar else 1.14)
    y += tf.size * 0.25
    for line in wrap(d, sub, sf, maxw, ar):
        draw_text(d, (ax, y), line, sf, C['text2'], anc, ar)
        y += sf.size * (1.5 if ar else 1.35)
    y += Hc * 0.035
    # device
    aspect = lw / lh
    avail_h = (Hc - y) * 1.07
    dw = min(Wc * 0.80, avail_h * aspect)
    bez = dw * (0.032 if lw < 600 else 0.026)
    sw = dw - 2 * bez
    sh = sw / aspect
    dh = sh + 2 * bez
    dx = (Wc - dw) / 2
    dy = y
    # shadow
    sh_im = Image.new('L', (Wc, Hc), 0)
    ImageDraw.Draw(sh_im).rounded_rectangle([dx, dy + dw * 0.02, dx + dw, dy + dh + dw * 0.02], radius=dw * 0.12, fill=150)
    sh_im = sh_im.filter(ImageFilter.GaussianBlur(dw * 0.03))
    canvas.paste((0, 0, 0), (0, 0), sh_im)
    d = ImageDraw.Draw(canvas)
    rad = dw * (0.13 if lw < 600 else 0.06)
    d.rounded_rectangle([dx, dy, dx + dw, dy + dh], radius=rad, fill=(28, 28, 32))
    d.rounded_rectangle([dx, dy, dx + dw, dy + dh], radius=rad, outline=(70, 70, 78), width=max(2, round(dw * 0.004)))
    # screen, supersampled
    SS = 2
    k = sw / lw * SS
    mode = MODES[idx]
    scr = home(lw, lh, lang, k, island) if mode == 'home' else editor(lw, lh, lang, mode, k, island)
    scr = scr.resize((round(sw), round(sh)), Image.LANCZOS)
    srad = rad - bez * 0.9
    mask = Image.new('L', scr.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, scr.width - 1, scr.height - 1], radius=srad, fill=255)
    canvas.paste(scr, (round(dx + bez), round(dy + bez)), mask)
    d = ImageDraw.Draw(canvas)
    if island:
        iw, ih = sw * 0.30, sw / lw * 34
        icx, icy = dx + dw / 2, dy + bez + sw / lw * 22
        d.rounded_rectangle([icx - iw / 2, icy - ih / 2, icx + iw / 2, icy + ih / 2], radius=ih / 2, fill=(0, 0, 0))
    if crease:
        overlay = Image.new('L', (Wc, Hc), 0)
        ImageDraw.Draw(overlay).line([dx + dw / 2, dy + bez, dx + dw / 2, dy + dh - bez], fill=22, width=max(2, round(dw * 0.003)))
        canvas.paste((255, 255, 255), (0, 0), overlay)
    return canvas


if __name__ == '__main__':
    only = sys.argv[3:] if len(sys.argv) > 3 else None
    for dev in DEVICES:
        for lang in ('en', 'ar'):
            for i in range(5):
                tag = f'{dev}/{lang}/{i + 1}'
                if only and not any(tag.startswith(o) for o in only):
                    continue
                img = compose(dev, lang, i)
                assert img.size == DEVICES[dev][:2] and img.mode == 'RGB'
                folder = os.path.join(OUT, dev, lang)
                os.makedirs(folder, exist_ok=True)
                name = f'{i + 1:02d}-{MODES[i]}.png'
                img.save(os.path.join(folder, name), optimize=True)
                print('saved', tag, img.size)
