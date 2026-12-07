from pathlib import Path
import subprocess,tempfile,unittest
R=Path(__file__).resolve().parents[1]
C=r'''#include "BatteryCycle.h"
#include <assert.h>
int main(void){
 INBatteryCycle s={0};
 #define STEP(e,l,h,v,m) INBatteryCycleStep(&s,e,true,l,true,h,v,m)
 STEP(true,20,80,.90f,false);assert(!s.high);
 STEP(true,20,80,.90f,true);assert(s.high&&!s.low);
 STEP(true,20,80,.95f,false);assert(s.high);
 STEP(true,20,80,NAN,false);assert(s.high);
 STEP(true,20,80,-1,false);assert(s.high);
 STEP(true,20,80,.80f,false);assert(!s.high);
 STEP(true,20,80,.81f,false);assert(!s.high);
 STEP(true,20,80,.80f,true);assert(!s.high);
 STEP(true,20,80,.20f,true);assert(s.low&&!s.high);
 STEP(true,20,80,.19f,false);assert(s.low);
 STEP(true,20,80,.21f,false);assert(!s.low);
 STEP(true,20,80,.20f,false);assert(!s.low);
 STEP(true,90,80,.85f,true);assert(s.low&&s.high);
 STEP(true,90,80,.80f,false);assert(s.low&&!s.high);
 STEP(true,90,80,.91f,false);assert(!s.low&&!s.high);
 STEP(true,90,80,.85f,true);assert(s.low&&s.high);
 STEP(true,90,70,.85f,false);assert(s.low&&!s.high);
 INBatteryCycleStep(&s,true,false,90,true,70,.85f,false);assert(!s.low&&!s.high);
 STEP(true,90,70,.85f,true);assert(s.low&&s.high);
 STEP(false,90,70,.85f,false);assert(!s.low&&!s.high);
 STEP(true,90,70,NAN,true);assert(!s.low&&!s.high);
 STEP(true,0,100,1.f,true);assert(!s.low&&!s.high);
 STEP(true,100,1,1.f,true);assert(s.low&&s.high);
 return 0;
}'''
class T(unittest.TestCase):
 def test_exact_production_cycle(self):
  with tempfile.TemporaryDirectory() as t:
   p=Path(t)/'test.c';p.write_text(C)
   subprocess.run(['cc','-std=c11','-Wall','-Wextra','-Werror','-I'+str(R/'addon'),str(p),'-o',t+'/test'],check=True)
   subprocess.run([t+'/test'],check=True)
 def test_integration(self):
  o=(R/'addon/Observer.mm').read_text();p=(R/'addon/CustomCPUPreferences.h').read_text();b=(R/'addon/BatteryManual.h').read_text()
  self.assertLess(o.index('INBatteryUpdate(inPrefs'),o.index('if (!enabled)'))
  self.assertLess(o.index('INBatteryUpdate(inPrefs'),o.index('INChargingRestoresDefault'))
  self.assertIn('inBatteryCycle.low, inBatteryCycle.high',o)
  self.assertIn('level > (float)threshold',p)
  self.assertIn('!skipLow',p);self.assertIn('!skipHigh',p)
  self.assertIn('INBatterySave(next,seen,lowMode,highMode)',b)
if __name__=='__main__':unittest.main(verbosity=2)
