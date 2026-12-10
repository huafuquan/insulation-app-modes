from pathlib import Path
import unittest,plistlib
A=Path(__file__).resolve().parents[1]
class StartupPhase2Tests(unittest.TestCase):
 def test_root(self):
  s=(A/'addon/UI.m').read_text()
  for x in ['@"按应用"','@"按电量"','@"启动项"','openStartup','pushViewController:[INStartupController new]']: self.assertIn(x,s)
  self.assertNotIn('#include "RuleTabs.inc"',s)
 def test_contract(self):
  s=(A/'addon/StartupUI.inc').read_text(); t=(A/'addon/StartupToolbar.inc').read_text(); e=(A/'addon/StartupEditor.inc').read_text()
  for x in ['UISearchController','已经禁用','正在运行','未在运行','尚未接入','INStartupMountEvidence']: self.assertIn(x,s)
  for x in ['@[@"导入", @"导出", @"增加", @"选择"]','@[@"删除", @"启用", @"禁用", @"取消"]','self.actualRecords','总数量','未写目标']: self.assertIn(x,t)
  self.assertIn('performsFirstActionWithFullSwipe = NO',e)
  self.assertIn('startupDraftUnchanged',e); self.assertIn('NOT-SAVED',e)
  self.assertNotIn('writeToFile',s+t+e)
  self.assertNotIn('posix_spawn',s+t+e)
 def test_bool(self):
  for fmt in [plistlib.FMT_XML,plistlib.FMT_BINARY]:
   d=plistlib.loads(plistlib.dumps({'a':True,'b':False},fmt=fmt));self.assertEqual(sum(v is True for v in d.values()),1)
if __name__=='__main__': unittest.main()
