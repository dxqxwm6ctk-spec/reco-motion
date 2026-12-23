import sys, os
FONTS, OUT = sys.argv[1], sys.argv[2]
sys.argv = ['render.py', FONTS, OUT]
sys.path.insert(0, '/home/user/shots')
import render as R
R.PHOTO_DIR = '/home/user/photos2'
R.FOCUS_X.update({'reco-v4': 0.12, 'reco-v6': 0.15})
CARDS = {
 'ar': [('كورس HTML', '04:12', 'reco-html'), ('الموقع كأنه بيت', '01:05', 'reco-html-2'), ('كود QR', '00:48', 'reco-v3'),
        ('كيف بيشتغل CGI', '04:55', 'reco-v4'), ('شو هو CGI', '01:30', 'reco-v5'), ('WattWise', '02:10', 'reco-v6')],
 'en': [('HTML course', '04:12', 'reco-html'), ('A website is a house', '01:05', 'reco-html-2'), ('QR code', '00:48', 'reco-v3'),
        ('How CGI works', '04:55', 'reco-v4'), ('What is CGI', '01:30', 'reco-v5'), ('WattWise', '02:10', 'reco-v6')],
}
# per screen: (title ar, title en, label ar, label en, preview, clips, overlay box, portrait-on-wide)
TALL = [
 ('شو هو CGI', 'What is CGI', 'الجزء الأول', 'Part 1', 'reco-v5', ['reco-v4', 'reco-v5', 'reco-html'], None),
 ('كود QR', 'QR code', 'بس بدي أعرف شو فيه', "What's inside?", 'reco-v3', ['reco-html-2', 'reco-v3', 'reco-v6'], None),
 ('كورس HTML', 'HTML course', 'السلام عليكم', 'Assalamu alaikum', 'reco-html', ['reco-v5', 'reco-html', 'reco-html-2'], (0.5, 0.448, 0.50, 0.055)),
 ('كورس HTML', 'HTML course', 'تخيّل الموقع بيت', 'Imagine a house', 'reco-html-2', ['reco-html', 'reco-html-2', 'reco-v3'], None),
]
WIDE_OVERRIDE = {
 0: ('كيف بيشتغل CGI', 'How CGI works', 'الجزء الأول', 'Part 1', 'reco-v4', ['reco-v5', 'reco-v4', 'reco-html'], None),
 3: ('WattWise', 'WattWise', 'المشكلة', 'The problem', 'reco-v6', ['reco-html-2', 'reco-v6', 'reco-v4'], None),
}
count = 0
for dev, spec in R.DEVICES.items():
    lw, lh = spec[2], spec[3]
    wide = lw / lh > 0.6
    for lang in ('en', 'ar'):
        R.T[lang]['cards'] = CARDS[lang]
        for idx in range(5):
            if idx < 4:
                row = WIDE_OVERRIDE.get(idx) if wide and idx in WIDE_OVERRIDE else TALL[idx]
                t_ar, t_en, l_ar, l_en, prev, clips, box = row
                R.T[lang]['project'] = t_ar if lang == 'ar' else t_en
                R.T[lang]['overlay'] = l_ar if lang == 'ar' else l_en
                R.PREVIEW_KEY, R.CLIP_KEYS, R.OVERLAY_BOX = prev, clips, box
                R.PREVIEW_PORTRAIT = prev not in ('reco-v4', 'reco-v6')
            img = R.compose(dev, lang, idx)
            assert img.size == spec[:2] and img.mode == 'RGB'
            folder = os.path.join(OUT, dev, lang)
            os.makedirs(folder, exist_ok=True)
            img.save(os.path.join(folder, f'{idx + 1:02d}-{R.MODES[idx]}.png'), optimize=True)
            count += 1
print('rendered', count)
