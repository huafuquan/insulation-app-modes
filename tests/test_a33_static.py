from pathlib import Path
import hashlib,ast
R=Path(__file__).resolve().parents[1]
p=(R/'tools/package.py').read_text();u=(R/'addon/UI.m').read_text();e=(R/'addon/Entry.m').read_text();a=(R/'addon/LPMAutoLock.m').read_text()
assert "'Executables':['SpringBoard','Preferences','backboardd','profiled']" in p
assert "'Bundles':" not in p and 'ScreenCoreHelper' not in p
assert 'Version: 0.1.43.5+appmode33' in p
assert '@"解除省电模式帧率限制",@"解除省电模式锁屏限制",@"隐藏省电模式电池颜色"' in u
assert 'section == 1 ? 6 : 4' in u
assert u.count('@"lpmRefresh",@"lpmAutoLock",@"lpmColor"')==2
assert e.index('"profiled"')<e.index('NSBundle.mainBundle') and 'INLPMAutoLockStart(@"profiled");return;' in e
assert sum(x.read_text().count('__attribute__((constructor))') for x in (R/'addon').glob('*') if x.is_file())==1
for bad in ['INStoreRead','flock','writeToFile','setPowerMode','lowPowerModeEnabled','autoLockTime','setAutoLock']:
 assert bad not in a,bad
assert 'static BOOL INALIdle(id self,SEL cmd,id batterySaverMode)' in a
assert 'return INALIdleOriginal(self,cmd,batterySaverMode);' in a
assert 'if(atomic_load(&INALActive))return NO;' in a
assert '_dyld_register_func_for_add_image' in a
# Baseline identity is checked using the source manifest copied before edits.
import json
frozen=json.loads((R/'tests/a33_baseline_sha256.json').read_text())
changed={'addon/Entry.m','addon/UI.m','addon/LPMPolicy.h','tools/package.py','tools/build-macos.sh'}
for rel,h in frozen.items():
 if rel not in changed:assert hashlib.sha256((R/rel).read_bytes()).hexdigest()==h,rel
print('PASS a33 static: all baseline files except five declared edits frozen; single constructor/dylib/filter; UI placement/default-off; read-only backend; BOOL(id) forwarding; no global LPM falsification')
