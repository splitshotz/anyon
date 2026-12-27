"""progress.py [--measure] [--issues]: draw progress/*.svg and the progress part of README.md.
progress/status.json is kept by hand: the roadmap. The apps come from anyondb/apps.json. --measure also surveys the apps in
~/.local/share/anyon/testhome/apps and the recorded shaders, and keeps the counts in progress/measured.json."""
import collections,concurrent.futures as cf,datetime,html,json,math,os,re,subprocess,sys
H=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); P=H+'/progress/'; sys.path.insert(0,H+'/tools')
G,X,Y,BG='#2ea043','#6e7681','#d29922','#0d1117'
def survey(d):
    import missing as m
    from macho_syms import MachO
    M=[]
    for p in m.machos(d):
        try: x=MachO(p)
        except Exception: continue
        if x.d: M.append(x)
    out=set()
    for x in M:
        for (s,o),w in x.imports().items():
            if 0<o<=len(x.libs):
                l=x.libs[o-1][0]
                if l.startswith(('/usr/lib/','/System/Library/')) and '/PrivateFrameworks/' not in l:
                    f=m.find(l)
                    exported=bool(f and s in m.closure(f))
                    is_stub=exported and (s in stub_closure(f) or s in STUB_OBJC)
                    out.add((os.path.basename(l),s,exported and not is_stub,is_stub))
    return os.path.basename(d.rstrip('/')),out
def stub_closure(p):
    import missing as m
    if p not in STUB_CL:
        s=set(); todo=[p]; seen=set()
        while todo:
            q=todo.pop()
            if q in seen: continue
            seen.add(q); s|=DYLIB_STUBS.get(q,set()); _,r=m.LIB[q]; todo+=[f for f in map(m.find,r) if f]
        STUB_CL[p]=s
    return STUB_CL[p]
def init(stubs):
    global DYLIB_STUBS,STUB_OBJC,STUB_CL
    import missing; missing.init()
    dylib_stubs,objc_stub_classes=stubs
    DYLIB_STUBS=dylib_stubs
    STUB_OBJC={f'_OBJC_CLASS_$_{c}' for c in objc_stub_classes}|{f'_OBJC_METACLASS_$_{c}' for c in objc_stub_classes}
    STUB_CL={}
def measure():
    import missing,hollow; missing.engine()
    stubs=hollow.engine_stubs()
    A=os.path.expanduser('~/.local/share/anyon/testhome/apps'); D=[f'{A}/{t}' for t in sorted(os.listdir(A)) if os.path.isdir(f'{A}/{t}')]
    have=collections.defaultdict(dict); stubbed=collections.defaultdict(dict); n=0
    with cf.ProcessPoolExecutor(8,initializer=init,initargs=(stubs,)) as e:
        for t,o in e.map(survey,D):
            n+=bool(o)
            for l,s,ok,is_stub in o:
                have[l][s]=have[l].get(s,False) or ok
                stubbed[l][s]=stubbed[l].get(s,False) or is_stub
    stubs_excluded=sum(1 for l,syms in stubbed.items() for s,st in syms.items() if st and not have[l].get(s,False))
    if 'MSLC' in os.environ:
        r=subprocess.run([H+'/tools/corpus.sh',os.environ['MSLC']],capture_output=True,text=True,env={**os.environ,'N':'1'}).stdout.split()
        shaders=[int(r[0]),int(r[2])]
    else:
        shaders=json.load(open(P+'measured.json'))['shaders']
    json.dump({'date':datetime.date.today().isoformat(),'programs':n,'stubs_excluded':stubs_excluded,'libraries':{l:[sum(v.values()),len(v)] for l,v in sorted(have.items())},'shaders':shaders},open(P+'measured.json','w'),indent=1)
def badge(name,label,value,frac):
    a,b=len(label)*6.6+12,len(value)*6.8+12; c=G if frac>=.9 else Y if frac>=.4 else '#e05d44'
    open(P+name,'w').write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{a+b:.0f}" height="20" role="img" aria-label="{label}: {value}"><rect width="{a:.0f}" height="20" fill="#555"/><rect x="{a:.0f}" width="{b:.0f}" height="20" fill="{c}"/><g fill="#fff" font-family="Verdana,DejaVu Sans,sans-serif" font-size="11" text-anchor="middle"><text x="{a/2:.0f}" y="14">{label}</text><text x="{a+b/2:.0f}" y="14">{value}</text></g></svg>\n')
def squarify(items,x,y,w,h):
    """[(name, size)] largest first, to (name, x, y, w, h) boxes near square"""
    out=[]; total=sum(s for _,s in items); k=w*h/total; items=[(n,s*k) for n,s in items]
    while items:
        side=min(w,h); row=[]; worst=1e9
        while items:
            t=row+[items[0]]; s=sum(a for _,a in t); q=max(max(side*side*a/s/s,s*s/side/side/a) for _,a in t)
            if row and q>worst: break
            row,worst=t,q; items=items[1:]
        s=sum(a for _,a in row); d=s/side; p=0
        for n,a in row:
            out.append((n,x,y+p,d,a/d) if w>=h else (n,x+p,y,a/d,d)); p+=a/d
        if w>=h: x+=d; w-=d
        else: y+=d; h-=d
    return out
def block(x,y,w,h,n,t):
    """t cells of one box, the first n green, with the grid drawn over them"""
    c=max(1,round(math.sqrt(t*w/h))); r=math.ceil(t/c); cw,ch=w/c,h/r; f=n//c; s=f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" fill="{X}"/>'
    if f: s+=f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{f*ch:.1f}" fill="{G}"/>'
    if n%c: s+=f'<rect x="{x:.1f}" y="{y+f*ch:.1f}" width="{n%c*cw:.1f}" height="{ch:.1f}" fill="{G}"/>'
    if r*c>t: s+=f'<rect x="{x+(t-(r-1)*c)*cw:.1f}" y="{y+(r-1)*ch:.1f}" width="{(r*c-t)*cw:.1f}" height="{ch:.1f}" fill="{BG}"/>'
    if min(cw,ch)>2.2: s+='<path stroke="%s" stroke-width=".5" d="%s"/>'%(BG,''.join(f'M{x+i*cw:.1f} {y:.1f}v{h:.1f}' for i in range(1,c))+''.join(f'M{x:.1f} {y+i*ch:.1f}h{w:.1f}' for i in range(1,r)))
    return s+f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" fill="none" stroke="{BG}" stroke-width="2"/>'
def draw():
    S=json.load(open(P+'status.json')); M=json.load(open(P+'measured.json')); L={re.sub(r'\.dylib$','',k):v for k,v in M['libraries'].items()}
    pc=lambda a,b:f'{100*a/b:.1f}%'; g,t=(sum(v[i] for v in L.values()) for i in (0,1)); sh,st=M['shaders']; ex=M.get('stubs_excluded',0)
    steps=[d for _,i in S['roadmap'] for _,d in i]; import anyondb; apps=[(a['name'],anyondb.state(a)) for a in anyondb.load()['apps']]; run=sum(s in ('works','mostly','opens') for _,s in apps); na=len(apps)
    badge('badge-roadmap.svg','roadmap',f'{sum(steps)}/{len(steps)} steps, {round(100*sum(steps)/len(steps))}%',sum(steps)/len(steps)); badge('badge-apps.svg','tested apps that open',f'{run}/{na}, {round(100*run/na)}%',run/na)
    badge('badge-functions.svg','macOS symbols (non-stub)',pc(g,t),g/t); badge('badge-shaders.svg','game shaders that compile',pc(sh,st),sh/st)
    text=lambda x,y,s,z=16,w='',a='start':f'<text x="{x:.1f}" y="{y:.1f}" font-size="{z}" fill="#fff" stroke="{BG}" stroke-width="3" paint-order="stroke" text-anchor="{a}"{w}>{html.escape(s)}</text>'
    o=[text(4,22,'Roadmap')]; y=34
    for n,i in S['roadmap']:
        k=sum(d for _,d in i); w=560/len(i); o.append(text(4,y+15,n,14))
        o+=[f'<rect x="{190+j*w:.1f}" y="{y}" width="{w-3:.1f}" height="20" rx="3" fill="{G if j<k else X}"/>' for j in range(len(i))]; o.append(text(996,y+15,f'{k} of {len(i)}',14,a='end')); y+=28
    y+=26; o.append(text(4,y,f'Tested apps: {run} of {na} open')); y+=12; c=5; w=1000/c
    for j,(n,s) in enumerate(apps): o.append(f'<rect x="{j%c*w+1:.1f}" y="{y+j//c*30}" width="{w-3:.1f}" height="26" rx="3" fill="{dict(faulty=Y,no=X).get(s,G)}"/>'+text(j%c*w+9,y+j//c*30+18,n,13))
    y+=math.ceil(na/c)*30+28; o.append(text(4,y,f'macOS symbols the surveyed programs link to: {pc(g,t)} non-stub ({g:,} of {t:,}{f"; {ex:,} stubs excluded" if ex else ""})')); y+=10
    big=[(k,v) for k,v in sorted(L.items(),key=lambda e:-e[1][1]) if v[1]>=20]; small=[(k,v) for k,v in sorted(L.items()) if v[1]<20]
    for n,bx,by,bw,bh in squarify([(k,v[1]) for k,v in big],0,y,1000,520):
        o.append(f'<g><title>{html.escape(n)}: {L[n][0]} of {L[n][1]}</title>'+block(bx,by,bw,bh,*L[n])); fit=int((bw-6)/7.2)
        if bh>16 and fit>2: o.append(text(bx+4,by+14,n[:fit],12))
        o.append('</g>')
    y+=546; o.append(text(4,y,'Smaller libraries')); y+=10; c=10; w=1000/c
    for j,(n,v) in enumerate(small): bx,by=j%c*w,y+j//c*26; o.append(f'<g><title>{html.escape(n)}: {v[0]} of {v[1]}</title>'+block(bx,by,w,26,*v)+text(bx+4,by+17,n[:13],11)+'</g>')
    y+=math.ceil(len(small)/c)*26+10
    open(P+'progress.svg','w').write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 {y}" width="1000" height="{y}" font-family="Verdana,DejaVu Sans,sans-serif"><rect width="1000" height="{y}" fill="{BG}"/>\n'+'\n'.join(o)+'\n</svg>\n')
    r=['<!-- progress: written by tools/progress.py from progress/status.json -->','## Progress','[![roadmap](progress/badge-roadmap.svg)](#roadmap) [![tested apps that open](progress/badge-apps.svg)](anyondb/README.md) ![macOS symbols (non-stub)](progress/badge-functions.svg) ![game shaders that compile](progress/badge-shaders.svg)','','[![progress map](progress/progress.svg)](progress/progress.svg)','',
     f'Measured {M["date"]}. What the numbers mean:','- **Roadmap**: steps finished, all counted the same. The remaining ones are larger than the finished ones.','- **Apps that open**: the app showed the right picture, on X11 and on Wayland where both were tried. Most were not used at length. [AnyonDB](anyondb/README.md) says for each app what was seen.',
     f'- **macOS symbols**: of the public system functions and classes that {M["programs"]} real Mac programs link to, those the engine exports outside of generated stubs{f" ({ex:,} stub exports excluded)" if ex else ""}. Exporting a name still does not prove it is complete, and Objective-C methods are not counted.',
     f'- **Game shaders**: of {st} Metal shaders recorded from real programs, those our compiler accepts whole. A few are fragments that no compiler would accept.','','### Roadmap']
    for n,i in S['roadmap']: r+=['',f'**{n}**: {sum(d for _,d in i)} of {len(i)}'+(f' ([tasks](../../issues/{S["areas"][n]["issue"]}))' if S['areas'][n]['issue'] else ''),'']+[f'- [{"x" if d else " "}] {s}' for s,d in i]
    r+=['<!-- /progress -->']; anyondb.table()
    f=H+'/README.md'; s=open(f).read(); s=re.sub(r'<!-- progress:.*<!-- /progress -->',lambda _:'\n'.join(r),s,flags=re.S); open(f,'w').write(s); print(f'roadmap {sum(steps)}/{len(steps)}, apps {run}/{na}, functions {g}/{t}, shaders {sh}/{st}')

def issues():
    """Write the overview issue of each roadmap area with gh; make the ones that have no number yet and note it in status.json."""
    f=P+'status.json'; S=json.load(open(f))
    for n,i in S['roadmap']:
        a=S['areas'][n]; title=f'{n}: overview and tasks'
        body='\n'.join([a['about'],'','## Steps']+[f'- [{"x" if d else " "}] {s}' for s,d in i]+['','## Join in',
          'Pick a task from the list of sub-issues below that is marked `ready` and comment `/claim` there, not here. How it works: [CONTRIBUTING.md](../blob/main/CONTRIBUTING.md).',
          'A step without a task? Propose one with the task form and name this area.','',f'Code: {a["code"]}','',
          '<sub>The steps come from progress/status.json; change them there.</sub>'])
        if a['issue']: subprocess.run(['gh','issue','edit',str(a['issue']),'--title',title,'--body',body],check=True,cwd=H,stdout=subprocess.DEVNULL)
        else:
            url=subprocess.run(['gh','issue','create','--title',title,'--label','overview','--body',body],check=True,cwd=H,capture_output=True,text=True).stdout.strip()
            s=open(f).read(); k=f'"{n}": {{"issue": 0,'; assert s.count(k)==1,n
            open(f,'w').write(s.replace(k,k[:-2]+url.rsplit('/',1)[1]+',')); print(n,url)

if __name__=="__main__":
    if "--issues" in sys.argv: issues()
    if "--measure" in sys.argv: measure()
    draw()
