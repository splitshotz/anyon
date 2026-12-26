"""Download current Mac apps (Intel variant) by Homebrew cask name, checking their published sha256."""
import json,os,shutil,subprocess,sys,hashlib,concurrent.futures as cf,urllib.request
D=os.path.expanduser('~/.local/share/anyon/testapps'); os.makedirs(D,exist_ok=True)
KEEP=int(os.environ.get('ANYON_KEEP_GB',50))*2**30  # stays free on the disk; six downloads at a time get 2 GB each on top
def get(t):
    try: x=json.load(urllib.request.urlopen(urllib.request.Request(f'https://formulae.brew.sh/api/cask/{t}.json',headers={'User-Agent':'curl/8'}),timeout=30))
    except Exception as e: return t,f'no cask: {e}'
    v=x.get('variations') or {}; u,h=x['url'],x['sha256']
    for k in ('sequoia','sonoma','tahoe','ventura'):  # keys without arm64_ are Intel builds
        if 'url' in v.get(k,{}): u,h=v[k]['url'],v[k].get('sha256',h); break
    if shutil.disk_usage(D).free<KEEP+6*2*10**9: return t,'not downloaded: would leave too little free space (ANYON_KEEP_GB)'
    d=f'{D}/{t}'; os.makedirs(d+'/x',exist_ok=True); f=d+'/dl'
    r=subprocess.run(['curl','-sSfL','-m','200','--max-filesize','450000000','-A','Mozilla/5.0','-o',f,'--',u],capture_output=True,text=True)
    if r.returncode: return t,'download failed '+r.stderr.strip()[-120:]
    if h!='no_check' and hashlib.file_digest(open(f,'rb'),'sha256').hexdigest()!=h: os.remove(f); return t,'sha256 mismatch, deleted'
    if open(f,'rb').read(2)==b'PK': subprocess.run(['bsdtar','-xf',f,'-C',d+'/x'],capture_output=True)  # 7z drops framework symlinks
    else:
        subprocess.run(['7z','x','-y','-snld','-o'+d+'/x',f],capture_output=True)
        subprocess.run([sys.executable,'-I',os.path.dirname(os.path.abspath(__file__))+'/hfslinks.py',f,d+'/x'],capture_output=True)
    a=subprocess.run(['find',d+'/x','-maxdepth','4','-name','*.app','-not','-path','*.app/*'],capture_output=True,text=True).stdout.split('\n')[0]
    os.remove(f); return t,f'v{x["version"]} sha={"ok" if h!="no_check" else "unpinned"} {a[len(d):] or "NO APP FOUND"}'
with cf.ThreadPoolExecutor(6) as e:
    for r in e.map(get,sys.argv[1:]): print(*r,flush=True)
