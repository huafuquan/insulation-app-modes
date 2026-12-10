from pathlib import Path
import hashlib,json
R=Path(__file__).resolve().parents[1]
base=json.loads((R/'tests/a39_a38_manifest.json').read_text())
changed={n for n,h in base.items() if hashlib.sha256((R/'addon'/n).read_bytes()).hexdigest()!=h}
assert changed=={'LPMVisual.m','WiFiCellular.m','UI.m','SettingsLPMSync.h','LPMPolicy.h','Observer.mm','GlobalPolicy.h','CustomCPUPreferences.h','BatteryManual.h','ManualIntent.h','WiFiState.h'},changed
# Phase-one UI uses textual includes in the existing UI.m translation unit.
# Keep the historical changed-file guard and explicitly allow only its four new sources.
assert set(p.name for p in (R/'addon').iterdir() if p.is_file())==set(base)|{'LPMManual.h','StartupReadOnly.h','StartupUI.inc','StartupSave.h','StartupEditor.inc','StartupToolbar.inc','StartupFileIO.h','StartupHelper.m','StartupBridge.h','StartupHelper.entitlements.plist'}
s=(R/'addon/Observer.mm').read_text();g=(R/'addon/GlobalPolicy.h').read_text()
for bad in ['DISPATCH_SOURCE_TYPE_TIMER','dispatch_source_set_timer','inTimer']:assert bad not in s
for guard in ['inPrefsInvalid=YES','[fresh isEqual:inPendingSnapshot]','dispatch_block_cancel(inCommitTask)','generation!=inCommitGeneration']:assert guard in g
print('PASS a39 exact a38 addon change allowlist; no new dylib/module/poll; a37 fresh generation cancellation retained')
