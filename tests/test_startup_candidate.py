from pathlib import Path
import unittest
R=Path(__file__).resolve().parents[1]
class Candidate(unittest.TestCase):
 def test_shared_toolbar(self):
  ui=(R/'addon/UI.m').read_text(); t=(R/'addon/StartupToolbar.inc').read_text()
  self.assertEqual(ui.count('static UIStackView *INApplicationToolbar(void)'),1)
  self.assertEqual(ui.count('UIStackView *header = INApplicationToolbar();'),1)
  self.assertIn('UIStackView *container = INApplicationToolbar();',t)
  for bad in ['buttonWithType','cornerRadius','imageEdgeInsets','systemFontOfSize','minimumScaleFactor','heightAnchor']:
   self.assertNotIn(bad,t[:t.index('self.recordSummary')])
  self.assertIn('@[self.categories, self.subcategories]',t)
  self.assertNotIn('selectionStatus',t)
  self.assertIn('运行中 未知，未运行 未知',t)
 def test_page_backdrop(self):
  u=(R/"addon/StartupUI.inc").read_text()
  self.assertNotIn("systemGroupedBackgroundColor",u)
  self.assertIn("self.recordsTable.backgroundView = nil",u)
  self.assertIn("[self.view insertSubview:backdrop atIndex:0]",u)
  self.assertIn("[backdrop.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor]",u)
 def test_restricted_helper(self):
  s=(R/'addon/StartupHelper.m').read_text(); b=(R/'addon/StartupBridge.h').read_text()
  for x in ['argc != 1','geteuid()!=0','setuid(0)','CFBooleanGetTypeID','O_NOFOLLOW','parent.st_uid==0','request.count != 5','disabled.plist','INStartupSave(']:self.assertIn(x,s)
  for bad in ['system(','popen(','execv(','posix_spawn(','chmod(','chown(']:self.assertNotIn(bad,s)
  self.assertIn('no launchctl command executed',s)
  diagnostic=s[s.index('static NSDictionary *INHelperDiagnose'):s.index('static NSDictionary *INHelperHandle')]
  for bad in ['write(', 'O_CREAT', 'O_TRUNC', 'INStartupSave(', 'ftruncate(', 'chmod(', 'chflags(']:self.assertNotIn(bad,diagnostic)
  self.assertEqual(b.count('posix_spawn(&pid'),1)
  self.assertIn('INStartupHelperExchange(helper,request',b)
  self.assertIn('INStartupPrivilegedSave(', (R/'addon/StartupEditor.inc').read_text())
  self.assertNotIn('if (!INStartupSave(', (R/'addon/StartupEditor.inc').read_text())
  self.assertIn('posix_spawn(',b); self.assertIn('[plist isEqual:records]',b)
 def test_preserved_factory_values(self):
  u=(R/'addon/UI.m').read_text()
  for x in ['b.layer.cornerRadius = 12','MIN(16, MAX(0, width - 12))','width - iconWidth - 8 - 4','(height - 18) / 2','bulk.spacing = 6','header.spacing = 10','UIEdgeInsetsMake(12, 16, 12, 16)','minimumScaleFactor = 0.7','systemFontOfSize:12 weight:UIFontWeightMedium']:
   self.assertIn(x,u)
 def test_no_old_status_or_label_suffix(self):
  u=(R/'addon/StartupUI.inc').read_text()
  self.assertNotIn(' · true',u);self.assertNotIn(' · false',u)
  self.assertIn('hidesSearchBarWhenScrolling = NO',u)
  self.assertIn('self.subcategories.selectedSegmentIndex = 0;',u)
  self.assertNotIn('INStartupDescription',u)
if __name__=='__main__':unittest.main()
