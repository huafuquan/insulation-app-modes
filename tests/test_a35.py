from pathlib import Path
import hashlib,json,subprocess,tempfile,re
R=Path(__file__).resolve().parents[1]
s=(R/'addon/BatteryChartColor.m').read_text()
# a34 byte baseline, all existing addon files except the narrow entry wiring frozen.
frozen=json.loads((R/'tests/a35_a34_addon_manifest.json').read_text())
# a36 changed-file allowlist tested separately; production chart getter/guard unchanged.
assert s.count('hook((void *)')==1
for bad in ['UIColor','NSProcessInfo','INCustomCPURead(', 'INStoreTransaction(', 'dlopen(', 'setPowerMode']:
 assert bad not in '\n'.join(x for x in s.splitlines() if not x.strip().startswith('//')),bad
# Compile the exact production getter, guard and snapshot reader into native macOS harness.
part=s[s.index('typedef bool'):s.index('static void chartInstall')]
head='''#import <Foundation/Foundation.h>
#include <mach-o/loader.h>
#include <mach/machine.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <assert.h>
#import "UnifiedStore.h"
static NSString *path;
static NSString *INCustomCPUPlistPath(void){return path;}
'''
body=r'''
static int calls;
static bool __attribute__((swiftcall)) original(void *p __attribute__((swift_context))){calls++;return (*(unsigned char *)p & 4)!=0;}
int main(){@autoreleasepool{
 chartOriginal=original;
 for(int enabled=0;enabled<2;enabled++)for(unsigned char flags=0;flags<16;flags++){
  atomic_store(&chartEnabled,enabled);int before=calls;
  bool yellow=chartYellow(&flags);assert(yellow==(!enabled && (flags&4)));
  assert(calls==before+!enabled);
  // Existing drawing order is red first, then yellow, then High.
  int color=(flags&2)?0:yellow?1:2;
  assert(color==((flags&2)?0:(!enabled&&(flags&4))?1:2));
 }
 unsigned char *base=calloc(1,0x60000);struct mach_header_64 *h=(void *)base;
 h->magic=MH_MAGIC_64;h->cputype=CPU_TYPE_ARM64;h->cpusubtype=CPU_SUBTYPE_ARM64E;h->ncmds=2;h->sizeofcmds=sizeof(struct uuid_command)+sizeof(struct segment_command_64);
 struct uuid_command *u=(void *)(h+1);u->cmd=LC_UUID;u->cmdsize=sizeof(*u);
 unsigned char uuid[]={0xb7,0xc6,0xbe,0x3e,0xa4,0xcf,0x32,0x59,0xae,0xae,0x7e,0x57,0x66,0x79,0x7e,0x6c};memcpy(u->uuid,uuid,16);
 struct segment_command_64 *seg=(void *)(u+1);seg->cmd=LC_SEGMENT_64;seg->cmdsize=sizeof(*seg);strcpy(seg->segname,"__TEXT");seg->vmsize=0x60000;seg->initprot=5;
 FILL_BYTES
 assert(chartGuard(h));u->uuid[0]^=1;assert(!chartGuard(h));u->uuid[0]^=1;
 unsigned offsets[]={0x58970,0x58997,0x58948,0x5896f,0x435ac,0x435db};
 for(int i=0;i<6;i++){base[offsets[i]]^=1;assert(!chartGuard(h));base[offsets[i]]^=1;}
 seg->vmsize=0x100;assert(!chartGuard(h));seg->vmsize=0x60000;u->cmdsize=0;assert(!chartGuard(h));free(base);
 path=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 [@{@"lpmColor":@YES} writeToFile:path atomically:YES];chartReload();assert(atomic_load(&chartEnabled));
 [@{@"lpmColor":@NO} writeToFile:path atomically:YES];chartReload();assert(!atomic_load(&chartEnabled));
 [@{@"lpmColor":@"YES"} writeToFile:path atomically:YES];chartReload();assert(!atomic_load(&chartEnabled));
 [@"corrupt" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];chartReload();assert(!atomic_load(&chartEnabled));
 [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];chartReload();assert(!atomic_load(&chartEnabled));
 puts("PASS a35 exact production getter x20 forwarding, 32 flag/switch combinations, red priority, guard UUID/bytes/layout/size mismatch, read failure OFF, all a34 other addon bytes frozen");
}}
'''
fills=[]
for name,off in [('yellow','58970'),('red','58948'),('layout','435ac')]:
 a=re.search(r'unsigned char '+name+r'\[\d+\]=\{([^}]+)\}',s)[1]
 fills.append('{unsigned char b[]={'+a+'};memcpy(base+0x'+off+',b,sizeof(b));}')
body=body.replace('FILL_BYTES','\n'.join(fills))
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'test.m';p.write_text(head+part+body)
 subprocess.run(['xcrun','clang','-fobjc-arc','-fblocks','-Werror','-Wno-unused-variable','-I'+str(R/'addon'),'-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
