from pathlib import Path
import hashlib,json
R=Path(__file__).resolve().parents[1]
B=R/'tests/a34_a33_addon_manifest.json'
frozen=json.loads(B.read_text())
for n,h in frozen.items():
 if n=='UI.m':continue
 assert hashlib.sha256((R/'addon'/n).read_bytes()).hexdigest()==h,n
assert set(p.name for p in (R/'addon').iterdir() if p.is_file())==set(frozen)|{'SettingsLPMSync.h'}
s=(R/'addon/UI.m').read_text();b=(R/'tests/a34_a33_UI.txt').read_text()
b=b.replace('@"锁屏自动开启" : ruleRow == 1 ? @"通话自动开启"','@"系统锁屏自动开启模式" : ruleRow == 1 ? @"系统通话自动开启模式"')
insert='#import "SettingsLPMSync.h"\n'
pos=s.index(insert)
end=s.index('    // dyld\'s add-image callback',pos)
assert s[:pos]+ 'void INCustomCPUUIStart(void) {\n'+s[end:]==b
h=(R/'addon/SettingsLPMSync.h').read_text()
for bad in ['lowPowerModeEnabled','systemUptime','10.0','dlopen(','setPowerMode:fromSource:']:
 # comment explicitly mentions state API to reject it, no executable use.
 assert bad not in '\n'.join(x for x in h.splitlines() if not x.strip().startswith('//')),bad
assert 'INCustomCPUUpdate' in h and 'p[@"lpmAlways"]=@(on)' in h
assert not (R/'addon/LPMSync.h').exists()
print('PASS a34 all a33 addon bytes frozen except two titles and independent binding start; sole new SettingsLPMSync.h; no state/time attribution')
