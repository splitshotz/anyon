"""anyondb.py check | table | site <folder> | add <issue number>: the compatibility database in anyondb/apps.json.
check: is the file in order? table: write anyondb/README.md. site: write the website. add: take over a report from GitHub (label app-report)."""
import datetime,html,json,os,re,subprocess,sys
from urllib.parse import quote
H=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); F=H+'/anyondb/apps.json'; REPO='https://github.com/splitshotz/anyon'
# best first: name, colour, what it means
RATINGS={
    'works':('Works','#1a7f37','Used for what it is made for, for a while, with no fault'),
    'mostly':('Mostly works','#5a7d0a','Usable; what is missing or was not tried is named'),
    'opens':('Opens','#0b6bcb','The first screen is right. Nobody has used it further'),
    'faulty':('Faulty','#b35900','Something shows, but it cannot be used as it should'),
    'no':('Does not start','#c62828','No window, or it ends at once')}
ORDER=list(RATINGS); FIELDS={'date','rating','seen','session'}; OPTIONAL={'system','version','issue'}
def load():
    with open(F,encoding='utf-8') as f: return json.load(f)
def save(db): # one line for each report, so that two people's reports do not collide
    J=lambda x: json.dumps(x,ensure_ascii=False)
    apps=[J({k:v for k,v in a.items() if k!='reports'})[:-1]+', "reports": [\n'+',\n'.join('    '+J(r) for r in a['reports'])+']}' for a in sorted(db['apps'],key=lambda a:a['name'].casefold())]
    with open(F,'w',encoding='utf-8') as f: f.write('{"system": '+J(db['system'])+',\n "apps": [\n'+',\n'.join('  '+a for a in apps)+'\n ]}\n')
def kind(session): return 'Wayland' if session.lower().startswith('wayland') else 'X11'
def latest(app): # the newest report from X11 and from Wayland
    new={}
    for r in app['reports']:
        k=kind(r['session'])
        if k not in new or r['date']>=new[k]['date']: new[k]=r
    return new
def state(app): # the worse of the two: an app that fails on one kind of desktop does not simply "work"
    return max((r['rating'] for r in latest(app).values()),key=ORDER.index)
def check(db):
    bad=[]; seen=set()
    for a in db['apps']:
        n=a.get('name','?'); e=lambda s: bad.append(f'{n}: {s}')
        if n.casefold() in seen: e('is there twice')
        seen.add(n.casefold())
        if a.get('kind') not in ('app','game'): e('kind is app or game')
        if not re.fullmatch(r'(https://[^\s"<>]+)?',a.get('site','')): e('site is an https address or empty')
        if not a.get('reports'): e('has no report')
        for r in a.get('reports',[]):
            if not FIELDS<=set(r)<=FIELDS|OPTIONAL: e(f'a report has {sorted(set(r)^FIELDS)}'); continue
            if r['rating'] not in RATINGS: e(f'unknown rating {r["rating"]}')
            if kind(r['session'])=='X11' and not r['session'].startswith('X11'): e('session starts with X11 or Wayland')
            try: datetime.date.fromisoformat(r['date'])
            except ValueError: e(f'date {r["date"]}')
    if db['apps']!=sorted(db['apps'],key=lambda a:a['name'].casefold()): bad.append('the apps are not in alphabetical order')
    return bad
def report(db,body,date,issue): # what the form of .github/ISSUE_TEMPLATE/app.yml makes
    part=dict(re.findall(r'^### (.+?)\n+(.*?)\s*(?=^### |\Z)',body.replace('\r',''),re.S|re.M)); get=lambda k: '' if part.get(k,'').strip()=='_No response_' else ' '.join(part.get(k,'').split())
    name=get('App'); rating=next((k for k,v in RATINGS.items() if get('How well does it run?').startswith(v[0]+':')),None)
    if not name or not rating: sys.exit('the report has no app or no rating')
    r={'date':date,'rating':rating,'seen':get('What happens')[:200],'session':get('Session'),'system':get('Your system')[:120],'version':get('Version of the app')[:40],'issue':issue}
    app=next((a for a in db['apps'] if a['name'].casefold()==name.casefold()),None)
    if not app: app={'name':name[:60],'kind':'game' if get('App or game')=='Game' else 'app','made_with':'','site':'','reports':[]}; db['apps'].append(app); db['apps'].sort(key=lambda a:a['name'].casefold())
    app['reports'].append({k:v for k,v in r.items() if v}); return app
def add(number):
    i=json.loads(subprocess.run(['gh','issue','view',str(int(number)),'--json','body,labels,createdAt'],capture_output=True,text=True,check=True,cwd=H).stdout)
    if 'app-report' not in [l['name'] for l in i['labels']]: sys.exit('that is no app report')
    db=load(); app=report(db,i['body'],i['createdAt'][:10],int(number)); bad=check(db)
    if bad: sys.exit('\n'.join(bad))
    save(db); table(); print(f'added to {app["name"]}. Read the line and shorten "seen": git diff anyondb/')
def table():
    db=load(); cell=lambda s: s.replace('|','\\|'); o=['<!-- written by tools/anyondb.py table from apps.json -->','# AnyonDB','How well Mac apps and games run with Anyon.',
        f'[Report an app]({REPO}/issues/new?template=app.yml), also when it works: almost all reports are from one PC so far ({db["system"]}).','',
        '| Rating | Apps | Meaning |','|---|---|---|']+[f'| {v[0]} | {sum(state(a)==k for a in db["apps"])} | {v[2]} |' for k,v in RATINGS.items()]+['',
        'An app counts with the worse of its newest results on Wayland and X11. Nobody signed in anywhere, and sound was only checked where the text says so.','','| App | Made with | On | Rating | Seen |','|---|---|---|---|---|']
    for a in db['apps']:
        for k,r in sorted(latest(a).items()): o.append(f'| {cell(a["name"])} | {cell(a["made_with"])} | {k} | {RATINGS[r["rating"]][0]} | {cell(r["seen"])} |')
    o+=['','The data is `apps.json`. `tools/anyondb.py site <folder>` makes a website of it that can be searched; maintainers take over a report with `tools/anyondb.py add <issue>`.']
    with open(H+'/anyondb/README.md','w',encoding='utf-8') as f: f.write('\n'.join(o)+'\n')
def site(out):
    db=load(); bad=check(db); E=lambda s: html.escape(str(s),quote=True)
    if bad: sys.exit('\n'.join(bad))
    n={k:sum(state(a)==k for a in db['apps']) for k in ORDER}; total=len(db['apps']); rows=[]
    pill=lambda k: f'<span class="pill {k}">{RATINGS[k][0]}</span>'
    for a in db['apps']:
        s=state(a); L=latest(a); each=' '.join(f'<span class="on">{k} {pill(L[k]["rating"])}</span>' for k in ('Wayland','X11') if k in L)
        reports=''.join(f'<li>{pill(r["rating"])} <p>{E(r["seen"])}</p><small>{E(r["date"])} · {E(r["session"])} · {E(r.get("system",db["system"]))}'
            +(f' · version {E(r["version"])}' if r.get('version') else '')+(f' · <a href="{REPO}/issues/{int(r["issue"])}">report {int(r["issue"])}</a>' if r.get('issue') else '')+'</small></li>' for r in sorted(a['reports'],key=lambda r:r['date'],reverse=True))
        ident=re.sub(r'[^a-z0-9]+','-',a['name'].casefold()).strip('-')
        rows.append(f'<details id="{ident}" data-state="{s}" data-kind="{a["kind"]}" data-text="{E((a["name"]+" "+a["made_with"]).casefold())}"><summary><b>{E(a["name"])}</b><span class="with">{E(a["made_with"])}</span>{each}</summary><ul>{reports}</ul><p class="links">'
            +(f'<a href="{E(a["site"])}" rel="nofollow">Website</a> ' if a['site'] else '')+f'<a href="{REPO}/issues/new?template=app.yml&amp;app={quote(a["name"])}">Add your report</a></p></details>')
    css=''.join(f'.{k}{{--c:{v[1]}}}' for k,v in RATINGS.items())
    bar=''.join(f'<i class="{k}" style="flex:{n[k]}" title="{RATINGS[k][0]}: {n[k]}"></i>' for k in ORDER if n[k])
    legend=''.join(f'<li><button type="button" class="pill {k}" data-filter="{k}" aria-pressed="false">{v[0]} <b>{n[k]}</b></button> {v[2]}.</li>' for k,v in RATINGS.items())
    with open(H+'/anyondb/page.html',encoding='utf-8') as f: page=f.read()
    for k,v in dict(CSS=css,BAR=bar,LEGEND=legend,APPS='\n'.join(rows),TOTAL=total,REPO=REPO,DATE=max(r['date'] for a in db['apps'] for r in a['reports'])).items(): page=page.replace('{{'+k+'}}',str(v))
    os.makedirs(out,exist_ok=True)
    with open(out+'/index.html','w',encoding='utf-8') as f: f.write(page)
    with open(F,encoding='utf-8') as src, open(out+'/apps.json','w',encoding='utf-8') as dst: dst.write(src.read())
    print(f'{total} apps: {out}/index.html')
if __name__=='__main__':
    c=sys.argv[1:]
    if c==['table']: table()
    elif c==['check']: b=check(load()); print('\n'.join(b) or 'ok'); sys.exit(bool(b))
    elif len(c)==2 and c[0]=='site': site(c[1])
    elif len(c)==2 and c[0]=='add': add(c[1])
    else: sys.exit(__doc__)
