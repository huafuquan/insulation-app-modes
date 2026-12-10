from pathlib import Path
import tarfile,hashlib,json,subprocess,runpy,io
A=Path(__file__).resolve().parents[1];D=A/'delivery';D.mkdir(exist_ok=True)
for k in ['control','data']:
 root=A/'stage/DEBIAN' if k=='control' else A/'stage'
 with tarfile.open(D/(k+'.tar.gz'),'w:gz',format=tarfile.USTAR_FORMAT) as t:
  for p in sorted(root.rglob('*')):
   rel=p.relative_to(root)
   if k=='data' and rel.parts[0]=='DEBIAN':continue
   info=t.gettarinfo(str(p),'./'+str(rel));info.uid=info.gid=0;info.uname=info.gname='root';info.mtime=int(info.mtime);info.pax_headers={}
   assert info.isfile() or info.isdir()
   if p.is_file():
    with p.open('rb') as f:t.addfile(info,f)
   else:t.addfile(info)
(D/'debian-binary').write_bytes(b'2.0\n');out=bytearray(b'!<arch>\n')
for name in ['debian-binary','control.tar.gz','data.tar.gz']:
 b=(D/name).read_bytes();h=(name+'/').ljust(16)+'0'.ljust(12)+'0'.ljust(6)+'0'.ljust(6)+'100644'.ljust(8)+str(len(b)).ljust(10)+'`\n';out+=h.encode()+b+(b'\n' if len(b)%2 else b'')
deb=D/'hua.insulationhelper_0.1.43.5+appmode32_iphoneos-arm64e.deb';deb.write_bytes(out)
compat=runpy.run_path(str(A/'tools/tar-compat.py'));(D/'TAR-RAW-AUDIT.json').write_text(json.dumps(compat['audit'](deb),indent=2))
report={}
def run(*args):return subprocess.check_output(args,stderr=subprocess.STDOUT).decode()
binary=A/'stage/Library/MobileSubstrate/DynamicLibraries/InsulationHelper.dylib'
report['host']=run('uname','-a');report['compiler']=run('xcrun','clang','--version');report['signature']=run('codesign','--verify','--strict','--verbose=2',str(binary))+run('codesign','-dv','--verbose=4',str(binary));report['dependencies']=run('xcrun','otool','-L',str(binary));report['header']=run('xcrun','otool','-hv',str(binary));report['loadcommands']=run('xcrun','otool','-l',str(binary))
assert '/PrivateFrameworks/' not in report['dependencies'];assert 'Preferences.framework' not in report['dependencies']
report['sourceHashes']={str(p.relative_to(A)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted((A/'addon').iterdir()) if p.is_file()}
(D/'MAC-AUDIT.json').write_text(json.dumps(report,indent=2))
with tarfile.open(D/'insulation-appmode32-mac-source.tar.gz','w:gz',format=tarfile.USTAR_FORMAT) as t:
 for p in sorted(A.rglob('*')):
  rel=p.relative_to(A)
  if any(x in rel.parts for x in ['out','stage','delivery','.sdk','.git','__pycache__','companion-test-source']):continue
  if p.is_file():t.add(p,'source/'+str(rel),recursive=False)
(D/'SHA256SUMS').write_text(''.join(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name+'\n' for p in sorted(D.iterdir()) if p.suffix in ['.deb','.gz']))
print((D/'SHA256SUMS').read_text())
