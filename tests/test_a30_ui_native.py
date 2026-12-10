from pathlib import Path
import subprocess,tempfile,sys
R=Path(__file__).resolve().parents[1];u=(R/'addon/UI.m').read_text()
if sys.platform!='darwin':print('SKIP Mac Foundation runtime required');sys.exit()
f=u[u.index('static NSHashTable *INVisibleRoots;'):u.index('static void (*INOriginalRootViewDidLoad)')]
h=r'''#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <dispatch/dispatch.h>
#include <assert.h>
@interface FakeView:NSObject
@property BOOL window;
@end
@implementation FakeView
@end
@interface UIViewController:NSObject
@property BOOL isViewLoaded;
@property(strong) FakeView *view;
@property int refreshCount;
-(void)refreshCards;
@end
@implementation UIViewController
-(void)refreshCards {assert(NSThread.isMainThread);self.refreshCount++;}
@end
'''
e=r'''
int main(){@autoreleasepool{
INVisibleRoots=[NSHashTable weakObjectsHashTable];
UIViewController *visible=[UIViewController new];visible.isViewLoaded=YES;visible.view=[FakeView new];visible.view.window=YES;
UIViewController *hidden=[UIViewController new];hidden.isViewLoaded=YES;hidden.view=[FakeView new];hidden.view.window=NO;
UIViewController *unloaded=[UIViewController new];
[INVisibleRoots addObject:visible];[INVisibleRoots addObject:hidden];[INVisibleRoots addObject:unloaded];
__weak UIViewController *weak;
@autoreleasepool{UIViewController *dead=[UIViewController new];weak=dead;[INVisibleRoots addObject:dead];}assert(!weak);
INRefreshExternal();dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
assert(visible.refreshCount==1);assert(hidden.refreshCount==0);assert(unloaded.refreshCount==0);assert(!unloaded.view); // no background view creation
hidden.view.window=YES;INRefreshExternal();dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{assert(hidden.refreshCount==1);puts("PASS exact production INRefreshExternal: weak deallocation, visible-only/main-queue, no unloaded view creation, hidden-to-visible notification refresh; Foundation fake controller not UIKit device lifecycle");exit(0);});
});}
CFRunLoopRun();}
'''
with tempfile.TemporaryDirectory() as t:
 p=Path(t)/'ui.m';p.write_text(h+f+e)
 subprocess.run(['xcrun','clang','-fobjc-arc','-fblocks','-framework','Foundation',str(p),'-o',t+'/run'],check=True)
 subprocess.run([t+'/run'],check=True,timeout=10)
