"""hfslinks.py <image.dmg> <folder 7z unpacked it to>: fill in the hard links of an HFS+ disk image.
7-Zip writes a hard-linked file as an empty one and puts the content in "[HFS+ Private Data]/iNode<number>"; which
number belongs to which name is only in the volume's catalog, read here as Apple's Technical Note TN1150 describes it."""
import os,sys,struct,subprocess as sp,shutil,tempfile,glob
def catalog(f):
    f.seek(1024); h=f.read(512)
    if h[:2] not in (b'H+',b'HX'): return
    bs=struct.unpack_from('>I',h,40)[0]; size,_,blocks=struct.unpack_from('>QII',h,272); ext=struct.unpack_from('>16I',h,288); d=b''
    for i in range(0,16,2):
        f.seek(ext[i]*bs); d+=f.read(ext[i+1]*bs)
    if len(d)<blocks*bs: raise SystemExit('the catalog has more than eight extents: not supported')
    n=struct.unpack_from('>I',d,24)[0]; ns=struct.unpack_from('>H',d,32)[0]
    while n:
        o=d[n*ns:(n+1)*ns]; n,_,_,_,cnt=struct.unpack_from('>IIbBH',o)
        for r in range(cnt):
            p=struct.unpack_from('>H',o,ns-2*(r+1))[0]; kl,parent,nl=struct.unpack_from('>HIH',o,p)
            name=o[p+8:p+8+2*nl].decode('utf-16-be','replace'); yield parent,name,o[p+2+kl+(kl&1):]
def main():
    img,out=sys.argv[1:3]; t=tempfile.mkdtemp(dir=os.path.dirname(os.path.abspath(img)))
    try:
        sp.run(['7z','x','-y','-tdmg','-o'+t,img],capture_output=True); done=0
        for part in sorted(glob.glob(t+'/*')):
            dirs={}; links=[]
            with open(part,'rb') as f:
                for parent,name,rec in catalog(f):
                    k=struct.unpack_from('>h',rec)[0]
                    if k==1: dirs[struct.unpack_from('>I',rec,8)[0]]=(parent,name)
                    elif k==2 and rec[48:56]==b'hlnkhfs+': links.append((parent,name,struct.unpack_from('>I',rec,44)[0]))
            inodes={int(n[5:]):os.path.join(d,n) for d,_,names in os.walk(out) for n in names if n[:5]=='iNode' and n[5:].isdigit()}  # not glob: it follows links, and an image's Applications link can point to itself
            for parent,name,num in links:
                parts=[name]
                while parent in dirs: parent,x=dirs[parent]; parts.append(x)
                p=os.path.realpath(os.path.join(out,*[x.replace('/',':') for x in reversed(parts)]))
                if not p.startswith(os.path.realpath(out)+'/') or num not in inodes or not os.path.isfile(p): print('skipped',p); continue
                os.remove(p); shutil.copy2(inodes[num],p); done+=1
        print(done,'hard links filled in')
    finally: shutil.rmtree(t)
main()
