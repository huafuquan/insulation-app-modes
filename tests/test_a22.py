from pathlib import Path
import unittest
from test_a21 import A21
R=Path(__file__).resolve().parents[1]
U=(R/'addon/UI.m').read_text()
class A22(A21):
 def test_version_and_architecture(self):
  self.assertIn('Version: 0.1.43.3+appmode22',(R/'tools/package.py').read_text())
  b=(R/'tools/build-macos.sh').read_text()
  for t in ['-target arm64e-apple-ios14.0','strip -x','codesign --verify --strict']:
   self.assertIn(t,b)
 def test_battery_separate_path(self):
  b=U.split('static UIImage *INBatteryEntryImage(void)')[1].split('@interface INEntryButton')[0]
  for t in ['INGlyphs()', 'height /=', 'INEntryCalibratedGlyph']:
   self.assertNotIn(t,b)
  for t in ['24 * visible.size.width / edge','24 * visible.size.height / edge','CGSizeMake(24, 16)','CGContextScaleCTM(context.CGContext, 0.8, 0.8)']:
   self.assertIn(t,b)
  self.assertIn('entry == openButton ? INEntryCalibratedGlyph(image) : image',U)
  for w,h in [(128,61),(38,12),(56,18),(20,23),(1,1),(120,20)]:
   nw,nh=24*w/max(w,h),24*h/max(w,h)
   self.assertAlmostEqual(max(nw,nh),24)
   self.assertAlmostEqual(nw/nh,w/h)
   self.assertAlmostEqual(nw/(20*w/max(w,h)),1.2)
  self.assertAlmostEqual(24/16,20/(40/3))
 def test_root_title_scoped(self):
  body=U.split('static void INRootViewDidLoad(id self, SEL selector) {')[1].split('\n}')[0]
  self.assertLess(body.index('INOriginalRootViewDidLoad(self, selector)'),body.index('largeTitleDisplayMode'))
  self.assertIn('navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever',body)
  for t in ['setTitle', 'navigationBar', 'tableHeaderView', 'hidden', 'frame', 'contentInset']:
   self.assertNotIn(t,body)
  self.assertIn('class_replaceMethod(root, @selector(viewDidLoad), (IMP)INRootViewDidLoad',U)
  self.assertNotIn('prefersLargeTitles =',U)
  for t in ['title.text = @"温控自定义"','self.title = @"按应用温控"','self.title = @"按电量设置"']:
   self.assertIn(t,U)
if __name__=='__main__':
 result=unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(A22))
 raise SystemExit(not result.wasSuccessful())
