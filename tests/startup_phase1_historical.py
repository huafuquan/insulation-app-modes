from pathlib import Path
import plistlib, unittest
A=Path(__file__).resolve().parents[1]
class StartupTests(unittest.TestCase):
 def test_siblings(self):
  s=(A/'addon/UI.m').read_text(); tabs=(A/'addon/RuleTabs.inc').read_text()
  for i in range(3): self.assertIn('initWithCategory:%d'%i,s)
  self.assertNotIn('pushViewController:[INStartupController new]',s)
  self.assertIn('@[@"按应用", @"按电量", @"启动项"]',tabs)
  self.assertIn('addChildViewController:page',tabs)
  self.assertNotIn('pushViewController',tabs)
  self.assertIn('INCPUAppsController new',tabs); self.assertIn('INCPUBatteryController new',tabs)
 def test_readonly(self):
  s=(A/'addon/StartupUI.inc').read_text()+(A/'addon/StartupReadOnly.h').read_text()
  for token in ['launchctl','NSTimer','writeToFile','writeToURL','posix_spawn','system(','contentsOfDirectory']:
   self.assertNotIn(token,s)
  self.assertIn('CFBooleanGetTypeID()',s); self.assertIn('尚未接入',s)
  self.assertIn('INInstallNativeBackdrop(self.tableView)',s)
  self.assertIn('cell.backgroundColor = INEntryBackground()',s)
 def test_model_cases(self):
  # Host reference semantics; not a substitute for execution of the ObjC parser.
  for fmt in [plistlib.FMT_XML,plistlib.FMT_BINARY]:
   d=plistlib.loads(plistlib.dumps({'disabled':True,'not_a_runtime_state':False},fmt=fmt))
   self.assertEqual([k for k,v in d.items() if v is True],['disabled'])
  for d in [{'numeric':1},{'text':'true'},[]]:
   self.assertFalse(isinstance(d,dict) and all(type(v) is bool for v in d.values()))
if __name__=='__main__': unittest.main()
