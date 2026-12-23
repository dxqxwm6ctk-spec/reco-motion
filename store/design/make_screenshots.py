"""Builds the store screenshots from the raw app captures.

Run from the repo root: python store/design/make_screenshots.py
Needs Chrome, Pillow and an internet connection (Alexandria font from Google Fonts).
"""
import sys,subprocess,os,tempfile
from PIL import Image,ImageDraw
HERE=os.path.dirname(os.path.abspath(__file__)); CAP=HERE+'/captures/'; W,H,N=1080,1920,6; T=W*N
OUT=os.path.join(HERE,'..','google-play'); TMP=tempfile.mkdtemp(prefix='reco-shots-'); os.chdir(TMP)
L={'ar':dict(dir='rtl',fs=100,h=['فيديوهاتك،<br>بلمستك أنت','لكل عنصر<br>مساره ولونه','قسّم المقطع<br>واحذف الزائد','أضف نصك<br>فوق الفيديو','صدّر واحفظ<br>في معرضك','مشاريعك تبقى<br>على جهازك'],
  s=['قص ونصوص وموسيقى في مكان واحد','الفيديو والصوت والموسيقى والنص أمامك','','وحدّد مدة ظهوره كما تريد','','التطبيق لا يجمع بياناتك'],shield=(862,45,912,95)),
 'en':dict(dir='ltr',fs=110,h=['Your videos,<br>your touch','A track for<br>every layer','Split a clip,<br>delete the extra','Add text to<br>your video','Export and save<br>to your gallery','Your projects<br>stay with you'],
  s=['Cuts, text and music in one place','Video, voice, music and text in view','','Choose how long it stays on screen','','Kept on your phone. No data collected.'],shield=(293,45,345,95))}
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
        i=Image.open(CAP+f'{lang}-{n}.png').convert('RGB'); x0,y0,x1,y1=c['shield']
        ImageDraw.Draw(i).rectangle((x0,y0,x1,y1),fill=i.getpixel((540,70))); i.save(f'{lang}-{n}.png')
    Image.open(CAP+f'{lang}-editor.png').convert('RGB').crop((0,1195,1080,2250)).save(f'{lang}-tl.png')
    Image.open(CAP+f'{lang}-home.png').convert('RGB').crop((0,125,1080,1345)).save(f'{lang}-hm.png')
    up=lambda n:f'<div class="ph" style="top:590px"><img src="{lang}-{n}.png"></div>'
    dn=lambda n:f'<div class="ph" style="top:-420px"><img src="{lang}-{n}.png"></div>'
    r=1 if ar else -1
    body=[up('editor'),f'<div class="card" style="top:690px;transform:rotate({-4*r}deg)"><img src="{lang}-tl.png"></div>',dn('split'),up('text'),dn('export'),f'<div class="card" style="top:660px;transform:rotate({4*r}deg)"><img src="{lang}-hm.png"></div>']
    out=''
    for i in range(N):
        x=(N-1-i if ar else i)*W; low=i in(2,4)
        sub=f'<p>{c["s"][i]}</p>' if c['s'][i] else ''
        out+=f'<div class="p" style="left:{x}px">{body[i]}<div class="t" style="top:{1450 if low else 100}px"><h1>{c["h"][i]}</h1>{sub}</div></div>'
    sx=T-W if ar else W
    hill=lambda Y,f:f'<path fill="{f}" d="{smooth([(k*540,y) for k,y in enumerate(Y)],ar)}"/>'
    html=f'''<!doctype html><html lang="{lang}"><meta charset="utf-8"><link href="https://fonts.googleapis.com/css2?family=Alexandria:wght@500;800&display=block" rel="stylesheet">
<style>*{{margin:0;box-sizing:border-box}}body{{width:{T}px;height:{H}px;overflow:hidden;font-family:Alexandria;color:#fff;position:relative;background:linear-gradient(#1c1240 0,#35205f 26%,#8a3a6c 50%,#d8586c 68%,#ffa766 88%)}}
svg{{position:absolute;left:0;top:0}}.p{{position:absolute;top:0;width:{W}px;height:{H}px;overflow:hidden}}
h1{{font-size:{c['fs']}px;font-weight:800;line-height:{1.52 if ar else 1.26};letter-spacing:{-1 if ar else -2}px;white-space:nowrap}}p{{font-size:{42 if ar else 40}px;font-weight:500;line-height:1.6;color:#f3e6ff;margin-top:{14 if ar else 26}px;white-space:nowrap}}
.t{{position:absolute;right:84px;left:84px;direction:{c['dir']}}}
.ph{{position:absolute;left:140px;width:800px;border-radius:92px;background:#0a0a0c;padding:16px;box-shadow:0 0 0 3px #57506c,0 40px 90px #14062c80}}.ph img{{display:block;width:100%;border-radius:76px}}
.card{{position:absolute;left:70px;width:940px;background:#0a0a0c;border-radius:56px;padding:34px 0;box-shadow:0 0 0 3px #57506c,0 40px 90px #14062c80;overflow:hidden}}.card img{{display:block;width:100%}}</style>
<svg width="{T}" height="{H}"><defs><radialGradient id="g"><stop offset="0" stop-color="#ffe9b8" stop-opacity=".85"/><stop offset="1" stop-color="#ffb070" stop-opacity="0"/></radialGradient></defs>
<circle cx="{sx}" cy="1290" r="620" fill="url(#g)"/><circle cx="{sx}" cy="1290" r="190" fill="#fff0c9"/>{hill(Y1,'#9a4771')}{hill(Y2,'#622d5e')}{hill(Y3,'#32183f')}</svg>{out}</html>'''
    open(f'{lang}.html','w',encoding='utf-8').write(html)
    here=os.getcwd().replace('\\','/')
    r=subprocess.run([r'C:\Program Files\Google\Chrome\Application\chrome.exe','--headless=new','--disable-gpu','--hide-scrollbars',f'--user-data-dir={here}/prof-{lang}',f'--window-size={T},{H}','--virtual-time-budget=8000',f'--screenshot={here}/{lang}-all.png',f'file:///{here}/{lang}.html'],capture_output=True)
    a=Image.open(f'{lang}-all.png').convert('RGB'); assert a.size==(T,H),a.size
    names=['01-editor','02-tracks','03-split','04-text','05-export','06-projects']; os.makedirs(f'{OUT}/{lang}',exist_ok=True)
    g=60; s=Image.new('RGB',(T+g*(N+1),H+2*g),(236,236,240))
    for i,n in enumerate(names):
        x=(N-1-i if ar else i)*W; p=a.crop((x,0,x+W,H)); p.save(f'{OUT}/{lang}/{n}.png',optimize=True); s.paste(p,(x+g*(x//W+1),g))
    s.resize((s.width*2//5,s.height*2//5),Image.LANCZOS).save(f'{TMP}/{lang}-preview.png')
from concurrent.futures import ThreadPoolExecutor
with ThreadPoolExecutor(2) as e: list(e.map(page,L))
print('Done. Previews and working files:',TMP)
