from pathlib import Path
import json,hashlib
R=Path(__file__).resolve().parents[1];A=R/'addon'
base=json.loads((R/'tests/a36_a35_addon_manifest.json').read_text())
allowed={'UnifiedStore.h','CustomCPUPreferences.h','ManualIntent.h','GlobalPolicy.h','BatteryManual.h','LPMPolicy.h','Observer.mm','LPMAutoLock.m','BatteryChartColor.m','LPMVisual.m','UI.m'}
changed={n for n,h in base.items() if hashlib.sha256((A/n).read_bytes()).hexdigest()!=h}
assert changed==allowed,(changed,allowed)
assert {p.name for p in A.iterdir() if p.is_file()}==set(base)
# Unmodified native selector / colors / FPS / manual CC / Settings binding / thresholds.
for n in {'Entry.m','LPMRefresh.m','SettingsLPMSync.h','BatteryCycle.h','ManualCC.h'}:
 assert n not in changed,n
obs=(A/'Observer.mm').read_text();g=(A/'GlobalPolicy.h').read_text()
assert '2*NSEC_PER_SEC),2*NSEC_PER_SEC,100*NSEC_PER_MSEC' in obs
assert 'if(inCallNeeded)[inCallState refresh]' in obs
assert 'call.hasConnected && !call.hasEnded' in obs
assert '[self refresh];' in obs and 'setDelegate:self queue:_queue' in obs
assert 'if(!needsScenes){INPublish(INCode(rule));return;}' in obs
assert 'if (!incomplete && custom && seen.count)' in obs
assert 'inLastCommitted' in g and 'thermalOverridesSuspended' in g
assert 'sameIntent' in g and 'INQueueEvaluation();return;' in g
assert '350*NSEC_PER_MSEC' in g
assert 'INManualSnapshot(prefs)' in (A/'BatteryManual.h').read_text()
assert 'INLPMEvaluateSnapshot(inPrefs ?: @{})' in obs
print('PASS a36 exact addon allowlist, unchanged Entry/FPS/Settings/ManualCC/battery thresholds; 2s fallback/delegate/unknown/held-call/scene priority/delayed fresh intent guards retained')
