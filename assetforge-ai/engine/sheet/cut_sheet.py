# 四面図を 4 枚に切り、背景と床の影を抜いて輪郭を測る（Blender の Python で動かす。numpy があるため）
import bpy, numpy as np, os, sys
D=os.path.abspath(sys.argv[sys.argv.index("--")+1])+"/"      # sheet.png を置いた作業フォルダ
im=bpy.data.images.load(D+"sheet.png"); W,H=im.size
if (W,H)!=(1536,1024): raise ValueError("Expected 1536x1024 four-view reference")
a=np.array(im.pixels[:],np.float32).reshape(H,W,4)[::-1,:,:3]
V={"front":(60,0,810,475),"left":(860,0,1410,475),"back":(60,505,810,985),"right":(860,505,1410,985)}
for n,(x0,y0,x1,y1) in V.items():
    c=a[y0:y1,x0:x1]; bg=np.median(a[5:40,780:860].reshape(-1,3),0)
    sat=c.max(2)-c.min(2); d=np.abs(c-bg).max(2)
    m=d>.10
    # 床の影: 明るく、色味が背景と同じ
    lum=c.mean(2); hue=c/np.maximum(lum[...,None],.01); hb=bg/bg.mean()
    shadow=(np.abs(hue-hb).max(2)<.10)&(lum>.40)&(np.arange(c.shape[0])[:,None]>c.shape[0]*.88)
    m&=~shadow
    ys,xs=np.where(m); print(n,"x",xs.min()+x0,xs.max()+x0,"y",ys.min()+y0,ys.max()+y0)
    prof=[(y,int(np.where(r)[0].min())+x0,int(np.where(r)[0].max())+x0) for y,r in enumerate(m) if r.sum()>4][::40]; print(prof)
    o=np.dstack([c,m.astype(np.float32)])[::-1]
    q=bpy.data.images.new(n,c.shape[1],c.shape[0],alpha=True); q.pixels.foreach_set(o.astype(np.float32).ravel()); q.filepath_raw=D+n+".png"; q.file_format="PNG"; q.save()

