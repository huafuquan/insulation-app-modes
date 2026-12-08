from pathlib import Path
import unittest
R=Path(__file__).resolve().parents[1]
U=(R/'addon/UI.m').read_text()
B=U.split('@implementation INEntryButton')[1].split('@interface INCPUEntryCell')[0]
class A18(unittest.TestCase):
 def test_symbol_fallback(self):
  f=U.split('static UIImage *INBatteryEntryImage(void)')[1].split('@interface INEntryButton')[0]
  self.assertLess(f.index('@"battery.100.fill"'),f.index('if (!image)'))
  self.assertIn('@"battery.100"',f)
  self.assertIn('if (image) return image;',f)
  self.assertIn('UIGraphicsImageRenderer',f)
  self.assertIn('UIImageRenderingModeAlwaysTemplate',f)
  self.assertNotIn('battery.100percent',U)
 def test_gray_vendor_evidence(self):
  self.assertIn('static UIColor *INEntryColor(void) { return UIColor.secondaryLabelColor; }',U)
  for address in ['0x94a4','0x94f8','0x9594','0x95e4']:self.assertIn(address,U)
  for text in ['self.entryGlyph.tintColor = INEntryColor()', 'self.entryTitle.textColor = INEntryColor()', '[entry setTitleColor:INEntryColor()']: self.assertIn(text,U)
 def test_single_complete_surface(self):
  for text in ['self.backgroundColor = UIColor.clearColor','_entrySurface.backgroundColor = UIColor.tertiarySystemFillColor','_entrySurface.layer.borderWidth','[_entrySurface addSubview:_entryGlyph]','[_entrySurface addSubview:_entryTitle]','self.imageView.hidden = YES; self.titleLabel.hidden = YES','INSelectionFeedback(self.entrySurface)']: self.assertIn(text,B)
  self.assertNotIn('INSelectionFeedback(self);',B)
  self.assertEqual(U.count('[feedback selectionChanged]'),1)
  self.assertEqual(U.count('addAnimation:pulse'),1)
 def test_navigation_and_cleanup(self):
  for text in ['self.navigationPending || !self.window || !self.enabled','UIAccessibilityIsReduceMotionEnabled()','0.35 * NSEC_PER_SEC','__weak INEntryButton','__weak id','generation != button.feedbackGeneration','!button.window || !button.enabled || !liveTarget','CGSizeEqualToSize','if (!self.window) [self cancelEntryFeedback]','self.feedbackGeneration++; self.navigationPending = NO']:self.assertIn(text,B)
  self.assertEqual(B.count('[super sendAction:action to:target forEvent:event]'),2)
  # Model-state exercise of the same generation/pending guards, not UIKit execution.
  for cancel in [None,'rotation','detach']:
   generation=0; pending=False; pushes=0; haptics=0
   for tap in range(20):
    if pending:continue
    pending=True;generation+=1;scheduled=generation;haptics+=1
   if cancel:generation+=1;pending=False
   if scheduled==generation:pending=False;pushes+=1
   self.assertEqual(haptics,1);self.assertEqual(pushes,0 if cancel else 1)
 def test_roundtrip_color_scope(self):
  # No callback remains that can mutate native cards on entry/return/layout.
  for text in ['INOrangeHomeView','INAccentReplacement','INOriginalApplyIndex','INOriginalHomeLayout','navigationBar.tintColor','class_replaceMethod(root, @selector(viewDidLayoutSubviews)','(IMP)INApplyIndex']:self.assertNotIn(text,U)
  self.assertEqual(U.count('self.view.tintColor = INOrange()'),2)
  self.assertIn('self.toggle.onTintColor = INOrange()',U)
 def test_business_frozen(self):
  baseline=R.parents[1]/'appmode17/source/addon'
  if not baseline.exists():self.skipTest('external baseline unavailable')
  for p in (R/'addon').iterdir():
   if p.name!='UI.m':self.assertEqual(p.read_bytes(),(baseline/p.name).read_bytes(),p.name)
if __name__=='__main__':unittest.main(verbosity=2)
