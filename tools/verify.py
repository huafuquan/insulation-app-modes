#!/usr/bin/env python3
import json,struct,subprocess,plistlib
from pathlib import Path
from add_load import slices
ROOT=Path('stage/Library/MobileSubstrate/DynamicLibraries')
filters={'InsulationCustomCPUUI':{'Bundles':['com.apple.Preferences']},'InsulationAppModeRuntime':{'Executables':['thermalmonitord']},'InsulationAppModeObserver':{'Executables':['SpringBoard']}}
report={}
for name,filt in filters.items():
 p=ROOT/(name+'.dylib'); data=p.read_bytes(); info=[]
 for off,size,*_ in slices(data):
  b=data[off:off+size]; h=struct.unpack_from('<8I',b); pos=32; deps=[]
  for _ in range(h[4]):
   cmd,n=struct.unpack_from('<II',b,pos)
   if cmd in (12,0x80000018,0x8000001f,32,0x80000023):
    start=struct.unpack_from('<I',b,pos+8)[0]; deps.append(b[pos+start:pos+n].split(b'\0')[0].decode())
   pos+=n
  info.append({'cpu':h[1],'subtype':h[2],'dependencies':deps})
 assert len(info)==2 and {r['subtype']&0xffffff for r in info}=={0,2}
 assert all(r['cpu']==0x100000c for r in info)
 if name.endswith('Runtime'): assert all('UIKit.framework' not in d and 'Preferences.framework' not in d for r in info for d in r['dependencies'])
 assert plistlib.loads((ROOT/(name+'.plist')).read_bytes())=={'Filter':filt}
 assert not (Path('pristine')/p.relative_to('stage')).exists(), 'original path collision'
 report[name]=info
 with Path('out/logs/macho.txt').open('a') as log:
  for cmd in [['xcrun','lipo','-info'],['xcrun','otool','-L'],['codesign','--verify','--strict','--verbose=2']]: subprocess.run(cmd+[str(p)],stdout=log,stderr=log,check=True)
assert len(list(ROOT.iterdir()))==6
subprocess.run(['python3','tests/test_runtime.py'],check=True)
Path('out/logs/verify.json').write_text(json.dumps(report,indent=2))
print('PASS: standalone addon, no original path collision, precise filters, genuine arm64+arm64e, signed binaries')
