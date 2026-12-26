"""missing.py [app...]: Apple symbols and libraries each test app imports that the engine does not provide.
HARD = app will not launch (or dies on first use); WEAK = resolves to NULL, crashes when guarded only by an OS-version check.
Imports come from the loader's own tables and are looked up in the library they name, as dyld does. N=<count> lists more."""
import os,sys,collections,concurrent.futures as cf,pickle
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from macho_syms import MachO
A=os.path.expanduser('~/.local/share/anyon'); ENG=os.environ.get('ANYON_ENGINE',A+'/engines/dev'); R=ENG+'/libexec/darling'
MAG=(b'\xcf\xfa\xed\xfe',b'\xca\xfe\xba\xbe')
def machos(root):
    for d,_,fs in os.walk(root):
        for f in fs:
            p=d+'/'+f
            if os.path.islink(p) or not os.path.isfile(p): continue
            try:
                with open(p,'rb') as h:
                    b=h.read(8)
                    if b[:4] in MAG and (b[0]!=0xca or b[4:8]<b'\0\0\0\x20'): yield p  # Java classes start like universal files, then have a version above 44
            except OSError: pass
def one(p): m=MachO(p); return os.path.realpath(p),m.id,m.exports(),[l[0] for l in m.libs if l[2]]
def engine():
    """{real path: (exports, re-exported install names)}"""
    c=A+'/cache/exports-'+os.path.basename(ENG)+'.pickle'
    if not os.path.exists(c) or os.path.getmtime(c)<os.path.getmtime(ENG+'/bin'):
        P=list(machos(R+'/usr/lib'))+list(machos(R+'/System/Library'))
        with cf.ProcessPoolExecutor(12) as e: S={p:(x,r) for p,_,x,r in e.map(one,P,chunksize=20)}
        with open(c+'.%d'%os.getpid(),'wb') as f: pickle.dump(S,f)
        os.replace(f.name,c)
    return pickle.load(open(c,'rb'))
def find(name):
    """path of an install name in the engine; the Swift runtime is also asked for as @rpath/libswift*.dylib"""
    for p in ([R+name] if name[0]=='/' else [R+'/usr/lib/swift/'+os.path.basename(name),R+'/usr/lib/'+os.path.basename(name)]):
        q=os.path.realpath(p)
        if q in LIB: return q
def closure(p):
    if p not in CL:
        s=set(); todo=[p]; seen=set()
        while todo:
            q=todo.pop()
            if q in seen: continue
            seen.add(q); x,r=LIB[q]; s|=x; todo+=[f for f in map(find,r) if f]
        CL[p]=s
    return CL[p]
def app(t):
    M=[m for m in map(MachO,machos(f'{A}/testapps/{t}/x')) if m.d]
    own={}  # libraries the app brings, by file name
    for m in M:
        if m.id: own.setdefault(os.path.basename(m.id),set()).update(m.exports()); own.setdefault(os.path.basename(m.path),own[os.path.basename(m.id)])
    allown=set().union(*(m.exports() for m in M)); n=set(); miss={}; libs={}
    for m in M:
        for l,w,_ in m.libs:
            if os.path.basename(l) not in own and not find(l): libs[l]=w and libs.get(l,True)
        for (s,o),w in m.imports().items():
            n.add(s)
            if o>0 and o<=len(m.libs):
                l=m.libs[o-1][0]; b=os.path.basename(l)
                if l[0]=='@' and b in own: continue  # its own library: the app's business
                f=find(l)
                if f and s in closure(f): continue
                k=b if f else b+' (no library)'
            elif o==0 or o==-1: continue
            else:
                if s in ALL or s in allown: continue
                k='flat'; w=True
            miss[s]=(k,w and miss.get(s,(0,True))[1])
    return t,len(n),miss,libs
def init(): global LIB,ALL,CL; LIB=engine(); ALL=set().union(*(x for x,_ in LIB.values())); CL={}
if __name__=='__main__':
    init(); T=sys.argv[1:] or sorted(os.listdir(A+'/testapps')); cnt=collections.defaultdict(set); src={}
    with cf.ProcessPoolExecutor(8,initializer=init) as e:
        for t,n,m,L in e.map(app,T):
            h=sum(not v[1] for v in m.values())
            print(f'{t:20s} imports {n:5d}  HARD {h:3d}  WEAK {len(m)-h:3d}'+''.join(f'  {"weak" if w else "HARD"} library {l}' for l,w in sorted(L.items())))
            for k,v in m.items(): cnt[k].add(t); src[k]=(v[0],v[1] and src.get(k,(0,True))[1])
    fw=collections.Counter(src[k][0] for k in cnt); print('\nby library:',fw.most_common(20)); print('\nmost shared:')
    for k,a in sorted(cnt.items(),key=lambda x:(src[x[0]][1],-len(x[1]),x[0]))[:int(os.environ.get('N',45))]: print(f'{len(a)} {"weak" if src[k][1] else "HARD"} {src[k][0]:22s} {k[:int(os.environ.get("W",95))]}  {",".join(sorted(a))}')
