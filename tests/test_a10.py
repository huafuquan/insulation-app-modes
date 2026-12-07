"""Source-bound regression/models; not device or UIKit rendering tests."""
from pathlib import Path
import unittest,json,hashlib,itertools
R=Path(__file__).resolve().parents[1]
U=(R/'addon/UI.m').read_text();H=(R/'addon/CustomCPUPreferences.h').read_text();O=(R/'addon/Observer.mm').read_text()
MODES=('off','lowPower','fullPower')
def resolve(p,charging=False,locked=False,calls=None,level=.5,app=None):
 if not p.get('customCPUEnabled'):return p['homeCPUMode']
 if p.get('chargingRestoreDefault') and charging:return p['homeCPUMode']
 if locked and p.get('lockScreenMode') in MODES:return p['lockScreenMode']
 if calls is not None and any(c.get('connected') and not c.get('ended') for c in calls) and p.get('callMode') in MODES:return p['callMode']
 if 0<p.get('lowBatteryThreshold',0)<=100 and 0<=level<=1 and level<=p['lowBatteryThreshold']/100 and p.get('lowBatteryMode') in MODES:return p['lowBatteryMode']
 if 0<p.get('batteryThreshold',0)<=100 and 0<=level<=1 and level>=p['batteryThreshold']/100 and p.get('batteryMode') in MODES:return p['batteryMode']
 return app or p['homeCPUMode']
class Tests(unittest.TestCase):
 def test_frozen_baseline_with_only_explicit_call_extension(self):
  hashes=json.loads((R/'tests/a9_frozen_sha256.json').read_text())
  deltas=json.loads((R/'tests/call_a10_changes.json').read_text())
  for rel,want in hashes.items():
   s=(R/rel).read_text()
   for before,after in reversed(deltas.get(rel,[])):
    self.assertEqual(s.count(after),1);s=s.replace(after,before,1)
   self.assertEqual(hashlib.sha256(s.encode()).hexdigest(),want,rel)
 def test_navigation_and_removed_descriptions(self):
  self.assertEqual(U.count('largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever'),2)
  self.assertNotIn('prefersLargeTitles =',U)
  for obsolete in ['stateLabel','titleForFooterInSection','顶部按钮设置全部','已清空全部应用覆盖']:
   self.assertNotIn(obsolete,U)
  self.assertIn('self.title = @"按应用温控"',U);self.assertIn('self.title = @"按电量设置"',U)
  self.assertIn('systemImageNamed:@"xmark.circle"',U);self.assertIn('setTitle:@"全不选"',U)
 def test_entry_surfaces(self):
  self.assertEqual(U.count('[INEntryButton buttonWithType:UIButtonTypeSystem]'),2)
  self.assertIn('tile.backgroundColor ?: UIColor.secondarySystemGroupedBackgroundColor',U)
  self.assertIn('tile.layer.cornerRadius > 0 ? tile.layer.cornerRadius : 12',U)
  self.assertIn('kCACornerCurveContinuous',U)
  self.assertIn('@[openButton, batteryButton]',U)
  self.assertIn('entries.distribution = UIStackViewDistributionFillEqually',U)
  self.assertIn('self.layer.cornerRadius',U)
 def test_font_and_sections(self):
  self.assertIn('_ruleTitle.titleLabel.font = INRuleTitleFont()',U)
  self.assertIn('cell.textLabel.font = INRuleTitleFont()',U)
  self.assertIn('cell.textLabel.textColor = INRuleTitleColor()',U)
  self.assertIn('setTitleColor:INRuleTitleColor()',U)
  self.assertIn('return section == 0 ? 1 : 4;',U)
  self.assertIn('if (path.section == 0)',U);self.assertIn('NSInteger ruleRow = path.row;',U)
  self.assertIn('ruleRow < 2 ? nil :',U);self.assertIn('ruleRow >= 2',U)
  keys=['INLockModeKey','INCallModeKey','INBatteryModeKey','INLowBatteryModeKey']
  mapping=U.split('NSString *key = ruleRow')[1].split(';')[0]
  self.assertEqual(sorted(keys,key=mapping.index),keys)
  self.assertIn('ruleRow == 3 ? INLowBatteryThresholdKey : INBatteryThresholdKey',U)
 def test_calls_priority_cancel_end_unknown_and_master(self):
  p={'customCPUEnabled':True,'homeCPUMode':'lowPower','chargingRestoreDefault':True,'lockScreenMode':'off','callMode':'fullPower','lowBatteryMode':'off','lowBatteryThreshold':80,'batteryMode':'lowPower','batteryThreshold':20}
  connected=[{'connected':True,'ended':False}]
  for charging,locked in itertools.product([True,False],repeat=2):
   self.assertEqual(resolve(p,charging,locked,connected), 'lowPower' if charging else 'off' if locked else 'fullPower')
  p.pop('lockScreenMode');self.assertEqual(resolve(p,locked=True,calls=connected),'fullPower')
  for calls in [None,[],[{'connected':False,'ended':False}],[{'connected':True,'ended':True}]]:
   self.assertEqual(resolve(p,calls=calls),'off')
  before=p.copy();p.pop('callMode');self.assertEqual(resolve(p,calls=connected),'off')
  p['callMode']='fullPower';self.assertEqual(p,before)
  p['customCPUEnabled']=False;saved=p.copy()
  for charging in [True,False]:
   self.assertEqual(resolve(p,charging,True,connected),'lowPower');self.assertEqual(p,saved)
  self.assertIn('call.hasConnected && !call.hasEnded',O)
  self.assertIn('inCallState.known && inCallState.connected',O)
  self.assertIn('setDelegate:nil queue:NULL',O)
  self.assertIn('dispatch_queue_create("insulation.call-state", DISPATCH_QUEUE_SERIAL)',O)
  self.assertNotIn('INCustomCPUUpdate',O)
  self.assertLess(H.index('return lockMode'),H.index('return callMode'))
  self.assertLess(H.index('return callMode'),H.index('return lowMode'))
if __name__=='__main__':unittest.main(verbosity=2)
