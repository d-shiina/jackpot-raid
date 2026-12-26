"""初期リール（16 コマ）の並びを探す。滑り制御（src/core/reel_control.gd）と同じ決まりを、ここにも書いてある（D-111 を変えたら両方を直す）。
条件: 未成立のボーナスが必ず外れる / どの絵柄も、中心から前後 1 コマ以内に 3 本とも押せば、どの押し順でも必ず揃う（中央はワイルドを狙っても同じ）。
ワイルドは中央だけで、2 枚が隣り合う（D-128）。左右の絵柄は隣り合わせない（主役を 2 枚並べて始めると、試算のクリア率が 9 割を超える）。
その中で、レア役（ドクロ・宝石）を外したときに別の役が揃う割合が高い並びを出す。
使い方: python3 tools/sim/reel_layout_search.py 2000   # 試す数。結果は tools/data/gen_characters.py へ手で写す
"""
import random,re,sys,itertools
from multiprocessing import Pool
LINES=[(-1,-1,-1),(0,0,0),(1,1,1),(-1,0,1),(1,0,-1)]
REACH={-1:1,0:4,1:8}
BON=set("7RB"); 
def match(s):
    if '・' in s: return ''
    f=''
    for c in s:
        if c=='W': continue
        if not f: f=c
        elif f!=c: return ''
    if not f: return 'W'
    if f in BON and 'W' in s: return ''
    return f
def leak(st):
    n=[len(x) for x in st]
    for last in range(3):
        o=[r for r in range(3) if r!=last]
        for a in range(n[o[0]]):
            for b in range(n[o[1]]):
                need=[]
                for l in LINES:
                    x=st[o[0]][(a-l[o[0]])%n[o[0]]]
                    if x in BON and x==st[o[1]][(b-l[o[1]])%n[o[1]]]: need.append((l[last],x))
                if len(need)>1 or need:
                    for c in range(n[last]):
                        if all(any(st[last][(c+s-r)%n[last]]==x for r,x in need) for s in range(5)): return True
    return False
def slip(st,stop,r,base,aim,follow=4):
    n=len(st[r]); last=len(stop)==2; sc=[]
    for s in range(5):
        h=v=bad=0
        for l in LINES:
            sy=[st[q][(stop[q]-l[q])%len(st[q])] for q in stop]+[st[r][(base+s-l[r])%n]]
            m=match(sy)
            if not m: continue
            if m in BON: bad+=last
            else:
                v+=1
                if s<=2 and (m==aim or (m=='W' and not last)):
                    w=1
                    for q in range(3):
                        if q!=r and q not in stop: w*=REACH[l[q]]
                    h+=w
        sc.append((bad,h,v))
    alive=any(b==0 and h for b,h,v in sc)
    lim=follow if stop and not alive else 2
    best=-1;bs=0
    for s,(b,h,v) in enumerate(sc):
        if b: continue
        q=h*1000+(v if s<=lim else 0)
        if q>best: best=q;bs=s
    return bs
def wins(st,p): 
    return [m for m in (match([st[r][(p[r]-l[r])%len(st[r])] for r in range(3)]) for l in LINES) if m and m not in BON]
ORD=[(0,1,2),(2,1,0),(1,0,2),(0,2,1),(1,2,0),(2,0,1)]
def aimed(st,sym):
    P=[[i for i,x in enumerate(s) if x==sym or (x=='W' and sym!='W')] for s in st]; n=h=0
    for t in itertools.product(*P):
        for bits in range(8):
            for o in ORD:
                stop={}
                for r in o:
                    b=t[r]+((bits>>r)&1); stop[r]=b+slip(st,stop,r,b,sym)
                n+=1; h+=sym in wins(st,stop)
    return h/n
def missed(st,sym):
    # 狙った絵柄の中心から −2〜+3 コマにばらつく打ち方: 外れたとき何か揃う割合
    P=[[i for i,x in enumerate(s) if x==sym] for s in st]; miss=f=0
    for t in itertools.product(*[p[:1] for p in P]):
        for d in itertools.product(range(-2,4),repeat=3):
            stop={}
            for r in (0,1,2):
                b=t[r]+d[r]; stop[r]=b+slip(st,stop,r,b,sym)
            w=wins(st,stop)
            if sym not in w: miss+=1; f+=bool(w)
    return f/max(miss,1)
def noadj(s):
    n=len(s)
    return all(s[i]!=s[(i+1)%n] or s[i]=='W' for i in range(n)) and all(not(s[i] in BON and s[(i+1)%n] in BON) for i in range(n))
def one(a):
    seed,cont=a; R=random.Random(seed); 
    for _ in range(400):
        st=[]
        for c in cont:
            while True:
                x=re.findall('WW|.',c); R.shuffle(x); x=list(''.join(x))   # WW は続けて 1 組
                if noadj(x): break
            i=x.index('7'); st.append(x[i:]+x[:i])
        if not leak(st): break
    else: return None
    syms=sorted(set(''.join(cont))-BON-set('・W'))
    g=[]
    for q in syms:
        g.append(aimed(st,q))
        if g[-1]<1: return (g[-1],0,None)
    return (1, min(missed(st,s) for s in syms if s!='W')+sum(missed(st,s) for s in '髑宝' if s in syms), [' '.join(s) for s in st])
if __name__=='__main__':
    side,mage='7RBB剣剣剣盾盾盾心心雷雷宝髑','7RBB雷雷雷宝宝宝盾盾盾心心剣'
    C={'剣':[side,'7RBBWW剣剣剣盾盾心心雷宝髑',side],'魔':[mage,'7RBBWW雷雷雷宝宝宝盾盾心剣',mage]}
    N=int(sys.argv[1])
    with Pool(4) as p:
        for k,c in C.items():
            res=[x for x in p.imap_unordered(one,[(i,c) for i in range(N)],chunksize=8) if x]
            ok=[x for x in res if x[2]]
            print(k,'漏れなし',len(res),'狙い100%',len(ok), 'best min', max((x[0] for x in res),default=0))
            for x in sorted(ok,key=lambda x:-x[1])[:3]: print(round(x[1],2),x[2])
