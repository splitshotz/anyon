"""sample.py <part of the Mac program's path> <report file> <seconds> <command...>: a sampling profiler that needs no privileges.
Runs the command (tools/play.sh -k ...) and stays until the Mac program ends. Each time <report file>.go appears, it samples the
program's threads for that many seconds and writes the report: for each busy thread where it was, and the whole call stack of each that only waited."""
import sys,os,time,glob,signal,struct,collections,ctypes as C,subprocess as sp
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import segv as G
lc=G.lc; INTERRUPT,DETACH=0x4207,17
def ticks(p,t):
    try: q=open(f'/proc/{p}/task/{t}/stat').read().rsplit(')',1)[1].split(); return int(q[11])+int(q[12])
    except (OSError,IndexError): return 0
def mine(p):
    while p>1:
        if p==os.getpid(): return True
        try: p=int(open(f'/proc/{p}/stat').read().rsplit(')',1)[1].split()[1])
        except (OSError,IndexError): return False
    return False
def find(m):
    best=None
    for d in glob.glob('/proc/[0-9]*'):
        try:
            if m in open(d+'/cmdline','rb').read().split(b'\0')[0].decode(errors='replace') and os.readlink(d+'/exe').endswith('mldr') and mine(int(d[6:])):
                r=int(open(d+'/statm').read().split()[1]); best=max(best or (0,0),(r,int(d[6:])))
        except (OSError,IndexError): pass
    return best and best[1]
def stack(p,t):
    r=G.regs(t)
    if not r: return ()
    o=[r['rip']]; fp=r['rbp']
    for _ in range(60):
        q=G.rd(p,fp,16)
        if len(q)<16: break
        n,ra=struct.unpack('<QQ',q)
        if not ra: break
        o.append(ra-1)
        if n<=fp: break
        fp=n
    return tuple(o)
def sample(p,secs,out):
    ts=[int(t) for t in os.listdir(f'/proc/{p}/task')]; t0=time.time(); c0={t:ticks(p,t) for t in ts}; got=collections.defaultdict(list)
    ok=[t for t in ts if lc.ptrace(G.SEIZE,t,None,None)==0]; use=ok; n=0
    while time.time()-t0<secs:
        for t in use:
            if lc.ptrace(INTERRUPT,t,None,None): continue
            try: _,st=os.waitpid(t,G.WALL)
            except ChildProcessError: continue
            if not os.WIFSTOPPED(st): continue
            sg=os.WSTOPSIG(st) if st>>16==0 else 0
            b=ticks(p,t); got[t].append((b,stack(p,t))); lc.ptrace(G.CONT,t,None,C.c_void_p(sg))
        n+=1
        if n==10: use=sorted(ok,key=lambda t:c0[t]-ticks(p,t))[:10] # the ten busiest from here on
        time.sleep(.02)
    dt=time.time()-t0; ms=G.maps(p); memo={}
    def nm(a):
        if a not in memo: memo[a]=G.sym(ms,a).split('  (vm')[0].rsplit('+0x',1)[0]
        return memo[a]
    with open(out+'.part','w') as f:
        for t in sorted(ok,key=lambda t:c0[t]-ticks(p,t))[:8]:
            s=got[t]; cpu=(ticks(p,t)-c0[t])/dt; f.write(f'\n=== thread {t} {open(f"/proc/{p}/task/{t}/comm").read().strip()}: {cpu:.0f}% of a core, {len(s)} samples\n')
            leaf=collections.Counter(nm(x[0]) for _,x in s if x); inc=collections.Counter(); 
            for _,x in s: inc.update({nm(a) for a in x})
            f.write('  at:\n'+''.join(f'   {100*v//len(s):3d}% {k[:150]}\n' for k,v in leaf.most_common(8))+'  under:\n'+''.join(f'   {100*v//len(s):3d}% {k[:170]}\n' for k,v in inc.most_common(45)))
        for t in ok: # where the threads that did nothing wait, innermost call first
            s=[x for _,x in got[t] if x]
            if s and (c:=collections.Counter(s).most_common(1)[0])[1]>.6*len(s): f.write(f'\n--- thread {t} waits ({c[1]} of {len(s)} samples):\n'+''.join(f'   {G.sym(ms,a)[:190]}\n' for a in c[0]))
    for t in ok:
        if lc.ptrace(INTERRUPT,t,None,None)==0:
            try: os.waitpid(t,G.WALL)
            except ChildProcessError: pass
            lc.ptrace(DETACH,t,None,None)
    os.rename(out+'.part',out)
m,out,secs=sys.argv[1],os.path.abspath(sys.argv[2]),float(sys.argv[3]); lc.prctl(36,1,0,0,0); c=sp.Popen(sys.argv[4:]); seen=False
while True:
    p=find(m); seen=seen or bool(p)
    if not p and seen and c.poll() is not None: break
    if p and os.path.exists(out+'.go'): os.remove(out+'.go'); sample(p,secs,out)
    time.sleep(.3)
