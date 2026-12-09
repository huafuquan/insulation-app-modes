"""Compile and execute the exact production C state machine, not a model clone."""
from pathlib import Path
import subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
code=r'''
#include "WiFiState.h"
#include <assert.h>
#include <stdio.h>
int main(void){
 INWiFiState s={0}; uint64_t a,b,c;
 assert(!INWiFiStateEvent(&s));
 INWiFiStateEnable(&s,true);
 a=INWiFiStateEvent(&s); b=INWiFiStateEvent(&s); c=INWiFiStateEvent(&s);
 assert(!INWiFiStateValid(&s,a)&&!INWiFiStateValid(&s,b)&&s.dirty);
 assert(INWiFiStateSettle(&s,a,1,1)==INWiFiNone);
 assert(INWiFiStateSettle(&s,c,0,0)==INWiFiWrite&&s.wanted==1&&!s.dirty);
 assert(INWiFiStateReadback(&s,c,0,1)==INWiFiVerified&&!s.pending);
 // duplicate same-value events never request redundant setters
 a=INWiFiStateEvent(&s); b=INWiFiStateEvent(&s);
 assert(INWiFiStateSettle(&s,b,1,0)==INWiFiVerified);
 assert(INWiFiStateSettle(&s,a,0,0)==INWiFiNone);
 // disable and disable/re-enable invalidate every queued callback
 a=INWiFiStateEvent(&s); INWiFiStateEnable(&s,false);
 assert(INWiFiStateSettle(&s,a,1,1)==INWiFiNone);
 INWiFiStateEnable(&s,true);
 assert(INWiFiStateSettle(&s,a,1,1)==INWiFiNone);
 // unknown WiFi and data never write
 a=INWiFiStateEvent(&s); assert(INWiFiStateSettle(&s,a,-1,1)==INWiFiNone);
 a=INWiFiStateEvent(&s); assert(INWiFiStateSettle(&s,a,0,-1)==INWiFiNone);
 // failed setter: exactly two readbacks, no further retry/write
 a=INWiFiStateEvent(&s); assert(INWiFiStateSettle(&s,a,1,1)==INWiFiWrite);
 assert(INWiFiStateReadback(&s,a,1,1)==INWiFiVerify);
 assert(INWiFiStateReadback(&s,a,1,1)==INWiFiFailed);
 assert(INWiFiStateReadback(&s,a,1,1)==INWiFiNone);
 // delayed setter success and unknown readback bounded
 a=INWiFiStateEvent(&s); assert(INWiFiStateSettle(&s,a,1,1)==INWiFiWrite);
 assert(INWiFiStateReadback(&s,a,1,-1)==INWiFiVerify);
 assert(INWiFiStateReadback(&s,a,1,0)==INWiFiVerified);
 // event arriving during readback wins; old readback cannot change new work
 a=INWiFiStateEvent(&s); assert(INWiFiStateSettle(&s,a,1,1)==INWiFiWrite);
 b=INWiFiStateEvent(&s); assert(INWiFiStateReadback(&s,a,1,0)==INWiFiNone);
 assert(INWiFiStateSettle(&s,b,0,0)==INWiFiWrite&&s.wanted==1);
 INWiFiStateEnable(&s,false);
 assert(INWiFiStateReadback(&s,b,0,0)==INWiFiNone);
 // association changes without a delivered event cannot be invented: fail closed
 INWiFiStateEnable(&s,true);a=INWiFiStateEvent(&s);
 assert(INWiFiStateSettle(&s,a,1,1)==INWiFiWrite);
 assert(INWiFiStateReadback(&s,a,0,0)==INWiFiFailed);
 puts("a38 exact production WiFi state machine PASS: burst, duplicate, disable, unknown, equal, failure, bounded readback");
}
'''
with tempfile.TemporaryDirectory() as d:
 src=Path(d)/'wifi.c';src.write_text(code);out=Path(d)/'wifi'
 subprocess.run([shutil.which('clang') or 'cc','-std=c11','-Wall','-Wextra','-Werror','-I'+str(root/'addon'),str(src),'-o',str(out)],check=True)
 subprocess.run([str(out)],check=True)
