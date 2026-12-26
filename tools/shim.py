"""shim.py <app> <framework install path> <file.c>: experiment only. In one app's test prefix, replace a framework by
file.c + a re-export of the original, to see what an app needs next before writing the real fix in the engine."""
import sys,os,glob,subprocess as sp,shutil
A=os.path.expanduser('~/.local/share/anyon'); ENG=os.environ.get('ANYON_ENGINE',sorted(glob.glob(A+'/engines/*'))[-1]); R=ENG+'/libexec/darling'
app,lib,src=sys.argv[1:]; real=os.path.realpath(R+lib); g=real[len(R):]; W=A+'/cache/shim'; os.makedirs(W,exist_ok=True)
def x(*a):
    r=sp.run(a,capture_output=True,text=True)
    if r.returncode: sys.exit(' '.join(a[:2])+': '+r.stderr[:800])
x('llvm-lipo',real,'-thin','x86_64','-output',W+'/real'); d=bytearray(open(W+'/real','rb').read()); o=32
for _ in range(int.from_bytes(d[16:20],'little')):
    c,z=(int.from_bytes(d[o+i:o+i+4],'little') for i in (0,4))
    if c==0xd:
        q=o+int.from_bytes(d[o+8:o+12],'little'); e=d.index(0,q); idn=d[q:e].decode(); d[e-1:e]=b'_'
    o+=z
open(W+'/real','wb').write(d); dst=f'{A}/prefixes/t-{app}'; os.makedirs(os.path.dirname(dst+g),exist_ok=True); os.makedirs(os.path.dirname(dst+idn),exist_ok=True); shutil.copy(W+'/real',dst+idn[:-1]+'_')
x('clang','-target','x86_64-apple-macos11','-ffreestanding','-fno-stack-protector','-O1','-c',src,'-o',W+'/s.o')
x('ld64.lld','-dylib','-arch','x86_64','-platform_version','macos','11.0','26.0','-syslibroot',R,'-o',dst+g,'-install_name',idn,'-compatibility_version','1','-current_version','1',W+'/s.o','-reexport_library',W+'/real','-framework','CoreFoundation','-lSystem','-adhoc_codesign')
print('shimmed',idn,'for',app)
