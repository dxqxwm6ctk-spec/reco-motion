import sys, os
sys.argv = ['render.py', '/home/user/fonts/package/files', '/home/user/trial2']
os.environ['RECO_PHOTOS'] = '/home/user/photos2'
sys.path.insert(0, '/home/user/shots')
import render as R
R.PHOTO_DIR = '/home/user/photos2'
R.T['ar']['project'] = 'كورس HTML'
R.T['ar']['overlay'] = 'السلام عليكم'
R.PREVIEW_KEY = 'reco-html'
R.CLIP_KEYS = ['reco-html', 'reco-html', 'reco-html']
R.OVERLAY_BOX = (0.5, 0.448, 0.50, 0.055)
os.makedirs('/home/user/trial2', exist_ok=True)
R.compose('iphone-6.9', 'ar', 2).save('/home/user/trial2/iphone-6.9-ar-03-text-html.png', optimize=True)
