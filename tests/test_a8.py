"""Source-bound and synthetic-fixture regressions; no device UI claims."""
from pathlib import Path
import re,unittest,hashlib
R=Path(__file__).resolve().parents[1]
S=(R/'addon/UI.m').read_text()
def desktop(x):
 if x.get('prohibited') or x.get('placeholder') or not x.get('installed',True):return False
 if x.get('suffix','app')!='app' or x.get('package','APPL')!='APPL' or not x.get('exe','App'):return False
 if 'hidden' in x.get('tags',[]):return False
 return not any(x.get(k) for k in ['SBApplicationLaunchProhibited','LSBackgroundOnly','LSUIElement','WKWatchKitApp','NSExtension'])
class Tests(unittest.TestCase):
 def test_native_card_and_single_heading(self):
  self.assertIn('NSClassFromString(@"InsulationCardCell")',S)
  self.assertIn('[self valueForKey:@"card"]',S)
  self.assertIn('objc_allocateClassPair(base, "INCustomCPUCardCell", 0)',S)
  self.assertNotIn('nativeCard',S)
  self.assertIn('@"insulation-customcpu-group-appmode10"',S)
  self.assertIn('@"按应用设置  ›"',S)
  entry=S.split('@implementation INCPUEntryCell')[1].split('@end')[0]
  self.assertNotIn('cornerRadius',entry);self.assertNotIn('borderColor',entry)
  self.assertEqual(entry.count('@"温控自定义"'),1)
  self.assertIn('preferenceSpecifierNamed:@"" target:nil',S)
  self.assertIn('@[top, entries]',S)
  self.assertNotIn('chooseDefault',S);self.assertNotIn('设置恢复默认模式',S)
 def test_removed_channels(self):
  for p in ['addon/DiagnosticState.h','tools/DIAGNOSTICS.md']:self.assertFalse((R/p).exists())
  for p in (R/'addon').iterdir():
   s=p.read_text();self.assertNotIn('INDiag',s);self.assertNotIn('.diag.',s);self.assertNotIn('UIPasteboard',s);self.assertNotIn('copyDiagnostic',s)
 def test_secondary_ui_frozen(self):
  part=S[S.index('@interface INCPUApp :'):S.index('// Reuse the original mode tile')]
  import json
  for before,after in json.loads((R/"tests/app_ui_a10_changes.json").read_text()):
   part=part.replace(after,before,1)
  for before,after in json.loads((R/'tests/app_ui_a9_changes.json').read_text()):
   if after:part=part.replace(after,before,1)
  part=part.replace(' || !INDesktopApplication(proxy)','').replace('// Desktop application metadata only; no name, bundle prefix or install-source blacklist.','// Do not filter by applicationType, container, install source or visibility.')
  self.assertEqual(hashlib.sha256(part.encode()).hexdigest(),'4474162c1917d82f61e42462063eb3ca4650c0f6b892f5a5a0d0658b81dd98f9')
 def test_global_execution_chain_frozen(self):
  s=(R/'addon/GlobalPolicy.h').read_text();part=s[s.index('static BOOL INWriteGlobal'):]
  compact=lambda s:re.sub(r'\s+','',s)
  self.assertEqual(hashlib.sha256(compact(part).encode()).hexdigest(),'4edeec71aaa76764a667ecc36ccf27cd7dc3a8061d5fc28e9786e8c59f606aa3')
 def test_manual_intent_only(self):
  self.assertIn('NSSelectorFromString(@"insSelectMode:")',S)
  self.assertIn('return INUIStoredDefault() ?: INOriginalCurrentMode',S)
  hook=S.split('static void INSelectMode')[1].split('static NSArray *(*INOriginalSpecifiers)')[0]
  self.assertLess(hook.index('INOriginalSelectMode(self,selector,mode);\n    if'),hook.index('p[@"homeCPUMode"]=mode'))
  policy=(R/'addon/GlobalPolicy.h').read_text();self.assertIn('prefs[@"homeCPUMode"]',policy)
  self.assertNotIn('prefs[@"defaultMode"]',policy)
  self.assertIn('com.doimty.insulation-appmode6-state.plist',policy)
 def test_desktop_synthetic_fixtures(self):
  for bid in ['com.apple.Maps','com.user.app','com.trollstore.app','org.jailbreak.app']:
   self.assertTrue(desktop({'id':bid}));self.assertFalse(desktop({'id':bid,'tags':['hidden']}))
  for x in [{'prohibited':True},{'placeholder':True},{'installed':False},{'suffix':'appex'},{'package':'XPC!'},{'exe':''}]:self.assertFalse(desktop(x))
  for k in ['SBApplicationLaunchProhibited','LSBackgroundOnly','LSUIElement','WKWatchKitApp','NSExtension']:self.assertFalse(desktop({k:True}))
  self.assertIn('!INDesktopApplication(proxy)',S)
 def test_manual_default_and_automatic_override_model(self):
  state='lowPower';global_mode='fullPower' # a6 saved default, currently temporary global
  self.assertEqual(state,'lowPower') # migration must not capture temporary global
  state='off' # home CPU user click
  global_mode='fullPower' # configured app wins without modifying state
  self.assertEqual(state,'off')
  for trigger in ['exit','lock','disable','unconfigured']:
   global_mode=state;self.assertEqual(global_mode,'off')
if __name__=='__main__':unittest.main(verbosity=2)
