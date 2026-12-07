#!/usr/bin/env python3
import os,re,stat
from pathlib import Path
p=Path('stage/DEBIAN/control'); s=p.read_text()
assert re.search(r'^Version: 0\.1\.43\.3$',s,re.M)
s=re.sub(r'^Version:.*$', 'Version: 0.1.43.3+appmode1',s,flags=re.M)
kib=(sum(x.stat().st_size for x in Path('stage').rglob('*') if x.is_file() and not x.is_symlink())+1023)//1024
s=re.sub(r'^Installed-Size:.*$',f'Installed-Size: {kib}',s,flags=re.M)
p.write_text(s)
assert Path('stage/usr/bin/ins').is_symlink() and os.readlink('stage/usr/bin/ins')=='insulationctl'
for name in ['postinst','prerm','postrm']:
 p=Path('stage/DEBIAN')/name
 if p.exists():assert p.stat().st_mode & stat.S_IXUSR,name
for bad in ['logs','verify.json','build.log','RUNTIME-PROTOCOL.md']:
 assert not list(Path('stage').rglob(bad)),bad+' must not enter deb'
print('PASS: version, original control/scripts, symlink, executable modes; diagnostics excluded')
