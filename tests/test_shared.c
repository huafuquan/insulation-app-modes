#include <assert.h>
#include <stdio.h>
#include "addon/SharedState.h"
int main(void){ unsigned n=0; uint32_t now=1800000000; for(unsigned m=0;m<4;m++)for(int age=-1;age<20;age++){uint64_t s=INRuntimePack(now-age,m);assert(INRuntimeMode(s,now)==((age>=0&&age<12)?m:0));assert(INRuntimeMode(s|0x100,now)==0);n+=2;}puts("PASS SharedState.h 168 freshness/reserved-bit cases");return 0;}
