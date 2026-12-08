from pathlib import Path
import unittest
R=Path(__file__).resolve().parents[1]
G=(R/'addon/GlobalPolicy.h').read_text();O=(R/'addon/Observer.mm').read_text();U=(R/'addon/UI.m').read_text();P=(R/'addon/CustomCPUPreferences.h').read_text();M=(R/'addon/ManualIntent.h').read_text()
def policy(enabled,charging,apps,call,locked,low,high,default):
 if not enabled:return None
 if charging:return default
 if not locked and any(custom for mode,custom in apps):return max([mode for mode,custom in apps],key=lambda m:{'lowPower':1,'off':2,'fullPower':3}[m])
 return call or (locked and 'off') or low or high or default
class T(unittest.TestCase):
 def test_priority(self):
  self.assertEqual(policy(True,True,[('fullPower',True)],'lowPower',False,'off','off','lowPower'),'lowPower')
  self.assertEqual(policy(True,False,[('fullPower',True)],'lowPower',False,'off','off','off'),'fullPower')
  self.assertEqual(policy(True,False,[('fullPower',True)],'lowPower',True,'off','off','fullPower'),'lowPower')
  self.assertEqual(policy(True,False,[('fullPower',True)],None,True,'lowPower','fullPower','lowPower'),'off')
  self.assertEqual(policy(True,False,[],None,False,'lowPower','fullPower','off'),'lowPower')
  self.assertIsNone(policy(False,True,[],None,False,None,None,'fullPower'))
 def test_split(self):
  for a,b,w in [('fullPower','off','fullPower'),('off','lowPower','off'),('lowPower','fullPower','fullPower')]:
   self.assertEqual(policy(True,False,[(a,True),(b,False)],None,False,None,None,'lowPower'),w)
 def test_source_priority_and_visibility(self):
  self.assertLess(O.index('INChargingRestoresDefault'),O.index('BOOL locked'))
  self.assertIn('if (!known || locked) { INPublish(INCode(rule)); return; }',O)
  self.assertIn('if (!incomplete && custom && seen.count) code=INCode(winner);',O)
  self.assertIn('else code=INCode(rule);',O)
  self.assertLess(P.index('if (connectedCall'),P.index('if (locked'))
  self.assertLess(P.index('if (locked'),P.index('if (low > 0'))
  self.assertLess(P.index('if (low > 0'),P.index('if (threshold > 0'))
  for gate in ['accessibilitySceneIsForegroundVisible','accessibilityIsSceneOccluded','accessibilityIsSceneOnMainScreen']:self.assertIn(gate,O)
 def test_disabled_initialization_and_manual(self):
  self.assertIn('BOOL release=inDidEvaluate && inWasEnabled && !enabled;',O)
  self.assertIn('inPending=nil;',O)
  self.assertIn('if (release && inGlobal) INPublish(0);',O)
  self.assertIn('if (!INCustomCPUValidMode(wanted)) return;',G)
  self.assertNotIn('!enabled) { INPublish(0)',O)
  self.assertIn('intent ? intent[@"mode"] : prefs[@"homeCPUMode"]',G)
  self.assertIn('INManualWrite(',U)
  self.assertIn('notify_register_dispatch(INManualNotify',O)
 def test_protocol_and_original_chain(self):
  for x in ['manual-intent.v1','@"version"','@"revision"','@"time"','LOCK_EX','mutableCopy','atomically:YES']:self.assertIn(x,M)
  for x in ['runtimeState','0x494e535500000000ULL','insulation-executePuppetEvent','insulation-restartThermalMonitor','NSMutableDictionary *merged=[fresh mutableCopy]']:self.assertIn(x,G)
  self.assertNotIn('INManualWrite(',G)
  self.assertNotIn('INManualWrite(',O)
  entry=U.split('@implementation INCPUEntryCell')[1].split('@end')[0]
  self.assertIn('entries.layoutMargins = UIEdgeInsetsMake(0, 6, 0, 6)',entry)
  self.assertIn('systemImageNamed:@"xmark.circle.fill"',U)
if __name__=='__main__':unittest.main(verbosity=2)
