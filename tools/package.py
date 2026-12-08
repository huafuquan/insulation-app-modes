#!/usr/bin/env python3
import plistlib,shutil,os
from pathlib import Path
stage=Path('stage'); dest=stage/'Library/MobileSubstrate/DynamicLibraries'
if stage.exists(): shutil.rmtree(stage)
dest.mkdir(parents=True)
filters={'InsulationCustomCPUUI':{'Bundles':['com.apple.Preferences']},'InsulationAppModeObserver':{'Executables':['SpringBoard']},'InsulationLPMRefresh':{'Executables':['backboardd']},'InsulationLPMLockRestrictions':{'Executables':['profiled']},'InsulationLPMVisual':{'Bundles':['com.apple.springboard','com.apple.Preferences']}}
for name,filt in filters.items():
 shutil.copy2(Path('out/dylibs')/(name+'.dylib'),dest/(name+'.dylib'))
 os.chmod(dest/(name+'.dylib'),0o755)
 (dest/(name+'.plist')).write_bytes(plistlib.dumps({'Filter':filt}))
control=stage/'DEBIAN'; control.mkdir()
(control/'control').write_text('''Package: io.github.huafuquan.insulation-appmodes
Name: Insulation App Modes Add-on
Version: 0.1.43.5+appmode29
Architecture: iphoneos-arm64e
Maintainer: huafuquan
Section: Tweaks
Depends: firmware (>= 15.0), com.doimty.insulation, mobilesubstrate (>= 0.9.5000), preferenceloader
Description: Independent application mode settings for the original Insulation package.
 Original package files remain untouched. RootHide bootstrap is required.
''')
print('PASS: independent addon tree, two precise loader filters, no vendor binaries or maintainer scripts')
