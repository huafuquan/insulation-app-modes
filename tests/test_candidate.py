from pathlib import Path
import unittest
R=Path(__file__).resolve().parents[1]
class Model:
 def __init__(self): self.applied=False; self.last=0; self.installed=False; self.rejected=False; self.attempts=0
 def apply(self,mode,status):
  if self.applied and mode==self.last:return False
  if status==0:self.last=mode;self.applied=True
  return True
 def install(self,image,valid=True):
  if self.installed or self.rejected:return
  self.attempts+=1
  if image:
   if valid:self.installed=True
   else:self.rejected=True
class Tests(unittest.TestCase):
 def test_failed_notify_not_deduplicated(self):
  m=Model();self.assertTrue(m.apply(0,1));self.assertFalse(m.applied);self.assertTrue(m.apply(0,0));self.assertFalse(m.apply(0,0));self.assertTrue(m.apply(3,1));self.assertEqual(m.last,0);self.assertTrue(m.apply(3,0))
 def test_late_image_after_old_deadline(self):
  m=Model()
  for _ in range(90):m.install(False)
  m.install(True);self.assertTrue(m.installed)
 def test_bad_integrity_terminal(self):
  m=Model();m.install(True,False);m.install(True);self.assertFalse(m.installed);self.assertEqual(m.attempts,1)
 def test_source_guards(self):
  s=(R/'addon/Runtime.mm').read_text();self.assertIn('if (status==NOTIFY_STATUS_OK) { gLast=mode; gApplied=true; }',s);self.assertNotIn('dispatch_get_main_queue()',s);self.assertNotIn('++gAttempts>60',s);self.assertIn('if (gInstalled || gRejected) return;',s);self.assertNotIn('restartThermalMonitor',s)
 def test_minimal_ui_and_diagnostic(self):
  s=(R/'addon/UI.m').read_text();self.assertIn('if (self.toggle) return;',s);self.assertIn('复制诊断信息',s)
  d=(R/'addon/DiagnosticState.h').read_text();self.assertIn('unknown (missing/stale)',d);self.assertNotIn('writeToFile',d);self.assertNotIn('NSLog',d)
if __name__=='__main__':unittest.main()
