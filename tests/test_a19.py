from pathlib import Path
import unittest, math
R=Path(__file__).resolve().parents[1]
U=(R/'addon/UI.m').read_text()
B=U.split('@implementation INEntryButton')[1].split('@interface INCPUEntryCell')[0]
class A19(unittest.TestCase):
 def test_immediate_navigation(self):
  action=B.split('- (void)sendAction:')[1].split('- (void)layoutSubviews')[0]
  self.assertIn('INSelectionFeedback(self.entrySurface)',action)
  self.assertIn('[super sendAction:action to:target forEvent:event]',action)
  for old in ['dispatch_after','feedbackGeneration','navigationPending','feedbackSize','deliverEntryAction']:
   self.assertNotIn(old,B)
  self.assertEqual(action.count('[super sendAction:'),1)
 def test_white_and_original_gray(self):
  self.assertIn('_entrySurface.backgroundColor = UIColor.whiteColor;',B)
  self.assertIn('static UIColor *INEntryColor(void) { return UIColor.secondaryLabelColor; }',U)
  self.assertIn('self.entryGlyph.tintColor = INEntryColor()',B)
  self.assertIn('self.entryTitle.textColor = INEntryColor()',B)
 def test_feedback_cleanup(self):
  self.assertIn('if (!self.window) [self cancelEntryFeedback]',B)
  self.assertIn('removeAnimationForKey:@"INSelectionFeedback"',B)
  self.assertEqual(U.count('[feedback selectionChanged]'),1)
  self.assertIn('UIAccessibilityIsReduceMotionEnabled()',U)
 def test_native_background(self):
  f=U.split('static void INInstallNativeBackdrop')[1].split('@interface INCPUAppsController')[0]
  for t in ['NSClassFromString(@"InsulationBackdropView")','isSubclassOfClass:UIView.class','isKindOfClass:backdrop','[[backdrop alloc] initWithFrame:table.bounds]','view.userInteractionEnabled = NO','table.backgroundView = view']:
   self.assertIn(t,f)
  self.assertEqual(U.count('INInstallNativeBackdrop(self.tableView)'),2)
  self.assertNotIn('self.tableView.backgroundView = nil',U)
  self.assertNotIn('self.tableView.backgroundView = empty',U)
  self.assertIn('[[self.tableView.backgroundView viewWithTag:0x494e454d] removeFromSuperview]',U)
  self.assertIn('empty.userInteractionEnabled = NO',U)
  self.assertIn('[self.tableView.backgroundView addSubview:empty]',U)
  self.assertIn('UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight',U)
 def test_reference_geometry(self):
  f=U.split('static CGFloat INEntryGlyphMaximumEdge(void)')[1].split('static UIImage *INBatteryEntryImage')[0]
  self.assertIn('configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold',f)
  self.assertIn('for (NSString *name in INGlyphs())',f)
  self.assertIn('MAX(reference.size.width, reference.size.height)',f)
  self.assertIn('MIN(1, maximum / edge)',B)
  self.assertIn('top + (26 - glyphHeight) / 2',B)
  for reference in [17,20,23,25.5]:
   for w,h in [(38,18),(20,23),(1,1),(30,20),(56,26)]:
    scale=min(1,reference/max(w,h),100/w,26/h)
    self.assertLessEqual(max(w*scale,h*scale),reference+1e-9)
    self.assertLessEqual(scale,1)
    self.assertAlmostEqual(w/h,(w*scale)/(h*scale))
 def test_symbol_fallback(self):
  for t in ['@"battery.100.fill"','@"battery.100"','UIGraphicsImageRenderer','UIImageRenderingModeAlwaysTemplate']:
   self.assertIn(t,U)
 def test_narrow_scope(self):
  for t in ['navigationBar.tintColor','INOrangeHomeView','INAccentReplacement','(IMP)INApplyIndex']:
   self.assertNotIn(t,U)
  self.assertEqual(U.count('self.view.tintColor = INOrange()'),2)
  self.assertIn('Version: 0.1.43.3+appmode19',(R/'tools/package.py').read_text())
if __name__=='__main__':unittest.main(verbosity=2)
