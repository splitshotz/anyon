"""Imports and exports of a Mach-O file's x86_64 slice, read the way dyld reads them: bind opcodes or chained fixups,
and the export trie. The symbol table is not used: release builds strip it (then llvm-nm shows nothing)."""
import struct
FAT=b'\xca\xfe\xba\xbe'
def slice64(path):
    try: d=open(path,'rb').read()
    except OSError: return None
    if d[:4]==FAT:
        for i in range(min(struct.unpack_from('>I',d,4)[0],20)):
            c,_,o,z,_=struct.unpack_from('>5I',d,8+20*i)
            if c==0x1000007: d=d[o:o+z]; break
    return d if d[:8]==b'\xcf\xfa\xed\xfe\x07\0\0\x01' else None
def uleb(d,p):
    r=s=0
    while 1:
        b=d[p]; p+=1; r|=(b&127)<<s; s+=7
        if b<128: return r,p
def cstr(d,p): return d[p:d.index(b'\0',p)].decode('utf8','replace')
class MachO:
    """id: install name; libs: [(path, weak, reexported)]; blob: (offset,size) of the linkedit tables"""
    def __init__(s,path):
        s.path=path; s.d=d=slice64(path); s.id=None; s.libs=[]; s.blob={}; s.rpaths=[]
        if d is None: return
        q=32
        for _ in range(struct.unpack_from('<I',d,16)[0]):
            c,z=struct.unpack_from('<II',d,q); k=c&0x7fffffff
            if k in(0xc,0x18,0x1f,0x20,0x23): s.libs.append((cstr(d,q+struct.unpack_from('<I',d,q+8)[0]),k==0x18,k==0x1f))
            elif k==0xd: s.id=cstr(d,q+struct.unpack_from('<I',d,q+8)[0])
            elif k==0x1c: s.rpaths.append(cstr(d,q+struct.unpack_from('<I',d,q+8)[0]))
            elif k==0x22:
                v=struct.unpack_from('<10I',d,q+8)
                for i,n in enumerate(('rebase','bind','weak','lazy','trie')):
                    if v[2*i+1]: s.blob[n]=v[2*i:2*i+2]
            elif k==2: s.blob['symtab']=struct.unpack_from('<4I',d,q+8)
            elif k==0x33: s.blob['trie']=struct.unpack_from('<II',d,q+8)
            elif k==0x34: s.blob['chain']=struct.unpack_from('<II',d,q+8)
            q+=z
    def _opcodes(s,which):
        if which not in s.blob: return
        d=s.d; p,z=s.blob[which]; e=p+z; o=0; n=''; w=False
        while p<e:
            b=d[p]; p+=1; op=b&0xf0; im=b&15
            if op==0:
                if which!='lazy': return
            elif op==0x10: o=im
            elif op==0x20: o,p=uleb(d,p)
            elif op==0x30: o=im-16 if im else 0
            elif op==0x40: n=cstr(d,p); p=d.index(b'\0',p)+1; w=bool(im&1)
            elif op in(0x60,0x70,0x80): _,p=uleb(d,p)
            elif op==0x90: yield n,o,w
            elif op==0xa0: _,p=uleb(d,p); yield n,o,w
            elif op==0xb0: yield n,o,w
            elif op==0xc0: _,p=uleb(d,p); _,p=uleb(d,p); yield n,o,w
            elif op==0xd0:  # threaded: only the ordinal-table subcommand has an operand
                if im==0: _,p=uleb(d,p)
    def _classic(s):
        """(name, type, ordinal, weak) of the symbol table, for libraries older than both kinds of tables"""
        if 'symtab' not in s.blob or 'chain' in s.blob or 'bind' in s.blob or 'lazy' in s.blob: return
        o,n,so,_=s.blob['symtab']
        for i in range(n):
            x,t,_,desc,_=struct.unpack_from('<IBBHQ',s.d,o+16*i)
            if t&1 and not t&0xe0: yield cstr(s.d,so+x),t&0xe,desc>>8&255,bool(desc&0x40)
    def imports(s):
        """{(symbol, library ordinal): weak}. Ordinal n>0 is libs[n-1]; 0 self, -1 main program, -2 flat, -3 coalesced."""
        r={}
        if s.d is None: return r
        def add(n,o,w): r[n,o]=w and r.get((n,o),True)
        for k in('bind','lazy'):
            for n,o,w in s._opcodes(k): add(n,o,w)
        for n,t,o,w in s._classic():
            if t==0: add(n,o-256 if o>0xfd else o,w)
        if 'chain' in s.blob:
            d=s.d; h=s.blob['chain'][0]; _,_,io,so,cnt,fmt,sf=struct.unpack_from('<7I',d,h)
            if sf: raise ValueError('compressed chained-fixup names: '+s.path)
            for i in range(cnt):
                if fmt==3: v=struct.unpack_from('<Q',d,h+io+16*i)[0]; o,w,no=v&0xffff,v>>16&1,v>>32; o-=65536*(o>0xfff0)
                else: v=struct.unpack_from('<I',d,h+io+(4 if fmt==1 else 8)*i)[0]; o,w,no=v&255,v>>8&1,v>>9; o-=256*(o>0xf0)
                add(cstr(d,h+so+no),o,bool(w))
        return r
    def exports(s):
        r=set()
        if s.d is None: return r
        if 'trie' not in s.blob: return {n for n,t,_,_ in s._classic() if t}
        d=s.d; b,z=s.blob['trie']
        if not z: return r
        st=[(b,b'')]
        while st:
            p,n=st.pop(); t,p=uleb(d,p)
            if t: r.add(n.decode('utf8','replace'))
            p+=t; c=d[p]; p+=1
            for _ in range(c):
                e=d.index(b'\0',p); m=n+d[p:e]; o,p=uleb(d,e+1); st.append((b+o,m))
        return r
