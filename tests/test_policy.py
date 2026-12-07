from itertools import product
modes=('off','lowPower','fullPower')
rank={'lowPower':0,'off':1,'fullPower':2}
def resolve(enabled,global_mode,visible,custom):
 if not enabled or not visible:return global_mode
 return max((custom.get(app,global_mode) for app in visible),key=rank.get)
n=0
for enabled,g,a,b in product((False,True),modes,(None,)+modes,(None,)+modes):
 custom={k:v for k,v in zip(('a','b'),(a,b)) if v is not None}
 r=resolve(enabled,g,['a','b'],custom)
 assert r in modes
 assert enabled or r==g
 if enabled:assert rank[r]==max(rank[a or g],rank[b or g])
 assert resolve(enabled,g,[],custom)==g
 assert resolve(False,g,['a'],custom)==g
 assert resolve(enabled,g,['background-unconfigured'],custom)==g
 n+=1
print(f'PASS {n} mode combinations; empty visible/disabled/unconfigured/global fallback checked')
