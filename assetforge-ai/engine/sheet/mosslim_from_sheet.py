"""モスリムを四面図から組む（試作）。1 単位 = 絵の 100 画素。-y が正面。"""
import sys, os
st=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),"stone_mol_from_sheet.py")).read()
head=st[:st.index("# ---- 体\n")]
head=head.replace('"left":(860,0,550,475)','"left":(860,0,550,475)')
for a,b in (("428+x*100,462-z*100","430+x*100,457-z*100"),("1135+y*100,462-z*100","1083+y*100,457-z*100"),("430-x*100,967-z*100","430-x*100,957-z*100"),
            ('("left","Y",1,1135,462,"ws")','("left","Y",1,1083,457,"ws")'),('("back","X",-1,430,967,"wb")','("back","X",-1,430,957,"wb")'),('("front","X",1,428,462,"wf")','("front","X",1,430,457,"wf")')):
    assert head.count(a)==1,a; head=head.replace(a,b)
# 絵の分類: 1=苔の傘の緑, 0=それ以外
i=head.index("KIND={}"); j=head.index("PAINT={}")
head=head[:i]+'''KIND={}
def grow(m,k):
    for _ in range(k): m=m|np.roll(m,1,0)|np.roll(m,-1,0)|np.roll(m,1,1)|np.roll(m,-1,1)
    return m
LOW={"front":285,"left":305,"back":272}
for n,im in IMG.items():
    c=im[:,:,:3]; yy=np.mgrid[:c.shape[0],:c.shape[1]][0]
    g=(c[...,1]-c[...,2]>.16)&(c[...,1]>c[...,0]*.97)&(yy<LOW[n])&(yy>108)
    for _ in range(2): g=~grow(~g,1)
    KIND[n]=grow(g,3).astype(int)
'''+head[j:]
head=head.replace("def projmat():","def projmat(name='proj',crack=.38,vary=.55):").replace('materials.new("proj")','materials.new(name)').replace('M["proj"]=m','M[name]=m').replace("cr.inputs[3].default_value=.38","cr.inputs[3].default_value=crack").replace("sc_.outputs[0],.55,.72","sc_.outputs[0],vary,1-vary/2").replace("\nprojmat()\n","\nprojmat(); projmat('mossp',1,0)\n")
exec(head)
STONE=[(.36,.26,.16),(.64,.50,.34),(.84,.70,.52),(.95,.85,.70)]
GREEN=[(.34,.42,.05),(.52,.61,.07),(.66,.74,.10),(.80,.86,.24)]
SEC=[(.13,.45,-.50,.50),(.25,.85,-.90,.86),(.44,1.16,-1.17,1.07),(.84,1.44,-1.42,1.36),(1.24,1.54,-1.48,1.46),(1.64,1.55,-1.44,1.45),(2.0,1.48,-1.36,1.42),(2.4,1.29,-1.16,1.17),(2.75,.98,-.88,.88),(3.0,.60,-.55,.50),(3.13,.28,-.26,.26)]
body=joinup([loft(SEC,120,1,80)],.0145,8)
for v in body.data.vertices:                                          # 目のくぼみ
    q=((v.co.x-.07)/.84)**2+((v.co.z-2.30)/.36)**2
    if v.co.y<-.3 and q<1: v.co.y+=.20*min(1,(1-q)*6)
stone=[body]
for sx in (1,-1): 
    f=sphere((.65*sx,-.27,.20),(.45,.54,.215),STONE,n=72); stone.append(f)
    nrm_=[v.normal.copy() for v in f.data.vertices]
    for v,nv in zip(f.data.vertices,nrm_):
        x=(v.co.x-.65*sx)*sx; k=max(0,min(1,(-.30-v.co.y)/.25)); 
        for g in (-.26,.05,.30): v.co-=nv*(.060*k*math.exp(-((x-g)/.045)**2)-.012*k*math.exp(-((abs(x-g)-.09)/.05)**2))
bpy.context.view_layer.update()
bt=BVHTree.FromObject(body,bpy.context.evaluated_depsgraph_get())
# ---- 苔の傘: 絵の縁の高さ（方位ごと）まで体をおおう
LOBE=[(2,14,2.58),(15,8,2.68),(25,9,2.60),(-12,8,2.67),(-22,9,2.60),(47,14,2.00),(-39,13,2.00),(75,14,1.93),(-68,14,1.93),(101,13,2.13),(131,15,1.60),(153,11,2.18),(175,14,2.00),(-162,12,2.42),(-135,14,1.94),(-113,13,1.70),(-92,12,2.10)]
MID=[(a,17,2.72-.10*math.sin(k*2.4)) for k,a in enumerate(range(-170,180,34))]
TOP=[(a,30,2.98) for a in range(-150,180,60)]
Za=[s[0] for s in SEC]
def near(a,c): return (a-c+180)%360-180
def rim(a): return min(min((zb+(2.68-zb)*(near(a,c)/w)**2 if abs(near(a,c))<w else 9) for c,w,zb in LOBE),2.68)
def swell(a,z,L,th,ln):                                                # 房のふくらみ。(高さ, 房の中心からの横ずれ)
    best=(0,0)
    for c,w,zb in L:
        d=near(a,c)/w
        if abs(d)>=1 or z<zb: continue
        e=zb+(ln*.8)*d*d
        if z<e: continue
        h=th*(1-d*d)**.5*min(1,((z-e)/.10+.05))**.5*max(0,1-(z-zb)/ln)**.6
        if h>best[0]: best=(h,d)
    return best
def surf(a,z,off):
    w,f,b=[float(np.interp(z,Za,[s[k] for s in SEC])) for k in (1,2,3)]; t=math.radians(a); d=Vector((math.sin(t),-math.cos(t),0)); yy=(-f if d.y<0 else b)
    r=1/math.sqrt((d.x/w)**2+(d.y/yy)**2); return Vector((d.x*(r+off),d.y*(r+off),z))
CS=[(1.5,1.50,-1.33,1.44),(2.07,1.48,-1.30,1.36),(2.37,1.36,-1.20,1.22),(2.57,1.29,-1.16,1.10),(2.77,1.15,-1.07,1.00),(2.87,1.07,-.95,.89),(2.97,.97,-.83,.72),(3.07,.77,-.70,.57),(3.17,.60,-.48,.38),(3.27,.41,-.28,.25),(3.37,.17,-.13,.13),(3.41,.04,-.04,.04)]
def csurf(a,z,off):
    w,f,b=[float(np.interp(z,[q[0] for q in CS],[q[k] for q in CS])) for k in (1,2,3)]; t=math.radians(a); d=Vector((math.sin(t),-math.cos(t),0)); yy=(-f if d.y<0 else b)
    r=1/math.sqrt((d.x/w)**2+(d.y/yy)**2); return Vector((d.x*(r+off),d.y*(r+off),z))
vs=[];fs=[];na,nt=420,100
def cap(a,t,full=False):
    zb=rim(a); u=1-(1-t)**1.7; z=3.41+(zb-3.41)*u; edge=max(0,(t-.90)/.10)
    h1,d1=swell(a,z,LOBE,.30,.95); h2,d2=swell(a,z,MID,.21,.55); h3,d3=swell(a,z,TOP,.13,.40)
    p=csurf(a,z,max(h1,h2+.02,h3+.02)*min(1,(1-u)*0+u*6)); p=p.lerp(surf(a,min(z,3.12),.03),.80*edge**2)
    return (p,max((h1,d1),(h2+.02,d2),(h3+.02,d3))[1]) if full else p
for i in range(nt+1):
    for j in range(na): vs.append(cap(-180+360*j/na,i/nt))
for i in range(nt):
    for j in range(na): fs.append((i*na+j,(i+1)*na+j,(i+1)*na+(j+1)%na,i*na+(j+1)%na))
fs.append(tuple(range(na))); shell=obj("moss",vs,fs)
for p in shell.data.polygons: p.use_smooth=True
bm=bmesh.new(); bm.from_mesh(shell.data); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); bm.to_mesh(shell.data); bm.free()
if shell.data.vertices[na*20].normal.dot(shell.data.vertices[na*20].co-Vector((0,0,2)))<0: shell.data.flip_normals()
# 葉のうろこ: 縁へ向かって重なる小さな葉
lv=[];lf=[]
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
rows=23
for i in range(rows):
    t=.03+.87*i/(rows-1); n=int(14+74*t**.7)
    for j in range(n):
        a=-180+360*(j+.5*(i%2)+rng.uniform(-.28,.28))/n; p,dl=cap(a,t,True); q=cap(a,min(1,t+.03)) if t<.96 else p+(p-cap(a,t-.03)); q2=cap(a+1.5,t)
        d=(q-p).normalized(); sd=(q2-p).normalized(); nn=sd.cross(d).normalized()
        if nn.dot(p-Vector((0,0,1.6)))<0: nn=-nn
        z=rng.uniform(.82,1.2); leaf(p-d*.05,(d+sd*(dl*.75+rng.uniform(-.15,.15))).normalized(),nn,.20*z,.155*z,rng.uniform(.010,.020))
tufts=obj("mossleaf",lv,lf)
# ---- 写す
SOL={"moss":GREEN,"mossleaf":GREEN}
allv=[];allf=[]
for o in stone+[shell]:
    k=len(allv); allv+=[v.co[:] for v in o.data.vertices]; allf+=[[i+k for i in p.vertices] for p in o.data.polygons]
tree=BVHTree.FromPolygons(allv,allf)
def blurw(me,w,n):
    e=np.empty(len(me.edges)*2,np.int64); me.edges.foreach_get("vertices",e); e=e.reshape(-1,2); deg=np.bincount(e.ravel(),minlength=len(w)).astype(np.float32)+1
    for _ in range(n):
        s=w.copy(); np.add.at(s,e[:,0],w[e[:,1]]); np.add.at(s,e[:,1],w[e[:,0]]); w=s/deg
    return w
def bx(x,r):
    for ax in (0,1):
        q=np.pad(x,[(r+1,r) if a==ax else (0,0) for a in (0,1)],mode="edge").cumsum(ax,dtype=np.float64); m=x.shape[ax]; x=((np.take(q,range(2*r+1,2*r+1+m),ax)-np.take(q,range(m),ax))/(2*r+1)).astype(np.float32)
    return x
REL={n:np.clip((bx(im[:,:,:3]@np.array([.3,.59,.11],np.float32),1)-bx(im[:,:,:3]@np.array([.3,.59,.11],np.float32),9))/.16,-1,.35) for n,im in IMG.items()}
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
Zm=lambda x,y:((265+x/3-430)/100,(457-(180+y/3))/100)
GROOVE=[Zm(*q) for q in ((688,643),(392,643),(376,628),(376,326),(690,326),(690,556),(480,556),(480,409),(605,409),(605,468),(562,478))]
def groove(X,Z):
    d=np.full(len(X),9,np.float32)
    for (ax,az),(bx1,bz) in zip(GROOVE,GROOVE[1:]):
        vx,vz=bx1-ax,bz-az; t=np.clip(((X-ax)*vx+(Z-az)*vz)/(vx*vx+vz*vz),0,1); d=np.minimum(d,np.maximum(np.abs(X-ax-t*vx),np.abs(Z-az-t*vz)))
    return d
ST=lambda x:np.clip(x,0,1)**2*(3-2*np.clip(x,0,1))
CRK={};PAT={}
for n_,im in IMG.items():
    c=im[:,:,:3]; L=c@np.array([.3,.59,.11],np.float32); CRK[n_]=np.clip((bx(L,7)-bx(L,1)-.035)/.13,0,1)
    gm=((c[...,1]>c[...,0]*.985)&(L<.80)&(L>.22)&(c[...,2]<c[...,1]*1.02)).astype(np.float32); PAT[n_]=np.clip((bx(gm,2)-.45)*2.5,0,1)*(1+1.2*(L-bx(L,4))/.2)
for o in stone+[shell,tufts]:
    green=o.name in SOL; me=o.data; n=len(me.vertices); P=np.empty(n*3,np.float32); me.vertices.foreach_get("co",P); P=P.reshape(-1,3); NN=np.empty(n*3,np.float32); me.vertex_normals.foreach_get("vector",NN); NN=NN.reshape(-1,3)
    if o is tufts:                                                     # 葉は傘の面の向きで写す
        ct=np.array([0,0,1.5],np.float32); NN=P-ct; NN/=np.linalg.norm(NN,axis=1)[:,None]
    out={}
    for wa,im,d in (("wf","front",(0,-1,0)),("ws","left",None),("wb","back",(0,1,0))):
        dv=np.array(d,np.float32)[None].repeat(n,0) if d else np.stack([np.where(P[:,0]>=0,1,-1),np.zeros(n),np.zeros(n)],1).astype(np.float32)
        c=(NN*dv).sum(1); w=np.clip((c-.10)/.28,0,1); u,v=pix(im,P); w*=sample(IMG[im],u,v)[:,3]>.5; w*=sample(KIND[im],u,v)==(1 if green else 0)
        for i in np.where(w>0)[0]:
            if tree.ray_cast(Vector(P[i])+Vector(NN[i])*(.08 if green else .04)+Vector(dv[i])*.03,Vector(dv[i]))[0] is not None: w[i]=0
        out[wa]=(w,c)
    f,cf=out["wf"]; s,cs=out["ws"]; b,cb=out["wb"]; f=f*np.clip((cf-cs)/.25+.75,0,1); b=b*np.clip((cb-cs)/.25+.75,0,1); k=4 if o is body else 1
    for name,w in (("wf",blurw(me,f,k)*(f>0)),("ws",blurw(me,s,k)*(s>0)),("wb",blurw(me,b,k)*(b>0))): me.attributes.new(name,"FLOAT","POINT").data.foreach_set("value",w.astype(np.float32))
    if o is not tufts:
        disp=np.zeros(n,np.float32); left=np.ones(n,np.float32)
        for im,w in (("front",f),("back",b),("left",s)): u,v=pix(im,P); w=np.minimum(w,left); left-=w; disp+=sample(REL[im],u,v)*w
        if o is shell: h=disp*.02
        else:
            def pick(T):
                a_=np.zeros(n,np.float32); l_=np.ones(n,np.float32)
                for im,w in (("front",f),("back",b),("left",s)): u,v=pix(im,P); w=np.minimum(w,l_); l_-=w; a_+=sample(T[im],u,v)*w
                return a_
            crack=blurw(me,pick(CRK),1); pat=blurw(me,np.clip(pick(PAT),0,2),1); face=blurw(me,facets(o,.15 if o is body else .24,.9 if o is body else .55),1 if o is body else 2)
            if o is not body: crack=crack*0; pat=pat*0
            if o is body: face*=1-.9*np.exp(-(np.clip(np.maximum(np.abs(P[:,0]-.11)-.62,np.abs(P[:,2]-1.16)-.62),0,9)/.16)**2)*(P[:,1]<-.7)
            h=face*(1-np.clip(pat,0,1))-.050*crack*(1-np.clip(pat,0,1))
            if o is body:
                front=P[:,1]<-.7; gd=groove(P[:,0],P[:,2]); box=np.maximum(np.abs(P[:,0]-(.13-.02))-.62,np.abs(P[:,2]-1.16)-.62)
                plate=ST((.03-box)/.07)*front; cutg=ST((.058-gd)/.028)*front; bev=np.exp(-((gd-.075)/.022)**2)*front
                zone=np.clip(plate,0,1); h=h*(1-.75*zone)*(1-cutg)+.055*plate-.135*cutg-.012*bev
                hole=((P[:,0]-.07)/.90)**2+((P[:,2]-2.30)/.40)**2; h=np.where(front&(hole<1),0,h)+.045*np.where(front,np.exp(-((hole-1.12)/.12)**2),0)*(P[:,2]<2.2)
                h+=np.where(front&(gd<.12),0,.070*np.clip(pat,0,1.8))*(P[:,2]<2.05)
        me.vertices.foreach_set("co",(P+NN*h[:,None]).ravel())
    base=.55+.12*NN[:,2]+(.06*np.sin(P[:,0]*9+P[:,1]*7+P[:,2]*11) if green else .04*np.sin(P[:,0]*5+P[:,2]*7)); cols=np.array([(*ramp(SOL.get(o.name,STONE),float(x)),1) for x in base],np.float32)
    a=me.color_attributes.get("Col") or me.color_attributes.new("Col","FLOAT_COLOR","POINT"); a.data.foreach_set("color",cols.ravel())
    me.materials.clear(); me.materials.append(M["mossp" if green else "proj"]); me.update()
    for p in me.polygons: p.use_smooth=True
# ---- 目
EYE=[(.05,.50,.46),(.16,.80,.73),(.36,.95,.87),(.92,1,.98)]
em=bpy.data.materials.new("eye"); em.use_nodes=True; b=em.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value=(.05,.55,.47,1); b.inputs["Emission Color"].default_value=(.08,.80,.66,1); b.inputs["Emission Strength"].default_value=.9; M["eye"]=em
wm=bpy.data.materials.new("glint"); wm.use_nodes=True; b=wm.node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value=(1,1,1,1); b.inputs["Emission Strength"].default_value=1; M["glint"]=wm
for X in (-.30,.47):
    h=bt.ray_cast(Vector((X,-5,2.26)),Vector((0,1,0)))[0]; e=sphere((X,h.y-.015,2.26),(.125,.055,.175),EYE,n=24); e.data.materials.clear(); e.data.materials.append(em)
    g=sphere((X-.02,h.y-.068,2.33),(.032,.012,.045),EYE,n=12); g.data.materials.clear(); g.data.materials.append(wm)
# ---- 大きな 2 枚の葉: 表は正面の絵、裏は背面の絵
def artmat(n):
    m=bpy.data.materials.new("art_"+n); m.use_nodes=True; t=m.node_tree; b=t.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value=.6; b.inputs["Specular IOR Level"].default_value=.25; i=t.nodes.new("ShaderNodeTexImage"); i.image=PAINT[n]; i.extension="EXTEND"; t.links.new(i.outputs[0],b.inputs["Base Color"]); M["art_"+n]=m
artmat("front"); artmat("back")
UR=[(432,92),(440,66),(450,48),(475,26),(500,17),(525,15),(560,22),(590,37),(610,54),(622,75)]; LR=[(446,110),(448,96),(455,87),(470,83),(500,86),(525,84),(550,74),(570,65),(590,61),(605,65),(622,76)]
UL=[(429,92),(420,72),(400,49),(370,29),(340,17),(310,20),(280,30),(255,50),(241,71),(236,86)]; LL=[(415,110),(412,96),(405,84),(390,78),(370,79),(340,82),(310,78),(290,72),(270,70),(250,76),(236,87)]
def along(P,k):
    P=[Vector((*p,0)) for p in P]; L=[0]
    for a,b in zip(P,P[1:]): L.append(L[-1]+(b-a).length)
    Q=[Vector([float(np.interp(L[-1]*i/k,L,[p[c] for p in P])) for c in (0,1)]+[0]) for i in range(k+1)]
    for _ in range(60): Q=[Q[0]]+[(Q[i-1]+Q[i]*2+Q[i+1])/4 for i in range(1,k)]+[Q[k]]
    return Q
def vein(t,s):
    d=abs(s-.5); f=(t*8-d*3.2)%1; f=min(f,1-f); return .050*math.exp(-(d/.035)**2)+.032*math.exp(-(f/.10)**2)*min(1,d*12)*min(1,(.5-d)*8)-.020*math.sin(math.pi*f)*min(1,(.5-d)*6)
MIDRIB=[]
for U,Lw,tl,ys in ((UR,LR,.60,((0,.02),(.25,.45),(.6,1.35),(1,2.18))),(UL,LL,0,((0,.02),(.3,.0),(.6,-.15),(1,-.60)))):
    nl,ns=120,48; A,B=along(U,nl),along(Lw,nl); grid=[]
    for i in range(nl+1):
        t=i/nl; y=float(np.interp(t,[q[0] for q in ys],[q[1] for q in ys])); w=(A[i]-B[i]).length/100
        for j in range(ns+1):
            s=j/ns; p=A[i].lerp(B[i],s); grid.append((Vector(((p.x-430)/100,y+(w*tl*(.5-s)*min(1,t*3) if tl else (.5-s)*1.05*math.sin(math.pi*t**.8)*(1-t**3))-.12*w*math.sin(math.pi*s)+vein(t,s)*min(1,t*5)*min(1,(1-t)*6),(457-p.y)/100)),p))
    F=[(i*(ns+1)+j,i*(ns+1)+j+1,(i+1)*(ns+1)+j+1,(i+1)*(ns+1)+j) for i in range(nl) for j in range(ns)]
    MIDRIB.append([grid[i*(ns+1)+ns//2][0]+Vector((0,.01,0)) for i in range(0,int(nl*.30),7)])
    for side,off,nm in ((0,-.022,"front"),(1,.022,"back")):
        vs=[];uv=[]
        for k,(v,p) in enumerate(grid):
            e=min(k%(ns+1),ns-k%(ns+1))/6; vs.append((v.x,v.y+off*min(1,e),v.z)); 
            if nm=="front": uv.append(((p.x-60)/750,1-p.y/475))
            else:                                                     # 背面の絵は左右が逆で、葉の形はほぼ同じ
                uv.append(((860-p.x-60)/750,1-(p.y+500-505)/480))
        obj("leaf",vs,F if side==0 else [f[::-1] for f in F],mat="art_"+nm,uv=uv)
def rod(pts,r0,r1,cols,n=12,light=.5,k=20):
    q=path(pts,k); vs=[];fs=[];co=[]
    for i,p in enumerate(q):
        t=(q[min(i+1,len(q)-1)]-q[max(i-1,0)]).normalized(); s=t.cross(Vector((.3,1,.1))).normalized(); m=s.cross(t); r=r0+(r1-r0)*i/(len(q)-1)
        for j in range(n): a=2*math.pi*j/n; d=s*math.cos(a)+m*math.sin(a); vs.append(p+d*r); co.append(ramp(cols,light+.16*d.z-.10*d.y+.05*math.sin(j*2.1)))
    for i in range(len(q)-1):
        for j in range(n): fs.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j))
    obj("rod",vs,fs,co)
STEM=[(.22,.27,.05),(.35,.43,.08),(.50,.58,.12),(.66,.72,.22)]
for q,x in ((MIDRIB[0],.02),(MIDRIB[1],-.02)):
    pts=[Vector((x,.02,3.05)),Vector((x,.02,3.35))]+[Vector(v) for v in q[1:]]; Q=path(pts,60); rod(pts,.155,.030,STEM,18,k=60)
# ---- 花・つぼみ・若葉
YEL=[(.80,.42,.02),(.94,.62,.04),(.99,.76,.08),(1,.88,.35)]
def flower(c,base,tilt,r):
    rod([base,Vector(base).lerp(Vector(c),.5)+Vector((.03,0,0)),c],.040,.030,STEM,8,k=10); A=Matrix.Rotation(tilt[0],3,"X")@Matrix.Rotation(tilt[1],3,"Y")
    for k in range(6):
        a=k*math.pi/3; o=sphere((0,0,0),(r*.40,r*.32,r*.15),YEL,n=12,light=.62); R=A@Matrix.Rotation(a,3,"Z")
        for v in o.data.vertices: v.co=R@(Matrix.Rotation(.22,3,'Y')@(v.co+Vector((r*.62,0,0)))+Vector((0,0,r*.16)))+Vector(c)
    o=sphere((0,0,0),(r*.26,r*.26,r*.18),[(.70,.32,.02),(.85,.46,.03),(.93,.58,.05),(.97,.70,.15)],n=10)
    for v in o.data.vertices: v.co=A@(v.co+Vector((0,0,r*.18)))+Vector(c)
flower((-.82,-.50,3.42),(-.70,-.44,2.95),(.50,-.03),.26); flower((-1.33,-.93,3.16),(-1.08,-.72,2.75),(.50,-.28),.225)
rod([(.93,.66,2.80),(1.02,.72,3.05),(1.10,.78,3.22)],.045,.035,STEM,8,k=10)
bud=sphere((0,0,0),(1,1,1),STEM,n=44); col=bud.data.color_attributes["Col"].data
for i,v in enumerate(bud.data.vertices):
    c=v.co.copy(); a=math.atan2(c.y,c.x); e=.62*abs(math.cos(2*a))**.7-.12; gr=c.z<e; k=.158 if gr else .140; z=c.z*.165+(max(0,c.z)**3)*.05
    fold=1-.05*(1-abs(math.sin(2*a)))**6; v.co=Vector((c.x*k*fold+1.13,c.y*k*fold+.79,z+3.33)); q=ramp([(.33,.42,.06),(.48,.57,.09),(.62,.68,.14),(.76,.78,.3)] if gr else YEL,.55+.3*c.z*(1 if gr else .6)); col[i].color=(*q,1)
lv=[];lf=[]
for bx_,by_,n in ((0,0,11),(-.70,-.44,7),(-1.08,-.72,6),(.93,.66,7)):
    for k in range(n):
        a=2*math.pi*k/n+rng.uniform(-.2,.2); h=tree.ray_cast(Vector((bx_+.10*math.cos(a),by_+.10*math.sin(a),6)),Vector((0,0,-1)))[0]; o=Vector((math.cos(a),math.sin(a),0)); R=.16 if bx_==0 else .06
        leaf(h+o*R*.6+Vector((0,0,-.02)),(o+Vector((0,0,.8))).normalized(),(Vector((0,0,1))*.8-o).normalized()*-1,rng.uniform(.20,.29),.12,-.05)
obj("sprout",lv,lf,[GREEN[2] if i%26%5==2 else GREEN[1] for i in range(len(lv))])
# ---- 背中の根
WOOD=[(.45,.25,.10),(.66,.41,.19),(.80,.54,.28),(.92,.70,.43)]
def root(px,r0,r1):
    pts=[]
    for u,v in px:
        h=bt.ray_cast(Vector(((430-u)/100,5,(957-v)/100)),Vector((0,-1,0)))[0]; pts.append(h+Vector((0,.025,0)))
    rod(pts,r0,r1,WOOD,9,.55,28)
for px,a,b in ((((380,705),(370,740),(375,765),(357,787),(343,834)),.075,.022),(((357,787),(335,793),(322,812)),.045,.018),(((355,790),(362,805),(368,824)),.040,.016),(((472,705),(468,750),(490,770),(496,797),(485,828)),.080,.022),(((468,755),(462,787),(432,808),(434,843)),.050,.018),(((494,785),(515,795),(521,818)),.042,.016),(((488,768),(508,775),(525,785)),.030,.012)): root(px,a,b)
print("頂点",sum(len(o.data.vertices) for o in sc.objects if o.type=="MESH"))
bpy.ops.wm.save_as_mainfile(filepath=D+"moss.blend")
r=src[src.index("# ---- 絵と同じ向きで撮る"):]; r=r[:r.index('shot("front"')]; exec(r)
sc.cycles.samples=16; w.node_tree.nodes["Background"].inputs[1].default_value=.85; key.data.energy=1.75
shot("front",750,475,(.05,-20,4.57-2.375),0,7.5); shot("left",550,475,(20,.52,4.57-2.375),90,5.5); shot("back",750,480,(-.05,20,4.52-2.40),180,7.5); shot("right",550,480,(-20,-.17,4.52-2.40),-90,5.5)
exec(src[src.index('cam.data.type="PERSP"'):])

clay=bpy.data.materials.new("clay"); clay.use_nodes=True; b=clay.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value=(.50,.47,.44,1); b.inputs["Roughness"].default_value=.75; bpy.context.view_layer.material_override=clay
key.data.angle=.08; key.data.energy=2.6; w.node_tree.nodes["Background"].inputs[1].default_value=.42
persp("ca",18,3.4); persp("cb",-150,4.0)
