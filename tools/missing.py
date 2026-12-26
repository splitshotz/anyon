"""missing.py [app...]: Apple symbols each test app imports that the engine does not export.
HARD = app will not launch (or dies on first use); WEAK = resolves to NULL, crashes when guarded only by an OS-version check."""
import subprocess as sp,os,re,sys,glob,collections,concurrent.futures as cf,hashlib
A=os.path.expanduser('~/.local/share/anyon'); ENG=os.environ.get('ANYON_ENGINE',A+'/engines/dev'); R=ENG+'/libexec/darling'
MAG=(b'\xcf\xfa\xed\xfe',b'\xca\xfe\xba\xbe')
def machos(root):
    for d,_,fs in os.walk(root):
        for f in fs:
            p=d+'/'+f
            if os.path.islink(p) or not os.path.isfile(p): continue
            try:
                with open(p,'rb') as h:
                    if h.read(4) in MAG: yield p
            except OSError: pass
def nm(*a): return sp.run(['llvm-nm','--arch=x86_64',*a],capture_output=True,text=True,errors='replace').stdout
def exports():
    c=A+'/cache/exports-'+os.path.basename(ENG)+'.txt'
    if not os.path.exists(c) or os.path.getmtime(c)<os.path.getmtime(ENG+'/bin'):
        P=list(machos(R+'/usr/lib'))+list(machos(R+'/System/Library'))
        with cf.ThreadPoolExecutor(12) as e: S=set(l.strip() for o in e.map(lambda i:nm('-g','--defined-only','-j',*P[i:i+20]),range(0,len(P),20)) for l in o.splitlines() if l and not l.endswith(':'))
        open(c,'w').write('\n'.join(sorted(S)))
    return set(open(c).read().split('\n'))
def app(t):
    own=set(); und={}
    for p in machos(f'{A}/testapps/{t}/x'):
        own.update(l.strip() for l in nm('-g','--defined-only','-j',p).splitlines())
        for l in nm('-u','-m',p).splitlines():
            g=re.search(r'\(undefined\)( weak)? .*?(_\S+) \(from ([^)]+)\)',l)
            if g: und[g[2]]=(g[3],bool(g[1]) and und.get(g[2],(0,True))[1])
    return t,len(und),{k:v for k,v in und.items() if k not in EXP and k not in own}
if __name__=='__main__':
    EXP=exports(); T=sys.argv[1:] or sorted(os.listdir(A+'/testapps')); cnt=collections.defaultdict(set); src={}
    with cf.ThreadPoolExecutor(8) as e:
        for t,n,m in e.map(app,T):
            h=[k for k,v in m.items() if not v[1]]; w=[k for k,v in m.items() if v[1]]
            print(f'{t:20s} imports {n:5d}  HARD {len(h):3d}  WEAK {len(w):3d}'); 
            for k,v in m.items(): cnt[k].add(t); src[k]=(v[0],'weak' if v[1] else 'HARD')
    fw=collections.Counter(src[k][0] for k in cnt); print('\nby library:',fw.most_common(20)); print('\nmost shared:')
    for k,a in sorted(cnt.items(),key=lambda x:(-len(x[1]),x[0]))[:int(os.environ.get('N',45))]: print(f'{len(a)} {src[k][1]} {src[k][0]:22s} {k[:95]}  {",".join(sorted(a))}')
