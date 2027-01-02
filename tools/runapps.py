"""Launch each app in its own prefix on a hidden gamescope display; record windows, first error and a screenshot."""
import subprocess as sp,os,sys,time,plistlib,re,glob,concurrent.futures as cf
A=os.path.expanduser('~/.local/share/anyon'); ENG=os.environ.get('ANYON_ENGINE',sorted(glob.glob(A+'/engines/*'))[-1]); D=ENG+'/bin/darling'
OUT=os.environ.get('ANYON_OUT',A+'/runs'); os.makedirs(OUT,exist_ok=True); WAIT=int(os.environ.get('ANYON_WAIT',30)); EXTRA=os.environ.get('ANYON_ENV','').split()
# as in testenv.sh: no message bus, or a link the app opens goes to the person's own browser, which may sign the app in to their account
SAFE=dict(x.split('=',1) for x in sp.run(['bash','-c','. "$0" && env -0',os.path.dirname(os.path.realpath(__file__))+'/testenv.sh'],capture_output=True,text=True,check=True).stdout.split('\0') if '=' in x)
assert '/run/user' not in SAFE['DBUS_SESSION_BUS_ADDRESS'],'the test environment would reach the desktop'
def out(*a,**k): return sp.run(a,capture_output=True,text=True,errors='replace',**k).stdout
def run(t):
    a=[p for p in out('find',f'{A}/testapps/{t}/x','-maxdepth','5','-name','*.app','-not','-path','*.app/*').split('\n') if p][0]
    pl=plistlib.load(open(a+'/Contents/Info.plist','rb')); ex=f"{a}/Contents/MacOS/{pl['CFBundleExecutable']}"; sp.run(['chmod','-R','u+rwX',a]); os.chmod(ex,0o755)
    env={k:SAFE[k] for k in ('HOME','USER','LANG','XDG_RUNTIME_DIR','PATH','XDG_CONFIG_HOME','PULSE_SERVER','PIPEWIRE_RUNTIME_DIR','DBUS_SESSION_BUS_ADDRESS') if k in SAFE}
    env.update(DPREFIX=f'{A}/testhome/prefixes/t-{t}',DARLING_ROOTLESS='1'); env.update(e.split('=',1) for e in EXTRA)
    log=f'{OUT}/{t}.log'; dn=f'{OUT}/{t}.display'
    for f in [dn,log,*glob.glob(f'{OUT}/{t}-*.png')]:  # never judge a run by the last one's leftovers
        if os.path.exists(f): os.remove(f)
    # gamescope starts a private Xwayland; the inner shell publishes its display number, then becomes the app
    p=sp.Popen(['gamescope','--backend','headless','-W','1280','-H','800','--','sh','-c','echo "$DISPLAY" >"$1"; unset WAYLAND_DISPLAY GAMESCOPE_WAYLAND_DISPLAY; shift; "$@" >"$0" 2>&1; echo "EXIT $?" >>"$0"',log,dn,D,'exec',ex]+os.environ.get('ANYON_ARGS','').split(),
      env=env,stdout=open(f'{OUT}/{t}.gs','wb'),stderr=sp.STDOUT,start_new_session=True)
    t0=time.time(); first=None; best=0; L=''; disp=None
    while time.time()-t0<WAIT and p.poll() is None:
        time.sleep(.5)
        if not disp and os.path.exists(dn): disp=open(dn).read().strip() or None
        if disp:
            n=0
            for w in out('xdotool','search','--onlyvisible','--name','.',env=dict(env,DISPLAY=disp)).split():
                g=re.search(r'(\d+)x(\d+)',out('xdotool','getwindowgeometry',w,env=dict(env,DISPLAY=disp)))
                n+=bool(g and int(g[1])>60 and int(g[2])>40)
            best=max(best,n); first=first or (n and time.time()-t0) or None
        L=open(log,errors='replace').read() if os.path.exists(log) else ''
        if re.search(r'^EXIT ',L,re.M): break
    alive=p.poll() is None and not re.search(r'^EXIT ',L,re.M); shot=f'{OUT}/{t}.png'
    if disp and alive:
        for w in out('xdotool','search','--onlyvisible','--name','.',env=dict(env,DISPLAY=disp)).split()[:4]: sp.run(['import','-display',disp,'-window',w,f'{OUT}/{t}-{w}.png'],env=env,capture_output=True,timeout=20)
    sp.run([D,'shutdown'],env=env,capture_output=True,timeout=30); p.terminate()
    k=re.findall(r'(Library not loaded: \S+|Symbol not found: \S+|\*\*\* Terminating[^\n]{0,200}|unrecognized selector[^\n]{0,90}|panicked[^\n]{0,160}|Fatal[^\n]{0,140})',L)
    e=re.search(r'^EXIT (\d+)',L,re.M); tail=[x for x in L.strip().splitlines() if not x.startswith('EXIT')]
    return f"{t:20s} {'ALIVE' if alive else 'exit '+(e[1] if e else '?'):9s} windows={best} first={'%.1fs'%first if first else '-':6s} {(k[0] if k else (tail or [''])[-1])[:200]}"
with cf.ThreadPoolExecutor(5) as ex_:
    for f in cf.as_completed([ex_.submit(run,t) for t in sys.argv[1:]]):
        try: print(f.result(),flush=True)
        except Exception as e: print('RUNNER ERROR',repr(e)[:300],flush=True)
