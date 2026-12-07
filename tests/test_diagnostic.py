from pathlib import Path
import re
root=Path(__file__).resolve().parents[1]
r=(root/'addon/Runtime.mm').read_text()
o=(root/'addon/Observer.mm').read_text()
d=(root/'addon/Diagnostic.h').read_text()
hook=r.split('static id ReadPrefs',1)[1].split('static const char *gValidationReason',1)[0]
assert not any(x in hook for x in ['NSLog','INDiagnostic','os_log','write(','open('])
for counter in ['gHookCalls','gHookCaller','gHookPath','gHookReplacement']:
 assert '__atomic_fetch_add(&'+counter in hook
 assert '__atomic_load_n(&'+counter in r
assert 'gDiagnosticTicks % 10' in r and 'gDiagnosticTicks % 30' in r
assert 'gAttempts>=60' not in r
assert 'gInstalled || gRejected' in r
assert 'dispatch_get_main_queue()' not in r
assert 'gRuntimeQueue' in r
state=(root/'addon/DiagnosticState.h').read_text()
assert 'tokens.count>=64' in state
assert 'unknown (missing/stale)' in state
assert 'notify_post OK means sent, NOT executed' in state
assert 'open(' not in d and 'jbroot_alloc' not in d
ax=o.split('static void INLoadVisibilityCategory',1)[1].split('static const char *INType',1)[0]
for selector in ['accessibilitySceneIsForegroundVisible','accessibilitySceneBelongsToTheSystemApp','accessibilitySceneOwnerIsAUIApplication','accessibilityIsSceneOnMainScreen','accessibilityIsSceneOccluded']:
 assert selector in ax
assert ax.count('for (NSString *key in required)')==2
assert 'if (complete)' in ax
assert 'if (!incomplete)' in o and 'firstClass' in o
assert '*stop =' not in o
print('PASS diagnostic static boundaries, four atomic hook counters, bounded sampling, RootHide-independent log resolver, all AX selector checks')
