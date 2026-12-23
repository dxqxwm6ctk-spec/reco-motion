import sys, os
sys.argv = ['render.py', '/home/user/fonts/package/files', '/home/user/trial3']
sys.path.insert(0, '/home/user/shots')
import render as R
R.PHOTO_DIR = '/home/user/photos2'
R.FOCUS_X.update({'reco-v4': 0.12, 'reco-v6': 0.15})
out = '/home/user/trial3'
os.makedirs(out, exist_ok=True)
R.T['ar']['cards'] = [('كورس HTML', '04:12', 'reco-html'), ('الموقع كأنه بيت', '01:05', 'reco-html-2'),
                      ('كود QR', '00:48', 'reco-v3'), ('كيف بيشتغل CGI', '04:55', 'reco-v4'),
                      ('شو هو CGI', '01:30', 'reco-v5'), ('WattWise', '02:10', 'reco-v6')]
plan = [
    # (screen index, project title, overlay label, preview, clips, overlay box)
    (0, 'شو هو CGI', 'الجزء الأول', 'reco-v5', ['reco-v4', 'reco-v5', 'reco-html'], None),
    (1, 'كود QR', 'بس بدي أعرف شو فيه', 'reco-v3', ['reco-html-2', 'reco-v3', 'reco-v6'], None),
    (2, 'كورس HTML', 'السلام عليكم', 'reco-html', ['reco-v5', 'reco-html', 'reco-html-2'], (0.5, 0.448, 0.50, 0.055)),
    (3, 'كورس HTML', 'تخيّل الموقع بيت', 'reco-html-2', ['reco-html', 'reco-html-2', 'reco-v3'], None),
    (4, None, None, None, None, None),
]
for idx, proj, lab, prev, clips, box in plan:
    if proj:
        R.T['ar']['project'] = proj
        R.T['ar']['overlay'] = lab
    R.PREVIEW_KEY, R.CLIP_KEYS, R.OVERLAY_BOX = prev, clips, box
    img = R.compose('iphone-6.9', 'ar', idx)
    assert img.size == (1320, 2868) and img.mode == 'RGB'
    img.save(f'{out}/iphone-6.9-ar-{idx + 1:02d}-{R.MODES[idx]}.png', optimize=True)
    print('ok', idx)
