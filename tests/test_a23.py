from pathlib import Path
import unittest
from test_a22 import A22
R=Path(__file__).resolve().parents[1]
class A23(A22):
 def test_version_and_architecture(self):
  p=(R/'tools/package.py').read_text()
  self.assertIn('Version: 0.1.43.5+appmode23',p)
  self.assertIn('com.doimty.insulation,',p)
  self.assertNotIn('com.doimty.insulation (=',p)
  self.assertIn('-target arm64e-apple-ios14.0',(R/'tools/build-macos.sh').read_text())
 def test_original_reset_suspension(self):
  p=(R/'addon/GlobalPolicy.h').read_text()
  self.assertIn('[fresh[@"thermalOverridesSuspended"] boolValue]',p)
  self.assertNotIn('removeObjectForKey:@"thermalOverridesSuspended"',p)
if __name__=='__main__':
 suite=unittest.defaultTestLoader.loadTestsFromTestCase(A23)
 result=unittest.TextTestRunner(verbosity=2).run(suite)
 raise SystemExit(not result.wasSuccessful())
