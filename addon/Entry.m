#import <Foundation/Foundation.h>
extern void INCustomCPUUIStart(void);
extern void INObserverStart(void);
extern void INWiFiCellularStart(void);
extern void INLPMVisualStart(void);
extern void INBatteryChartColorStart(void);
extern void INLPMRefreshStart(void);
#include <string.h>
#include <stdlib.h>
extern void INLPMAutoLockStart(NSString *role);
__attribute__((constructor)) static void INHelperStart(void) {
 @autoreleasepool {
  if(getprogname() && !strcmp(getprogname(),"profiled")){INLPMAutoLockStart(@"profiled");return;}
  if(getprogname() && !strcmp(getprogname(),"backboardd")){INLPMRefreshStart();return;}
  NSString *bundle=NSBundle.mainBundle.bundleIdentifier;
  if([bundle isEqualToString:@"com.apple.springboard"]){INObserverStart();INWiFiCellularStart();INLPMVisualStart();INLPMAutoLockStart(@"SpringBoard");}
  else if([bundle isEqualToString:@"com.apple.Preferences"]){INCustomCPUUIStart();INLPMAutoLockStart(@"Preferences");INBatteryChartColorStart();}
 }
}
