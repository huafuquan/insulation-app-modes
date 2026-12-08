from pathlib import Path
import subprocess,sys,tempfile
R=Path(__file__).resolve().parents[1]
s=(R/'addon/LPMVisual.m').read_text()
a26=(R.parents[1]/'appmode26/source/addon/LPMVisual.m')
assert 'if(!autoLock)idleOrig(self,cmd,input)' in s
assert 'autoLock?NO:input' not in s
u=(R/'addon/UI.m').read_text()
assert 'return INOriginalCurrentMode(self,selector);' in u
assert 'INRefreshLiveRoots' in u
assert 'if(path.row==4) cell.detailTextLabel' not in u
assert 'if(path.row==5) cell.detailTextLabel' not in u
if sys.platform!='darwin':
 print('PASS a29 static gates; Foundation integration requires CI');sys.exit()
# Reuse real production BatteryManual/ManualIntent Foundation harness, add unknown sample.
t=(R/'tests/test_battery_native.py').read_text()
t=t.replace('INBatteryStart();INBatteryUpdate(p,.9f);assert(!inBatteryCycle.high);', 'INBatteryStart();INBatteryUpdate(p,.9f);assert(!inBatteryCycle.high);')
t=t.replace('assert(INManualWrite(dir,@"lowPower",@"arc"));INBatteryUpdate(p,.9f);assert(inBatteryCycle.high);', 'assert(INManualWrite(dir,@"lowPower",@"arc"));INBatteryUpdate(p,-1.f);INBatteryUpdate(p,.9f);assert(inBatteryCycle.high);',1)
exec(compile(t,str(R/'tests/test_battery_native.py'),'exec'))

# Prove the unknown-sample protocol defect against the exact a26 header.
base=subprocess.check_output(['git','show','3c47f1678b9597260c81982ef1f7a2eb97a861fd:addon/BatteryManual.h'],cwd=R,text=True)
current=(R/'addon/BatteryManual.h').read_text()
assert base!=current
# Harness uses unchanged production ManualIntent plus BatteryManual and native plist IO.
script=(R/'tests/test_battery_native.py').read_text()
script=script.replace('assert(INManualWrite(dir,@"lowPower",@"arc"));INBatteryUpdate(p,.9f);assert(inBatteryCycle.high);','assert(INManualWrite(dir,@"lowPower",@"arc"));INBatteryUpdate(p,-1.f);INBatteryUpdate(p,.9f);assert(inBatteryCycle.high);',1)
with tempfile.TemporaryDirectory() as tmp:
 root=Path(tmp);(root/'tests').mkdir();(root/'addon').mkdir()
 (root/'addon/ManualIntent.h').write_bytes((R/'addon/ManualIntent.h').read_bytes())
 (root/'addon/BatteryCycle.h').write_bytes((R/'addon/BatteryCycle.h').read_bytes())
 (root/'tests/test.py').write_text(script)
 for label,header,expected in [('a26',base,False),('a29',current,True)]:
  (root/'addon/BatteryManual.h').write_text(header)
  result=subprocess.run([sys.executable,str(root/'tests/test.py')],capture_output=True,text=True)
  print(label,'returncode',result.returncode,flush=True)
  print(result.stdout,flush=True)
  assert (result.returncode==0)==expected,result.stderr
print('PASS actual a26 fails / a29 passes unknown-sample manual protocol integration')
