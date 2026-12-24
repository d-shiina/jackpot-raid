"""7 に代わる幾何学のレア図柄の下描き 3 案（運命の眼・三つの尖塔・運命の環）。python3 tools/art/geo_symbol_drafts.py → /tmp/geo/。人間の選択待ち。"""
import sys; from pathlib import Path as _P; sys.path.insert(0, str(_P(__file__).parent))
import build_reel_symbols as B, numpy as np, colorsys
from math import sin,cos,pi
from pathlib import Path
from PIL import Image,ImageDraw
from scipy import ndimage as nd
S=B.N*B.UP; U=S/2
def P(pts):
    im=Image.new('L',(S,S)); ImageDraw.Draw(im).polygon([(U+x*U,U+y*U) for x,y in pts],fill=255); return np.asarray(im)>127
def C(r,x=0,y=0):
    yy,xx=np.mgrid[0:S,0:S]; return np.hypot((xx-U)/U-x,(yy-U)/U-y)<r
def rot(p,a): return [(x*cos(a)-y*sin(a),x*sin(a)+y*cos(a)) for x,y in p]
def pol(r,a): return (r*sin(a),-r*cos(a))
# 各案: [(マスク, 明るさ, 色相)] 。赤では明るさだけ、虹では色相を使う
def eye():   # 運命の眼: 角ばった眼と、縦長の瞳、上下の光芒
    f=[]
    W,H,w,h=.90,.56,.60,.33
    q=[(-W,0),(0,-H),(W,0),(0,H)]; qi=[(-w,0),(0,-h),(w,0),(0,h)]
    for i in range(4):
        j=(i+1)%4; f.append((P([q[i],q[j],qi[j],qi[i]]),[1.18,1.0,.72,.86][i],[.0,.16,.62,.36][i]))
    hexr=lambda r:[pol(r,k*pi/3) for k in range(6)]
    inner=P(qi)
    iris=P([(-.25,-.06),(0,-.31),(.25,-.06),(.25,.06),(0,.31),(-.25,.06)])
    f.append((iris,1.25,.09,'core'))
    for s in (-1,1):
        f.append((P([(-.11,s*.68),(0,s*.94),(.11,s*.68),(0,s*.62)]),1.1,.5 if s>0 else .05))
        for t in (-1,1): f.append((P([(t*.33,s*.50),(t*.52,s*.74),(t*.50,s*.42)]),.95,.75 if s>0 else .12))
    return f
def spire():  # 尖塔: 雲を突く三本の塔と、土台の山形、頂の核
    f=[]
    def tower(x,top,mid,bot,w):
        for s in (-1,1): f.append((P([(x,top),(x+s*w,mid),(x+s*w*.62,bot),(x,bot+.05)]),1.2 if s<0 else .74,.02+x*.35+(0 if s<0 else .45)))
    tower(0,-.93,-.16,.36,.25); tower(-.50,-.42,.02,.30,.17); tower(.50,-.42,.02,.30,.17)
    for s in (-1,1): f.append((P([(0,.52),(s*.86,.30),(s*.62,.66),(0,.90)]),1.05 if s<0 else .7,.33 if s<0 else .72))
    f.append((P([(0,-.30),(.10,-.14),(0,.02),(-.10,-.14)]),1.3,.13,'core'))
    return f
def wheel():  # 運命の環: 六枚の刃が渦を巻く環と、中心の核
    f=[]
    for k in range(6):
        a=k*pi/3
        p=[pol(.93,a),pol(.80,a+pi/3*.80),pol(.33,a+pi/3*1.25),pol(.33,a+pi/3*.25)]
        lx=.5+.5*cos(a+.9)
        f.append((P(p),.74+.48*lx,k/6))
    f.append((P([pol(.17,k*pi/3) for k in range(6)]),1.3,.13,'core'))
    return f
def render(f,mode,out,name):
    GAP=4.2
    ds=[B.signed(m)+GAP/2 for m,*_ in f]
    d=np.min(ds,0)
    solid=np.logical_or.reduce([m for m,*_ in f]); solid=nd.binary_closing(np.pad(solid,80),iterations=5*B.UP)[80:-80,80:-80]
    o=B.signed(solid)
    yy=np.mgrid[0:S,0:S][0]/S
    rgb=np.zeros((S,S,3)); al=np.zeros((S,S,1))
    ink=np.array([.20,.07,.05]) if mode=='red' else np.array([.03,.05,.12])
    gold=np.array([.80,.56,.16])
    def face(x):
        gy,gx=np.gradient(nd.gaussian_filter(x,2.*B.UP)); n=np.maximum(np.hypot(gx,gy),1e-6); return ((-gx*.45-gy*.89)/n)[...,None]
    if mode=='red':
        rgb,al=B.over(rgb,al,ink,B.cover(o-6.6)); rgb,al=B.over(rgb,al,np.clip(gold*(1.02+.42*face(o)),0,1),B.cover(o-5.0)); rgb,al=B.over(rgb,al,ink,B.cover(o-.4))
    else:
        rgb,al=B.over(rgb,al,ink,B.cover(o-3))
    for (m,l,h,*k),x in zip(f,ds):
        c=np.array([.80,.155,.13])*l if mode=='red' else np.array(colorsys.hsv_to_rgb(h%1,.88,min(1,.80*l+.1)))
        if k and mode=='red': c=np.array([1.0,.74,.24])
        if k: rgb,al=B.over(rgb,al,ink,B.cover(x-4.5))
        fc=face(x); bev=B.cover(-(x+4.5),1.2)
        rgb,al=B.over(rgb,al,np.clip(c*(1+bev*.30*fc),0,1),B.cover(x))
    B.OUT=Path(out); Path(out).mkdir(parents=True,exist_ok=True); B.save(name,rgb,al,.93)
if __name__=='__main__':
    W=Image.new('RGB',(1200,900),(150,148,128))
    for i,(n,fn) in enumerate([('A',eye),('B',spire),('C',wheel)]):
        f=fn()
        for j,(mode,nm) in enumerate([('red','seven'),('rb','rainbow_seven')]):
            render(f,mode,f'/tmp/geo/{n}',nm)
            im=Image.open(f'/tmp/geo/{n}/{nm}.png').resize((380,380),3); W.paste(im,(i*400,j*390),im)
            t=im.resize((90,80),1); W.paste(t,(i*400+j*120,800),t)
    W.save('/tmp/geo/sheet.png')
