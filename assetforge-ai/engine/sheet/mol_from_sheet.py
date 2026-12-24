"""四面図からモルを組む（試作）。1 単位 = 絵の 100 画素。-y が正面、+x が本人の左。"""
import bpy, bmesh, math, os, random, sys
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
D=os.path.abspath(sys.argv[sys.argv.index("--")+1])+"/"      # cut_sheet.py の出力がある作業フォルダ
random.seed(4); rng=np.random.default_rng(4)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
FUR=[(.045,.070,.105),(.115,.175,.245),(.190,.285,.370),(.33,.46,.55)]
CREAM=[(.50,.38,.27),(.72,.58,.44),(.84,.72,.57),(.92,.82,.68)]
BONE=[(.42,.30,.19),(.70,.57,.41),(.85,.74,.57),(.95,.88,.74)]
GOLD=[(.20,.13,.07),(.42,.29,.14),(.60,.43,.21),(.86,.67,.38)]
IRON=[(.08,.07,.07),(.17,.15,.14),(.24,.21,.19),(.36,.32,.28)]
HIDE=[(.14,.07,.05),(.27,.15,.11),(.36,.21,.15),(.50,.32,.23)]
SKIN=[(.36,.17,.14),(.66,.36,.30),(.80,.48,.40),(.92,.66,.56)]
def ramp(c,t):
    t=min(max(t,0),1)*3; i=min(int(t),2); return tuple(c[i][k]+(c[i+1][k]-c[i][k])*(t-i) for k in range(3))
def obj(name,vs,fs,cols=None,smooth=True,mat="paint",uv=None):
    me=bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in vs],[],fs); me.update()
    o=bpy.data.objects.new(name,me); sc.collection.objects.link(o)
    if cols is not None:
        a=me.color_attributes.new("Col","FLOAT_COLOR","POINT"); a.data.foreach_set("color",np.array([(*c,1) for c in cols],np.float32).ravel())
    for p in me.polygons: p.use_smooth=smooth
    if uv is not None:
        l=me.uv_layers.new(name="UV"); 
        for lp in me.loops: l.data[lp.index].uv=uv[lp.vertex_index]
    me.materials.append(M[mat]); return o
M={}
def mats():
    for n in ("paint","reel","disc"):
        m=bpy.data.materials.new(n); m.use_nodes=True; t=m.node_tree; b=t.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value=.75; b.inputs["Specular IOR Level"].default_value=.25
        if n=="paint":
            c=t.nodes.new("ShaderNodeVertexColor"); c.layer_name="Col"; g=t.nodes.new("ShaderNodeGamma"); g.inputs[1].default_value=2.2; t.links.new(c.outputs[0],g.inputs[0]); 
            geo=t.nodes.new("ShaderNodeTexCoord"); no=t.nodes.new("ShaderNodeTexNoise"); no.inputs["Scale"].default_value=2.6; no.inputs["Detail"].default_value=5; no.inputs["Roughness"].default_value=.65; t.links.new(geo.outputs["Object"],no.inputs[0])
            mr=t.nodes.new("ShaderNodeMapRange"); mr.inputs[1].default_value=.33; mr.inputs[2].default_value=.67; mr.inputs[3].default_value=.62; mr.inputs[4].default_value=1.22; t.links.new(no.outputs[0],mr.inputs[0])
            ao=t.nodes.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value=.28; ao.samples=8; am=t.nodes.new("ShaderNodeMapRange"); am.inputs[1].default_value=.15; am.inputs[2].default_value=.85; am.inputs[3].default_value=.42; am.inputs[4].default_value=1.08; t.links.new(ao.outputs["AO"],am.inputs[0])
            mu=t.nodes.new("ShaderNodeMath"); mu.operation="MULTIPLY"; t.links.new(mr.outputs[0],mu.inputs[0]); t.links.new(am.outputs[0],mu.inputs[1])
            vm=t.nodes.new("ShaderNodeVectorMath"); vm.operation="SCALE"; t.links.new(g.outputs[0],vm.inputs[0]); t.links.new(mu.outputs[0],vm.inputs["Scale"]); t.links.new(vm.outputs[0],b.inputs["Base Color"])
        else:
            i=t.nodes.new("ShaderNodeTexImage"); i.image=bpy.data.images.load(D+("front" if n=="reel" else "back")+".png"); i.interpolation="Cubic"; t.links.new(i.outputs[0],b.inputs["Base Color"])
            if n=="reel": t.links.new(i.outputs[0],b.inputs["Emission Color"]); b.inputs["Emission Strength"].default_value=.35
        M[n]=m
mats()
fuv=lambda x,z:((x*100+435-60)/750,(462-z*100)/475)     # 正面の絵での位置
def uvf(x,z): u,v=fuv(x,z); return u,1-v
def uvb(x,z): return ((437-x*100)-60)/750,1-((967-z*100)-505)/480
def sphere(c,r,cols,name="ball",n=24,rot=None,light=.5):
    vs=[];fs=[];co=[]
    for i in range(n+1):
        a=math.pi*i/n
        for j in range(n*2):
            b=math.pi*j/n; d=Vector((math.sin(a)*math.cos(b),math.sin(a)*math.sin(b),math.cos(a))); p=Vector([d[k]*r[k] for k in range(3)])
            if rot: p=rot@p; d=rot@d
            vs.append(p+Vector(c)); co.append(ramp(cols,light+.28*d.z))
    m=n*2
    for i in range(n):
        for j in range(m): fs.append((i*m+j,(i+1)*m+j,(i+1)*m+(j+1)%m,i*m+(j+1)%m))
    return obj(name,vs,fs,co)
# ---- 体: 断面を重ねた 1 つのなめらかな形に、腕と尻尾を溶かし込む
SEC=[(.14,1.45,-1.05,1.05),(.38,1.95,-1.58,1.42),(.8,2.17,-1.84,1.64),(1.6,2.20,-1.88,1.72),(2.4,2.08,-1.78,1.68),(3.0,1.95,-1.68,1.50),(3.4,1.78,-1.64,1.28),(3.8,1.44,-1.50,.96),(4.08,1.04,-1.16,.60),(4.26,.62,-.74,.24),(4.36,.15,-.40,-.05)]
Z=[s[0] for s in SEC]
def sec(z): return [float(np.interp(z,Z,[s[k] for s in SEC])) for k in (1,2,3)]
vs=[];fs=[];n=64;zs=np.linspace(.14,4.36,46)
for z in zs:
    w,f,b=sec(z); cy,ry=(f+b)/2,(b-f)/2
    for j in range(n):
        a=2*math.pi*j/n; c,s=math.cos(a),math.sin(a); e=2/2.25
        vs.append((w*math.copysign(abs(c)**e,c),cy+ry*math.copysign(abs(s)**e,s),z))
for i in range(len(zs)-1):
    for j in range(n): fs.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j))
fs+= [tuple(range(n))[::-1],tuple((len(zs)-1)*n+j for j in range(n))]
body=obj("body",vs,fs)
ARM=[((1.72,.12,2.98),.55),((2.05,.05,2.62),.75),((2.33,-.02,2.25),.79),((2.55,-.12,1.95),.72),((2.62,-.22,1.70),.60)]
parts=[body]
for sx in (1,-1):
    for k in range(len(ARM)-1):
        (p,r),(q,s)=ARM[k],ARM[k+1]
        for t in np.linspace(0,1,5): 
            c=Vector(p).lerp(Vector(q),t); rr=r+(s-r)*t; parts.append(sphere((c.x*sx,c.y,c.z),(rr*.92,rr*1.05,rr),FUR,n=12))
parts.append(sphere((0,-1.66,3.42),(.98,.60,.42),FUR,n=14)); parts+=[sphere((0,-1.30-.17*k,3.68+.015*k),(.88-.115*k,.46,.50-.055*k),FUR,n=12) for k in range(5)]      # 口もと
parts.append(sphere((0,1.62,.42),(.30,.42,.30),FUR,n=12)); parts.append(sphere((0,1.92,.22),(.18,.26,.16),FUR,n=12))
bpy.ops.object.select_all(action="DESELECT")
for o in parts: o.select_set(True)
bpy.context.view_layer.objects.active=body; bpy.ops.object.join()
m=body.modifiers.new("r","REMESH"); m.mode="VOXEL"; m.voxel_size=.055
m=body.modifiers.new("s","SMOOTH"); m.iterations=14; m.factor=.5
bpy.ops.object.modifier_apply(modifier="r"); bpy.ops.object.modifier_apply(modifier="s")
for v in body.data.vertices:
    q=(v.co.x/1.42)**2+((v.co.z-1.72)/1.08)**2
    if v.co.y<-.5 and q<1: v.co.y=max(v.co.y,-.95+.9*q**4*-1)
bvh=BVHTree.FromObject(body,bpy.context.evaluated_depsgraph_get())
# ---- 部品の位置
RC=Vector((0,0,1.72)); RW,RH=1.55,1.20
ringy=lambda x,z:-2.18+.95*(abs(x)/1.72)**2+.10*((z-1.72)/1.4)**2
def near_ring(p): return p.y<-.6 and (p.x/1.62)**2+((p.z-1.72)/1.30)**2<1
def near_disc(p): return p.y>1.0 and p.x**2+(p.z-2.42)**2<1.40**2
STR=[[(1.42,-1.62,2.72),(1.75,-1.25,3.15),(2.0,-.55,3.45),(2.0,.25,3.55),(1.85,.95,3.35),(1.45,1.5,3.0),(1.05,1.85,2.85)],
     [(1.5,-1.5,1.05),(2.2,-.7,.95),(2.35,.1,.98),(2.2,.75,1.12),(1.75,1.45,1.42),(1.15,1.85,1.72)]]
def path(pts,n=60):
    P=[Vector(p) for p in pts]; P=[P[0]*2-P[1]]+P+[P[-1]*2-P[-2]]; out=[]
    for i in range(1,len(P)-2):
        for t in np.linspace(0,1,n//(len(P)-3),endpoint=False):
            a,b,c,d=P[i-1:i+3]; out.append(.5*((2*b)+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    return out+[P[-2]]
STRAPS=[]
for s in STR:
    for sx in (1,-1):
        q=[]
        for p in path([(x*sx,y,z) for x,y,z in s]):
            h,nn,_,_=bvh.find_nearest(p); q.append((h+nn*.17,nn))
        for _ in range(6):
            q=[q[0]]+[((q[i-1][0]+q[i][0]*2+q[i+1][0])/4,(q[i-1][1]+q[i][1]*2+q[i+1][1]).normalized()) for i in range(1,len(q)-1)]+[q[-1]]
        STRAPS.append(q)
strap_pts=[p for q in STRAPS for p,_ in q]
from mathutils.kdtree import KDTree
kd=KDTree(len(strap_pts)); [kd.insert(p,i) for i,p in enumerate(strap_pts)]; kd.balance()
# ---- 地の毛の色と、葉のような毛の束
def furcol(p,nn,t): 
    k=.30+.26*max(0,nn.z)+.10*(p.z/4.5); return ramp(FUR,k*.55+t)
me=body.data; a=me.color_attributes.get("Col") or me.color_attributes.new("Col","FLOAT_COLOR","POINT")
cream=lambda p:p.y<-1.35 and (p.x/.98)**2+((p.z-3.36)/.42)**2<1
a.data.foreach_set("color",np.array([(*(ramp(CREAM,.62+.5*(v.co.z-3.4)) if cream(v.co) else ramp(FUR,.14)),1) for v in me.vertices],np.float32).ravel())
tri=[p for p in me.polygons]; ar=np.array([p.area for p in tri]); cand=rng.choice(len(tri),26000,p=ar/ar.sum())
grid={}; placed=[]
def ok(p,r):
    k=tuple(int(math.floor(c/.35)) for c in p)
    for i in (-1,0,1):
        for j in (-1,0,1):
            for l in (-1,0,1):
                for q in grid.get((k[0]+i,k[1]+j,k[2]+l),()):
                    if (q-p).length<r: return False
    grid.setdefault(k,[]).append(p); return True
V=[];F=[];C=[]
W=[.50,.90,1.0,.80,.44,.02]; L=[0,.18,.38,.62,.83,1.0]; UP=[-.05,.01,.045,.068,.078,.072]
for ci in cand:
    f=tri[ci]; p=f.center.copy(); nn=f.normal.copy()
    if p.z<.42 or near_ring(p) or near_disc(p): continue
    cr=cream(p); arm=abs(p.x)>1.95 and p.z>1.3
    if kd.find(p)[2]<.21: continue
    if cr and ((p.x/.98)**2+((p.z-3.36)/.42)**2<.60 or p.z>3.55): continue
    size=(.20 if cr else .33 if p.z>3.35 else .54 if arm else .48)
    if not ok(p,size*(.36 if cr else .33)): continue
    head=np.clip((p.z-2.9)/.8,0,1)*(p.y<1.0)
    down=Vector((0,0,-1)); away=(p-Vector((0,-2.1,3.6)))
    d=(down*(1-head)+away.normalized()*head*1.2)+Vector((p.x*.10,0,0))+Vector(rng.normal(0,.10,3))
    d=(d-nn*d.dot(nn)); 
    if d.length<.05: d=Vector((0,1,0))-nn*nn.y
    d.normalize(); s=d.cross(nn).normalized(); ln=size*rng.uniform(1.15,1.55); wd=size*rng.uniform(.44,.60); tone=rng.uniform(-.05,.07)
    b=len(V)
    for k in range(6):
        cpt=p+d*(L[k]*ln-.25*ln)
        h,hn,_,_=bvh.find_nearest(cpt); base=h+hn*(UP[k]*size*2.4+.012)
        for e,(u,rid) in enumerate(((-1,0),(0,.16),(1,0))):
            V.append(base+s*u*W[k]*wd*.5*1.15+hn*rid*wd*W[k]*.5)
            t=-.04+.44*L[k]**1.2+tone+(.10 if e==1 else -.07 if e==0 else .02)
            C.append(ramp(CREAM,.42+.4*L[k]+tone) if cr else furcol(p,hn,t))
    for k in range(5):
        for e in (0,1): F.append((b+k*3+e,b+k*3+e+1,b+k*3+e+4,b+k*3+e+3))
obj("fur",V,F,C,smooth=True); print("tufts",len(V)//18)
# ---- 金具と革
def ribbon(q,w,th,cols):
    vs=[];fs=[];co=[]
    for i,(p,nn) in enumerate(q):
        t=(q[min(i+1,len(q)-1)][0]-q[max(i-1,0)][0]).normalized(); s=t.cross(nn).normalized(); nn=s.cross(t)
        for u,h,l in ((-1,-.5,.1),(-1,.75,.75),(-.84,1,.8),(-.76,.8,.25),(.76,.8,.25),(.84,1,.8),(1,.75,.6),(1,-.5,.1)):
            if u in (-.76,.76): pass
            vs.append(p+s*u*w+nn*h*th); co.append(ramp(cols,l if abs(u)!=.76 else .42+.14*nn.z))
    for i in range(len(q)-1):
        for k in range(8): fs.append((i*8+k,i*8+(k+1)%8,(i+1)*8+(k+1)%8,(i+1)*8+k))
    return obj("strap",vs,fs,co,smooth=False)
def block(c,ax,sz,cols,bev=.03,l=.5,name="block"):
    bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1)
    for v in bm.verts: v.co=Vector([v.co[i]*sz[i] for i in range(3)])
    bmesh.ops.bevel(bm,geom=bm.edges[:],offset=bev,segments=2,affect="EDGES")
    vs=[ax@v.co+Vector(c) for v in bm.verts]; hi=max(sz)/2
    co=[]
    for v in bm.verts:
        e=sum(abs(v.co[i])>sz[i]/2-bev*1.05 for i in range(3)); co.append(ramp(cols,l+(.25 if e==2 else 0)+.12*(ax@v.co).z/hi))
    fs=[[v.index for v in f.verts] for f in bm.faces]; bm.free(); return obj(name,vs,fs,co,smooth=False)
def frame(p,t,nn):
    s=t.cross(nn).normalized(); nn=s.cross(t).normalized(); return Matrix((t,s,nn)).transposed()
def buckle(q,i,w):
    p,nn=q[i]; t=(q[i+1][0]-q[i-1][0]).normalized(); A=frame(p,t,nn); c=p+A.col[2]*.09
    for u in (-1,1): block(c+A.col[0]*u*.17,A,(.075,w*2+.20,.10),GOLD,.02,.6); block(c+A.col[1]*u*(w+.065),A,(.40,.075,.10),GOLD,.02,.6)
def rivet(p,nn,r=.045,cols=GOLD): sphere(p,(r,r,r),cols,n=6,light=.65)
for k,q in enumerate(STRAPS):
    w=.17 if k<2 else .15; ribbon(q,w,.05,HIDE)
    for i in ((14,34) if k<2 else (32,)): buckle(q,i,w)
    for i in ((8,22,28,44) if k<2 else (22,42)): rivet(q[i][0]+q[i][1]*.06,q[i][1])
def ring(fc,prof,cols,name,n=96,smooth=False):
    """fc(a)->中心, 外向き, 前向き。prof=[(外へ,前へ,明るさ)]"""
    vs=[];fs=[];co=[];m=len(prof)
    for j in range(n):
        c,o,f=fc(2*math.pi*j/n)
        for u,h,l in prof: vs.append(c+o*u+f*h); co.append(ramp(cols,l+.10*o.z))
    for j in range(n):
        for k in range(m): fs.append((j*m+k,j*m+(k+1)%m,((j+1)%n)*m+(k+1)%m,((j+1)%n)*m+k))
    return obj(name,vs,fs,co,smooth=smooth)
def mouth(a):
    x,z=RW*math.cos(a),RH*math.sin(a); c=Vector((x,ringy(x,z+1.72),z+1.72)); o=Vector((math.cos(a)/RW,0,math.sin(a)/RH)).normalized()
    f=Vector((x*.62,-1,0)).normalized(); o=(o-f*o.dot(f)).normalized(); return c,o,f
ring(mouth,[(-.20,-.95,.02),(-.20,.05,.30),(-.17,.10,.75),(-.12,.05,.30),(.08,.05,.36),(.13,.12,.80),(.18,.06,.5),(.10,-.95,.10)],GOLD,"mouth")
for a in (.02,.52,.98,2.16,2.62,3.12,3.72,4.18,5.24,5.70):
    c,o,f=mouth(a); t=o.cross(f); block(c+o*.20-f*.08,Matrix((t,o,f)).transposed(),(.34,.20,.34),GOLD,.035,.45)
for a in np.arange(12)*math.pi/6+.26: c,o,f=mouth(a); rivet(c+f*.07,f,.05)
# 口の中と 3 本のリール
vs=[(0,-1.00,1.72)];co=[(.05,.03,.02)]
for j in range(64): c,o,f=mouth(2*math.pi*j/64); vs.append(c-o*.12-f*.80); co.append((.06,.035,.02))
obj("hole",vs,[(0,1+j,1+(j+1)%64) for j in range(64)],co)
def drum(cx,cy,yaw,wd,r=.72,cz=1.745):
    R=Matrix.Rotation(yaw,3,"Z"); vs=[];uv=[];fs=[];n=40
    for i,x in enumerate(np.linspace(-wd/2,wd/2,7)):
        for j in range(n+1):
            a=-math.pi*.62+math.pi*1.24*j/n; p=R@Vector((x,-r*math.cos(a),0))+Vector((cx,cy,cz+r*math.sin(a))); vs.append(p)
            uv.append(uvf(cx+x*.80/wd,1.745+.68*np.clip(a/(math.pi*.5),-1,1)))
    for i in range(6):
        for j in range(n): fs.append((i*(n+1)+j,i*(n+1)+j+1,(i+1)*(n+1)+j+1,(i+1)*(n+1)+j))
    obj("drum",vs,fs,mat="reel",uv=uv)
    for x in (-wd/2,wd/2):
        c=R@Vector((x,0,0))+Vector((cx,cy,cz)); ax=R@Vector((1,0,0))
        ring(lambda a:(c,R@Vector((0,-math.cos(a),0))+Vector((0,0,math.sin(a))),ax),[(0,-.03,.05),(.55,-.03,.15),(.75,-.04,.55),(.78,0,.85),(.75,.04,.55),(.55,.03,.15),(0,.03,.05)],GOLD,"rim",48)
drum(.085,-1.62,0,.80); drum(-.715,-1.53,-.30,.84); drum(.885,-1.53,.30,.84)
sphere((.08,-1.12,1.74),(1.36,.74,.84),IRON,n=28,light=.22)
for sx in (-1,1): sphere((sx*1.18+.08,-1.20,1.74),(.26,.42,.68),IRON,n=18,light=.35)
# 牙と爪
def horn(p,q,r,cols,bend,name="horn",n=14,m=12):
    p,q=Vector(p),Vector(q); ax=(q-p); ln=ax.length; ax.normalize(); s=ax.orthogonal().normalized(); t=ax.cross(s); vs=[];fs=[];co=[]
    for i in range(m+1):
        u=i/m; rr=r*(1-u**2.1)**.8*(.86+.5*u*(1-u))+.004; c=p.lerp(q,u)+Vector(bend)*math.sin(math.pi*u)
        for j in range(n):
            a=2*math.pi*j/n; d=s*math.cos(a)+t*math.sin(a); vs.append(c+d*rr); g=.10 if j%4==0 else 0
            co.append(ramp(cols,.12+.62*min(1,u*2.6)+.12*d.z-g*(1-u)*.8))
    for i in range(m):
        for j in range(n): fs.append((i*n+j,(i+1)*n+j,(i+1)*n+(j+1)%n,i*n+(j+1)%n))
    return obj(name,vs,fs,co)
zf=lambda y:(462-y)/100; xf=lambda x:(x-437)/100
for x,y0,y1,r in ((328,190,252,.13),(376,178,236,.13),(505,178,233,.13),(549,195,252,.13),(333,392,326,.14),(380,402,343,.13),(498,402,343,.13),(546,385,328,.14)):
    X=xf(x); a=ringy(X,zf(y0)); up=1 if y1>y0 else -1; horn((X,a-.02,zf(y0)),(X+(.03 if x<437 else -.03),a-.22,zf(y1)),r*1.12,BONE,(0,-.06,0))
CL=[((2.30,-.78,1.72),(2.33,-1.06,.64)),((2.70,-.52,1.70),(2.70,-.70,.40)),((3.08,-.10,1.62),(3.04,-.27,.42))]
for sx in (1,-1):
    for k,(p,q) in enumerate(CL):
        horn((p[0]*sx,p[1],p[2]),(q[0]*sx,q[1],q[2]),.235,BONE,(.10*sx,-.14,0),n=20,m=18)
        sphere((p[0]*sx,p[1]+.10,p[2]+.02),(.29,.29,.20),[tuple(c*.45 for c in s) for s in SKIN],n=14,light=.30)
    sphere((1.42*sx,-1.02,.17),(.62,.62,.24),[tuple(c*.62 for c in s) for s in SKIN],n=16,light=.40)
    for i,dx in enumerate((-.42,-.15,.13,.38)): sphere(((1.42+dx)*sx,-1.48+.12*abs(dx)*2,.16),(.145,.24,.155),BONE,n=12,light=.50)
    # 耳・目
    sphere((1.24*sx,-.42,4.08),(.21,.13,.23),FUR,n=14,light=.35); sphere((1.24*sx,-.53,4.07),(.14,.07,.17),SKIN,n=12,light=.45)
    sphere((.66*sx,-1.66,3.95),(.105,.07,.095),[(.01,.02,.03)]*4,n=12)
    sphere((.66*sx,-1.69,3.95),(.078,.062,.072),[(.03,.22,.24),(.10,.48,.48),(.25,.72,.68),(.6,.95,.9)],n=12,light=.45)
    sphere((.66*sx,-1.742,3.95),(.030,.016,.034),[(.01,.02,.03)]*4,n=8); sphere((.64*sx,-1.752,3.975),(.018,.012,.018),[(1,1,1)]*4,n=6)
    for k,(dz,ln) in enumerate(((.28,1.05),(.12,1.2),(-.06,1.15),(-.22,.95))):
        q=path([(.55*sx,-2.02,3.46+dz*.35),((.55+ln*.5)*sx,-2.05,3.50+dz*.8),((.55+ln)*sx,-1.80,3.42+dz*1.5)],20)
        vs=[];fs=[]
        for i,p in enumerate(q):
            r=.014*(1-i/len(q)*.8)
            for a in (0,2.1,4.2): vs.append(p+Vector((0,math.cos(a)*r,math.sin(a)*r)))
        for i in range(len(q)-1):
            for a in range(3): fs.append((i*3+a,i*3+(a+1)%3,i*3+3+(a+1)%3,i*3+3+a))
        obj("whisker",vs,fs,[(.80,.72,.58)]*len(vs))
sphere((0,-2.20,3.78),(.385,.36,.30),SKIN,n=24,light=.50)
for sx in (1,-1): sphere((.155*sx,-2.515,3.77),(.075,.05,.105),[(.10,.03,.03)]*4,n=12)
# 口の線
for sx in (1,-1):
    q=path([(0,-2.30,3.20),(.10*sx,-2.29,3.14),(.26*sx,-2.23,3.15)],14); vs=[];fs=[]
    for p in q:
        for a in (0,2.1,4.2): vs.append(p+Vector((0,math.cos(a)*.016,math.sin(a)*.016)))
    for i in range(len(q)-1):
        for a in range(3): fs.append((i*3+a,i*3+(a+1)%3,i*3+3+(a+1)%3,i*3+3+a))
    obj("lip",vs,fs,[(.16,.08,.06)]*len(vs))
# 口の輪の上下の飾り
for z,h,s in ((2.93,.52,1),(.52,.46,-1)):
    y=ringy(0,z)-.10
    for w,hh,dy,l in ((.46,h,0,.40),(.30,h*.8,-.07,.55)):
        out=[(-w/2,.5),( -w*.30,.62),(0,.42),(w*.30,.62),(w/2,.5),(w/2,-.15),(0,-.62),(-w/2,-.15)]
        vs=[(x,y+dy+.12,z+v*hh*s) for x,v in out]+[(x*.86,y+dy-.06,z+v*hh*.86*s) for x,v in out]+[(0,y+dy-.12,z)]
        fs=[(i,(i+1)%8,8+(i+1)%8,8+i) for i in range(8)]+[(8+i,8+(i+1)%8,16) for i in range(8)]
        obj("crest",vs,fs,[ramp(GOLD,.15)]*8+[ramp(GOLD,l+.25)]*8+[ramp(GOLD,l)],smooth=False)
# ---- 背中の円盤
dc=lambda a:(Vector((0,1.80,2.42)),Vector((math.sin(a),0,math.cos(a))),Vector((0,1,0)))
ring(dc,[(.0,-.35,.1),(1.36,-.35,.1),(1.36,.06,.5),(1.31,.12,.85),(1.20,.12,.8),(1.16,.07,.3),(0,.07,.3)],GOLD,"plate",96)
for k in range(8):
    c,o,f=dc(k*math.pi/4); t=o.cross(f); block(c+o*1.42-f*.10,Matrix((t,o,f)).transposed(),(.46,.30,.42),GOLD,.04,.48)
R=np.linspace(0,1.17,24); vs=[];uv=[];fs=[]
for r in R:
    for j in range(72):
        c,o,f=dc(2*math.pi*j/72); p=c+o*r+f*(.10+.17*(1-(r/1.17)**2)); vs.append(p); uv.append(uvb(p.x,p.z))
for i in range(23):
    for j in range(72): fs.append((i*72+j,i*72+(j+1)%72,(i+1)*72+(j+1)%72,(i+1)*72+j))
obj("disc",vs,fs,mat="disc",uv=uv)
for rr,h in ((.94,.165),(.60,.23)): ring(lambda a:(dc(a)[0]+dc(a)[1]*rr,dc(a)[1],dc(a)[2]),[(-.03,h-.05,.3),(-.02,h+.02,.8),(.02,h+.02,.8),(.03,h-.05,.4)],GOLD,"line")
G=[(.02,.25,.25),(.08,.52,.50),(.22,.78,.72),(.75,1,.95)]
for s,hw,cols,y0,y1 in ((.60,.20,GOLD,2.04,2.20),(.24,.17,G,2.16,2.34)):
    if cols is GOLD: pts=[(s if k%2==0 else .17)*Vector((math.sin(k*math.pi/4),math.cos(k*math.pi/4))) for k in range(8)]
    else: pts=[Vector((0,.27)),Vector((.2,0)),Vector((0,-.27)),Vector((-.2,0))]
    m=len(pts); vs=[];co=[];fs=[]
    for i in range(m):
        a,b=pts[i],pts[(i+1)%m]; k=len(vs); vs+=[(a.x,y0,2.42+a.y),(b.x,y0,2.42+b.y),(0,y1,2.42)]; l=.45+.3*math.sin(i*2.3); co+=[ramp(cols,l+.1)]*3; fs.append((k,k+1,k+2))
    obj("star",vs,fs,co,smooth=False)
bpy.ops.wm.save_as_mainfile(filepath=D+"mol.blend")
# ---- 絵と同じ向きで撮る
w=bpy.data.worlds.new("w"); sc.world=w; w.use_nodes=True; w.node_tree.nodes["Background"].inputs[0].default_value=(1,.97,.92,1); w.node_tree.nodes["Background"].inputs[1].default_value=.75
def sun(rot,e,ang=.6):
    l=bpy.data.lights.new("s","SUN"); l.energy=e; l.angle=ang; o=bpy.data.objects.new("s",l); sc.collection.objects.link(o); return o
key=sun(None,3.0,.25)
cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera=cam; cam.data.type="ORTHO"
sc.render.engine="CYCLES"; sc.cycles.samples=24; sc.cycles.use_denoising=bool(getattr(__import__("_cycles"),"with_openimagedenoise",False)); sc.render.film_transparent=True; sc.view_settings.view_transform="Standard"
try:
    pr=bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type="METAL"; pr.get_devices(); [setattr(d,"use",True) for d in pr.devices]; sc.cycles.device="GPU"
except Exception as e: print(e)
W_={"front":(750,475,0,(0,-20),60+375-435,462-237.5),"left":(550,475,90,(20,0),0,0),"back":(750,480,180,(0,20),0,0),"right":(550,480,-90,(-20,0),0,0)}
def shot(name,w_,h_,loc,rotz,ortho,rx=90):
    cam.location=loc; cam.rotation_euler=(math.radians(rx),0,math.radians(rotz)); cam.data.ortho_scale=ortho
    key.rotation_euler=(math.radians(48),0,math.radians(rotz-28))
    sc.render.resolution_x,sc.render.resolution_y=w_,h_; sc.render.filepath=D+"r_"+name+".png"; bpy.ops.render.render(write_still=True)
shot("front",750,475,(0,-20,4.62-2.375),0,7.5)
shot("left",550,475,(20,(1135-1140)/100,4.62-2.375),90,5.5)
shot("back",750,480,(.02,20,4.62-2.40),180,7.5)
shot("right",550,480,(-20,.0,4.62-2.40),-90,5.5)

cam.data.type="PERSP"; cam.data.lens=70
def persp(name,yaw,h,dist=15):
    a=math.radians(yaw); cam.location=(dist*math.sin(a),-dist*math.cos(a),h); d=Vector((0,0,2.1))-cam.location; cam.rotation_euler=d.to_track_quat("-Z","Y").to_euler(); key.rotation_euler=(math.radians(48),0,a-.5)
    sc.render.resolution_x,sc.render.resolution_y=1000,860; sc.render.filepath=D+"p_"+name+".png"; bpy.ops.render.render(write_still=True)
persp("a",32,4.2); persp("b",-150,4.6)

