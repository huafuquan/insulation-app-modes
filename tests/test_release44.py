from pathlib import Path
import hashlib,json,re,runpy,plistlib
R=Path(__file__).resolve().parents[1]
base=json.loads((R/'tests/release44_a39_manifest.json').read_text())
footer='    [group setProperty:@"Insulation Helper 0.1.44" forKey:@"footerText"];\n'
# No deleted paths. No addon changes except one inert settings version footer.
for name,h in base.items():
 p=R/name
 assert p.is_file(),('deleted baseline path',name)
 if name.startswith('addon/'):
  b=p.read_bytes()
  if name=='addon/UI.m':
   assert b.decode().count(footer)==1
   b=b.decode().replace(footer,'').encode()
  assert hashlib.sha256(b).hexdigest()==h,('runtime drift',name)
assert {p.name for p in (R/'addon').iterdir()}=={Path(n).name for n in base if n.startswith('addon/')}
for p in (R/'addon').iterdir():
 s=p.read_text()
 for forbidden in ['重置电池','电池诊断','batteryReset','BatteryDiagnostics','resetBatteryStatistics','DISPATCH_SOURCE_TYPE_TIMER']:
  assert forbidden not in s,(p.name,forbidden)
assert 'Version: 0.1.44\n' in (R/'tools/package.py').read_text()
assert 'hua.insulationhelper_0.1.44_iphoneos-arm64e.deb' in (R/'tools/release38.py').read_text()
# Package generated tree is a strict whitelist; resources/reports/scripts cannot leak.
if (R/'stage').exists():
 expected={'DEBIAN/control','Library/MobileSubstrate/DynamicLibraries/InsulationHelper.dylib','Library/MobileSubstrate/DynamicLibraries/InsulationHelper.plist'}
 assert {str(p.relative_to(R/'stage')) for p in (R/'stage').rglob('*') if p.is_file()}==expected
 c=(R/'stage/DEBIAN/control').read_text();assert 'Version: 0.1.44\n' in c
 assert 'Package: hua.insulationhelper\n' in c and 'Architecture: iphoneos-arm64e\n' in c
 assert plistlib.loads((R/'stage/Library/MobileSubstrate/DynamicLibraries/InsulationHelper.plist').read_bytes())=={'Filter':{'Executables':['SpringBoard','Preferences','backboardd','profiled']}}
print('PASS release44: baseline deleted paths=0; addon exact except version footer; no diagnostics/reset/poll; version synchronized; strict stage whitelist when present')
