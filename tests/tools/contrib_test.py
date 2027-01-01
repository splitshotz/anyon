"""Does tools/contrib.py let good pull requests through and say what is wrong with others?"""
import os,pathlib,sys,unittest
H=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); sys.path.insert(0,H+'/tools')
import contrib as c
FORM=pathlib.Path(H,".github/PULL_REQUEST_TEMPLATE.md").read_text()
BODY='''Task: #123
AI used: yes
Models: Claude Opus 5.6

## Cause and fix
x
## Evidence
tools/ctest.sh paste.m: FAIL before, PASS after. Zed, VS Code pasted.
## Sources
https://developer.apple.com/documentation/appkit/nspasteboard
## Not checked
Wayland
## Promises
- [x] Clean room: yes
- [x] I understand every line
- [x] The test fails without the change
'''
PATCH='''diff --git a/AppKit/X.m b/AppKit/X.m
--- a/AppKit/X.m
+++ b/AppKit/X.m
@@ -1 +1,2 @@
 a
+b
diff --git a/tests/x.m b/tests/x.m
--- /dev/null
+++ b/tests/x.m
@@ -0,0 +1 @@
+t
'''
Q='patches/queue/0123-paste/cocotron.patch'
TASK={'state':'open','labels':[{'name':'ready'}],'assignees':[{'login':'ann'}]}
def run(body=BODY,files=None,msg='Fix paste',**k):
    files={Q:PATCH} if files is None else files
    k={'task':TASK,'author':'ann',**k}
    return c.check(body,{p:t.count('\n') for p,t in files.items()},files.get,msg,**k)
class T(unittest.TestCase):
    def bad(self,word,**k): e,_=run(**k); self.assertTrue(any(word in x for x in e),(word,e))
    def good(self,**k): self.assertEqual(run(**k)[0],[])
    def models(self,m): return BODY.replace('Claude Opus 5.6',m)
    def test_good(self): self.good()
    def test_no_ai(self): self.good(body=self.models('').replace('used: yes','used: no'))
    def test_models_allowed(self):
        for m in ('Opus 5.6','claude-opus-5-6','Claude Opus 6','GPT-Astra 6.3','gpt-astra-6.10','Gemini Neon','Claude Opus 5.6, Gemini Neon'): self.good(body=self.models(m))
    def test_models_refused(self):
        for m,w in (('Claude Opus 5.5','older'),('Claude Opus 4','older'),('Claude Opus','version'),('Claude Sonnet 5.6','not on the list'),('GPT-Astra 6.2','older'),('GPT-Astra mini 6.3','not on the list'),
            ('Gemini 3 Flash','not on the list'),('Claude Opus 5.6, Claude Haiku 5.5','not on the list'),('','is empty')): self.bad(w,body=self.models(m))
    def test_model_approved(self): self.good(body=self.models('Other 9'),labels=['model-approved'])
    def test_ai_not_said(self): self.bad('AI used',body=BODY.replace('AI used: yes','AI used:'))
    def test_untouched_form(self):
        e,_=run(body=FORM)
        for w in ('Task','AI used','clean room','Evidence','Sources','Not checked'): self.assertTrue(any(w in x for x in e),(w,e))
    def test_template_can_be_filled(self):
        b=FORM.replace('Task: #','Task: #123').replace('AI used:','AI used: yes').replace('Models:','Models: Gemini Neon').replace('[ ]','[x]')
        self.good(body=b.replace('## Evidence','## Evidence\n'+'ran it '*10).replace('## Sources','## Sources\nRFC 6455').replace('## Not checked','## Not checked\nWayland'))
    def test_tasks(self):
        self.bad('not an open task',task={**TASK,'state':'closed'}); self.bad('not marked "ready"',task={**TASK,'labels':[]}); self.bad('/claim',author='bob')
        self.bad('another task',files={Q.replace('0123','0124'):PATCH}); self.bad('Task: #',body=BODY.replace('#123',''))
    def test_small_fix_needs_no_task(self): self.good(body=BODY.replace('#123','none'),files={'tools/x.sh':'a\n'*10})
    def test_folded_patch(self): self.bad('only maintainers fold',files={'patches/cocotron.patch':PATCH})
    def test_progress(self): self.bad('maintainers measure',files={'progress/status.json':'x\n'})
    def test_size(self):
        big={Q:PATCH.replace('+b\n','+b\n'*900)}; self.bad('is the limit',files=big); self.good(files=big,labels=['large-approved'])
        self.good(files={Q:PATCH.replace('+t\n','+t\n'*900)})
    def test_tests(self):
        p={Q:PATCH.split('diff --git a/tests')[0]}; self.bad('no test changed',files=p); self.good(files=p,labels=['no-test-needed'])
        self.bad('no test changed',files={'src/lib.rs':'x\n'}); self.good(files={'src/lib.rs':'#[cfg(test)]\n'})
    def test_binaries(self): self.bad('no binaries',files={'x/libfoo.dylib':''}); self.bad('no binaries',files={Q:PATCH.replace('AppKit/X.m','AppKit/x.metallib')})
    def test_files_of_macos(self):
        for n in ('Assets.car','default.metallib','AppKit.tbd','AppIcon.icns','SFNS.ttf','Menlo.ttc','Symbols.otf','libz.dylib'):
            self.bad('no binaries',files={Q:PATCH.replace('AppKit/X.m','AppKit/'+n)}); self.bad('no binaries',files={'ui/'+n:'x\n'})
        self.bad('no binaries',files={'tools/helper':'\ufffd\ufffd\ufffd\ufffd\7\0\0\1'})  # a program without an ending, as git show gives it
        blob='diff --git a/AppKit/%s b/AppKit/%s\nnew file mode 100755\nindex 0000000..1111111\nGIT binary patch\nliteral 9\nabc\n'
        self.bad('no binaries',files={Q:PATCH+blob%('helper','helper')}); self.good(files={Q:PATCH+blob%('arrow.png','arrow.png')}); self.good(files={Q:PATCH,'docs/a.png':'\ufffdPNG\0'})
    def test_sources(self): self.bad('Sources',body=BODY.replace('https://developer.apple.com/documentation/appkit/nspasteboard',''))
    def test_trailers(self):
        for m in ('Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>','🤖 Generated with [Claude Code](x)'): self.bad('credits an AI',msg='Fix\n\n'+m)
        self.good(msg='Fix\n\nCo-Authored-By: Ann Aida <ann@example.org>')
    def test_open(self): self.bad('open; 2',open_prs=3); self.good(open_prs=2)
    def test_hints(self):
        self.assertTrue(run(files={Q:PATCH.replace('+b\n','+if ([id isEqual: @"com.microsoft.VSCode"])\n')})[1]); self.assertFalse(run(files={Q:PATCH.replace('+b\n','+x = @"com.apple.foo.bar";\n')})[1])
if __name__=='__main__': unittest.main()
