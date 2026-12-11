from pathlib import Path
import subprocess,tempfile
R=Path(__file__).resolve().parents[1]
s=(R/'addon/Observer.mm').read_text()
reload=s[s.index('static void INReload(void)'):s.index('static int INRank')]
queue=s[s.index('static void INQueueEvaluation(void) {'):s.index('extern "C"')]
events=(R/'addon/SceneEvents.h').read_text().split('static BOOL INSceneSignature')[0]
sc=(R/'addon/ScreenCoreEvents.h').read_text().split('static void INInstallScreenCoreEvents')[0]
head=r'''#import <Foundation/Foundation.h>
#include <assert.h>
static BOOL inQueued,inPrefsInvalid=YES;static NSDictionary *inPrefs;static NSString *inGlobal,*inDefault=@"off";
static int evaluations,reads,originals;static NSMutableArray *tasks;
static void enqueue(dispatch_queue_t q,dispatch_block_t b){(void)q;[tasks addObject:[b copy]];}
#define dispatch_async enqueue
static void INEvaluate(){evaluations++;}
static NSString *INCustomCPUPlistPath(){return @"/tmp/preferences/hua.plist";}
static NSDictionary *INStoreRead(NSString *p){(void)p;reads++;return @{@"nested":@{@"mode":@"off"}};}
static BOOL INPrepareDefault(NSDictionary *p){return p!=nil;}
static void drain(){NSArray *copy=[tasks copy];[tasks removeAllObjects];for(dispatch_block_t b in copy)b();}
static void u(id s,SEL c,id a,id b,id d){(void)s;(void)c;(void)a;(void)b;(void)d;originals++;}
static void a(id s,SEL c,id b,id d){(void)s;(void)c;(void)b;(void)d;originals++;}
static void d(id s,SEL c,id b){(void)s;(void)c;(void)b;originals++;}
static void z(id s,SEL c){(void)s;(void)c;originals++;}
static BOOL t(id s,SEL c,NSInteger a,NSInteger b){(void)s;(void)c;(void)a;(void)b;originals++;return YES;}
'''
body=r'''int main(){@autoreleasepool{tasks=[NSMutableArray new];
 INReload();assert(reads==1);id snapshot=inPrefs;for(int i=0;i<1000;i++)INReload();assert(reads==1 && snapshot==inPrefs);
 inPrefsInvalid=YES;INReload();assert(reads==2);
 INSceneUpdateOriginal=u;INSceneActivateOriginal=a;INSceneDeactivateOriginal=d;INSceneInvalidateOriginal=z;
 INSCTransitionOriginal=t;INSCDetachOriginal=z;INSCFinishOriginal=z;INSCGeometryOriginal=a;
 for(int i=0;i<1000;i++){INSceneUpdate(nil,NULL,nil,nil,nil);INSceneActivate(nil,NULL,nil,nil);INSceneDeactivate(nil,NULL,nil);INSceneInvalidate(nil,NULL);assert(INSCTransition(nil,NULL,0,1));INSCDetach(nil,NULL);INSCFinish(nil,NULL);INSCGeometry(nil,NULL,nil,nil);}
 assert(originals==8000 && tasks.count==1 && evaluations==0);drain();assert(evaluations==1 && !inQueued);
 INQueueEvaluation();assert(tasks.count==1);drain();assert(evaluations==2);
 puts("PASS exact production INReload/INQueueEvaluation/FBScene and ScreenCore wrapper bodies: 1000 cache hits no read; invalidation reload; 8000 event hints preserve originals and coalesce one evaluation. OS lifecycle mocked; NOT device coverage.");}}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'t.mm';p.write_text(head+reload+queue+events+sc+body)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
