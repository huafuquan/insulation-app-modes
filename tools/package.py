#!/usr/bin/env python3
import plistlib,shutil,os
from pathlib import Path
stage=Path('stage'); dest=stage/'Library/MobileSubstrate/DynamicLibraries'
if stage.exists(): shutil.rmtree(stage)
dest.mkdir(parents=True)
filters={'InsulationHelper':{'Executables':['SpringBoard','Preferences','backboardd','profiled']}}
for name,filt in filters.items():
 shutil.copy2(Path('out/dylibs')/(name+'.dylib'),dest/(name+'.dylib'))
 os.chmod(dest/(name+'.dylib'),0o755)
 (dest/(name+'.plist')).write_bytes(plistlib.dumps({'Filter':filt}))
control=stage/'DEBIAN'; control.mkdir()
(control/'control').write_text('''Package: hua.insulationhelper
Name: Insulation Helper
Version: 0.1.43.6+startup3
Architecture: iphoneos-arm64e
Maintainer: hua
Author: hua
Replaces: io.github.huafuquan.insulation-appmodes
Conflicts: io.github.huafuquan.insulation-appmodes
Provides: io.github.huafuquan.insulation-appmodes
Section: Tweaks
Depends: firmware (>= 15.0), com.doimty.insulation, mobilesubstrate (>= 0.9.5000), preferenceloader
Description: Independent application mode settings for the original Insulation package.
 Original package files remain untouched. RootHide bootstrap is required.
''')
helper=stage/'usr/libexec/insulation-startup-save'
helper.parent.mkdir(parents=True,exist_ok=True)
shutil.copy2('out/insulation-startup-save',helper)
os.chmod(helper,0o4755)
with (control/'control').open('a') as f:
 f.write('Installed-Size: '+str(sum((p.stat().st_size+1023)//1024 for p in stage.rglob('*') if p.is_file() and 'DEBIAN' not in p.relative_to(stage).parts))+'\n')
print('PASS: independent addon tree, full payload size including restricted helper')
