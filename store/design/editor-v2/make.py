"""Draws the proposed editor screens. Run: python make.py  (Windows, needs Flutter and playwright)."""
import re, pathlib, shutil, sys
from playwright.sync_api import sync_playwright
here = pathlib.Path(__file__).parent
fl = pathlib.Path(shutil.which('flutter')).resolve().parents[1] / 'bin/cache/artifacts/material_fonts'
codes = dict(l.split() for l in (fl/'codepoints').read_text().splitlines() if l.strip())
missing = set()
def ic(n, s=22, c='', st=''):
    k = n + '_rounded'
    if k not in codes: missing.add(n); k = n
    return f'<i class="ic {c}" style="font-size:{s}px;{st}">&#x{codes.get(k,"e5cd")};</i>'

SCENES = '''<svg width="0" height="0" style="position:absolute"><defs>
<linearGradient id="g1" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2b2a5e"/><stop offset=".42" stop-color="#c2587c"/><stop offset=".62" stop-color="#ffb067"/></linearGradient>
<linearGradient id="g1s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#e88a6a"/><stop offset=".35" stop-color="#6b4a7d"/><stop offset="1" stop-color="#1d2350"/></linearGradient>
<linearGradient id="g2" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0d1838"/><stop offset="1" stop-color="#3b4f8f"/></linearGradient>
<linearGradient id="g3" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#f3d9b0"/><stop offset="1" stop-color="#d99a5b"/></linearGradient>
<linearGradient id="g4" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9ed4d6"/><stop offset="1" stop-color="#e9f3e6"/></linearGradient>
<symbol id="sea" viewBox="0 0 180 320" preserveAspectRatio="xMidYMid slice">
<rect width="180" height="320" fill="url(#g1)"/><circle cx="118" cy="168" r="24" fill="#fff0c4"/><circle cx="118" cy="168" r="42" fill="#fff0c4" opacity=".18"/>
<path d="M0 60q40-14 80 0t100-6v10q-50 14-100 4t-80 4z" fill="#ffd0b0" opacity=".25"/><path d="M20 104q50-10 90 0t70-4v7q-40 10-80 3t-80 4z" fill="#ffe0c0" opacity=".3"/>
<path d="M0 182q24-26 50-14t44 14z" fill="#5a3a68"/><rect y="182" width="180" height="138" fill="url(#g1s)"/>
<g stroke="#ffe7b8" stroke-linecap="round" stroke-width="2.4" opacity=".8"><path d="M96 190h44M104 199h30M92 209h50M108 220h26M100 233h38M112 247h18"/></g>
<path d="M44 196h40l-7 9H51z" fill="#1b1838"/><path d="M63 150v44l-20 0z" fill="#fff6e6"/><path d="M66 158v36h15z" fill="#ffd9c0"/>
<path d="M0 282q50-22 96-8t84-6v52H0z" fill="#e7b98b"/><path d="M0 282q50-22 96-8t84-6v5q-40 16-84 9T0 291z" fill="#fff3e2" opacity=".8"/></symbol>
<symbol id="desert" viewBox="0 0 180 320" preserveAspectRatio="xMidYMid slice"><rect width="180" height="320" fill="url(#g2)"/>
<g fill="#fff"><circle cx="30" cy="70" r="1.5"/><circle cx="60" cy="110" r="1"/><circle cx="96" cy="60" r="1.6"/><circle cx="80" cy="140" r="1.2"/><circle cx="24" cy="130" r="1"/><circle cx="160" cy="146" r="1.3"/></g>
<circle cx="136" cy="106" r="17" fill="#fdf3d2"/><circle cx="129" cy="101" r="15" fill="#15224a"/><path d="M0 200q60-44 110-10t70-10v140H0z" fill="#8a5d5e"/><path d="M0 232q50-20 100 6t80-10v92H0z" fill="#c98a5f"/>
<path d="M88 190l24-30 24 34z" fill="#f0c98e"/><path d="M112 160l24 34h-15z" fill="#b57f52"/></symbol>
<symbol id="coffee" viewBox="0 0 180 320" preserveAspectRatio="xMidYMid slice"><rect width="180" height="320" fill="url(#g3)"/><rect y="200" width="180" height="120" fill="#7b4a2b"/><ellipse cx="90" cy="206" rx="56" ry="11" fill="#5c3520"/>
<path d="M52 142h76l-7 48q-2 14-16 14H75q-14 0-16-14z" fill="#fffaf1"/><path d="M126 152q26-2 22 18t-26 18" fill="none" stroke="#fffaf1" stroke-width="8"/><ellipse cx="90" cy="143" rx="38" ry="8" fill="#4b2a18"/>
<path d="M76 124q-9-12 0-24t0-22M100 124q-9-12 0-24t0-22" stroke="#fff" stroke-width="4" fill="none" opacity=".6" stroke-linecap="round"/></symbol>
<symbol id="road" viewBox="0 0 180 320" preserveAspectRatio="xMidYMid slice"><rect width="180" height="320" fill="url(#g4)"/><path d="M0 170l46-50 34 40 40-60 60 74v20H0z" fill="#5f8f93"/><path d="M106 121l14-21 18 22-9 6-9-7-7 6z" fill="#fff"/><rect y="172" width="180" height="148" fill="#79a05e"/><path d="M84 172h12l54 148H30z" fill="#41454d"/><path d="M89 182h2l1 18h-4zM88 214h4l2 26h-8zM86 258h8l3 40H83z" fill="#ffd76a"/></symbol>
</defs></svg>'''
def scene(n, st=''): return f'<svg class="sc" style="{st}"><use href="#{n}" width="100%" height="100%"/></svg>'

PX = 44
def X(t, now): return 196.5 + (t-now)*PX
def wave(w, col, seed):
    import random; r = random.Random(seed); n = int(w/4)
    return '<div class="wv">' + ''.join(f'<b style="height:{int(18+70*abs(r.random()*r.random()+.25*((i//6)%3)/2))}%;background:{col}"></b>' for i in range(n)) + '</div>'
def film(n, w): return '<div class="fm">' + scene(n, 'width:34px;height:100%;flex:none')*(int(w/34)+1) + '</div>'

def lane(icon, col, y, h, items, dim=False):
    return f'<div class="gut" style="top:{y}px;height:{h}px;color:{col};{"opacity:.4" if dim else ""}">{ic(icon,17)}</div>' + ''.join(items)
def item(t0, t1, now, y, h, body, st='', cls=''):
    return f'<div class="it {cls}" style="left:{X(t0,now)}px;width:{(t1-t0)*PX-2}px;top:{y}px;height:{h}px;{st}">{body}</div>'

RED,CORAL,AMB,PINK,GRN,BLU,LAV = '#ff5d73','#ff8a65','#f5a524','#ff85bf','#3ddc97','#7db8ff','#b9a6ff'

def timeline(now, sel=None, only=None, h=262):
    y=26; out=''
    ruler=''.join(f'<span style="left:{X(s,now)}px">{"00:%02d"%s if s%2==0 else "·"}</span>' for s in range(0,16))
    d = lambda k: 'opacity:.38;' if sel and sel!=k else ''
    keys = lambda ts,t0: ''.join(f'<u style="left:{(t-t0)*PX-5}px"></u>' for t in ts)
    if only is None or 'layer' in only:
        s = 'sel' if sel=='layer' else ''
        out += lane('layers',CORAL,y,34,[item(4.6,10.2,now,y,34,film('coffee',250)+('' if sel=='layer' else '<em style="background:#0008">فنجان قهوة</em>')+(keys([5.2,7.4,9.3],4.6) if sel=='layer' else ''),f'--c:{CORAL};border-color:{CORAL}'+(';' if s else ';opacity:1;')+d('layer'),s),
                        item(11,14.5,now,y,34,film('desert',160),f'--c:{CORAL};border-color:{CORAL};'+d('layer'))]); y+=40
    if only is None or 'video' in only:
        s = 'sel' if sel=='video' else ''
        out += lane('movie',RED,y,54,[item(0,4.2,now,y,54,film('road',190),d('video')+'border-color:transparent'),
             item(4.2,11.4,now,y,54,film('sea',330)+('<em style="background:#0009">1.6x</em>' if sel=='video' else ''),f'--c:{RED};'+('border-color:'+RED if s else 'border-color:transparent;')+d('video'),s),
             item(11.4,16,now,y,54,film('desert',210),d('video')+'border-color:transparent'),
             f'<div class="tr" style="left:{X(4.2,now)-11}px;top:{y+16}px;{d("video")}">{ic("compare_arrows",14)}</div>',
             f'<div class="tr" style="left:{X(11.4,now)-11}px;top:{y+16}px;{d("video")}">{ic("add",14)}</div>'][:3 if sel=='video' else 5]); y+=60
    if only is None or 'text' in only:
        out += lane('title',AMB,y,28,[item(5.2,9.6,now,y,28,'<em>على البحر</em>',f'background:{AMB};border-color:{AMB};color:#1a1206;'+d('text')),item(11.8,15,now,y,28,'<em>ليل الصحراء</em>',f'background:{AMB};border-color:{AMB};color:#1a1206;'+d('text'))]); y+=34
    if only is None or 'cap' in only:
        ws=[(3.6,5.6,'مرحبا بكم'),(5.65,7.2,'اليوم نمشي'),(7.25,9.4,'على شاطئ البحر'),(9.6,11.2,'وقت الغروب')]
        out += lane('closed_caption',PINK,y,28,[item(a,b,now,y,28,f'<em>{w}</em>',f'background:{PINK if a==7.25 else "#6d3551"};border-color:{PINK};color:{"#2a0a1a" if a==7.25 else "#ffd9ea"};'+d('cap')) for a,b,w in ws]); y+=34
    if only is None or 'music' in only:
        out += lane('music_note',GRN,y,34,[item(1.5,14.6,now,y,34,wave(576,GRN,3)+'<em style="background:#0c2417cc;color:#cff7e3">مساء هادئ</em>',f'background:#12301f;border-color:{GRN}66;'+d('music'))]); y+=40
    if only is None or 'voice' in only:
        out += lane('mic',BLU,y,34,[item(3.4,11.2,now,y,34,wave(340,BLU,8),f'background:#1b3354;border-color:{BLU}66;'+d('voice'))])
    return f'<div class="tl" style="height:{h}px"><div class="rl">{ruler}</div>{out}<div class="ph"></div>'+('' if only else f'<div class="add">{ic("add",26)}</div>')+'</div>'

def top(title='غروب العقبة'):
    return f'''<div class="sb"><span>9:41</span><span class="isl"></span><span class="sbr">{ic("signal_cellular_alt",17)}{ic("wifi",17)}{ic("battery_full",19,st="transform:rotate(90deg)")}</span></div>
<div class="tb">{ic("arrow_forward",24)}<div class="ti">{title}<small>محفوظ</small></div><div class="q">1080p · 30</div><div class="ex">تصدير</div></div>'''
def transport(now='00:07', c=LAV):
    return f'<div class="tp"><div class="ud">{ic("undo",22)}{ic("redo",22,st="opacity:.35")}</div><div class="pl">{ic("play_arrow",30)}</div><div class="tm" dir="ltr"><b style="color:{c}">{now}</b> / 00:16 {ic("fullscreen",20)}</div></div>'
def tools(items, c=LAV, on=-1, back=False):
    h = f'<div class="bk">{ic("keyboard_arrow_down",24)}</div>' if back else ''
    return f'<div class="bar" style="--c:{c}">{h}' + ''.join(f'<div class="t {"on" if i==on else ""}">{ic(n,24)}<span>{l}</span></div>' for i,(n,l) in enumerate(items)) + '</div><div class="hi"></div>'

def frame(h, inner): 
    w=round(h*9/16); return f'<div class="pv" style="height:{h+12}px"><div class="fr" style="width:{w}px;height:{h}px">{inner}</div></div>'
title_txt = '<div class="big" style="top:12%">على البحر</div>'
cap = lambda s=17: f'<div class="cp" style="font-size:{s}px"><span>على</span> <span class="hot">شاطئ</span> <span>البحر</span></div>'
pip = lambda x: f'<div class="pip {x}">{scene("coffee","width:100%;height:100%")}</div>'

S={}
S['01-overview'] = top()+frame(330, scene('sea')+title_txt+pip('')+cap())+transport()+timeline(7.4,h=270)+tools([('auto_awesome','ذكاء'),('content_cut','تعديل'),('layers','طبقة'),('title','نص'),('closed_caption','ترجمة'),('music_note','صوت'),('auto_fix_high','تأثيرات')],on=0)

path='<svg class="mp" viewBox="0 0 186 330"><path d="M30 226Q60 160 128 126" fill="none" stroke="#ff8a65" stroke-width="2" stroke-dasharray="4 4"/><g fill="#ff8a65"><rect x="25" y="221" width="10" height="10" transform="rotate(45 30 226)"/><rect x="123" y="121" width="10" height="10" transform="rotate(45 128 126)" fill="#fff"/></g></svg>'
handles=f'<div class="hd"><s></s><s></s><s></s><s></s><div class="rot">{ic("sync",13)}</div></div>'
insp = '<div class="ins">'+''.join(f'<div class="v"><small>{a}</small><b dir="ltr">{b}</b></div>' for a,b in [('المكان','64, 38'),('الحجم','42%'),('الدوران','-8°'),('الشفافية','100%')])+f'<div class="kf"><i class="dm"></i><small>حركة</small></div></div>'
S['02-layer'] = top()+frame(318, scene('sea')+title_txt+path+f'<div class="pip selp">{scene("coffee","width:100%;height:100%;border-radius:10px")}{handles}</div>'+cap())+transport(c=CORAL)+insp+timeline(7.4,'layer',h=224)+tools([('animation','حركة'),('person_remove','بلا خلفية'),('colorize','كروما'),('crop','قص'),('interests','قناع'),('opacity','مزج'),('delete_outline','حذف')],CORAL,0,True)

curve='''<svg class="cv" viewBox="0 0 353 150" preserveAspectRatio="none"><g stroke="#2b2b31"><path d="M0 30H353M0 75H353M0 120H353"/><path d="M88 0V150M176 0V150M264 0V150"/></g>
<path d="M0 75C50 75 56 26 96 26S150 122 190 122S248 75 285 75H353V150H0Z" fill="#ff5d73" opacity=".13"/><path d="M0 75C50 75 56 26 96 26S150 122 190 122S248 75 285 75H353" fill="none" stroke="#ff5d73" stroke-width="3"/>
<path d="M160 0V150" stroke="#f2f2f4" stroke-width="1.5"/></svg>'''
dots=''.join(f'<u class="dt" style="left:{x/353*100}%;top:{y}px"></u>' for x,y in [(0,75),(96,26),(190,122),(285,75),(353,75)])
pre=lambda n,p,on=0:f'<div class="pr {"on" if on else ""}"><svg viewBox="0 0 60 34"><path d="{p}" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round"/></svg><span>{n}</span></div>'
S['03-speed'] = top()+frame(284, scene('sea')+title_txt+cap(15))+transport(c=RED)+timeline(7.4,'video',['video'],h=92)+f'''<div class="pn"><div class="pnh">{ic("close",22)}<div class="seg"><span>ثابتة</span><span class="on">منحنى</span></div>{ic("check",24,st="color:#ff5d73")}</div>
<div class="gr"><div class="yl" dir="ltr"><span>4x</span><span>1x</span><span>0.2x</span></div>{curve}{dots}</div><div class="gi"><span>المدة <b dir="ltr">11.5s → 7.2s</b></span><span class="sm">{ic("auto_awesome",15)} بطيء ناعم</span></div>
<div class="prs">{pre("مخصص","M4 17C14 17 14 6 22 6S32 28 40 28S48 12 56 12",1)}{pre("بطل","M4 8H16C24 8 22 28 30 28S38 8 46 8H56")}{pre("رصاصة","M4 6H20C26 6 24 28 30 28S36 6 42 6H56")}{pre("قفزة","M4 26H22C30 26 28 8 36 8H56")}{pre("تسارع","M4 28C30 28 34 8 56 6")}</div></div><div class="hi"></div>'''

w=lambda t,c='':f'<span class="w {c}">{t}</span>'
S['04-captions'] = top()+frame(300, scene('sea')+cap(21).replace('class="cp"','class="cp lo"'))+transport(c=PINK)+timeline(7.4,'cap',['cap','voice'],h=100)+f'''<div class="pn" style="height:300px"><div class="pnh">{ic("close",22)}<div class="seg pk"><span class="on">الكلام</span><span>الشكل</span><span>اللغة</span></div>{ic("check",24,st="color:#ff85bf")}</div>
<div class="tx"><p>{w("مرحبا")} {w("بكم")} {w("في")} {w("الفيديو")} {w("الجديد")} {w("0.9 ث","sil")}</p><p>{w("اليوم")} {w("يعني","cut")} {w("نمشي")} {w("على")} {w("شاطئ","now")} {w("البحر")} {w("1.4 ث","sil")}</p><p>{w("وقت")} {w("الغروب")} {w("بكون")} {w("آه","cut")} {w("أحلى")} {w("وقت")}</p></div>
<div class="acts"><div class="ac pri">{ic("content_cut",17)} احذف السكتات <b>2</b></div><div class="ac">{ic("auto_awesome",17)} كلمات زايدة <b>2</b></div></div>
<div class="sts"><div class="st a">شاطئ</div><div class="st b">شاطئ</div><div class="st c">شاطئ</div><div class="st d">شاطئ</div></div></div><div class="hi"></div>'''

CSS=f'''@font-face{{font-family:MI;src:url("{(fl/'materialicons-regular.otf').as_uri()}")}}
*{{box-sizing:border-box;margin:0}}body{{background:#0a0a0c;color:#f2f2f4;font-family:Dubai,"Segoe UI";direction:rtl}}.ic{{font-family:MI;font-style:normal;line-height:1;direction:ltr;display:inline-block}}
.s{{width:393px;height:852px;background:#0a0a0c;position:relative;overflow:hidden}}
.sb{{height:52px;display:flex;justify-content:space-between;align-items:center;padding:8px 30px 0;font-weight:700;font-size:16px;direction:ltr}}.isl{{width:112px;height:32px;border-radius:20px;background:#000}}.sbr{{display:flex;gap:3px;align-items:center}}
.tb{{height:46px;display:flex;align-items:center;gap:10px;padding:0 14px}}.ti{{flex:1;font-weight:700;font-size:16px;line-height:1.1}}.ti small{{display:block;font-weight:400;font-size:11px;color:#8d8d96}}.q{{font-size:13px;background:#1b1b1f;border-radius:9px;padding:5px 10px;direction:ltr}}.ex{{background:{LAV};color:#0a0a0c;font-weight:700;font-size:15px;border-radius:10px;padding:5px 16px}}
.pv{{display:flex;justify-content:center;align-items:center;background:#050506}}.fr{{position:relative;overflow:hidden;border-radius:4px}}.fr>.sc{{width:100%;height:100%;position:absolute;inset:0}}.sc{{display:block}}
.big{{position:absolute;width:100%;text-align:center;font-weight:700;font-size:31px;color:#fff;text-shadow:0 2px 10px #0006}}
.cp{{position:absolute;bottom:17%;width:100%;text-align:center;font-weight:700;color:#fff;text-shadow:0 1px 5px #000a}}.cp.lo{{bottom:18%}}.hot{{background:{PINK};color:#2a0a1a;border-radius:6px;padding:0 6px;text-shadow:none;display:inline-block}}
.pip{{position:absolute;left:50%;top:27%;width:42%;height:24%;border-radius:10px;overflow:hidden;border:2px solid #fff;transform:rotate(-8deg);box-shadow:0 6px 18px #0007}}.pip.selp{{overflow:visible;border:0}}
.hd{{position:absolute;inset:-4px;border:2px solid {CORAL};border-radius:4px}}.hd s{{position:absolute;width:11px;height:11px;background:#fff;border-radius:50%;box-shadow:0 0 0 2px {CORAL}}}.hd s:nth-child(1){{left:-6px;top:-6px}}.hd s:nth-child(2){{right:-6px;top:-6px}}.hd s:nth-child(3){{left:-6px;bottom:-6px}}.hd s:nth-child(4){{right:-6px;bottom:-6px}}.rot{{position:absolute;bottom:-30px;left:calc(50% - 10px);width:21px;height:21px;border-radius:50%;background:#fff;color:#222;display:grid;place-items:center}}.mp{{position:absolute;inset:0;width:100%;height:100%}}
.tp{{height:44px;display:grid;grid-template-columns:1fr auto 1fr;align-items:center;padding:0 16px}}.pl{{display:grid;place-items:center}}.ud{{display:flex;gap:18px}}.tm{{display:flex;gap:5px;align-items:center;font-size:13px;color:#9a9aa2}}.tm b{{font-size:15px}}.tm .ic{{margin-left:6px;color:#f2f2f4}}
.tl{{position:relative;direction:ltr;overflow:hidden;background:#0e0e11}}.rl span{{position:absolute;top:4px;font-size:11px;color:#6e6e76;transform:translateX(-50%)}}
.gut{{position:absolute;left:0;width:34px;display:grid;place-items:center;background:#0e0e11;z-index:3;border-right:1px solid #232328}}
.it{{position:absolute;border:1.5px solid;border-radius:7px;overflow:hidden}}.it em{{position:absolute;right:5px;top:50%;transform:translateY(-50%);font-style:normal;font-size:12.5px;font-weight:500;border-radius:5px;padding:0 4px;direction:rtl;white-space:nowrap;line-height:1.5;max-width:calc(100% - 12px);overflow:hidden;text-overflow:ellipsis}}.it.sel{{border-width:2.5px;overflow:visible;opacity:1!important}}.it.sel .fm{{border-radius:4px}}.it.sel::before,.it.sel::after{{content:"";position:absolute;top:-2.5px;bottom:-2.5px;width:13px;background:linear-gradient(#fff,#fff) center/2px 14px no-repeat,var(--c);z-index:2}}.it.sel::before{{left:-12px;border-radius:7px 0 0 7px}}.it.sel::after{{right:-12px;border-radius:0 7px 7px 0}}
.it u{{position:absolute;top:calc(50% - 5px);width:10px;height:10px;background:#fff;transform:rotate(45deg);border-radius:2px;box-shadow:0 0 0 1.5px #0008;z-index:3}}
.fm+em{{color:#fff}}.fm{{display:flex;height:100%;overflow:hidden}}.wv{{display:flex;align-items:center;gap:2px;height:100%;padding:0 4px}}.wv b{{width:2px;border-radius:2px;opacity:.75;flex:none}}
.tr{{position:absolute;width:22px;height:22px;border-radius:6px;background:#f2f2f4;color:#0a0a0c;display:grid;place-items:center;z-index:2}}.ph{{position:absolute;left:195.5px;top:20px;bottom:0;width:2px;background:#f2f2f4;z-index:4;border-radius:2px}}.ph::before{{content:"";position:absolute;top:-3px;left:-4px;width:10px;height:10px;border-radius:50%;background:#f2f2f4}}
.add{{position:absolute;right:12px;top:69px;width:42px;height:42px;border-radius:12px;background:#f2f2f4;color:#0a0a0c;display:grid;place-items:center;z-index:5;box-shadow:0 3px 12px #000a}}
.bar{{height:76px;display:flex;align-items:center;padding:0 6px;border-top:1px solid #1d1d22;background:#0a0a0c}}.t{{flex:1;display:flex;flex-direction:column;align-items:center;gap:3px;font-size:12px;color:#d6d6dc;white-space:nowrap}}.t.on{{color:var(--c)}}.bk{{width:34px;height:52px;border-radius:10px;background:color-mix(in srgb,var(--c) 22%,#0a0a0c);color:var(--c);display:grid;place-items:center;margin-left:4px;flex:none}}
.hi{{width:134px;height:5px;border-radius:5px;background:#f2f2f4;position:absolute;bottom:8px;left:calc(50% - 67px)}}
.ins{{height:46px;display:flex;align-items:center;padding:0 14px;gap:8px;background:#151518}}.v{{flex:1;line-height:1.15}}.v small{{display:block;color:#8d8d96;font-size:11px}}.v b{{font-size:14px;font-weight:500}}.kf{{display:flex;align-items:center;gap:4px;background:{CORAL};color:#2a0f06;border-radius:9px;padding:3px 10px}}.dm{{width:11px;height:11px;border-radius:2px;background:#2a0f06;transform:rotate(45deg);margin:0 3px}}.kf small{{font-size:13px;font-weight:700}}
.pn{{background:#151518;border-radius:18px 18px 0 0;height:320px;padding:12px 16px}}.pnh{{display:flex;justify-content:space-between;align-items:center}}.seg{{display:flex;background:#222227;border-radius:10px;padding:3px}}.seg span{{padding:3px 20px;font-size:14px;border-radius:8px;color:#a9a9b2}}.seg .on{{background:{RED};color:#24060b;font-weight:700}}.seg.pk .on{{background:{PINK};color:#2a0a1a}}
.gr{{position:relative;height:150px;margin:12px 4px 6px;direction:ltr}}.cv{{width:100%;height:150px}}.dt{{position:absolute;width:15px;height:15px;margin:-7.5px;border-radius:50%;background:#fff;border:3.5px solid {RED}}}.yl{{position:absolute;inset:0;font-size:11px;color:#77777f}}.yl span{{position:absolute;left:4px}}.yl span:nth-child(1){{top:12px}}.yl span:nth-child(2){{top:80px}}.yl span:nth-child(3){{top:124px}}
.gi{{display:flex;justify-content:space-between;font-size:13px;color:#a9a9b2}}.gi b{{color:#f2f2f4;font-weight:500}}.sm{{color:#ff9aa8}}.sm .ic{{vertical-align:-3px}}
.prs{{display:flex;gap:8px;margin-top:8px}}.pr{{flex:1;text-align:center;font-size:12px;color:#a9a9b2}}.pr svg{{display:block;width:100%;height:36px;background:#222227;border-radius:9px;padding:5px;border:1.5px solid transparent}}.pr.on{{color:{RED}}}.pr.on svg{{border-color:{RED}}}
.tx{{margin-top:8px;font-size:17px;line-height:1.75}}.w{{border-radius:6px;padding:0 3px}}.w.now{{background:{PINK};color:#2a0a1a;font-weight:700;padding:0 7px}}.w.cut{{color:#77777f;text-decoration:line-through}}.w.sil{{font-size:12px;background:#2a2a30;color:#a9a9b2;padding:2px 7px}}
.acts{{display:flex;gap:8px;margin-top:8px}}.ac{{flex:1;background:#25252b;border-radius:10px;font-size:14px;display:flex;align-items:center;justify-content:center;gap:6px;height:36px}}.ac.pri{{background:{PINK};color:#2a0a1a;font-weight:700}}.ac b{{background:#0003;border-radius:6px;padding:0 7px;font-size:12px}}
.sts{{display:flex;gap:8px;margin-top:9px}}.st{{flex:1;height:40px;border-radius:10px;background:#222228;display:grid;place-items:center;font-weight:700;font-size:17px}}.st.a{{border:1.5px solid {PINK};color:{PINK}}}.st.b{{color:#ffe14d;-webkit-text-stroke:.4px #000}}.st.c{{color:#fff;text-shadow:0 0 9px {LAV},0 0 3px {LAV}}}.st.d{{color:transparent;-webkit-text-stroke:1.1px #fff}}
.board{{width:1800px;padding:56px 48px 60px;display:grid;grid-template-columns:repeat(4,393px);justify-content:space-between;background:#1a1a1f}}.board .s{{border-radius:46px;box-shadow:0 0 0 9px #000,0 0 0 11px #3a3a42}}.lb{{font-size:25px;font-weight:700;margin:0 8px 26px}}.lb small{{display:block;font-size:17px;font-weight:400;color:#a9a9b2}}'''
LB={'01-overview':('الشاشة الرئيسية','كل نوع إله مسار ولون'),'02-layer':('طبقة محددة','تحريك وتدوير وحركة بين نقطتين'),'03-speed':('منحنى السرعة','اسحب النقاط أو اختار جاهز'),'04-captions':('الترجمة','احذف كلمة، بتنحذف من الفيديو')}
# Other palettes: every color of the first one, swapped. The drawn scenes keep their colors.
THEMES={
'a-lavender':{},
'b-navy':dict(zip('0a0a0c 0e0e11 050506 151518 1b1b1f 222227 25252b 2a2a30 1d1d22 232328 2b2b31 1a1a1f f2f2f4 d6d6dc a9a9b2 9a9aa2 8d8d96 77777f 6e6e76 b9a6ff ff5d73 ff9aa8 24060b ff8a65 2a0f06 f5a524 ff85bf 2a0a1a 6d3551 ffd9ea 3ddc97 12301f cff7e3 0c2417 7db8ff 1b3354'.split(),
 '07111f 0a1628 040a14 0f1f36 152842 1a2f4d 1e3556 223a5d 15263f 1a2e4b 22395a 12233c f1f6fc cfdcec a3b6ce 93a7c0 869bb6 7389a5 6c829e 2fe6d0 5b8cff 9dbaff 050f2b b583ff 180632 ffc84a ff7a6b 2b0a06 5c2d35 ffe0dc a5e65a 22391c e6f8d2 14260f 5fd0ff 113a55'.split())),
'c-light':dict(zip('0a0a0c 0e0e11 050506 151518 1b1b1f 222227 25252b 2a2a30 1d1d22 232328 2b2b31 1a1a1f f2f2f4 d6d6dc a9a9b2 9a9aa2 8d8d96 77777f 6e6e76 b9a6ff ff5d73 ff9aa8 24060b ff8a65 2a0f06 f5a524 1a1206 ff85bf 2a0a1a 6d3551 ffd9ea 3ddc97 12301f cff7e3 0c2417 7db8ff 1b3354'.split(),
 'ffffff f3f4f7 e3e5eb ffffff eceef3 eceef3 eceef3 e6e8ee dfe2e9 d9dce4 dcdfe7 d3d7e0 14161f 3a3f4d 5a6070 5a6070 666c7c 7c8292 6b7181 4a3aff dd2348 c21c3d ffffff df4d17 ffffff f2b01e 1c1503 d6277e ffffff f7d3e5 7d1249 0c9a60 d6f2e4 07532f c4ecd8 1c6fd4 d8e7fb'.split())),
}
def tint(t,x): return re.sub('#('+'|'.join(t)+')',lambda m:'#'+t[m[1]],x) if t else x
page=lambda b,t:f'<!doctype html><meta charset=utf-8><style>{tint(t,CSS)}</style><body>{SCENES}{tint(t,b)}'
with sync_playwright() as p:
    b=p.chromium.launch(channel='chrome')
    def shot(t,html,w,h,scale,out):
        f=here/'_p.html'; f.write_text(page(html,t),encoding='utf8'); g=b.new_page(viewport=dict(width=w,height=h),device_scale_factor=scale); g.goto(f.as_uri()); g.evaluate('document.fonts.ready'); g.wait_for_timeout(250)
        g.screenshot(path=str(out)); g.close(); f.unlink()
    for name,t in THEMES.items():
        d=here/name; d.mkdir(exist_ok=True)
        for k,v in S.items(): shot(t,f'<div class="s">{v}</div>',393,852,3,d/(k+'.png'))
        shot(t,'<div class="board">'+''.join(f'<div><div class="lb">{LB[k][0]}<small>{LB[k][1]}</small></div><div class="s">{v}</div></div>' for k,v in S.items())+'</div>',1800,1068,1.5,d/'00-board.png')
    b.close()
print('missing',missing)
