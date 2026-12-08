from pathlib import Path
import unittest
R=Path(__file__).resolve().parents[1]
U=(R/'addon/UI.m').read_text()
class Feedback(unittest.TestCase):
 def test_single_strategy(self):
  self.assertEqual(U.count('[feedback selectionChanged]'),1)
  self.assertEqual(U.count('addAnimation:pulse'),1)
  self.assertNotIn('CASpringAnimation',U)
  self.assertIn('@0.90, @1.025, @1.0',U)
  self.assertIn('pulse.duration = 0.35',U)
  self.assertIn('@(0.10 / 0.35)',U)
  self.assertIn('layer.presentationLayer',U)
  self.assertIn('if (reduced) continue;',U)
  self.assertNotIn('view.transform =',U)
 def test_original_order_and_cpu_surface(self):
  h=U.split('static void INTileTapped(')[1].split('static void (*INOriginalSelectMode)')[0]
  self.assertLess(h.index('INOriginalTileTapped(self'),h.index('INSelectionFeedbackSurfaces(sender, thumb)'))
  self.assertIn('[tiles containsObject:sender]',h)
  self.assertIn('thumb.superview != [sender superview]',h)
  self.assertIn('tile != sender',h)
  for sel in ['setHighlighted:', 'insTapFeedback']:
   self.assertIn('class_replaceMethod(tileClass, '+('@selector(setHighlighted:)' if sel=='setHighlighted:' else 'NSSelectorFromString(@"insTapFeedback")'),U)
  self.assertNotIn('class_replaceMethod(pressable',U)
 def test_rule_click_no_reload(self):
  h=U.split('cell.onMode = ^(NSInteger index)')[1].split('return cell;')[0]
  self.assertNotIn('reloadData',h.split('// Recolor')[0])
  self.assertNotIn('[weakSelf.tableView reloadData]',h)
  self.assertIn('[weakCell showMode:INCustomCPURead()[key]]',h)
  self.assertEqual(U.count('prepareForReuse { [super prepareForReuse]'),2)
 def test_policy_unchanged(self):
  baseline=R.parents[1]/'appmode15/source/addon'
  if not baseline.exists(): self.skipTest('External baseline unavailable on build host')
  for p in (R/'addon').iterdir():
   if p.name!='UI.m': self.assertEqual(p.read_bytes(),(baseline/p.name).read_bytes(),p.name)
if __name__=='__main__':unittest.main(verbosity=2)
