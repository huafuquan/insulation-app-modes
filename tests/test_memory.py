from pathlib import Path
import plistlib
R=Path(__file__).resolve().parents[1]
s=(R/'addon/MemoryRuntime.m').read_text();u=(R/'addon/MemoryUI.inc').read_text();w=(R/'addon/memory/Worker.m').read_text()
assert 'if(mbusy)return;Sample();' in s
assert 'NSUInteger fresh=mask&~thresholdLatched;thresholdLatched=mask;Admit(fresh,NO);' in s
assert 'BOOL needed=subscribers||thresholds;' in s
assert 'if(mbusy){__atomic_add_fetch(&generation' in s
assert 'ticket!=__atomic_load_n' in s and 'ticket!=lockGeneration' in s
assert 'lastEnd=Now()' in s and 'INMemoryCanAdmit((unsigned)mask,mbusy,manual,lastEnd,Now(),cooldown)' in s
assert 'for(NSUInteger i=0;i<3;i++)' in s
assert 'S_ISUID' in s and 'sb.st_uid!=0' in s and 'sb.st_mode&0022' in s
assert 'char *env[]={"PATH=/usr/bin:/bin",NULL}' in s
assert 'lastWorkerResult' in s and 'sbPhysBytes' in s and 'task.phys_footprint' in s
assert 'UIApplicationDidEnterBackgroundNotification' in u and 'self.requestedHere=NO' in u
assert 'row==0?@"memoryNotify":@"memoryCooldownEnabled"' in u
assert 'toggle.on=prefs[key]?[prefs[key] boolValue]:YES' in u
assert 'argc!=2' in w and 'getuid()!=0 && getuid()!=501' in w
for forbidden in ['system(', 'execv(', 'popen(', 'argv[2]']:assert forbidden not in w
ent=plistlib.loads((R/'addon/memory/Executable.entitlements').read_bytes())
assert set(ent)=={'platform-application','com.apple.private.security.no-sandbox'}
if (R/'stage').exists():
 worker=R/'stage/usr/libexec/insulation-memory-worker'
 assert worker.is_file() and worker.stat().st_mode&0o7777==0o4755
print('PASS memory integration source contracts: bounded worker, fixed IPC, lifecycle sampling, edge latch, cancellation and serial cooldown. Not device execution proof.')
