from pathlib import Path
import unittest, math, hashlib
R=Path(__file__).resolve().parents[1]
U=(R/'addon/UI.m').read_text()
B=U.split('@implementation INEntryButton')[1].split('@interface INCPUEntryCell')[0]
class A20(unittest.TestCase):
 def test_no_entry_animation(self):
  for token in ['INSelectionFeedback(', 'cancelEntryFeedback','didMoveToWindow','dispatch_after','CAKeyframeAnimation','removeAnimation','navigationPending']:
   self.assertNotIn(token,B)
  action=B.split('- (void)sendAction:')[1].split('- (void)layoutSubviews')[0]
  self.assertEqual(action.count('[feedback selectionChanged]'),1)
  self.assertEqual(action.count('[super sendAction:'),1)
  self.assertLess(action.index('[feedback selectionChanged]'),action.index('[super sendAction:'))
 def test_native_colors(self):
  self.assertIn('_entrySurface.backgroundColor = INEntryBackground()',B)
  self.assertIn('alpha:traits.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.08 : 0.5',U)
  self.assertIn('static UIColor *INEntryColor(void) { return UIColor.secondaryLabelColor; }',U)
  self.assertIn('self.entryGlyph.tintColor = INEntryColor()',B)
  self.assertIn('self.entryTitle.textColor = INEntryColor()',B)
 def test_visible_height_and_bounds(self):
  self.assertNotIn('INEntryGlyphMaximumEdge',U)
  for token in ['bytes[(y * w + x) * 4 + 3] < 16','CGImageCreateWithImageInRect','height /= INGlyphs().count','INEntryCalibratedGlyph(image)']:
   self.assertIn(token,U)
  for width in [0,1,40,70,100,200]:
   for w,h in [(38,12),(56,18),(20,23),(1,1),(120,20)]:
    target=22; nw=w*target/h; nh=target
    scale=min(1,width/nw,26/nh)
    self.assertLessEqual(nw*scale,width+1e-9)
    self.assertLessEqual(nh*scale,26+1e-9)
    self.assertGreaterEqual(scale,0)
  self.assertIn('width / natural.width',B)
  self.assertIn('26 / natural.height',B)
 def test_other_feedback_preserved(self):
  self.assertEqual(U.count('[feedback selectionChanged]'),2)
  self.assertEqual(U.count('addAnimation:pulse'),1)
  for token in ['INSelectionFeedbackSurfaces(sender, thumb)','UIAccessibilityIsReduceMotionEnabled()','pulse.duration = 0.35']:
   self.assertIn(token,U)
 def test_original_background(self):
  self.assertEqual(U.count('INInstallNativeBackdrop(self.tableView)'),2)
  self.assertIn('table.backgroundView = view',U)
 def test_version_and_architecture(self):
  self.assertIn('Version: 0.1.43.3+appmode20',(R/'tools/package.py').read_text())
  build=(R/'tools/build-macos.sh').read_text()
  self.assertIn('-target arm64e-apple-ios14.0',build)
  self.assertIn('strip -x',build)
  self.assertNotIn('lipo -create',build)
if __name__=='__main__':unittest.main(verbosity=2)
