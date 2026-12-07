#!/usr/bin/env python3
import json,struct,hashlib,subprocess,os,stat
from pathlib import Path
from add_load import slices
ROOT=Path('stage'); ORIG=Path('pristine')
def inspect(path):
 data=path.read_bytes(); result=[]
 for off,size,cpu,sub,align in slices(data):
  b=data[off:off+size]; endian='<' if b[:4]==b'\xcf\xfa\xed\xfe' else '>'
  h=struct.unpack_from(endian+'8I',b); pos=32; deps=[]
  for _ in range(h[4]):
   cmd,n=struct.unpack_from(endian+'II',b,pos)
   if cmd in (12,0x80000018,0x8000001f,32,0x80000023):
    start=struct.unpack_from(endian+'I',b,pos+8)[0]
    deps.append((cmd,b[pos+start:pos+n].split(b'\0')[0].decode()))
   pos+=n
  result.append({'cpu':h[1],'subtype':h[2],'dependencies':deps})
 return result
pairs={'Library/PreferenceBundles/InsulationPrefs.bundle/InsulationPrefs':'@loader_path/InsulationCustomCPUUI.dylib','Library/MobileSubstrate/DynamicLibraries/insulation.dylib':'@loader_path/InsulationAppModeRuntime.dylib'}
report={}
for rel,added in pairs.items():
 before=inspect(ORIG/rel); after=inspect(ROOT/rel)
 assert [(r['cpu'],r['subtype']) for r in before]==[(r['cpu'],r['subtype']) for r in after],rel+' original architecture changed'
 for a,b in zip(before,after):
  assert set(a['dependencies'])|{(12,added)}==set(b['dependencies']),rel+' unexpected dependency change'
 report[rel]={'before':before,'after':after}
for rel in ['Library/PreferenceBundles/InsulationPrefs.bundle/InsulationCustomCPUUI.dylib','Library/MobileSubstrate/DynamicLibraries/InsulationAppModeRuntime.dylib','Library/MobileSubstrate/DynamicLibraries/InsulationAppModeObserver.dylib']:
 info=inspect(ROOT/rel)
 assert len(info)==2 and {r['subtype']&0xffffff for r in info}=={0,2} and all(r['cpu']==0x100000c for r in info),rel+' not true arm64+arm64e'
 if rel.endswith('InsulationAppModeRuntime.dylib'):
  assert all('Preferences.framework' not in d and 'UIKit.framework' not in d for r in info for _,d in r['dependencies']), 'Runtime must not load UI frameworks'
 report[rel]=info
subprocess.run(['python3','tests/test_runtime.py'],check=True)
# Original files other than the two intentionally patched binaries must remain byte-identical.
for old in ORIG.rglob('*'):
 rel=old.relative_to(ORIG); new=ROOT/rel
 if old.is_symlink():assert new.is_symlink() and os.readlink(old)==os.readlink(new),str(rel)
 elif old.is_file():
  assert new.is_file() and stat.S_IMODE(old.stat().st_mode)==stat.S_IMODE(new.stat().st_mode),str(rel)
  if str(rel) not in pairs: assert old.read_bytes()==new.read_bytes(),str(rel)
assert (ROOT/'usr/bin/ins').is_symlink() and os.readlink(ROOT/'usr/bin/ins')=='insulationctl'
Path('out/logs/verify.json').write_text(json.dumps(report,indent=2))
with Path('out/logs/macho.txt').open('w') as log:
 for rel in report:
  for cmd in [['xcrun','lipo','-info'],['xcrun','otool','-L'],['codesign','--verify','--strict','--verbose=2']]:
   subprocess.run(cmd+[str(ROOT/rel)],stdout=log,stderr=log,check=True)
print('PASS: original architecture/dependencies, untouched files, modes, symlinks and true addon fat binaries')
