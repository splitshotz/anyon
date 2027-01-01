"""Is the database in order, and does a report from the form end up in it?"""
import copy,os,pathlib,re,sys,unittest
H=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); sys.path.insert(0,H+'/tools'); import anyondb
FORM=pathlib.Path(H,'.github/ISSUE_TEMPLATE/app.yml').read_text(encoding='utf-8')
def body(**kw):
    v={'App':'Zed','Version of the app':'_No response_','App or game':'App','How well does it run?':re.search(r'"(Faulty: [^"]+)"',FORM)[1],'What happens':'Menus are\r\nempty','Session':'Wayland (GNOME)','Your system':'Fedora 43','Log':'```text\n### not a heading of ours\n```'}|kw
    return '\n\n'.join(f'### {k}\n\n{x}' for k,x in v.items())
class T(unittest.TestCase):
    def setUp(self): self.db=copy.deepcopy(anyondb.load())
    def test_file(self): self.assertEqual(anyondb.check(self.db),[])
    def test_written(self): # by save() and table(), so that a report changes only its own lines
        old=[pathlib.Path(H,'anyondb',f).read_text(encoding='utf-8') for f in ('apps.json','README.md')]; anyondb.save(self.db); anyondb.table()
        self.assertEqual(old,[pathlib.Path(H,'anyondb',f).read_text(encoding='utf-8') for f in ('apps.json','README.md')],'run tools/anyondb.py table')
    def test_form_has_our_fields(self):
        for k in ('App','Version of the app','App or game','How well does it run?','What happens','Session','Your system'): self.assertRegex(FORM,r'label: '+re.escape(k)+r'[,\n]')
        for v in anyondb.RATINGS.values(): self.assertIn(f'"{v[0]}: ',FORM)
    def test_known_app(self):
        n=len(self.db['apps']); a=anyondb.report(self.db,body(),'2099-01-01',7); r=a['reports'][-1]
        self.assertEqual((len(self.db['apps']),r['rating'],r['seen'],r['session'],r['issue']),(n,'faulty','Menus are empty','Wayland (GNOME)',7)); self.assertNotIn('version',r)
        self.assertEqual(anyondb.state(a),'faulty'); self.assertEqual(anyondb.check(self.db),[])
    def test_new_app(self):
        a=anyondb.report(self.db,body(App='<b>New</b>',**{'App or game':'Game'}),'2099-01-01',8); self.assertEqual(a['kind'],'game'); self.assertEqual(anyondb.check(self.db),[])
    def test_bad(self):
        for k,v in dict(date='x',rating='great',session='Windows').items():
            db=copy.deepcopy(self.db); db['apps'][0]['reports'][0][k]=v; self.assertTrue(anyondb.check(db),k)
if __name__=='__main__': unittest.main()
