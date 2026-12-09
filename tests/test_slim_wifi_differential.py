from pathlib import Path
import subprocess,tempfile
R=Path(__file__).resolve().parents[1]
code=r'''#include "WiFiState.h"
#include "PreSlimWiFiState.h"
#include <assert.h>
#include <stdio.h>
int main(void){
 INWiFiState a={0};OldINWiFiState b={0};unsigned rng=1;uint64_t tickets[8]={0};
 for(unsigned i=0;i<1000000;i++){
  rng=rng*1664525u+1013904223u;unsigned op=(rng>>16)%5,slot=(rng>>8)%8;
  int wifi=(int)(rng%5)-1,data=(int)((rng>>5)%5)-1,x=0,y=0;
  if(op==0){INWiFiStateEnable(&a,rng&1);OldINWiFiStateEnable(&b,rng&1);}
  if(op==1){tickets[slot]=INWiFiStateEvent(&a);assert(tickets[slot]==OldINWiFiStateEvent(&b));}
  if(op==2){x=INWiFiStateSettle(&a,tickets[slot],wifi,data);y=OldINWiFiStateSettle(&b,tickets[slot],wifi,data);}
  if(op==3){x=INWiFiStateReadback(&a,tickets[slot],wifi,data);y=OldINWiFiStateReadback(&b,tickets[slot],wifi,data);}
  if(op==4)assert(INWiFiStateValid(&a,tickets[slot])==OldINWiFiStateValid(&b,tickets[slot]));
  assert(x==y && a.enabled==b.enabled && a.pending==b.pending && a.generation==b.generation && a.phase==b.phase && a.wanted==b.wanted);
 }
 puts("PASS 1,000,000 exact production WiFi transitions differential vs pre-slim baseline, including stale tickets, invalid readings, toggles and readbacks");
}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'t.c';p.write_text(code)
 subprocess.run(['clang','-O2','-I'+str(R/'addon'),'-I'+str(R/'tests'),str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
