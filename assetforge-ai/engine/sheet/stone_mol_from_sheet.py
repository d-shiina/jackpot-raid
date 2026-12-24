"""石のモルを四面図から組む（試作）。1 単位 = 絵の 100 画素。-y が正面。"""
import sys, os
A=os.path.join(os.path.dirname(os.path.abspath(__file__)),"mol_from_sheet.py")
src=open(A).read(); exec(src[:src.index("# ---- 体: 断面")])            # 共通の部品（球、色など）
h=src.index("def path("); exec(src[h:src.index("STRAPS=[]")])
h=src.index("def block("); exec(src[h:src.index("def frame(")])
h=src.index("def ring("); exec(src[h:src.index("def mouth(")])
h=src.index("def horn("); exec(src[h:src.index("zf=lambda")])
STONE=[(.27,.21,.15),(.55,.45,.34),(.71,.61,.48),(.86,.78,.65)]
DARK=[(.07,.07,.075),(.16,.155,.165),(.26,.25,.26),(.42,.41,.42)]
WOODY=[(.26,.16,.10),(.43,.28,.18),(.58,.40,.27),(.74,.55,.40)]
MOSS=[(.34,.38,.08),(.52,.56,.12),(.66,.69,.18),(.80,.82,.32)]
def load(n):
    i=bpy.data.images.load(D+n+".png"); w,h=i.size; return np.array(i.pixels[:],np.float32).reshape(h,w,4)[::-1]
IMG={n:load(n) for n in ("front","left","back")}
CROP={"front":(60,0,750,475),"left":(860,0,550,475),"back":(60,505,750,480)}
def pix(n,p):
    x,y,z=p[:,0],p[:,1],p[:,2]
    if n=="front": u,v=428+x*100,462-z*100
    elif n=="left": u,v=1135+y*100,462-z*100
    else: u,v=430-x*100,967-z*100
    X,Y,_,_=CROP[n]; return u-X,v-Y
def sample(im,u,v):
    h,w=im.shape[:2]; return im[np.clip(np.round(v).astype(int),0,h-1),np.clip(np.round(u).astype(int),0,w-1)]
# 背景の色が縁ににじまないよう、外側へ色を広げる
def spread(im,k=14):
    c=im[:,:,:3].copy(); m=im[:,:,3]>.5; m&=np.roll(m,2,0)&np.roll(m,-2,0)&np.roll(m,2,1)&np.roll(m,-2,1)
    for _ in range(k):
        s=np.zeros_like(c); n=np.zeros(m.shape,np.float32)
        for d,ax in ((1,0),(-1,0),(1,1),(-1,1)):
            r=np.roll(m,d,ax); s+=np.roll(c,d,ax)*r[...,None]; n+=r
        f=(~m)&(n>0); c[f]=s[f]/n[f][:,None]; m=m|f
    return c
KIND={}
def grow(m,k):
    for _ in range(k): m=m|np.roll(m,1,0)|np.roll(m,-1,0)|np.roll(m,1,1)|np.roll(m,-1,1)
    return m
for n,im in IMG.items():
    c=im[:,:,:3]; h,w=c.shape[:2]; lum=c.mean(2); sat=c.max(2)-c.min(2); yy,xx=np.mgrid[:h,:w]
    dk=(lum<.34)&(sat<.10)
    for _ in range(2): dk=~grow(~dk,1)                              # 細い影の線は除く
    dk=grow(dk,6); kd_=dk.astype(int)
    if n=="front": kd_[((xx-370)/146)**2+((yy-297)/86)**2<1]=2; kd_[(np.abs(xx-(363-60))<34)&(np.abs(yy-108)<18)]=0; kd_[(np.abs(xx-(488-60))<34)&(np.abs(yy-108)<18)]=0
    if n=="left": kd_[(xx>30)&(xx<165)&(yy>232)&(yy<362)]=2; kd_[(np.abs(xx-(988-860))<30)&(np.abs(yy-112)<16)]=0
    if n=="back": kd_[:]=np.where(yy<330,0,kd_); 
    KIND[n]=kd_
PAINT={}
for n,im in IMG.items():
    c=spread(im); h,w=c.shape[:2]; i=bpy.data.images.new("p_"+n,w,h); i.pixels.foreach_set(np.dstack([c,np.ones((h,w),np.float32)])[::-1].astype(np.float32).ravel()); i.pack(); PAINT[n]=i
# ---- 材質: 絵を 3 方向から写す。写せない所は石の色
def projmat():
    m=bpy.data.materials.new("proj"); m.use_nodes=True; t=m.node_tree; b=t.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value=.85; b.inputs["Specular IOR Level"].default_value=.2
    N=t.nodes.new; L=t.links.new; sep=N("ShaderNodeSeparateXYZ"); L(N("ShaderNodeTexCoord").outputs["Object"],sep.inputs[0])
    def ma(op,a,k,c=0):
        q=N("ShaderNodeMath"); q.operation=op
        for i,x in enumerate((a,k,c)):
            if isinstance(x,(int,float)): q.inputs[i].default_value=x
            else: L(x,q.inputs[i])
        return q.outputs[0]
    fill=N("ShaderNodeVertexColor"); fill.layer_name="Col"; g=N("ShaderNodeGamma"); g.inputs[1].default_value=2.2; L(fill.outputs[0],g.inputs[0]); 
    co=N("ShaderNodeTexCoord").outputs["Object"]; nz=N("ShaderNodeTexNoise"); nz.inputs["Scale"].default_value=3; L(co,nz.inputs[0]); ad=N("ShaderNodeVectorMath"); ad.operation="MULTIPLY_ADD"; L(nz.outputs[1],ad.inputs[0]); ad.inputs[1].default_value=(.25,.25,.25); L(co,ad.inputs[2])
    v1=N("ShaderNodeTexVoronoi"); v1.inputs["Scale"].default_value=2.3; L(ad.outputs[0],v1.inputs[0]); v2=N("ShaderNodeTexVoronoi"); v2.feature="DISTANCE_TO_EDGE"; v2.inputs["Scale"].default_value=2.3; L(ad.outputs[0],v2.inputs[0])
    sc_=N("ShaderNodeSeparateColor"); L(v1.outputs["Color"],sc_.inputs[0]); cr=N("ShaderNodeMapRange"); cr.inputs[1].default_value=0; cr.inputs[2].default_value=.035; cr.inputs[3].default_value=.38; cr.inputs[4].default_value=1; L(v2.outputs[0],cr.inputs[0])
    n2=N("ShaderNodeTexNoise"); n2.inputs["Scale"].default_value=14; n2.inputs["Detail"].default_value=6; L(co,n2.inputs[0])
    k=ma("MULTIPLY",ma("MULTIPLY",cr.outputs[0],ma("MULTIPLY_ADD",sc_.outputs[0],.55,.72)),ma("MULTIPLY_ADD",n2.outputs[0],.9,.55)); vs_=N("ShaderNodeVectorMath"); vs_.operation="SCALE"; L(g.outputs[0],vs_.inputs[0]); L(k,vs_.inputs["Scale"]); cur=vs_.outputs[0]
    for n,ax,s,off,g0,wa in (("left","Y",1,1135,462,"ws"),("back","X",-1,430,967,"wb"),("front","X",1,428,462,"wf")):
        X,Y,w,h=CROP[n]; cb=N("ShaderNodeCombineXYZ")
        L(ma("MULTIPLY_ADD",sep.outputs[ax],s*100/w,(off-X)/w),cb.inputs[0]); L(ma("MULTIPLY_ADD",sep.outputs["Z"],100/h,1-(g0-Y)/h),cb.inputs[1])
        i=N("ShaderNodeTexImage"); i.image=PAINT[n]; i.extension="EXTEND"; i.interpolation="Cubic"; L(cb.outputs[0],i.inputs[0])
        at=N("ShaderNodeAttribute"); at.attribute_name=wa; mx=N("ShaderNodeMix"); mx.data_type="RGBA"; L(at.outputs["Fac"],mx.inputs[0]); L(cur,mx.inputs[6]); L(i.outputs[0],mx.inputs[7]); cur=mx.outputs[2]
    L(cur,b.inputs["Base Color"])
    sp=N("ShaderNodeSeparateColor"); L(cur,sp.inputs[0])               # 青緑のひびは光らせる
    gl=ma("MULTIPLY",ma("SUBTRACT",sp.outputs[1],ma("MULTIPLY",sp.outputs[0],1.25)),6); cl=N("ShaderNodeClamp"); L(gl,cl.inputs[0]); L(cur,b.inputs["Emission Color"]); L(ma("MULTIPLY",cl.outputs[0],ma("GREATER_THAN",sp.outputs[2],.12)),b.inputs["Emission Strength"])
    M["proj"]=m
projmat()
def joinup(parts,vox,smooth):
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts: o.select_set(True)
    bpy.context.view_layer.objects.active=parts[0]; bpy.ops.object.join(); o=parts[0]
    m=o.modifiers.new("r","REMESH"); m.mode="VOXEL"; m.voxel_size=vox; bpy.ops.object.modifier_apply(modifier="r")
    if smooth: m=o.modifiers.new("s","SMOOTH"); m.iterations=smooth; m.factor=.5; bpy.ops.object.modifier_apply(modifier="s")
    for p in o.data.polygons: p.use_smooth=True
    return o
def loft(SEC,n=80,e=2/2.2,rows=50):
    Z=[s[0] for s in SEC]; zs=np.linspace(Z[0],Z[-1],rows); vs=[];fs=[]
    for z in zs:
        w,f,b=[float(np.interp(z,Z,[s[k] for s in SEC])) for k in (1,2,3)]; cy,ry=(f+b)/2,(b-f)/2
        for j in range(n):
            a=2*math.pi*j/n; c,s=math.cos(a),math.sin(a); vs.append((w*math.copysign(abs(c)**e,c),cy+ry*math.copysign(abs(s)**e,s),z))
    for i in range(rows-1):
        for j in range(n): fs.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j))
    return obj("body",vs,fs+[tuple(range(n))[::-1],tuple((rows-1)*n+j for j in range(n))])
# ---- 体
SEC=[(.06,1.5,-1.75,1.0),(.22,1.80,-2.10,1.42),(.5,2.05,-2.32,1.78),(.9,2.26,-2.36,2.12),(1.4,2.36,-2.20,2.38),(2.0,2.44,-2.15,2.48),(2.5,2.50,-2.12,2.42),(2.9,2.42,-2.05,2.22),(3.2,2.20,-1.98,1.98),(3.5,1.88,-1.82,1.55),(3.75,1.45,-1.45,1.10),(3.92,.95,-1.05,.70),(3.99,.45,-.6,.3)]
parts=[loft(SEC)]
parts+=[sphere((0,-1.62,3.10),(1.12,.68,.44),STONE,n=16),sphere((0,-1.85,3.26),(.66,.52,.34),STONE,n=14)]
arms=[]
shoulders={}
for sx in (1,-1):
    segments=[]
    ARM=[((1.50,.50,2.72),.64),((2.00,.50,2.48),.74),((2.39,.26,2.20),.80),((2.56,-.10,1.92),.80),((2.60,-.35,1.66),.74)]
    for k in range(len(ARM)-1):
        (p,r),(q,s)=ARM[k],ARM[k+1]
        for t in np.linspace(0,1,5):
            c=Vector(p).lerp(Vector(q),t); rr=r+(s-r)*t; segments.append(sphere(((c.x+.085)*sx,c.y-.14,c.z),(rr*.94,rr,rr*.95),STONE,n=12))
    arm=joinup(segments,.022,6)
    arm.name="Arm.L" if sx>0 else "Arm.R"
    arms.append(arm)
    # Parent without moving mesh coordinates used by the projection shader.
    pivot=bpy.data.objects.new("Shoulder.L" if sx>0 else "Shoulder.R",None)
    sc.collection.objects.link(pivot)
    pivot.location=(sx*1.95,.36,2.55)
    shoulders[sx]=pivot
    arm.parent=pivot
    arm.matrix_parent_inverse=Matrix.Translation(-pivot.location)
body=joinup(parts,.0175,10)
OP=(0,1.66)                                                          # 口の開き
for v in body.data.vertices:
    q=(v.co.x/1.50)**2+((v.co.z-OP[1])/.98)**2
    if v.co.y<-.4 and q<1: v.co.y=max(v.co.y,-.75-.9*q**4)
# 指
fing=[((3.02,-.28,1.50),(.42,.52,.52)),((2.52,-.86,1.60),(.46,.50,.56)),((2.10,-.92,1.56),(.50,.60,.62))]
def rbox(c,s,rot,cols,name,bev=.10):
    A=Matrix.Rotation(rot,3,"Z"); return block(c,A,s,cols,bev,.5,name)
stone=[body,*arms]
for sx in (1,-1):
    f=[rbox((c[0]*sx,c[1],c[2]),(s[0]*1.05,s[1]*1.1,s[2]),(-.5+.35*k)*sx,STONE,"finger",.12) for k,(c,s) in enumerate(fing)]
    for finger in f:
        finger.parent=shoulders[sx]
        finger.matrix_parent_inverse=Matrix.Translation(-shoulders[sx].location)
    stone+=f
    ft=[sphere(((1.40+dx)*sx,-1.42+abs(dx)*.4,.17),(.25,.42,.19),STONE,n=14) for dx in (-.36,0,.36)]+[sphere((1.40*sx,-1.05,.15),(.62,.50,.20),STONE,n=14),sphere((1.50*sx,1.18,.20),(.60,.58,.30),STONE,n=16)]
    stone+=ft
# 口の輪（石の唇）
ringy=lambda x,z:-2.36+1.42*(abs(x)/1.65)**2
def mouth(a):
    x,z=1.56*math.cos(a),1.03*math.sin(a); c=Vector((x,ringy(x,z),z+OP[1])); o=Vector((math.cos(a)/1.56,0,math.sin(a)/1.03)).normalized(); f=Vector((x*.8,-1,0)).normalized(); o=(o-f*o.dot(f)).normalized(); return c,o,f
stone.append(ring(mouth,[(-.17,-1.2,.1),(-.17,.02,.5),(-.12,.07,.6),(.17,.07,.6),(.24,.0,.5),(.24,-1.0,.2)],STONE,"lip",120))
stone.append(rbox((0,-2.36,.62),(1.0,.30,.42),0,STONE,"chin",.05))
# 背中の円い彫り: 外の輪を一段高く
dc=lambda a:(Vector((0,2.40,2.19)),Vector((math.sin(a),0,math.cos(a))),Vector((0,1,0)))
# 祠と岩
for c,s,r in (((-.55,-.05,4.18),(.20,.34,.52),0),((.13,-.05,4.18),(.20,.34,.52),0),((-.21,.16,4.18),(.55,.14,.50),0),((-.20,-.05,4.42),(1.14,.62,.15),0),((-.21,-.05,3.96),(1.35,.80,.16),0),((-1.38,.2,3.82),(.34,.30,.32),.5),((.05,.62,3.96),(.42,.30,.24),.3)): stone.append(rbox(c,s,r,STONE,"shrine",.03))
# ---- 写す: 見えている向きの絵だけを使う
bpy.context.view_layer.update(); dg=bpy.context.evaluated_depsgraph_get()
nose=sphere((0,-2.17,3.36),(.345,.30,.27),DARK,n=60,light=.42)
for v in nose.data.vertices:
    if v.co.y<-2.2: v.co.y+=.11*math.exp(-(((abs(v.co.x)-.13)/.055)**2+((v.co.z-3.33)/.075)**2)**1.5)
claw=[((3.04,-.24,1.30),(2.82,-.34,.18),.225),((2.50,-.84,1.34),(2.38,-.86,.16),.245),((2.08,-1.10,1.30),(2.09,-1.12,.42),.205)]
solid=[nose]
for sx in (1,-1):
    for p,q,r in claw:
        tip=horn((p[0]*sx,p[1],p[2]),(q[0]*sx,q[1],q[2]),r,DARK,(.06*sx,-.19,0),"claw",9,12)
        tip.parent=shoulders[sx]
        tip.matrix_parent_inverse=Matrix.Translation(-shoulders[sx].location)
        solid.append(tip)
zf=lambda y:(462-y)/100
for x,y0,y1,r in ((350,184,250,.25),(427,176,238,.25),(507,184,250,.25),(358,412,344,.27),(425,412,362,.23),(500,412,342,.27)):
    X=(x-428)/100; a=ringy(X,0); u=1 if y1>y0 else -1; solid.append(horn((X,a-.04,zf(y0)),(X*.99,a-.22,zf(y1)),r,STONE,(0,-.05,0),"tooth",10,10))
for o in solid:
    bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.holes_fill(bm,edges=[e for e in bm.edges if e.is_boundary]); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); bm.to_mesh(o.data); bm.free()
    if o.name.startswith("claw"):
        for p in o.data.polygons: p.use_smooth=False
bpy.context.view_layer.update()
allv=[];allf=[]
for o in stone+solid:
    k=len(allv); allv+=[v.co[:] for v in o.data.vertices]; allf+=[[i+k for i in p.vertices] for p in o.data.polygons]
tree=BVHTree.FromPolygons(allv,allf)
def dens(o,vox):
    m=o.modifiers.new("d","REMESH"); m.mode="VOXEL"; m.voxel_size=vox; bpy.context.view_layer.objects.active=o; bpy.ops.object.modifier_apply(modifier="d")
def blurw(me,w,n):
    e=np.empty(len(me.edges)*2,np.int64); me.edges.foreach_get("vertices",e); e=e.reshape(-1,2); deg=np.bincount(e.ravel(),minlength=len(w)).astype(np.float32)+1
    for _ in range(n):
        s=w.copy(); np.add.at(s,e[:,0],w[e[:,1]]); np.add.at(s,e[:,1],w[e[:,0]]); w=s/deg
    return w
from mathutils.kdtree import KDTree
def seeds(o,d):
    pts=[]; vv=o.data.vertices; idx=list(range(len(vv))); rng.shuffle(idx); g={}
    for i in idx:
        c=vv[i].co; k=(int(c.x//d),int(c.y//d),int(c.z//d))
        if any((c-q).length<d for x in (-1,0,1) for y in (-1,0,1) for z in (-1,0,1) for q in g.get((k[0]+x,k[1]+y,k[2]+z),())): continue
        g.setdefault(k,[]).append(c.copy()); pts.append((c.copy(),(vv[i].normal+Vector([rng.uniform(-.17,.17) for _ in range(3)])).normalized()))
    t=KDTree(len(pts)); [t.insert(p,i) for i,(p,_) in enumerate(pts)]; t.balance(); return pts,t
def facets(o,d,fl):                                                    # 欠けた石の面: かけらごとに平らにし、境を少し掘る
    pts,t=seeds(o,d); n=len(o.data.vertices); out=np.zeros(n,np.float32)
    for i,v in enumerate(o.data.vertices):
        (c0,i0,d0),(c1,i1,d1)=t.find_n(v.co,2); pn=pts[i0][1]; h=-(v.co-c0).dot(pn)/max(.4,v.normal.dot(pn)); out[i]=max(-.03,min(.03,h*fl))-.010*math.exp(-((d1-d0)/.018)**2)
    return out
ST=lambda x:np.clip(x,0,1)**2*(3-2*np.clip(x,0,1))
def bx(x,r):
    for ax in (0,1):
        q=np.pad(x,[(r+1,r) if a==ax else (0,0) for a in (0,1)],mode="edge").cumsum(ax,dtype=np.float64); m=x.shape[ax]; x=((np.take(q,range(2*r+1,2*r+1+m),ax)-np.take(q,range(m),ax))/(2*r+1)).astype(np.float32)
    return x
def poly(n,pts):                                                       # 絵の座標の多角形の中=1
    X,Y,_,_=CROP[n]; h,w=IMG[n].shape[:2]; yy,xx=np.mgrid[:h,:w]; xx=xx+X; yy=yy+Y; m=np.zeros((h,w),bool)
    for (x0,y0),(x1,y1) in zip(pts,pts[1:]+pts[:1]):
        if y0!=y1: m^=((yy<y0)!=(yy<y1))&(xx<(x1-x0)*(yy-y0)/(y1-y0)+x0)
    return m.astype(np.float32)
BF=[(200,146),(256,146),(296,200),(268,238),(234,214),(200,202),(148,218),(104,258),(116,226),(140,192)]
BL=[(1026,203),(1094,148),(1184,122),(1289,148),(1342,190),(1378,264),(1357,316),(1315,264),(1236,222),(1131,206),(1039,240)]
BAND={"front":[BF,[(856-x,y) for x,y in BF]],"left":[BL,[(1140,412),(1256,372),(1256,430),(1150,446)],[(1246,350),(1350,326),(1340,385),(1262,424)]],
      "back":[[(x-428+430,y+505-1) for x,y in ()] or [(112,712),(188,642),(292,682),(268,770),(160,722)],[(748,712),(672,642),(568,682),(592,770),(700,722)],[(190,850),(290,822),(332,880),(240,914),(205,900)],[(670,850),(570,822),(528,880),(620,914),(655,900)]]}
HGT={}
for n_,im in IMG.items():                                              # 絵から高さ: 暗い床は掘り、帯と輪は持ち上げる
    c=im[:,:,:3]; L=c@np.array([.3,.59,.11],np.float32); X,Y,_,_=CROP[n_]; l1=bx(bx(L,1),1)
    flr=ST((bx(L,11)-l1-.035)/.070); fine=np.clip((bx(L,4)-l1)/.10,0,1)
    teal=ST(((c[...,1]-c[...,0]*1.2)/.12))*(c[...,2]>c[...,0]); H=-.040*np.maximum(flr,0)-.005*fine-.050*bx(teal.astype(np.float32),1)
    for q in BAND[n_]: H+=.075*ST(bx(poly(n_,q),2)*1.0)
    lich=((c[...,2]>c[...,0]*.93)&(c[...,1]>=c[...,0]*.98)&(L>.25)&(teal<.2)); green=(c[...,1]>c[...,0]*1.0)&(c[...,2]<c[...,1]*.72)&(L>.18)
    pt=np.clip((bx((lich|green).astype(np.float32),2)-.5)*3,0,1); H=H*(1-pt)+pt*(.045+.10*(L-bx(L,3)))
    if n_=="back":
        yy,xx=np.mgrid[:L.shape[0],:L.shape[1]]; ex=np.abs(xx+X-431)*1.92; ey=np.abs(yy+Y-748)*1.92; R=np.hypot(xx+X-430,yy+Y-748)/100; bo=lambda a,b:(ex<a)&(ey<b)
        em=(bo(31,166)|bo(78,112)|bo(126,71)|bo(179,29))&~(bo(54,80)|bo(92,40)); em&=~((ex<6)|(ey<6)); em=ST(bx(em.astype(np.float32),1)*1.6-.3)
        inn=ST((1.13-R)/.05); H=H*(1-inn)+inn*(-.150+.125*em-.012*fine)+.090*ST((R-1.12)/.03)*ST((1.42-R)/.04)*ST((l1-.36)/.10)
    HGT[n_]=H
def samb(im,u,v):                                                      # なめらかに読む
    h,w=im.shape; u=np.clip(u,0,w-1.001); v=np.clip(v,0,h-1.001); i=u.astype(int); j=v.astype(int); a=u-i; b=v-j
    return (im[j,i]*(1-a)+im[j,i+1]*a)*(1-b)+(im[j+1,i]*(1-a)+im[j+1,i+1]*a)*b
SOL={}
for o in solid:
    SOL[o.name]=DARK if not o.name.startswith('tooth') else STONE
for o in stone+solid:
    big=o is body or o in arms
    if not big and not o.name.startswith(("lip","claw","tooth")): dens(o,.017)
    elif not big:
        m=o.modifiers.new("d","SUBSURF"); m.subdivision_type="SIMPLE"; m.levels=2; bpy.context.view_layer.objects.active=o; bpy.ops.object.modifier_apply(modifier="d")
    me=o.data; n=len(me.vertices); P=np.empty(n*3,np.float32); me.vertices.foreach_get("co",P); P=P.reshape(-1,3); NN=np.empty(n*3,np.float32); me.vertex_normals.foreach_get("vector",NN); NN=NN.reshape(-1,3)
    if o.name not in SOL:                                              # 面の細かい段をならす
        for q in range(3): P[:,q]=blurw(me,P[:,q],8 if big else 3)
        me.vertices.foreach_set("co",P.ravel()); me.update(); me.vertex_normals.foreach_get("vector",(tmp:=np.empty(n*3,np.float32))); NN=tmp.reshape(-1,3)
        NN=np.stack([blurw(me,NN[:,q],14 if big else 4) for q in range(3)],1); NN/=np.linalg.norm(NN,axis=1)[:,None]+1e-6
    out={}
    for wa,im,d in (("wf","front",(0,-1,0)),("ws","left",None),("wb","back",(0,1,0))):
        dv=np.array(d,np.float32)[None].repeat(n,0) if d else np.stack([np.where(P[:,0]>=0,1,-1),np.zeros(n),np.zeros(n)],1).astype(np.float32)
        c=(NN*dv).sum(1); w=np.clip((c-.12)/.30,0,1); idx=np.where(w>0)[0]
        u,v=pix(im,P); al=sample(IMG[im],u,v)[:,3]; w*=al>.5; kind=sample(KIND[im],u,v)
        w*=(kind==1) if SOL.get(o.name) is DARK else (kind==0)          # 爪と鼻の絵は爪と鼻にだけ、リールの絵は石に写さない
        for i in idx:
            if w[i]<=0: continue
            if tree.ray_cast(Vector(P[i])+Vector(NN[i])*(.05 if o.name not in SOL else .02)+Vector(dv[i])*.03,Vector(dv[i]))[0] is not None: w[i]=0
        out[wa]=(w,c)
        lum=sample(LUM[im],u,v) if "LUM" in globals() else None
    # 正面・背面は、横より向いている所だけ
    f,cf=out["wf"]; s,cs=out["ws"]; b,cb=out["wb"]
    f=f*np.clip((cf-cs)/.25+.75,0,1); b=b*np.clip((cb-cs)/.25+.75,0,1)
    k=6 if big else 2
    for name,w in (("wf",blurw(me,f,k)*(f>0)),("ws",blurw(me,s,k)*(s>0)),("wb",blurw(me,b,k)*(b>0))):
        at=me.attributes.new(name,"FLOAT","POINT"); at.data.foreach_set("value",w.astype(np.float32))
    # 彫りの段差: 絵の、まわりより暗い所を内側へ
    disp=np.zeros(n,np.float32); left=np.ones(n,np.float32)
    for im,w in (("front",f),("back",b),("left",s)):
        u,v=pix(im,P); w=np.minimum(w,left); left-=w; disp+=samb(HGT[im],u,v)*w
    seen=np.clip(1-left,0,1); disp=blurw(me,disp,2); own=o.name in SOL
    if not own: disp+=blurw(me,facets(o,.40 if big else .28,.48),2)*(1-.55*seen)
    me.vertices.foreach_set("co",(P+NN*(disp*(0 if o.name.startswith(("claw","tooth")) else .78 if big else .30 if own or o.name.startswith("shrine") else .6))[:,None]).ravel())
    up=NN[:,2]; rr=(.68 if o.name.startswith("tooth") else .42)+.16*up+.05*np.sin(P[:,0]*5+P[:,2]*7); cols=np.array([(*ramp(SOL.get(o.name,STONE),float(x)),1) for x in rr],np.float32)
    a=me.color_attributes.get("Col") or me.color_attributes.new("Col","FLOAT_COLOR","POINT"); a.data.foreach_set("color",cols.ravel())
    me.materials.clear(); me.materials.append(M["paint" if own else "proj"]); me.update()
    for p in me.polygons: p.use_smooth=not o.name.startswith("claw")
# ---- リール
M["reel"].node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value=.38
def uvf(x,z): return ((428+x*100)-60)/750,1-(462-z*100)/475
# Three sealed drums on local X axes. Repeat the available 7 art on
# the reverse half. Assign UV per loop so the seams stay welded.
def drum(px0,px1,k):
    xmid=((px0+px1)*.5-428)/100
    width=(px1-px0)/100-.012
    n=96
    verts=[]
    faces=[]
    coords=[]
    for i in range(5):
        x=width*(i/4-.5)
        radius=.76-.06*xmid**2-(.035 if i in (0,4) else 0)
        for j in range(n):
            a=math.tau*j/n
            verts.append((x,-radius*math.cos(a),radius*math.sin(a)))
    for i in range(4):
        for j in range(n):
            a=i*n+j
            b=i*n+(j+1)%n
            faces.append((a,a+n,b+n,b))
            t=(j+n//4)%(n//2)-n//4
            for col,row in ((i,t),(i+1,t),(i+1,t+1),(i,t+1)):
                coords.append(uvf(xmid+width*(col/4-.5),1.63+.61*math.sin(math.tau*row/n)))
    faces.extend([tuple(range(n)),tuple(reversed(range(4*n,5*n)))])
    coords.extend([uvf(xmid-width*.48,1.63)]*(2*n))
    o=obj("reel%d"%k,verts,faces,mat="reel")
    o.location=(xmid,-1.56+.24*xmid**2,1.63)
    layer=o.data.uv_layers.new(name="UV")
    for loop,uv in zip(layer.data,coords):
        loop.uv=uv
    for face in list(o.data.polygons)[-2:]:
        face.use_smooth=False

for k,(a,b) in enumerate(((316,391),(391,470),(470,552)),1):
    drum(a,b,k)
sphere((.02,-.70,1.63),(1.52,.68,.74),IRON,n=30,light=.12)
# 鼻の穴・目
# 苔・根・花
bt=BVHTree.FromObject(body,bpy.context.evaluated_depsgraph_get())
PROF=((0,.45,.0),(.22,.85,.55),(.48,1,.85),(.74,.80,.95),(.92,.42,.85),(1,0,.7))
def leaf(p,dirv,nrm,L,W,lift):
    s=dirv.cross(nrm).normalized(); k=len(lv); up=nrm*lift; m=len(PROF)
    for t,w,h in PROF:
        c=p+dirv*L*t+up*h
        if w==0: lv.append(c)
        else: lv.extend((c-s*W*w*.5-nrm*W*.10,c-s*W*w*.27+nrm*W*.04,c+nrm*W*.02,c+s*W*w*.27+nrm*W*.04,c+s*W*w*.5-nrm*W*.10))
    for r in range(m-2):
        for q in range(4): lf.append((k+r*5+q,k+r*5+q+1,k+r*5+q+6,k+r*5+q+5))
    e=k+(m-2)*5
    for q in range(4): lf.append((e+q,e+q+1,e+5))
lv=[];lf=[];lc=[]
def tuft(h,nn,sc_):
    k0=len(lv); a=rng.uniform(0,6.283); d=Vector((math.cos(a),math.sin(a),0)); d=(d-nn*d.dot(nn)).normalized(); leaf(h,(d+nn*rng.uniform(.25,.9)).normalized(),(nn-d*.5).normalized(),.13*sc_,.085*sc_,.02); q=ramp(MOSS,rng.uniform(.30,.80)); lc.extend([q]*(len(lv)-k0))
for _ in range(5200):
    a=rng.uniform(0,2*math.pi); q=rng.uniform(0,1)**.55*(1.12+.25*math.sin(a*5)+.16*math.sin(a*11)); x,y=q*math.cos(a)*1.05,q*math.sin(a)*.95+.15
    if y<-.80: continue
    h=bt.ray_cast(Vector((x,y,6)),Vector((0,0,-1)))
    if h[0]: tuft(h[0]+Vector((0,0,.05*rng.random()+.05*max(0,math.sin(x*7)*math.cos(y*8)))),h[1],rng.uniform(.8,1.3))
for _ in range(700): tuft(Vector((rng.uniform(-.77,.37),rng.uniform(-.36,.27),4.475+rng.uniform(0,.03))),Vector((0,0,1)),rng.uniform(.7,1.1))
obj("mossy",lv,lf,lc)
def tube(pts,r0,r1,cols):
    q=path(pts,36); vs=[];fs=[];co=[];n=7
    for i,p in enumerate(q):
        h,nn,_,_=bt.find_nearest(p); p=h+nn*.03; r=r0+(r1-r0)*i/len(q)
        t=(q[min(i+1,len(q)-1)]-q[max(i-1,0)]).normalized(); s=t.cross(nn).normalized(); m=s.cross(t)
        for j in range(n): a=2*math.pi*j/n; d=s*math.cos(a)+m*math.sin(a); vs.append(p+d*r); co.append(ramp(cols,.42+.3*d.z+.1*math.sin(i*.9+j)))
    for i in range(len(q)-1):
        for j in range(n): fs.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j))
    obj("root",vs,fs,co)
for sx in (1,-1):
    tube([(.95*sx,.05,3.9),(1.45*sx,-.15,3.6),(1.75*sx,-.35,3.3),(1.95*sx,-.45,2.95)],.07,.02,WOODY); tube([(1.0*sx,.1,3.9),(1.5*sx,.15,3.6),(1.95*sx,.05,3.25),(2.2*sx,.2,2.8)],.075,.02,WOODY); tube([(1.45*sx,-.12,3.6),(1.62*sx,-.55,3.35),(1.7*sx,-.8,3.0)],.045,.015,WOODY)
    tube([(.8*sx,.6,3.85),(1.3*sx,.9,3.5),(1.7*sx,1.0,3.1)],.06,.02,WOODY)
for x,y,h in ((.62,-.05,.48),(.78,.05,.40)):
    z=4.0; obj("stem",[(x-.012,y,z-.2),(x+.012,y,z-.2),(x,y+.012,z+h-.12)],[(0,1,2)],[MOSS[1]]*3)
    for k in range(5): a=k*1.257; sphere((x+.052*math.cos(a),y-.02,z+h-.12+.052*math.sin(a)),(.040,.020,.040),[(.95,.70,.08)]*4,"petal",6)
    for k in range(5): a=k*1.3; obj("blade",[(x-.02,y,z-.15),(x+.02,y,z-.15),(x+.17*math.cos(a),y+.17*math.sin(a),z+.14)],[(0,1,2)],[MOSS[1],MOSS[1],MOSS[3]])
G=[(.02,.25,.25),(.08,.62,.56),(.22,.85,.76),(.75,1,.95)]
pts=[(0,.24),(.22,0),(0,-.24),(-.22,0)]; vs=[];fs=[];co=[]
for i in range(4):
    a,b=pts[i],pts[(i+1)%4]; k=len(vs); vs+=[(a[0],2.44,2.19+a[1]),(b[0],2.44,2.19+b[1]),(0,2.62,2.19)]; co+=[ramp(G,.45+.3*math.sin(i*2.3+1))]*3; fs.append((k,k+1,k+2))
obj("gem",vs,fs,co,smooth=False)
print("頂点",sum(len(o.data.vertices) for o in sc.objects if o.type=="MESH"))
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=D+"stone.blend")
r=src[src.index("# ---- 絵と同じ向きで撮る"):]; r=r[:r.index('shot("front"')]; exec(r)
import _cycles
sc.cycles.use_denoising=bool(getattr(_cycles,"with_openimagedenoise",False))
sc.cycles.samples=int(os.environ.get("MOL_SAMPLES","16")); w.node_tree.nodes["Background"].inputs[1].default_value=.72; key.data.energy=1.55
shot("front",750,475,(.07,-20,4.62-2.375),0,7.5); shot("left",550,475,(20,0,4.62-2.375),90,5.5); shot("back",750,480,(-.05,20,4.62-2.40),180,7.5); shot("right",550,480,(-20,-.30,4.62-2.40),-90,5.5)
exec(src[src.index('cam.data.type="PERSP"'):])

clay=bpy.data.materials.new("clay"); clay.use_nodes=True; b=clay.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value=(.50,.47,.44,1); b.inputs["Roughness"].default_value=.75; bpy.context.view_layer.material_override=clay
key.data.angle=.08; key.data.energy=2.6; w.node_tree.nodes["Background"].inputs[1].default_value=.42
persp("ca",18,3.4); persp("cb",-150,4.0)

