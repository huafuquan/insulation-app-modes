from pathlib import Path
import tarfile,hashlib,json,subprocess,runpy
A=Path(__file__).resolve().parents[1];D=A/'delivery';D.mkdir(exist_ok=True)
def files():
 return [p for p in sorted(A.rglob('*')) if p.is_file() and not any(s in p.relative_to(A).parts for s in ('out','stage','delivery','.sdk','.git','__pycache__','companion-test-source'))]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
manifest={str(p.relative_to(A)):sha(p) for p in files()}
(D/'SOURCE-MANIFEST.json').write_text(json.dumps(manifest,indent=2))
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
deb=D/'hua.insulationhelper_0.1.43.6+startup5_iphoneos-arm64e.deb';deb.write_bytes(out)
compat=runpy.run_path(str(A/'tools/tar-compat.py'));(D/'TAR-RAW-AUDIT.json').write_text(json.dumps(compat['audit'](deb),indent=2))
def run(*args):return subprocess.check_output(args,stderr=subprocess.STDOUT).decode()
binary=A/'stage/Library/MobileSubstrate/DynamicLibraries/InsulationHelper.dylib'
helper=A/'stage/usr/libexec/insulation-startup-save'
helperAudit={'signature':run('codesign','--verify','--strict','--verbose=2',str(helper))+run('codesign','-dv','--verbose=4',str(helper)), 'header':run('xcrun','otool','-hv',str(helper)), 'dependencies':run('xcrun','otool','-L',str(helper)), 'sha256':sha(helper), 'mode':oct(helper.stat().st_mode & 0o7777)}
assert helperAudit['mode']=='0o4755'
(D/'HELPER-AUDIT.json').write_text(json.dumps(helperAudit,indent=2))
report={'host':run('uname','-a'),'compiler':run('xcrun','clang','--version'),'signature':run('codesign','--verify','--strict','--verbose=2',str(binary))+run('codesign','-dv','--verbose=4',str(binary)),'dependencies':run('xcrun','otool','-L',str(binary)),'header':run('xcrun','otool','-hv',str(binary)),'loadcommands':run('xcrun','otool','-l',str(binary)),'sourceHashes':manifest,'binarySHA256':sha(binary)}
assert '/PrivateFrameworks/' not in report['dependencies'];assert 'Preferences.framework' not in report['dependencies']
(D/'MAC-AUDIT.json').write_text(json.dumps(report,indent=2))
with tarfile.open(D/'insulation-0.1.43.6+startup5-mac-source.tar.gz','w:gz',format=tarfile.USTAR_FORMAT) as t:
 for p in files():t.add(p,'source/'+str(p.relative_to(A)),recursive=False)
(D/'SHA256SUMS').write_text(''.join(sha(p)+'  '+p.name+'\n' for p in sorted(D.iterdir()) if p.is_file() and p.name!='SHA256SUMS'))
print((D/'SHA256SUMS').read_text())
