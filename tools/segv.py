"""segv.py <app> [args]: run a test app off-screen as our own descendant, trace its threads, and print a symbolised
guest backtrace for every fatal-looking signal. Needs no debugger privileges (we are the subreaper, so Yama allows it)."""
import ctypes as C,os,sys,time,glob,signal,struct,subprocess as sp,plistlib,re,bisect,functools
A=os.path.expanduser('~/.local/share/anyon'); ENG=os.environ.get('ANYON_ENGINE',A+'/engines/dev'); D=ENG+'/bin/darling'; NM=next((x for x in ('/usr/bin/llvm-nm',) if os.path.exists(x)),'llvm-nm'); LIM=int(os.environ.get('ANYON_WAIT',25)); MAXH=int(os.environ.get('ANYON_HITS',6))
lc=C.CDLL(None,use_errno=True); lc.ptrace.argtypes=[C.c_long,C.c_long,C.c_void_p,C.c_void_p]; lc.ptrace.restype=C.c_long
CONT,GETREGS,SEIZE,GETSIG,LISTEN=7,12,0x4206,0x4202,0x4208; WALL=0x40000000
R='r15 r14 r13 r12 rbp rbx r11 r10 r9 r8 rax rcx rdx rsi rdi orig_rax rip cs eflags rsp ss fs_base gs_base ds es fs gs'.split()
def rd(pid,a,n):
    try:
        with open(f'/proc/{pid}/mem','rb',0) as f: f.seek(a); return f.read(n)
    except (OSError,ValueError,OverflowError): return b''
def maps(pid):
    o=[]
    for l in open(f'/proc/{pid}/maps'):
        p=l.split(None,5); a,b=(int(x,16) for x in p[0].split('-')); o.append((a,b,p[1],int(p[2],16),p[5].strip() if len(p)>5 else ''))
    return o
@functools.lru_cache(None)
def macho(path):
    """(slice offset, [(vmaddr,fileoff,size)], sorted symbols) of the x86_64 slice"""
    try: d=open(path,'rb').read(4096*16)
    except OSError: return None
    off=0
    if d[:4]==b'\xca\xfe\xba\xbe':
        for i in range(struct.unpack('>I',d[4:8])[0]):
            c,_,o,_,_=struct.unpack('>5I',d[8+20*i:28+20*i])
            if c==0x1000007: off=o
    f=open(path,'rb'); f.seek(off); h=f.read(32)
    if h[:4]!=b'\xcf\xfa\xed\xfe': return None
    n,z=struct.unpack('<II',h[16:24]); lc_=f.read(z); q=0; seg=[]
    for _ in range(n):
        c,s=struct.unpack('<II',lc_[q:q+8])
        if c==0x19: seg.append(struct.unpack('<4Q',lc_[q+24:q+56])[:4])
        q+=s
    sy=[]
    for l in sp.run([NM,'--arch=x86_64','--defined-only','-n',path],capture_output=True,text=True,errors='replace').stdout.splitlines():
        p=l.split(None,2)
        if len(p)==3 and p[1] in 'tTsS': sy.append((int(p[0],16),p[2]))
    return off,seg,sy
def sym(ms,a):
    for lo,hi,pr,fo,p in ms:
        if lo<=a<hi:
            if not p.startswith('/'): return f'[{p or "anon"} {pr}]+{a-lo:#x}'
            p=re.sub(r'^/.*?/prefixes/[^/]+(?=/)','',p) if not os.path.exists(p) else p
            m=macho(p) or macho(next((x for x in (ENG+'/libexec/darling'+p,) if os.path.exists(x)),p)); b=os.path.basename(p)
            if not m: return f'{p}+{a-lo+fo:#x} (file)'
            x=a-lo+fo-m[0]
            for va,vs,o,fs in m[1]:
                if o<=x<o+fs: 
                    v=x-o+va; i=bisect.bisect(m[2],(v,'\x7f'))-1
                    return f'{b} {m[2][i][1][:90]}+{v-m[2][i][0]:#x}  (vm {v:#x})' if i>=0 else f'{b} vm {v:#x}'
            return f'{b}+{x:#x}'
    return 'unmapped'
def regs(t):
    b=(C.c_ulonglong*27)(); return dict(zip(R,b)) if lc.ptrace(GETREGS,t,None,C.byref(b))==0 else None
def report(pid,t,sg):
    r=regs(t); 
    if not r: return
    si=(C.c_char*128)(); lc.ptrace(GETSIG,t,None,C.byref(si)); code,=struct.unpack('<i',si.raw[8:12]); addr,=struct.unpack('<Q',si.raw[16:24]); ms=maps(pid)
    nm=open(f'/proc/{pid}/task/{t}/comm').read().strip()
    print(f'\n=== {signal.Signals(sg).name} code {code} fault address {addr:#x}  thread "{nm}" {t} of {pid}\n'+' '.join(f'{k}={r[k]:#x}' for k in 'rax rbx rcx rdx rsi rdi rbp rsp r8 r9 r10 r11 r12 r13 r14 r15'.split()))
    print('  pc ',sym(ms,r['rip']),' bytes',rd(pid,r['rip'],16).hex()); fp=r['rbp']; k=0
    if not sym(ms,r['rip']).count(' ') : 
        q=rd(pid,r['rsp'],8); print('  [sp]',sym(ms,struct.unpack('<Q',q)[0]) if q else '?')
    while k<32:
        q=rd(pid,fp,16)
        if len(q)<16: break
        n,ra=struct.unpack('<QQ',q)
        if not ra: break
        print(f'  #{k:<2d}',sym(ms,ra-1)); k+=1
        if n<=fp: break
        fp=n
    sys.stdout.flush()
def trace(a,ex,runner=None):
    seen={}; hits=0; t0=time.time()
    while time.time()-t0<LIM and (hits<MAXH or runner) and not (runner and runner.returncode is not None):
        for p in glob.glob('/proc/[0-9]*'):
            pid=int(p[6:])
            if pid in seen: continue
            try: cl=open(p+'/cmdline','rb').read().split(b'\0')[0].decode(errors='replace'); e=os.readlink(p+'/exe')
            except OSError: continue
            if (a or ex) in cl and e.endswith('mldr'):
                for th in os.listdir(p+'/task'):
                    if int(th) not in seen and lc.ptrace(SEIZE,int(th),None,C.c_void_p(8|2|4))==0: seen[int(th)]=pid
        while True:
            try: w,st=os.waitpid(-1,os.WNOHANG|WALL)
            except ChildProcessError: break
            if not w: break
            if not os.WIFSTOPPED(st):
                if runner and w==runner.pid: runner.returncode=st; break
                if seen.pop(w,None)==w: print(f'process {w} ended, status {st:#x}',flush=True)
                continue
            sg=os.WSTOPSIG(st); ev=st>>16; send=0
            if ev in(1,2,3):
                m=C.c_ulong(); lc.ptrace(0x4201,w,None,C.byref(m)); seen[m.value]=seen.get(w,w) if ev==3 else m.value
            elif ev==128: 
                seen.setdefault(w,w)
                if sg in(19,20,21,22): lc.ptrace(LISTEN,w,None,None); continue
            elif not ev:
                send=sg
                if sg in(4,5,6,7,8,11): 
                    try: report(int(re.search(r'Tgid:\s+(\d+)',open(f'/proc/{w}/status').read())[1]),w,sg); hits+=1
                    except Exception as x: print('report failed',repr(x))
            lc.ptrace(CONT,w,None,C.c_void_p(send))
        time.sleep(.003)
def main():
    t=sys.argv[1]
    follow=t=='-c'  # segv.py -c <part of the Mac program's path> <command...>: run a command (tools/play.sh) and trace the program it starts
    if follow:
        lc.prctl(36,1,0,0,0); a=None; ex=sys.argv[2]; runner=sp.Popen(sys.argv[3:]); return trace(a,ex,runner)
    if os.path.isfile(t): ex=os.path.abspath(t); t=os.path.basename(t); a=None  # a single Mac program
    else: a=[p for p in sp.run(['find',f'{A}/testapps/{t}/x','-maxdepth','5','-name','*.app','-not','-path','*.app/*'],capture_output=True,text=True).stdout.split('\n') if p][0]
    if a: ex=f"{a}/Contents/MacOS/{plistlib.load(open(a+'/Contents/Info.plist','rb'))['CFBundleExecutable']}"
    os.makedirs(A+'/runs',exist_ok=True); log=f'{A}/runs/{t}.trace.log'
    env={k:os.environ[k] for k in ('HOME','USER','LANG','XDG_RUNTIME_DIR','PATH') if k in os.environ}; env.update(DPREFIX=f'{A}/testhome/prefixes/t-{t}',DARLING_ROOTLESS='1',PULSE_SERVER='unix:/nonexistent'); env.update(e.split('=',1) for e in os.environ.get('ANYON_ENV','').split())
    lc.prctl(36,1,0,0,0) # PR_SET_CHILD_SUBREAPER: daemonised engine processes stay our descendants
    sp.run([D,'shutdown'],env=env,capture_output=True)
    sp.Popen(['gamescope','--backend','headless','-W','1280','-H','800','--','sh','-c','unset WAYLAND_DISPLAY GAMESCOPE_WAYLAND_DISPLAY; "$@"','x',D,'exec',ex,*sys.argv[2:]],env=env,stdout=open(log,'wb'),stderr=sp.STDOUT)
    trace(a,ex)
    sp.run([D,'shutdown'],env=env,capture_output=True)
if __name__=='__main__': main()
