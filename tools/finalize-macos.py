from pathlib import Path
import subprocess,tarfile,hashlib,json,os
A=Path(__file__).resolve().parents[1];H=Path(os.environ.get('HELPER_SOURCE','/Users/builder/ScreenCoreHelper-builds/drawer79'));D=A/'delivery';D.mkdir(exist_ok=True)
def run(c):return subprocess.check_output(c,stderr=subprocess.STDOUT).decode()
# Native ar tar package generation on actual Darwin, no Linux substitute.
for k in ['control','data']:
 with tarfile.open(D/(k+'.tar.gz'),'w:gz',format=tarfile.USTAR_FORMAT) as t:
  root=A/'stage/DEBIAN' if k=='control' else A/'stage'
  for p in sorted(root.rglob('*')):
   rel=p.relative_to(root)
   if k=='data' and rel.parts[0]=='DEBIAN':continue
   info=t.gettarinfo(str(p),'./'+str(rel));info.uid=info.gid=0;info.uname=info.gname='root'
   info.mtime=int(info.mtime);info.pax_headers={}
   assert info.isfile() or info.isdir(), 'unsupported payload member'
   if p.is_file():
    with p.open('rb') as f:t.addfile(info,f)
   else:t.addfile(info)
(D/'debian-binary').write_text('2.0\n')
deb='hua.insulationhelper_0.1.43.5+appmode31_iphoneos-arm64e.deb'
os.chdir(D)
# Write canonical Debian ar, avoiding Apple ar's symbol table/ranlib member.
out=bytearray(b'!<arch>\n')
for name in ['debian-binary','control.tar.gz','data.tar.gz']:
 blob=(D/name).read_bytes();header=(name+'/').ljust(16)+'0'.ljust(12)+'0'.ljust(6)+'0'.ljust(6)+'100644'.ljust(8)+str(len(blob)).ljust(10)+'`\n';out+=header.encode()+blob+(b'\n' if len(blob)%2 else b'')
(D/deb).write_bytes(out)
# Mandatory raw-block validation before a package can be delivered.
import runpy
compat=runpy.run_path(str(A/'tools/tar-compat.py'))
raw_report=compat['audit'](D/deb)
(D/'TAR-RAW-AUDIT.json').write_text(json.dumps(raw_report,indent=2))
import shutil
helper_deb=next((H/'packages').glob('*.deb'))
compat['audit'](helper_deb)
shutil.copy2(helper_deb,D)
# Avoid linked companion or extra build paths in complete project archive.
for root,name in [(A,'insulation-appmode31-mac-source.tar.gz'),(H,'screencorehelper-drawer79-mac-source.tar.gz')]:
 with tarfile.open(D/name,'w:gz') as t:
  for p in sorted(root.rglob('*')):
   rel=p.relative_to(root)
   if any(x in rel.parts for x in ['out','stage','delivery','delivery-old-pax','packages','.theos','.git','__pycache__','companion-test-source']) or rel.name in ['MAC_EXIT','mac-console.log']:continue
   if p.is_file():t.add(p,'source/'+str(rel),recursive=False)
report={'host':run(['uname','-a']),'xcode':run(['xcodebuild','-version']),'artifacts':{},'signatures':{}}
import io
payload=D/'helper-final-payload';payload.mkdir(exist_ok=True)
raw=next((H/'packages').glob('*.deb')).read_bytes();off=8
while off<len(raw):
 h=raw[off:off+60];n=int(h[48:58]);name=h[:16].decode().strip().rstrip('/');blob=raw[off+60:off+60+n];off+=60+n+n%2
 if name.startswith('data.tar'):
  with tarfile.open(fileobj=io.BytesIO(blob),mode='r:*') as t:t.extractall(payload)
for p in [*list((A/'stage').rglob('*.dylib')),payload/'Library/MobileSubstrate/DynamicLibraries/ScreenCoreHelperUnified.dylib',payload/'Library/PreferenceBundles/ScreenCoreHelperPrefs.bundle/ScreenCoreHelperPrefs',payload/'Library/PreferenceBundles/ScreenCoreHelperPrefs.bundle',payload/'usr/libexec/SCHCellular']:
 report['signatures'][str(p)]=run(['codesign','--verify','--strict','--verbose=2',str(p)])+'\n'+run(['codesign','-dv','--verbose=4',str(p)])
for p in D.iterdir():
 if p.suffix in ['.deb','.gz']:report['artifacts'][p.name]={'size':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()}
(D/'MAC-AUDIT.json').write_text(json.dumps(report,indent=2))
(D/'SHA256SUMS').write_text(''.join(v['sha256']+'  '+k+'\n' for k,v in report['artifacts'].items()))
shutil.copy2(A/'mac-console.log',D/'appmode31-mac-build.log');shutil.copy2(H.parent/'drawer79-mac.log',D/'drawer79-mac-build.log')
print(json.dumps(report['artifacts'],indent=2))
