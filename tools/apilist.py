"""apilist.py <folder>: the names of everything public in the frameworks of macOS, from the index of Apple's documentation.
Writes <folder>/api.txt, one line each: framework, kind, class or protocol, name. tools/apicheck.m reads it. Downloads are kept in the folder;
the lists are Apple's, so they stay out of the repository: only the counts go into it."""
import concurrent.futures as cf,json,os,sys,urllib.request
O=sys.argv[1]; os.makedirs(O+'/raw',exist_ok=True); B='https://developer.apple.com/tutorials/data/'
KINDS={'class','protocol','method','property','func','var'}
def get(path,name):
    f=f'{O}/raw/{name}.json'
    if not os.path.exists(f):
        try: d=urllib.request.urlopen(urllib.request.Request(B+path,headers={'User-Agent':'Mozilla/5.0'}),timeout=60).read()
        except Exception as e:
            if getattr(e,'code',0)!=404: print('not read:',path,e,file=sys.stderr); return {}
            d=b'{}'
        with open(f+'~','wb') as h: h.write(d)
        os.replace(f+'~',f)
    try: return json.load(open(f))
    except ValueError: return {}
def framework(slug):
    m=get(f'documentation/{slug}.json','about-'+slug).get('metadata',{})
    mac=[p for p in m.get('platforms') or [] if p.get('name')=='macOS' and not p.get('unavailable')]
    if m.get('symbolKind')!='module' or not mac: return slug,None,[],0
    L=get(f'index/{slug}','index-'+slug).get('interfaceLanguages',{}); title=m['title']; out=set(); swift=0
    def walk(n,owner):
        nonlocal swift
        k,t=n.get('type'),n.get('title') or ''
        # an entry of another framework is counted there
        if (n.get('path') or '').startswith(f'/documentation/{slug}/') and not n.get('external') and k in KINDS:
            if k in('method','property') and owner is None: pass
            else: out.add((title,k,owner[1]+':'+owner[0] if k in('method','property') else '',t))
        own=(t,k) if k in('class','protocol') else owner
        for c in n.get('children') or []: walk(c,own)
    for n in L.get('occ') or []: walk(n,None)
    if not out:
        def count(n):
            nonlocal swift
            swift+=n.get('type') in('struct','class','func','method','property','init','protocol','enum')
            for c in n.get('children') or []: count(c)
        for n in L.get('swift') or []: count(n)
    return slug,title,sorted(out),swift
T=get('documentation/technologies.json','technologies')
S=sorted({r['url'].split('/')[2].lower() for r in T['references'].values() if r.get('url','').startswith('/documentation/') and r['url'].count('/')==2})
with cf.ThreadPoolExecutor(8) as e: R=[r for r in e.map(framework,S) if r[1]]
with open(O+'/api.txt','w') as f:
    for _,_,l,_ in R:
        for x in l: f.write('\t'.join(x)+'\n')
with open(O+'/swift.txt','w') as f:
    for _,t,l,s in R:
        if not l: f.write(f'{t}\t{s}\n')
print(len(R),'frameworks on macOS;',sum(1 for r in R if r[2]),'with C or Objective-C names:',sum(len(r[2]) for r in R),'names;',sum(1 for r in R if not r[2]),'only for Swift:',sum(r[3] for r in R if not r[2]))
