import unittest
from pathlib import Path
R=Path(__file__).resolve().parents[1]
rank={'lowPower':0,'off':1,'fullPower':2}
class Model:
 def __init__(self,disk,state=None):self.disk=disk;self.default=state;self.last=None;self.failed=False;self.calls=0
 def tick(self,enabled,visible,custom,locked=False,request=None,status=True):
  if self.default is None:
   if not enabled and request is None:return
   self.default=self.disk['thermalPowerMode']
  if request:self.default=request
  target=self.default
  if enabled and not locked and any(a in custom for a in visible):target=max((custom.get(a,self.default) for a in visible),key=rank.get)
  if self.disk['thermalPowerMode']==target and not self.failed:self.last=target;return
  self.disk={**self.disk,'thermalPowerMode':target};self.calls+=1
  self.failed=not status
  if status:self.last=target
class Tests(unittest.TestCase):
 def test_capture_only_on_enable(self):
  m=Model({'thermalPowerMode':'off'});m.tick(False,[],{});self.assertIsNone(m.default);m.disk['thermalPowerMode']='lowPower';m.tick(True,['a'],{'a':'fullPower'});self.assertEqual(m.default,'lowPower')
 def test_restore_exit_home_lock_disable(self):
  for args in [(True,[],{},False),(True,['b'],{'a':'fullPower'},False),(True,['a'],{'a':'fullPower'},True),(False,['a'],{'a':'fullPower'},False)]:
   m=Model({'thermalPowerMode':'off'});m.tick(True,['a'],{'a':'fullPower'});m.tick(*args);self.assertEqual(m.disk['thermalPowerMode'],'off');self.assertEqual(m.default,'off')
 def test_restart_keeps_saved_default(self):
  m=Model({'thermalPowerMode':'fullPower'},'lowPower');m.tick(False,[],{});self.assertEqual(m.disk['thermalPowerMode'],'lowPower')
 def test_fresh_merge_unknown_and_switches(self):
  d={'thermalPowerMode':'off','cpu':True,'gpu':False,'display':True,'other':42};m=Model(d);m.tick(True,['a'],{'a':'fullPower'});self.assertEqual({k:v for k,v in m.disk.items() if k!='thermalPowerMode'},{k:v for k,v in d.items() if k!='thermalPowerMode'})
 def test_failure_retries_same_target(self):
  m=Model({'thermalPowerMode':'off'});m.tick(True,['a'],{'a':'fullPower'},status=False);m.tick(True,['a'],{'a':'fullPower'},status=True);self.assertEqual(m.calls,2);m.tick(True,['a'],{'a':'fullPower'});self.assertEqual(m.calls,2)
 def test_split_default_participates(self):
  m=Model({'thermalPowerMode':'off'});m.tick(True,['a','b'],{'a':'lowPower'});self.assertEqual(m.disk['thermalPowerMode'],'off')
 def test_explicit_default_does_not_capture_temporary(self):
  m=Model({'thermalPowerMode':'off'});m.tick(True,['a'],{'a':'fullPower'});m.tick(True,['a'],{'a':'fullPower'},request='lowPower');m.tick(False,[],{});self.assertEqual(m.disk['thermalPowerMode'],'lowPower')
 def test_removed_and_native_chain(self):
  for p in ['Runtime.mm','RuntimeManifest.h','SharedState.h']:self.assertFalse((R/'addon'/p).exists())
  s=(R/'addon/GlobalPolicy.h').read_text();self.assertIn('0x494e535500000000ULL',s);self.assertIn('CFSTR("com.doimty.insulation-restartThermalMonitor")',s);self.assertIn('NSMutableDictionary *merged=[fresh mutableCopy]',s);self.assertIn('inFailures',s);self.assertIn('350*NSEC_PER_MSEC',s)
if __name__=='__main__':unittest.main()
