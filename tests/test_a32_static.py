from pathlib import Path
import re
R=Path(__file__).resolve().parents[1]
u=(R/'addon/UI.m').read_text();v=(R/'addon/LPMVisual.m').read_text();f=(R/'addon/LPMRefresh.m').read_text();e=(R/'addon/Entry.m').read_text();p=(R/'tools/package.py').read_text()
assert 'return 3; }' in u and 'section == 0 ? 1 : section == 1 ? 5 : 4' in u
names=['充电解除所有限制条件','始终开启系统省电模式','锁屏自动开启省电模式','低频自动开启省电模式','解除省电模式帧率限制','隐藏省电模式电池颜色']
for n in names:assert n in u
assert u.index(names[1])<u.index(names[2])<u.index(names[3])<u.index(names[4])<u.index(names[5])
for bad in ['lpmAutoLock','MCBatterySaverMode','profiled','updateAutoLockSpecifier','updateIdleTimerSettingsForBatterySaverMode:']:assert bad not in u+v+f+e
assert 'isLowPowerModeEnabled' not in v and 'setSaverModeActive:' in v
assert 'chargingState' in v and '_updateFillColor' in v and 'batteryInputs' in v
assert 'backboardd' in p and p.count('InsulationHelper\'')==1
assert 'com.hua.screencorehelper (' not in p and 'com.doimty.insulation (' not in p
assert e.count('__attribute__((constructor))')==1
for file in (R/'addon').iterdir():
 if file.suffix in ['.m','.mm'] and file.name!='Entry.m':assert '__attribute__((constructor))' not in file.read_text()
assert e.index('backboardd')<e.index('NSBundle.mainBundle')
for gate in ['iPhone15,3','20C65','0xe0,0xe4,0x7b,0x5d','0x27a290','v24@0:8@16','B16@0:8','pthread_setspecific','scope.previous','self==LPMProcessInfo']:assert gate in f
assert 'hua.insulationhelper.plist' in f and 'customcpu.plist' not in f
assert (R/'addon/UnifiedStore.h').read_bytes()==Path('/Users/builder/Insulation-builds/appmode31/addon/UnifiedStore.h').read_bytes() if Path('/Users/builder/Insulation-builds/appmode31').exists() else True
print('PASS exact 3 sections/1+5+4 rows, requested labels/order; one constructor, backboardd-first routing; no lockscreen-time hooks; single configuration; scoped frame ABI/model/build/UUID/TLS gates; no paired version dependency')
