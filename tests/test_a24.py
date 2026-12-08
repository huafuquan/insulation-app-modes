from pathlib import Path
import itertools,unittest,subprocess,sys,tempfile
R=Path(__file__).resolve().parents[1]
class A24(unittest.TestCase):
 def test_preserve_pause_and_safe_ui(self):
  self.assertIn('thermalOverridesSuspended',(R/'addon/LPMPolicy.h').read_text())
  self.assertIn('if (!prefsMethod ||',(R/'addon/UI.m').read_text())
  self.assertIn('Version: 0.1.43.5+appmode25',(R/'tools/package.py').read_text())
 def test_frozen_refresh_guards(self):
  s=(R/'addon/LPMRefresh.m').read_text()
  for x in ['iPhone15,3','20C65','0x27a290','pthread_setspecific','scope && self==LPMProcessInfo','LPMQuartzCoreMatches','notify_register_dispatch','LPMConfigPath']:
   self.assertIn(x,s)
  self.assertNotIn('atomic_store_explicit(&LPMEnabled,true',s)
 def test_native_all_decisions(self):
  if sys.platform!='darwin': self.skipTest('requires macOS Foundation; CI executes')
  s=(R/'addon/LPMPolicy.h').read_text();s=s[s.index('static int INLPMDecision'):s.index('static BOOL INLPMSetterMatches')]
  cases=[]
  for c,e,a,k,m,l,w in itertools.product([0,1],repeat=7):
   expected=0 if c and e else 1 if a else int((k and l) or (m and w)) if k or m else -1
   cases.append('assert(INLPMDecision(@{@"chargingRestoreDefault":@%d,@"lpmAlways":@%d,@"lpmLock":@%d,@"lpmLowMode":@%d},%d,%d,%d)==%d);'%(c,a,k,m,e,l,w,expected))
  code='#import <Foundation/Foundation.h>\n#include <assert.h>\nstatic NSString *INChargingDefaultKey=@"chargingRestoreDefault";\n'+s+'\nint main(){@autoreleasepool{'+''.join(cases)+'}}'
  with tempfile.TemporaryDirectory() as t:
   p=Path(t)/'test.m';p.write_text(code)
   subprocess.run(['xcrun','clang','-fobjc-arc','-framework','Foundation',str(p),'-o',t+'/run'],check=True)
   subprocess.run([t+'/run'],check=True)
  print('PASS 128 production-function decision combinations; external means Charging OR Full')
if __name__=='__main__': unittest.main(verbosity=2)
