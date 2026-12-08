from pathlib import Path
import unittest, math
from test_a20 import A20
R=Path(__file__).resolve().parents[1]
U=(R/'addon/UI.m').read_text()
class A21(A20):
 def test_version_and_architecture(self):
  self.assertIn('Version: 0.1.43.3+appmode21',(R/'tools/package.py').read_text())
  build=(R/'tools/build-macos.sh').read_text()
  self.assertIn('-target arm64e-apple-ios14.0',build)
  self.assertIn('strip -x',build)
  self.assertNotIn('lipo -create',build)
 def test_battery_separate_path(self):
  battery=U.split('static UIImage *INBatteryEntryImage(void)')[1].split('@interface INEntryButton')[0]
  for token in ['INGlyphs()', 'height /=', 'INEntryCalibratedGlyph']:
   self.assertNotIn(token,battery)
  self.assertIn('MAX(visible.size.width, visible.size.height)',battery)
  self.assertIn('20 * visible.size.width / edge',battery)
  self.assertIn('20 * visible.size.height / edge',battery)
  self.assertIn('entry == openButton ? INEntryCalibratedGlyph(image) : image',U)
  for w,h in [(128,61),(38,12),(56,18),(20,23),(1,1),(120,20)]:
   edge=max(w,h); nw=20*w/edge; nh=20*h/edge
   self.assertAlmostEqual(max(nw,nh),20)
   self.assertAlmostEqual(nw/nh,w/h)
 def test_secondary_background_scope(self):
  self.assertEqual(U.count('self.backgroundColor = INEntryBackground();'),2)
  self.assertEqual(U.count('cell.backgroundColor = INEntryBackground();'),1)
  for name,end in [('INCPUAppCell','// RootListController'),('INCPURuleCell','@interface INCPUBatteryController')]:
   body=U.split('@implementation '+name)[1].split(end)[0]
   self.assertIn('self.backgroundColor = INEntryBackground();',body)
  self.assertEqual(U.count('INInstallNativeBackdrop(self.tableView)'),2)
  self.assertIn('table.backgroundView = view',U)
  self.assertNotIn('appearance]',U)
if __name__=='__main__':
 # The a20 class remains immutable historical evidence; run only its inherited
 # current assertions with the a21 metadata override, not the old class itself.
 suite=unittest.defaultTestLoader.loadTestsFromTestCase(A21)
 result=unittest.TextTestRunner(verbosity=2).run(suite)
 raise SystemExit(not result.wasSuccessful())
