from pathlib import Path
import unittest
A=Path(__file__).resolve().parents[1]
class StartupTests(unittest.TestCase):
 def test_contract(self):
  ui=(A/'addon/StartupUI.inc').read_text(); t=(A/'addon/StartupToolbar.inc').read_text();e=(A/'addon/StartupEditor.inc').read_text()
  for x in ['@[@"已挂载项", @"系统服务"]','@[@"禁用", @"启用"]','safeAreaLayoutGuide.topAnchor','self.fixedHeader.bottomAnchor','当前已挂载','dispatch_get_main_queue','尚未接入']:self.assertIn(x,ui)
  for x in ['@[@"导入", @"导出", @"增加", @"多选"]','@[@"删除", @"启用", @"禁用", @"取消"]','saveStartupChanges:incoming','@(index == 2)','shareActualStartup']:self.assertIn(x,t)
  for x in ['INStartupSave(','refreshStartup','performsFirstActionWithFullSwipe = NO','self.loading','startupSnapshotUnchanged']:self.assertIn(x,e)
  for x in ['exportStartupDraft','draftUndo','NOT-SAVED','非内核','StartupMount','RuleTabs','posix_spawn','launchctl(']:self.assertNotIn(x,ui+t+e)
  for p in ['StartupMount.h','RuleTabs.inc']:self.assertFalse((A/'addon'/p).exists())
 def test_save(self):
  s=(A/'addon/StartupSave.h').read_text()
  for x in ['O_NOFOLLOW','LOCK_EX | LOCK_NB','initial.st_ino','StartupBackups','metadata.plist','isEqual:expected','isEqual:next','samePath']:self.assertIn(x,s)
  for x in ['rename(','unlink(','chmod(','chown(']:self.assertNotIn(x,s)
if __name__=='__main__':unittest.main()
