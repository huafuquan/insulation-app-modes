#include "AdmissionPolicy.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
 for(unsigned mask=0;mask<8;mask++)for(unsigned busy=0;busy<2;busy++)for(unsigned manual=0;manual<2;manual++) {
  bool actual=INMemoryCanAdmit(mask,busy,manual,100,101,60);
  assert(actual==(mask!=0&&!busy&&manual));
 }
 double lastEnd=100;
 assert(INMemoryCanAdmit(1,false,true,lastEnd,101,60));
 lastEnd=102; // manual completion refreshes automatic cooldown
 assert(!INMemoryCanAdmit(2,false,false,lastEnd,103,60));
 assert(INMemoryCanAdmit(2,false,true,lastEnd,103,60));
 assert(!INMemoryCanAdmit(2,true,true,lastEnd,103,60));
 assert(INMemoryCanAdmit(2,false,false,lastEnd,162,60));
 assert(INMemoryCanAdmit(2,false,false,lastEnd,102,0));
 puts("PASS admission: 32 combinations, repeat manual, busy rejection, refreshed automatic cooldown and exact expiry");
}
