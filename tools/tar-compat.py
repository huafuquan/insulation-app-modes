"""Inspect RAW tar blocks: tarfile.getmembers hides PAX metadata headers."""
import gzip,lzma,hashlib,json,sys,io,tarfile
from pathlib import Path
def members(path):
 b=Path(path).read_bytes();assert b[:8]==b'!<arch>\n';off=8;out={}
 while off<len(b):
  h=b[off:off+60];assert len(h)==60 and h[58:]==b'`\n';n=int(h[48:58]);name=h[:16].decode().strip().rstrip('/');out[name]=b[off+60:off+60+n];off+=60+n+n%2
 assert len(out)==3 and out['debian-binary']==b'2.0\n';return out
def rawscan(blob):
 b=gzip.decompress(blob) if blob[:2]==b'\x1f\x8b' else lzma.decompress(blob);off=0;rows=[]
 while off+512<=len(b):
  h=b[off:off+512]
  if h==bytes(512):assert not any(b[off:]);break
  typ=h[156:157];name=h[:100].split(b'\0')[0].decode();prefix=h[345:500].split(b'\0')[0].decode()
  assert typ in [b'0',b'\0',b'5'],(name,'unsupported raw type',typ)
  assert h[257:263] in [b'ustar\0',b'ustar '],(name,'not USTAR')
  assert not name.startswith('/') and '..' not in name.split('/');assert not prefix.startswith('/')
  number=lambda x:int(x.strip(b'\0 ') or b'0',8)
  size=number(h[124:136]);assert number(h[108:116])==number(h[116:124])==0
  assert number(h[148:156])==sum(h[:148])+8*32+sum(h[156:]),name
  rows.append({'path':(prefix+'/' if prefix else '')+name,'type':typ.decode(),'size':size,'mtime':number(h[136:148])})
  off+=512+((size+511)//512)*512
 assert rows;return rows
def payload(path):
 d=members(path);name=next(n for n in d if n.startswith('data.tar'))
 with tarfile.open(fileobj=io.BytesIO(d[name]),mode='r:*') as t:return {m.name.lstrip('./'):hashlib.sha256(t.extractfile(m).read()).hexdigest() for m in t.getmembers() if m.isfile()}
def audit(path):return {n:rawscan(b) for n,b in members(path).items() if n!='debian-binary'}
if __name__=='__main__':
 result={str(p):audit(p) for p in sys.argv[1:]};print(json.dumps(result,indent=2))
