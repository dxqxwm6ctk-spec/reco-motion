"""Builds the store screenshots from the raw app captures.

Run from the repo root: python store/design/make_screenshots.py [google-play|iphone|ipad]
google-play uses the Android captures in captures/; iphone and ipad use the simulator
captures in captures/iphone and captures/ipad (from the "iOS screens" workflow).
Needs Chrome, Pillow and an internet connection (Alexandria font from Google Fonts).
"""
import sys,subprocess,os,tempfile
from PIL import Image,ImageDraw
HERE=os.path.dirname(os.path.abspath(__file__)); KIND=sys.argv[1] if len(sys.argv)>1 else 'google-play'; N=6
# The page is drawn W x H and enlarged by S to the size the store wants (SIZE).
SETS={'google-play':dict(cap='captures/',out='google-play/{lang}',W=1080,H=1920,S=1,size=(1080,1920)),
      'iphone':dict(cap='captures/iphone/',out='app-store/{lang}/iphone',W=1080,H=2346,S=1320/1080,size=(1320,2868)),
      'ipad':dict(cap='captures/ipad/',out='app-store/{lang}/ipad',W=1440,H=1920,S=2064/1440,size=(2064,2752))}
# Crops of the timeline and of the home screen; device frame: left, width, corner, top when
# the text is above it, top when the text is below it; cards: left, width, top of each.
G={'google-play':dict(tl=(0,1195,1080,2250),hm=(0,125,1080,1345),ph=(140,800,92,590,-420),card=(70,940,690,660),low=1450),
   'iphone':dict(tl=(0,1470,1320,2766),hm=(0,170,1320,1690),ph=(110,860,128,620,-250),card=(70,940,800,830),low=1810),
   'ipad':dict(tl=(0,905,1330,1440),hm=(0,60,2048,1640),ph=(190,1060,56,560,-190),card=(80,1280,700,600),low=1390)}
K=SETS[KIND]; Q=G[KIND]; PX,PW,PR,UP,DOWN=Q['ph']; CX,CW,C1,C2=Q['card']; CAP=os.path.join(HERE,K['cap']); W,H=K['W'],K['H']; T=W*N; DY=H-1920; TMP=tempfile.mkdtemp(prefix='reco-shots-'); os.chdir(TMP)
L={'ar':dict(dir='rtl',fs=100,h=['فيديوهاتك،<br>بلمستك أنت','لكل عنصر<br>مساره ولونه','قسّم المقطع<br>واحذف الزائد','أضف نصك<br>فوق الفيديو','صدّر واحفظ<br>في معرضك','مشاريعك تبقى<br>على جهازك'],
  s=['قص ونصوص وموسيقى في مكان واحد','الفيديو والصوت والموسيقى والنص أمامك','','وحدّد مدة ظهوره كما تريد','','التطبيق لا يجمع بياناتك'],shield=(862,45,912,95)),
 'en':dict(dir='ltr',fs=110,h=['Your videos,<br>your touch','A track for<br>every layer','Split a clip,<br>delete the extra','Add text to<br>your video','Export and save<br>to your gallery','Your projects<br>stay with you'],
  s=['Cuts, text and music in one place','Video, voice, music and text in view','','Choose how long it stays on screen','','Kept on your phone. No data collected.'],shield=(293,45,345,95))}
if KIND=='ipad': L['en']['s'][5]=L['en']['s'][5].replace('phone','iPad')
def smooth(pts,flip):
    if flip: pts=[(T-x,y) for x,y in pts][::-1]
    d='M%g %g'%pts[0]
    for i in range(len(pts)-1):
        p0=pts[max(i-1,0)];p1=pts[i];p2=pts[i+1];p3=pts[min(i+2,len(pts)-1)]
        d+='C%g %g %g %g %g %g'%(p1[0]+(p2[0]-p0[0])/6,p1[1]+(p2[1]-p0[1])/6,p2[0]-(p3[0]-p1[0])/6,p2[1]-(p3[1]-p1[1])/6,p2[0],p2[1])
    return d+'V%dH0Z'%H
Y1=[1500,1535,1480,1545,1430,1350,1430,1540,1430,1350,1430,1540,1500]
Y2=[1640,1690,1620,1660,1720,1640,1680,1620,1700,1640,1690,1650,1700]
Y3=[1800,1770,1825,1790,1775,1820,1790,1830,1780,1815,1785,1825,1800]
def page(lang):
    c=L[lang]; ar=lang=='ar'
    for n in ('editor','split','text','export'):
        i=Image.open(CAP+f'{lang}-{n}.png').convert('RGB')
        if KIND=='google-play': ImageDraw.Draw(i).rectangle(c['shield'],fill=i.getpixel((540,70)))
        i.save(f'{lang}-{n}.png')
    Image.open(CAP+f'{lang}-editor.png').convert('RGB').crop(Q['tl']).save(f'{lang}-tl.png')
    Image.open(CAP+f'{lang}-home.png').convert('RGB').crop(Q['hm']).save(f'{lang}-hm.png')
    up=lambda n:f'<div class="ph" style="top:{UP}px"><img src="{lang}-{n}.png"></div>'
    dn=lambda n:f'<div class="ph" style="top:{DOWN}px"><img src="{lang}-{n}.png"></div>'
    r=1 if ar else -1
    body=[up('editor'),f'<div class="card" style="top:{C1}px;transform:rotate({-4*r}deg)"><img src="{lang}-tl.png"></div>',dn('split'),up('text'),dn('export'),f'<div class="card" style="top:{C2}px;transform:rotate({4*r}deg)"><img src="{lang}-hm.png"></div>']
    out=''
    for i in range(N):
        x=(N-1-i if ar else i)*W; low=i in(2,4)
        sub=f'<p>{c["s"][i]}</p>' if c['s'][i] else ''
        out+=f'<div class="p" style="left:{x}px">{body[i]}<div class="t" style="top:{Q['low'] if low else 100}px"><h1>{c["h"][i]}</h1>{sub}</div></div>'
    sx=T-W if ar else W
    hill=lambda Y,f:f'<path fill="{f}" d="{smooth([(k*W/2,y+DY) for k,y in enumerate(Y)],ar)}"/>'
    html=f'''<!doctype html><html lang="{lang}"><meta charset="utf-8"><link href="https://fonts.googleapis.com/css2?family=Alexandria:wght@500;800&display=block" rel="stylesheet">
<style>*{{margin:0;box-sizing:border-box}}body{{width:{T}px;height:{H}px;overflow:hidden;font-family:Alexandria;color:#fff;position:relative;background:linear-gradient(#1c1240 0,#35205f 26%,#8a3a6c 50%,#d8586c 68%,#ffa766 88%)}}
svg{{position:absolute;left:0;top:0}}.p{{position:absolute;top:0;width:{W}px;height:{H}px;overflow:hidden}}
h1{{font-size:{c['fs']}px;font-weight:800;line-height:{1.52 if ar else 1.26};letter-spacing:{-1 if ar else -2}px;white-space:nowrap}}p{{font-size:{42 if ar else 40}px;font-weight:500;line-height:1.6;color:#f3e6ff;margin-top:{14 if ar else 26}px;white-space:nowrap}}
.t{{position:absolute;right:84px;left:84px;direction:{c['dir']}}}
.ph{{position:absolute;left:{PX}px;width:{PW}px;border-radius:{PR}px;background:#0a0a0c;padding:16px;box-shadow:0 0 0 3px #57506c,0 40px 90px #14062c80}}.ph img{{display:block;width:100%;border-radius:{PR-16}px}}
.card{{position:absolute;left:{CX}px;width:{CW}px;background:#0a0a0c;border-radius:56px;padding:34px 0;box-shadow:0 0 0 3px #57506c,0 40px 90px #14062c80;overflow:hidden}}.card img{{display:block;width:100%}}</style>
<svg width="{T}" height="{H}"><defs><radialGradient id="g"><stop offset="0" stop-color="#ffe9b8" stop-opacity=".85"/><stop offset="1" stop-color="#ffb070" stop-opacity="0"/></radialGradient></defs>
<circle cx="{sx}" cy="{1290+DY}" r="620" fill="url(#g)"/><circle cx="{sx}" cy="{1290+DY}" r="190" fill="#fff0c9"/>{hill(Y1,'#9a4771')}{hill(Y2,'#622d5e')}{hill(Y3,'#32183f')}</svg>{out}</html>'''
    open(f'{lang}.html','w',encoding='utf-8').write(html)
    here=os.getcwd().replace('\\','/')
    r=subprocess.run([r'C:\Program Files\Google\Chrome\Application\chrome.exe','--headless=new','--disable-gpu','--hide-scrollbars',f'--user-data-dir={here}/prof-{lang}',f'--window-size={T},{H}',f'--force-device-scale-factor={K["S"]}','--virtual-time-budget=8000',f'--screenshot={here}/{lang}-all.png',f'file:///{here}/{lang}.html'],capture_output=True)
    a=Image.open(f'{lang}-all.png').convert('RGB'); sw,sh=K['size']; assert abs(a.width-sw*N)<=N and abs(a.height-sh)<=2,a.size
    names=['01-editor','02-tracks','03-split','04-text','05-export','06-projects']; out=os.path.join(HERE,'..',K['out'].format(lang=lang)); os.makedirs(out,exist_ok=True)
    if a.size!=(sw*N,sh): a=a.resize((sw*N,sh),Image.LANCZOS)
    g=60; s=Image.new('RGB',(sw*N+g*(N+1),sh+2*g),(236,236,240))
    for i,n in enumerate(names):
        x=(N-1-i if ar else i)*sw; p=a.crop((x,0,x+sw,sh)); p.save(f'{out}/{n}.png',optimize=True);
        # Apple's required iPhone size is the 6.3 inch one; same shape, slightly smaller.
        if KIND=='iphone': os.makedirs(out+'-6.3',exist_ok=True); p.resize((1206,2622),Image.LANCZOS).save(f'{out}-6.3/{n}.png',optimize=True)
        s.paste(p,(x+g*(x//sw+1),g))
    s.resize((s.width*2//5,s.height*2//5),Image.LANCZOS).save(f'{TMP}/{lang}-preview.png')
from concurrent.futures import ThreadPoolExecutor
with ThreadPoolExecutor(2) as e: list(e.map(page,L))
print('Done. Previews and working files:',TMP)
