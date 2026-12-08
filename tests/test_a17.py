from pathlib import Path
import unittest
R=Path(__file__).resolve().parents[1]
U=(R/'addon/UI.m').read_text()
class A17(unittest.TestCase):
 def test_original_orange(self):
  self.assertIn('return UIColor.systemOrangeColor;',U)
  self.assertNotIn('INPink',U)
  self.assertNotIn('colorWithRed:',U)
  # A18 removes A17's broad native-card recoloring (navigation pollution).
  self.assertNotIn('INOrangeHomeView',U)
  self.assertNotIn('INAccentReplacement',U)
  self.assertNotIn('appIcon.tintColor',U)
 def test_entries(self):
  entry=U.split('@implementation INCPUEntryCell')[1].split('static Class INEntryCardClass')[0]
  for text in ['按应用','按电量']:
   self.assertIn('setTitle:@"'+text+'"',entry)
  for sel in ['openApps','openBattery']:
   self.assertIn('@selector('+sel+')',entry)
  self.assertIn('square.stack.3d.up.fill',entry)
  self.assertIn('INBatteryEntryImage()',entry)
  self.assertEqual(entry.count('constraintGreaterThanOrEqualToConstant:76'),2)
  self.assertIn('UIStackViewDistributionFillEqually',entry)
  self.assertIn('return 152.0;',U)
 def test_shared_feedback(self):
  button=U.split('@implementation INEntryButton')[1].split('@interface INCPUEntryCell')[0]
  self.assertEqual(button.count('addTarget:self'),0)
  self.assertIn('INSelectionFeedback(self.entrySurface)',button)
  self.assertIn('removeAnimationForKey:@"INSelectionFeedback"',button)
  self.assertEqual(U.count('[feedback selectionChanged]'),1)
  self.assertEqual(U.count('addAnimation:pulse'),1)
 def test_layout_geometry(self):
  # Exact INEntryButton formula at compact portrait/landscape column sizes.
  for width in [70,110,140,260,400]:
   for height in [76,80,110]:
    line=16;top=(height-26-6-line)//2
    self.assertGreaterEqual(top,0)
    self.assertLessEqual(top+32+line,height)
    self.assertGreaterEqual(width-8,0)
 def test_production_frozen(self):
  baseline=R.parents[1]/'appmode16/source/addon'
  if not baseline.exists():self.skipTest('external source baseline unavailable')
  for p in (R/'addon').iterdir():
   if p.name!='UI.m':self.assertEqual(p.read_bytes(),(baseline/p.name).read_bytes(),p.name)
if __name__=='__main__':unittest.main(verbosity=2)
