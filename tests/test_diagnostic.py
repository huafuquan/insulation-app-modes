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
assert 'gAttempts>=60' in r and 'install timeout=' in r
assert '15*60' in d and '256*1024' in d
assert 'O_NOFOLLOW' in d and 'st.st_uid!=geteuid()' in d
assert 'jbroot_alloc' in d and '.jbroot/usr/lib/libroothide.dylib' in d
start=d.split('static void INDiagnosticStart',1)[1].split('static void INDiagnosticPrefs',1)[0]
assert 'InsulationPrefsPlistPath' not in re.sub(r'//[^\n]*','',start)
assert 'raw-fallback' not in start
ax=o.split('static void INLoadVisibilityCategory',1)[1].split('static const char *INType',1)[0]
for selector in ['accessibilitySceneIsForegroundVisible','accessibilitySceneBelongsToTheSystemApp','accessibilitySceneOwnerIsAUIApplication','accessibilityIsSceneOnMainScreen','accessibilityIsSceneOccluded']:
 assert selector in ax
assert ax.count('for (NSString *key in required)')==2
assert 'if (complete)' in ax
assert 'if (!incomplete)' in o and 'firstClass' in o
assert '*stop =' not in o
print('PASS diagnostic static boundaries, four atomic hook counters, bounded sampling, RootHide-independent log resolver, all AX selector checks')
