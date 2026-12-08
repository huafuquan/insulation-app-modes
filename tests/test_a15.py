from pathlib import Path
import subprocess,tempfile,unittest
R=Path(__file__).resolve().parents[1]
class T(unittest.TestCase):
 def test_production_float_boundaries(self):
  p=(R/'addon/CustomCPUPreferences.h').read_text()
  low=p.split('if (low > 0 && !skipLow && known && ')[1].split(' && INCustomCPUValidMode')[0]
  high=p.split('BOOL meets = ')[1].split(';')[0].replace('isfinite(level) && level >= 0 && level <= 1 && ','')
  code='#include <math.h>\n#include <assert.h>\n#include "BatteryCycle.h"\nint main(void){ for(int t=0;t<=100;t++){float eq=(float)t/100.0f;float values[]={nextafterf(eq,-INFINITY),eq,nextafterf(eq,INFINITY)};for(int j=0;j<3;j++){float level=values[j];int low=t,threshold=t;int known=isfinite(level)&&level>=0&&level<=1;int l=low>0&&known&&('+low+');int h=threshold>0&&known&&('+high+');assert(l==(t>0&&known&&j==0));assert(h==(t>0&&known&&j==2));INBatteryCycle s={0};INBatteryCycleStep(&s,1,1,t,1,t,level,1);assert(s.low==l&&s.high==h);INBatteryCycleStep(&s,1,1,t,1,t,eq,0);assert(!s.low&&!s.high);}}return 0;}'
  with tempfile.TemporaryDirectory() as t:
   f=Path(t)/'t.c';f.write_text(code)
   subprocess.run(['cc','-std=c11','-Wall','-Wextra','-Werror','-I'+str(R/'addon'),str(f),'-lm','-o',t+'/t'],check=True)
   subprocess.run([t+'/t'],check=True)
 def test_button_coverage(self):
  u=(R/'addon/UI.m').read_text()
  self.assertIn('ruleRow == 0 ? @"锁屏自动开启" : ruleRow == 1 ? @"通话自动开启"',u)
  self.assertNotIn('高于等于',u)
  self.assertIn('INSelectionFeedback(sender); self.onMode(sender.tag)',u)
  self.assertIn('INSelectionFeedback(sender); self.onMode(bid, sender.tag)',u)
  for name in ['clearAllApps:','bulkTapped:']:
   handler=u.split('- (void)'+name,1)[1].split('\n}',1)[0]
   self.assertIn('INSelectionFeedback(sender)',handler)
  self.assertIn('class_replaceMethod(card, NSSelectorFromString(@"tileTapped:")',u)
  self.assertIn('INSelectionFeedbackSurfaces(sender, thumb)',u) # a16 sibling selection surface
  self.assertEqual(u.count('[feedback selectionChanged]'),1)
  self.assertIn('BOOL reduced = UIAccessibilityIsReduceMotionEnabled()',u)
  self.assertIn('if (reduced) continue;',u)
  self.assertNotIn('view.transform =',u)
if __name__=='__main__':unittest.main(verbosity=2)
