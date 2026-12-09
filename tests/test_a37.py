from pathlib import Path
import hashlib,json
R=Path(__file__).resolve().parents[1];A=R/'addon'
base=json.loads((R/'tests/a37_a36_manifest.json').read_text())
changed={n for n,h in base.items() if hashlib.sha256((A/n).read_bytes()).hexdigest()!=h}
assert changed=={'Observer.mm','GlobalPolicy.h','UI.m','Entry.m'},changed
assert {p.name for p in A.iterdir() if p.is_file()}==set(base)|{'SceneEvents.h','ScreenCoreEvents.h','WiFiCellular.m','WiFiState.h'}
s=(A/'Observer.mm').read_text();g=(A/'GlobalPolicy.h').read_text();e=(A/'SceneEvents.h').read_text()
for word in ['DISPATCH_SOURCE_TYPE_TIMER','dispatch_source_set_timer','inTimer']:
 assert word not in s
assert 'inPrefsInvalid' in s and '[INStoreRead' in s
assert 'inPrefsInvalid=YES' in g
assert '[fresh isEqual:inPendingSnapshot]' in g
assert 'dispatch_block_cancel(inCommitTask)' in g and 'generation!=inCommitGeneration' in g
assert 'if ([fresh[@"thermalPowerMode"] isEqual:target]) return YES;' in g
assert 'if (!incomplete && custom && seen.count)' in s
assert 'INRank(effective)>INRank(winner)' in s
assert '_refreshAgain' in s
for selector in ['updateSettings:withTransitionContext:completion:','activateWithTransitionContext:completion:','deactivateWithTransitionContext:','invalidate']:
 assert selector in e
assert 'MSHookMessageEx' in e and 'method_copyArgumentType' in e
print('PASS a37 frozen feature hashes; no recurring observer poll; event ABI gates, cancel/fresh guards, immutable configuration source; static only')
