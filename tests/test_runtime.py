import struct,sys,hashlib,json,re
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'tools'))
from add_load import slices
root=Path(__file__).resolve().parents[1]
manifest=(root/'addon/RuntimeManifest.h').read_text()
rows=[]
for line in manifest.splitlines():
 if not re.match(r'\s*\{[02],',line):continue
 vals=[int(x,0) for x in re.findall(r'0x[0-9a-f]+|\b[02]\b',line)]
 rows.append(vals)
assert len(rows)==2
for rel in ['pristine/Library/MobileSubstrate/DynamicLibraries/insulation.dylib']:
 b=(root/rel).read_bytes()
 for off,size,cpu,sub,align in slices(b):
  s=b[off:off+size]; sub=struct.unpack_from('<I',s,8)[0]&0xffffff
  row=next(r for r in rows if r[0]==sub)
  uuid=bytes(row[1:17]); textaddr,textsize=row[17:19]; digest=bytes(row[19:51])
  pos=32; found=None; text=None
  for _ in range(struct.unpack_from('<I',s,16)[0]):
   cmd,cs=struct.unpack_from('<II',s,pos)
   if cmd==0x1b:found=s[pos+8:pos+24]
   if cmd==0x19:
    for j in range(struct.unpack_from('<I',s,pos+64)[0]):
     q=pos+72+j*80
     if s[q:q+16].split(b'\0')[0]==b'__text':
      addr,length,offset=struct.unpack_from('<QQI',s,q+32);text=(addr,length,offset)
   pos+=cs
  assert found==uuid and text[:2]==(textaddr,textsize)
  assert hashlib.sha256(s[text[2]:text[2]+textsize]).digest()==digest
  e=sub==2;call,stub,ret=(0x4174,0x9900,0x4178) if e else (0x4124,0x9140,0x4128)
  assert struct.unpack_from('<I',s,call)[0]==0x94000000|(((stub-call)//4)&0x3ffffff)
  words=struct.unpack_from('<6I' if e else '<5I',s,stub)
  expected=(0xf0000021,0xf9402821,0xf0000011,0x9101e231,0xf9400230,0xd71f0a11) if e else (0xf0000021,0xf9402821,0xf0000010,0xf9403e10,0xd61f0200)
  assert words==expected
  print('PASS original UUID/text/selector-stub/return',rel,'subtype',sub,hex(ret))

# Notification retry and recovery invariants are intentionally source-checked.
runtime=(root/'addon/Runtime.mm').read_text()
apply=runtime.split('static void ApplyIfChanged(void) {',1)[1].split('static void ConfigChanged(void)',1)[0]
assert 'if (gApplied && mode==gLast) return;' in apply
assert apply.index('notify_post(') < apply.index('if (status==NOTIFY_STATUS_OK) { gLast=mode; gApplied=true; }')
assert 'gLast=mode;' not in apply.split('notify_post(',1)[0]
assert 'com.doimty.insulation-executePuppetEvent' in apply
print('PASS notification failure retries; successful apply deduplicated; recovery reapplies')
