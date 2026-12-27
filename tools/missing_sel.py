"""missing_sel.py [apps]: Objective-C methods that apps call but neither they nor any engine library implement.
A hit is a candidate: the app may check respondsToSelector: first, or may be calling something it only uses on old systems."""
import os,sys,struct,glob,collections,pickle,concurrent.futures as cf
A=os.path.expanduser('~/.local/share/anyon'); ENG=os.environ.get('ANYON_ENGINE',A+'/engines/dev')
def scan(path):
    """(selectors called, selectors implemented) of the x86_64 slice, or None if it is not a Mach-O file"""
    try:
        with open(path,'rb') as f:
            m=f.read(4)
            if m not in(b'\xca\xfe\xba\xbe',b'\xcf\xfa\xed\xfe'): return None
            d=m+f.read()
    except OSError: return None
    if m==b'\xca\xfe\xba\xbe':
        if len(d)<8 or d[4:8]>=b'\0\0\0\x20': return None # a Java class: a version from 44 on where the number of slices would be
        for i in range(min(struct.unpack('>I',d[4:8])[0],20)):
            c,_,o,z,_=struct.unpack_from('>5I',d,8+20*i)
            if c==0x1000007: d=d[o:o+z]; break
        else: return None
    if d[:8]!=b'\xcf\xfa\xed\xfe\x07\0\0\x01': return None
    n=struct.unpack_from('<I',d,16)[0]; q=32; segs=[]; sec={}; base=None
    for _ in range(n):
        c,z=struct.unpack_from('<II',d,q)
        if c==0x19:
            va,vs,fo,fs=struct.unpack_from('<4Q',d,q+24); segs.append((va,vs,fo,fs)); ns=struct.unpack_from('<I',d,q+64)[0]
            if d[q+8:q+15]==b'__TEXT\0': base=va
            for k in range(ns):
                s=q+72+80*k; sec[d[s:s+16].rstrip(b'\0').decode()]=struct.unpack_from('<QQI',d,s+32)
        q+=z
    if '__objc_imageinfo' not in sec: return set(),set()
    def off(v):
        for va,vs,fo,fs in segs:
            if va<=v<va+fs: return fo+v-va
    def ptr(v):
        if v>>63 or not v: return 0
        t=v&0xfffffffff
        return t if t>=(base or 0) else t+base
    def u64(v):
        o=off(v); return struct.unpack_from('<Q',d,o)[0] if o is not None and o+8<=len(d) else 0
    def s(v):
        o=off(v)
        if o is None: return ''
        return d[o:d.find(b'\0',o)].decode('latin1')
    def lst(name):
        if name not in sec: return []
        va,z,fo=sec[name]; return [ptr(x) for x in struct.unpack_from(f'<{z//8}Q',d,fo)]
    impl=set()
    def methods(v):
        o=off(v) if v else None
        if o is None: return
        f,c=struct.unpack_from('<II',d,o)
        if c>200000: return
        if f&0x80000000:
            for i in range(c):
                a=v+8+12*i; r=struct.unpack_from('<i',d,o+8+12*i)[0]; impl.add(s(ptr(u64(a+r))) if not f&0x40000000 else s(a+r))
        else:
            for i in range(c): impl.add(s(ptr(struct.unpack_from('<Q',d,o+8+(f&0xfffc)*i)[0])))
    def props(v):
        # dynamic properties are resolved at run time, so their accessors count as implemented
        o=off(v) if v else None
        if o is None: return
        z,c=struct.unpack_from('<II',d,o)
        for i in range(min(c,20000)):
            a,b=struct.unpack_from('<QQ',d,o+8+z*i); nm,at=s(ptr(a)),s(ptr(b))
            if ',D' in at and nm: impl.update((nm,'set'+nm[0].upper()+nm[1:]+':'))
    for c in lst('__objc_classlist'):
        for k in (c,ptr(u64(c))):
            if k:
                ro=ptr(u64(k+32))&~7
                if ro: methods(ptr(u64(ro+32))); props(ptr(u64(ro+64)))
    for c in lst('__objc_catlist')+lst('__objc_catlist2'):
        methods(ptr(u64(c+16))); methods(ptr(u64(c+24)))
    return {s(p) for p in lst('__objc_selrefs') if p}-{''},impl-{''}
def tree(root):
    return [os.path.join(r,f) for r,_,fs in os.walk(root) for f in fs if not os.path.islink(os.path.join(r,f)) and not f.endswith(('.png','.h','.strings','.plist','.nib','.js','.py'))]
if __name__=='__main__':
    apps=sys.argv[1:] or sorted(os.listdir(A+'/testapps')); R=ENG+'/libexec/darling'
    with cf.ProcessPoolExecutor(8) as ex:
        eng=set()
        for r in ex.map(scan,tree(R+'/System/Library')+tree(R+'/usr/lib'),chunksize=40):
            if r: eng|=r[1]
        use=collections.defaultdict(set)
        for a in apps:
            u,i=set(),set()
            for r in ex.map(scan,tree(f'{A}/testapps/{a}/x'),chunksize=20):
                if r: u|=r[0]; i|=r[1]
            for x in u-i-eng: use[x].add(a)
            print(f'{a:20} calls {len(u):6}  missing {len(u-i-eng)}')
    print(f'engine implements {len(eng)}\n')
    for x,a in sorted(use.items(),key=lambda t:(-len(t[1]),t[0])): print(len(a),x,'  ',','.join(sorted(a)))
