from PIL import Image
from pathlib import Path
import json,hashlib
root=Path('/var/minis/attachments/uploads')
results={}
for filename in ['photo_152C1199.png','photo_7A194E76.png','photo_624CA095.png']:
 p=root/filename
 im=Image.open(p).convert('RGB'); results[filename]={'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'size':im.size,'samples':{str((x,y)):im.getpixel((x,y)) for x,y in [(150,800),(150,1400),(150,1800),(650,1500),(650,1900)]}}
im=Image.open(root/'photo_152C1199.png').convert('RGB')
for name,box in [('cpu',(180,1090,1040,1165)),('entry',(300,1655,1000,1740))]:
 pts=set()
 for y in range(box[1],box[3]):
  for x in range(box[0],box[2]):
   r,g,b=im.getpixel((x,y))
   if (max(r,g,b)-min(r,g,b)<25 and max(r,g,b)<180) or (r>180 and 65<g<210 and b<100): pts.add((x,y))
 groups=[]
 while pts:
  p=pts.pop();todo=[p];group=[p]
  while todo:
   x,y=todo.pop()
   for q in [(x-1,y),(x+1,y),(x,y-1),(x,y+1)]:
    if q in pts: pts.remove(q);todo.append(q);group.append(q)
  if len(group)>80:
   xs,ys=zip(*group);groups.append({'pixels':len(group),'bbox':[min(xs),min(ys),max(xs)+1,max(ys)+1],'size':[max(xs)-min(xs)+1,max(ys)-min(ys)+1]})
 results[name]=sorted(groups,key=lambda g:g['bbox'][0])
print(json.dumps(results,indent=2))
