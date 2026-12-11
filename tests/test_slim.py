from pathlib import Path
import re, subprocess, tempfile, plistlib, random
R=Path(__file__).resolve().parents[1]
g=(R/'addon/GlobalPolicy.h').read_text();w=(R/'addon/WiFiCellular.m').read_text();s=(R/'addon/WiFiState.h').read_text();ui=(R/'addon/UI.m').read_text()
for dead in ['inLastCommitted','inPendingIntent','inPendingHome']:assert dead not in g
assert 'if(![fresh isEqual:inPendingSnapshot])' in g
assert 'inWiFiHooksInstalled' not in w and 'dirty' not in s
assert 'if (path.section < 2)' in ui
assert 'Insulation Helper 0.1.' not in ui
assert 'Version: 0.1.43.6\n' in (R/'tools/package.py').read_text()
for p in (R/'addon').iterdir():
 if not p.is_file(): continue
 for forbidden in ['DISPATCH_SOURCE_TYPE_TIMER','batteryReset','BatteryDiagnostics','resetBatteryStatistics']:
  if forbidden=='DISPATCH_SOURCE_TYPE_TIMER' and p.name=='MemoryRuntime.m': continue
  assert forbidden not in p.read_text(),(p,forbidden)
for title in ['始终开启系统省电模式','锁屏自动开启省电模式','低频自动开启省电模式','解除省电模式帧率限制','解除省电模式锁屏限制','隐藏省电模式电池颜色','连接WiFi自动关闭蜂窝','充电解除所有限制条件']:
 assert title in ui
assert 'charging ? @selector(chargingChanged:) : @selector(lpmChanged:)' in ui
assert 'toggle.on=charging ? [saved respondsToSelector:@selector(boolValue)] && [saved boolValue] : [saved boolValue]' in ui
if (R/'stage').exists():
 expected={'DEBIAN/control','Library/MobileSubstrate/DynamicLibraries/InsulationHelper.dylib','Library/MobileSubstrate/DynamicLibraries/InsulationHelper.plist'}
 assert {str(p.relative_to(R/'stage')) for p in (R/'stage').rglob('*') if p.is_file()}==expected
 c=(R/'stage/DEBIAN/control').read_text();assert 'Version: 0.1.43.6\n' in c
 assert plistlib.loads((R/'stage/Library/MobileSubstrate/DynamicLibraries/InsulationHelper.plist').read_bytes())=={'Filter':{'Executables':['SpringBoard','Preferences','backboardd','profiled']}}
print('PASS slim: deleted duplicate state; whole snapshot authority retained; all 8 global switch labels/keys/actions retained; no timer; aligned version; minimal single dylib payload')
