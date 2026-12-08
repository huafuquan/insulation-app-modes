"""Source-bound models, not device/UIKit execution."""
from pathlib import Path
import unittest, math, struct, hashlib
R=Path(__file__).resolve().parents[1]
H=(R/'addon/CustomCPUPreferences.h').read_text();O=(R/'addon/Observer.mm').read_text();U=(R/'addon/UI.m').read_text()
MODES=('off','lowPower','fullPower')
def f32(x):return struct.unpack('f',struct.pack('f',x))[0]
def resolve(enabled,locked,lockmode,batterymode,threshold,level,app='fullPower',default='lowPower'):
 if not enabled:return default
 if locked is True and lockmode in MODES:return lockmode
 valid=isinstance(threshold,int) and 0<threshold<=100
 if valid and math.isfinite(level) and 0<=level<=1 and f32(level)>=f32(threshold/100) and batterymode in MODES:return batterymode
 return default if locked is not False else app or default
class Tests(unittest.TestCase):
 def test_clear_all_and_disable_preserve(self):
  import copy
  prefs={'customCPUEnabled':True,'customCPUModes':{'shown':'off','search-hidden':'fullPower','uninstalled':'lowPower'},'lockScreenMode':'off','batteryMode':'fullPower','batteryThreshold':70,'homeCPUMode':'lowPower','unknown':42}
  before=copy.deepcopy(prefs);prefs['customCPUModes'].clear()
  self.assertEqual(prefs['customCPUModes'],{})
  for key in before:
   if key!='customCPUModes':self.assertEqual(prefs[key],before[key])
  self.assertEqual(resolve(True,True,prefs['lockScreenMode'],prefs['batteryMode'],70,.8,app=None),'off')
  self.assertEqual(resolve(True,False,None,prefs['batteryMode'],70,.8,app=None),'fullPower')
  saved=copy.deepcopy(prefs);prefs['customCPUEnabled']=False
  self.assertEqual(resolve(False,True,'off','fullPower',70,1),'lowPower')
  for key in saved:
   if key!='customCPUEnabled':self.assertEqual(prefs[key],saved[key])
  block=U.split('- (void)clearAllApps:')[1].split('- (void)bulkTapped:')[0]
  self.assertIn('[modes removeAllObjects]',block)
  for forbidden in ['self.filtered','self.apps','INBatteryModeKey','INLockModeKey','INCustomCPUEnabledKey']:self.assertNotIn(forbidden,block)
  self.assertIn('b.tag == 3 || apps.count > 0',U)
 def test_low_threshold_overlap_and_independence(self):
  def result(low,level,lock=None,lowmode='off',high=50):
   if lock in MODES:return lock
   if 0<low<=100 and math.isfinite(level) and 0<=level<=1 and f32(level)<=f32(low/100) and lowmode in MODES:return lowmode
   return resolve(True,False,None,'fullPower',high,level,app=None)
  for t in range(1,101):
   self.assertEqual(result(t,t/100),'off')
  for level in [0,.5,1]:self.assertNotEqual(result(0,level),'off')
  self.assertEqual(result(100,1),'off')
  self.assertNotEqual(result(20,.2001),'off')
  for level in [-1,float('nan'),float('inf'),1.1]:self.assertNotEqual(result(100,level),'off')
  self.assertEqual(result(80,.7),'off') # overlap high 50, low 80
  self.assertEqual(result(80,.7,lock='lowPower'),'lowPower')
  self.assertEqual(result(80,.7,lowmode=None),'fullPower')
  prefs={'batteryThreshold':80,'batteryMode':'fullPower','lowBatteryThreshold':20,'lowBatteryMode':'off','lockScreenMode':'lowPower','homeCPUMode':'off'}
  before=prefs.copy();prefs['lowBatteryThreshold']=30
  self.assertEqual({k:v for k,v in prefs.items() if k!='lowBatteryThreshold'},{k:v for k,v in before.items() if k!='lowBatteryThreshold'})
  self.assertIn('level <= (float)low / 100.0f',H)
  self.assertLess(H.index('return lowMode'),H.index('return mode;'))
  self.assertIn('p[thresholdKey] = @(text.integerValue)',U)
  self.assertIn('return section == 0 ? 1 : 4;',U)
  self.assertNotIn('titleForFooterInSection',U)
 def test_charging_policy_never_changes_master(self):
  import copy
  def target(p,state,level=-1):
   if not p['customCPUEnabled']:return p['homeCPUMode']
   if p['chargingRestoreDefault'] and state in ('Charging','Full'):return p['homeCPUMode']
   return p['lockScreenMode']
  p={'customCPUEnabled':True,'chargingRestoreDefault':True,'lockScreenMode':'off','batteryMode':'fullPower','lowBatteryMode':'lowPower','homeCPUMode':'lowPower'}
  before=copy.deepcopy(p)
  for state in ['Charging','Full']:
   self.assertEqual(target(p,state),'lowPower');self.assertEqual(p,before)
   self.assertEqual(target(p.copy(),state),'lowPower')
  for state in ['Unplugged','Unknown']:self.assertEqual(target(p,state),'off')
  p['homeCPUMode']='fullPower';self.assertEqual(target(p,'Charging'),'fullPower')
  p['customCPUEnabled']=False;before=copy.deepcopy(p)
  for state in ['Unplugged','Charging','Full','Unplugged','Unknown']:
   self.assertEqual(target(p,state),'fullPower');self.assertFalse(p['customCPUEnabled']);self.assertEqual(p,before)
  p['customCPUEnabled']=True;p['chargingRestoreDefault']=False
  self.assertEqual(target(p,'Charging'),'off')
  self.assertIn('UIDeviceBatteryStateCharging || state == UIDeviceBatteryStateFull',H)
  self.assertIn('INChargingRestoresDefault(inPrefs, batteryState)',O)
  self.assertLess(O.index('INChargingRestoresDefault(inPrefs, batteryState)'),O.index('NSString *rule ='))
  for obsolete in ['INChargingSuspended','INEffectiveEnabled','INEntryRefreshKey','NSTimer']:self.assertNotIn(obsolete,U+H+O)
  self.assertIn('self.toggle.on = [enabled respondsToSelector:',U)
  self.assertIn('BOOL value = sender.on;',U)
  self.assertNotIn('INCustomCPUUpdate',O);self.assertNotIn('writeToFile',O)
  self.assertIn('p[INChargingDefaultKey] = @(value)',U)
 def test_priority(self):
  self.assertEqual(resolve(True,True,'off','fullPower',50,.8),'off')
  self.assertEqual(resolve(True,False,'off','off',50,.8),'off')
  self.assertEqual(resolve(False,True,'off','fullPower',50,1),'lowPower')
 def test_thresholds(self):
  for t in range(1,101):
   self.assertEqual(resolve(True,False,None,'off',t,t/100),'off')
   self.assertEqual(resolve(True,False,None,'off',t,(t-.01)/100),'fullPower')
  for level in [0,.5,1]:self.assertEqual(resolve(True,False,None,'off',0,level),'fullPower')
  for level in [-1,float('nan'),float('inf'),1.01]:self.assertEqual(resolve(True,False,None,'off',50,level),'fullPower')
  self.assertEqual(resolve(True,False,None,'off',100,1),'off')
  self.assertEqual(resolve(True,False,None,'off',100,.9999),'fullPower')
 def test_lock_cancel_and_fallback(self):
  prefs={'lockScreenMode':'off'}
  for selected in ['off','off']:
   if prefs.get('lockScreenMode')==selected:prefs.pop('lockScreenMode')
   else:prefs['lockScreenMode']=selected
  self.assertEqual(prefs['lockScreenMode'],'off')
  self.assertEqual(resolve(True,True,None,'fullPower',50,.8),'fullPower')
  self.assertEqual(resolve(True,True,None,'fullPower',50,.4),'lowPower')
  self.assertEqual(resolve(True,None,'off',None,50,.8),'lowPower')
  self.assertEqual(resolve(True,False,None,'off',50,.4),'fullPower')
  self.assertEqual(resolve(True,False,None,None,50,.8,app=None),'lowPower')
 def test_default_not_polluted(self):
  default='lowPower'
  for locked,level in [(True,.8),(False,.8),(False,.2),(True,.2)]:
   resolve(True,locked,'off','fullPower',50,level,default=default)
   self.assertEqual(default,'lowPower')
  self.assertNotIn('homeCPUMode',H[H.index('static inline NSString *INRuleOverride'):H.index('// Caller serializes')])
 def test_source_contracts(self):
  self.assertIn('level >= (float)threshold / 100.0f',H);self.assertIn('threshold > 0',H)
  self.assertLess(O.index('NSString *rule ='),O.index('if (!known || locked)'))
  self.assertIn('batteryMonitoringEnabled = YES',O)
  self.assertIn('UIDeviceBatteryLevelDidChangeNotification',O)
  self.assertIn('2*NSEC_PER_SEC',O)
  self.assertIn('if ([p[key] isEqual:mode]) [p removeObjectForKey:key]',U)
  self.assertIn('UIKeyboardTypeNumberPad',U);self.assertIn('text.integerValue <= 100',U)
  self.assertIn('INCustomCPUUpdate',U)
  self.assertIn('@[openButton, batteryButton]',U)
  self.assertIn('@[top, entries]',U)
  self.assertIn('INButton(i, NO)',U)
  self.assertIn('UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_ruleTitle, modes]]',U)
  self.assertIn('minimumScaleFactor = 0.65',U)
 def test_original_app_page_exact(self):
  s=U[U.index('@interface INCPUApp :'):U.index('// Reuse the original mode tile')]
  import json
  for before,after in json.loads((R/"tests/app_ui_a10_changes.json").read_text()):
   s=s.replace(after,before,1)
  for before,after in json.loads((R/'tests/app_ui_a9_changes.json').read_text()):
   if after:s=s.replace(after,before,1)
  s=s.replace(' || !INDesktopApplication(proxy)','').replace('// Desktop application metadata only; no name, bundle prefix or install-source blacklist.','// Do not filter by applicationType, container, install source or visibility.')
  self.assertEqual(hashlib.sha256(s.encode()).hexdigest(),'4474162c1917d82f61e42462063eb3ca4650c0f6b892f5a5a0d0658b81dd98f9')
if __name__=='__main__':unittest.main(verbosity=2)
