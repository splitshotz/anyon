#!/usr/bin/env python3
"""contrib.py check --body <file> [--base origin/main] [--head HEAD]: does a pull request follow CONTRIBUTING.md? Run it before opening one.
contrib.py github: the same for the pull request in $GITHUB_EVENT_PATH, with its task and labels (.github/workflows/policy.yml).
It reads the change and never runs it. A person still reviews: this only stops what cannot be merged anyway."""
import argparse,fnmatch,json,os,re,subprocess,sys
HERE=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
with open(HERE+'/.github/ai-models.json',encoding='utf-8') as _f: MODELS=json.load(_f)
MAX_LINES=800; SMALL=40; MAX_OPEN=2
PROMISES=['clean room','understand','fails without']  # words of the boxes in the pull request form
# also what files of macOS and its SDKs look like (docs/CLEAN-ROOM.md): none belongs here, whoever made it
BINARY=re.compile(r'\.(dylib|so|a|o|dmg|pkg|app|ipa|metallib|air|car|nib|tbd|icns|ttf|ttc|otf|dfont|exe|dll|zip|7z|gz|xz|zst|bin)$',re.I)
PICTURE=re.compile(r'\.(png|webp|jpe?g|gif|tiff?|ico)$',re.I)
TEST=re.compile(r'(^|/)(tests?|testing)/|(^|/)test[^/]*$|_tests?\.',re.I)
AI_TRAILER=re.compile(r'^(co-authored-by:.*(claude|anthropic|openai|gpt|codex|gemini|copilot|cursor|\bai\b)|.*generated (with|by) .*(claude|gpt|codex|gemini|copilot|cursor)|claude-session:)',re.I|re.M)
APP_ID=re.compile(r'"(com|org|net|io|md|dev|app)\.(?!apple\b|darlinghq\b|example\b|anyon\b)[a-z0-9-]+\.[\w.-]+"',re.I)

def field(body,name):
    m=re.search(rf'^[ \t]*(?:[-*][ \t]*)?\**{re.escape(name)}\**[ \t]*:\**[ \t]*(.*)$',body,re.I|re.M); return m.group(1).strip() if m else ''
def section(body,name):
    m=re.search(rf'^##+[ \t]*{re.escape(name)}[^\n]*\n(.*?)(?=^##|\Z)',body,re.I|re.M|re.S); return m.group(1).strip() if m else ''
def model_error(text):
    """None if every named model is allowed. Several are separated by commas."""
    names=[t.strip() for t in re.split(r'[,;+]|\band\b',text) if t.strip()]
    if not names: return 'AI was used, but "Models" is empty: name each one with its version, such as "Claude Opus 5.6"'
    for n in names:
        rule=next((r for r in MODELS['allowed'] if re.search(r['match'],n,re.I)),None)
        if rule is None or re.search(MODELS['smaller_versions'],n,re.I): return f'"{n}" is not on the list of allowed models ({allowed()}). If it is at least as capable, a maintainer can decide so: ask in the task before you start'
        if rule['min']:
            v=re.search(r'(\d+)(?:[.-](\d+))?',re.sub(rule['match'],'',n,flags=re.I))
            if not v: return f'"{n}": give the version'
            if (int(v[1]),int(v[2] or 0))<tuple(rule['min']): return f'"{n}" is older than {rule["name"]} {".".join(map(str,rule["min"]))}'
def allowed(): return ', '.join(r['name']+(' '+'.'.join(map(str,r['min'])) if r['min'] else '') for r in MODELS['allowed'])+', or newer ones of the same line'

def patch_files(text):
    """{path: [added lines]} of a patch"""
    out={}; cur=None; inhunk=False
    for l in text.split('\n'):
        if l.startswith('diff --git '): cur=out.setdefault(l.rsplit(' b/',1)[-1],[]); inhunk=False
        elif l.startswith('@@'): inhunk=True
        elif inhunk and l.startswith('+') and cur is not None: cur.append(l[1:])
    return out

def binary_files(text):
    """What a patch adds as a binary, other than pictures"""
    return [m[1] for m in re.finditer(r'^diff --git a/.* b/(.*)\n(?:(?!diff --git ).*\n)*?GIT binary patch$',text,re.M) if not PICTURE.search(m[1])]

def check(body,changed,read,messages,labels=(),task=None,author=None,open_prs=0):
    """changed: {path: lines added}; read(path): the new text. Returns (errors, hints)."""
    body=re.sub(r'<!--.*?-->','',body or '',flags=re.S); err=[]; hint=[]; labels=set(labels)
    queue={}; other=0; engine={}
    for p,n in changed.items():
        m=re.match(r'patches/queue/([^/]+)/([^/]+)\.patch$',p)
        if m:
            t=read(p)
            if t is None: continue
            queue.setdefault(m[1],[]).append(m[2])
            for f,a in patch_files(t).items(): engine[m[2]+'/'+f]=a
            for f in binary_files(t):
                if not BINARY.search(f): err.append(f'{m[2]}/{f}: no binaries in the engine')
        elif p.startswith('patches/') : err.append(f'{p}: only maintainers fold changes into it. Yours goes in patches/queue/ with "tools/engine.sh export"') if p!='patches/versions' else hint.append('patches/versions changed: a new engine part needs a maintainer\'s word first')
        elif fnmatch.fnmatch(p,'progress/*'): err.append(f'{p}: maintainers measure and write the progress. Say in "Evidence" what changed')
        elif not (p.endswith('.lock') or TEST.search(p) or p.endswith('.md')): other+=n
        if BINARY.search(p) or not PICTURE.search(p) and '\0' in (read(p) or ''): err.append(f'{p}: no binaries in the repository')
    for f in engine:
        if BINARY.search(f): err.append(f'{f}: no binaries in the engine')
    lines=other+sum(len(a) for f,a in engine.items() if not TEST.search(f))
    if lines>MAX_LINES and 'large-approved' not in labels: err.append(f'{lines} lines added besides tests and documents; {MAX_LINES} is the limit. Split it into steps that each work, or agree on it in the task first (label large-approved)')
    if len(queue)>1: err.append('more than one change in patches/queue/: one pull request, one change')
    tests=any(TEST.search(p) for p in changed) or any(TEST.search(f) for f in engine)
    if (queue or any(p.startswith(('src/','ui/')) for p in changed)) and not tests and not any('#[cfg(test)]' in (read(p) or '') for p in changed if p.endswith('.rs')) and 'no-test-needed' not in labels:
        err.append('no test changed. A fix comes with a test that fails without it (or a maintainer adds the label no-test-needed)')
    for f,a in engine.items():
        if not TEST.search(f) and any(APP_ID.search(l) for l in a): hint.append(f'{f} names an app by its identifier: fix the cause in the engine, not one app')
        if not TEST.search(f) and any(re.search(r'\bSTUB\b|unimplemented',l,re.I) for l in a): hint.append(f'{f} adds a stub: does it answer with an error that programs handle, and is the gap written down?')
    # the form
    t=re.search(r'#(\d+)',field(body,'Task')); number=int(t[1]) if t else None
    if number is None:
        if queue or lines>SMALL: err.append(f'"Task: #<number>" is missing. Everything but a small fix ({SMALL} lines, not in the engine) starts with a task')
    else:
        for q in queue:
            if not re.match(rf'0*{number}-',q): err.append(f'patches/queue/{q} belongs to another task than #{number}')
        if task is not None:
            if 'pull_request' in task or task.get('state')!='open': err.append(f'#{number} is not an open task')
            elif not any(l['name']=='ready' for l in task.get('labels',[])): err.append(f'task #{number} is not marked "ready": what it should do is not agreed yet')
            elif author not in [a['login'] for a in task.get('assignees',[])]: err.append(f'task #{number} is not yours. Comment /claim on it, so that nobody does it twice')
    ai=field(body,'AI used').lower()
    if ai.startswith('y'):
        e=model_error(field(body,'Models'))
        if e and 'model-approved' not in labels: err.append(e)
    elif not ai.startswith('n'): err.append('"AI used: yes" or "AI used: no" is missing')
    for w in PROMISES:
        if not re.search(rf'^\s*[-*] \[x\].*{w}',body,re.I|re.M): err.append(f'the box with "{w}" is not ticked')
    if len(section(body,'Evidence'))<40: err.append('"Evidence" is empty: what did you run, and what came out?')
    if len(section(body,'Sources'))<4: err.append('"Sources" is empty: where does the knowledge come from? Documentation, a standard, your own test, or "none needed" (docs/CLEAN-ROOM.md)')
    if len(section(body,'Not checked'))<4: err.append('"Not checked" is empty: say what you did not try, or "nothing"')
    if AI_TRAILER.search(messages): err.append('a commit message credits an AI tool. Take the line out: the form is the place for it')
    if open_prs>MAX_OPEN: err.append(f'you have {open_prs} pull requests open; {MAX_OPEN} is the limit. Finish one first')
    return err,hint

def git(*a): return subprocess.run(['git',*a],capture_output=True,text=True,errors='replace',check=True).stdout
def from_git(base,head):
    m=git('merge-base',base,head).strip(); ch={}
    for l in git('diff','--numstat','--no-renames',m,head).splitlines():
        a,_,p=l.split('\t',2); ch[p]=int(a) if a!='-' else 0
    def read(p):
        try: return git('show',f'{head}:{p}')
        except subprocess.CalledProcessError: return None
    return ch,read,git('log','--format=%B',f'{m}..{head}')
def gh(path): return json.loads(subprocess.run(['gh','api',path],capture_output=True,text=True,check=True).stdout)

def main():
    p=argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter); s=p.add_subparsers(dest='cmd',required=True)
    c=s.add_parser('check'); c.add_argument('--body',required=True); c.add_argument('--base',default='origin/main'); c.add_argument('--head',default='HEAD'); s.add_parser('github'); a=p.parse_args()
    if a.cmd=='check':
        with open(a.body,encoding='utf-8') as f: err,hint=check(f.read(),*from_git(a.base,a.head))
    else:
        with open(os.environ['GITHUB_EVENT_PATH'],encoding='utf-8') as f: e=json.load(f)
        repo=e['repository']['full_name']; pr=gh(f'repos/{repo}/pulls/{e["pull_request"]["number"]}'); who=pr['user']['login']
        t=re.search(r'#(\d+)',field(re.sub(r'<!--.*?-->','',pr['body'] or '',flags=re.S),'Task')); task=None
        if t:
            try: task=gh(f'repos/{repo}/issues/{int(t[1])}')
            except subprocess.CalledProcessError: task={'state':'missing'}
        n=sum(x['user']['login']==who and not x['draft'] for x in gh(f'repos/{repo}/pulls?state=open&per_page=100'))
        err,hint=check(pr['body'],*from_git(pr['base']['sha'],pr['head']['sha']),labels=[l['name'] for l in pr['labels']],task=task,author=who,open_prs=n)
    for h in hint: print('look at:',h)
    for x in err: print('fix:',x)
    if os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'],'a',encoding='utf-8') as f:
            f.write('\n'.join(['### '+('To fix before review' if err else 'Follows the rules'),*('- '+x for x in err),*(['','For the reviewer:'] if hint else []),*('- '+x for x in hint)])+'\n')
    if not err: print('ok: ready for review')
    return bool(err)
if __name__=='__main__': sys.exit(main())
