from pathlib import Path
import subprocess
import tempfile
r = Path(__file__).resolve().parents[1]
s = (r/'addon/MemoryRuntime.m').read_text()
u = (r/'addon/MemoryUI.inc').read_text()
assert '@"SB  高于"' in u and '@"SB  高于（MB）"' in u
assert 'SB高于' not in u
assert '剩余内存变化' not in s
assert 'if(ticket!=generation)failed=YES;NSNumber *a=before[@"availableBytes"],*b=ms[@"availableBytes"]' in s
assert 'failed?@"优化未完成"' in s
assert 'if(!a||!b)failed=YES;' in s
assert '(b.doubleValue-a.doubleValue)/1048576.0' in s
assert '@"优化完成：+0MB"' in s and '@"优化完成：%+.3fMB"' in s
assert 'static void Run(NSUInteger mask,BOOL lockSource)' in s
assert 'Run(mask,lockSource);' in s and '(void)manual' not in s
# Native printf exercises the exact signed format; Free is measured in pages.
code = r'''#include <stdio.h>
#include <string.h>
#include <assert.h>
int main(void){
 double d[]={12.375,0.0,-4.125,4096.0/1048576.0,-4096.0/1048576.0};
 const char *want[]={"+12.375MB","+0MB","-4.125MB","+0.004MB","-0.004MB"};
 for(int i=0;i<5;i++){char b[80];if(d[i]==0)snprintf(b,sizeof(b),"+0MB");else snprintf(b,sizeof(b),"%+.3fMB",d[i]);assert(!strcmp(b,want[i]));}
 puts("PASS positive/zero/negative and +/- one 4KiB page");return 0;
}'''
with tempfile.TemporaryDirectory() as td:
 p=Path(td);(p/'format.c').write_text(code)
 subprocess.run(['cc','-Wall','-Wextra','-Werror',str(p/'format.c'),'-o',str(p/'format')],check=True)
 subprocess.run([str(p/'format')],check=True)
print('PASS exact two-space title, truthful completion guards and unused parameter removal')
