#pragma once
#import "BatteryCycle.h"
// Main queue owns updates. Constructor captures a baseline before async startup so
// a manual write between registration and first evaluation is not swallowed.
static INBatteryCycle inBatteryCycle;
static BOOL inBatteryDirty;
static NSString *inBatteryRevision, *inBatteryLowMode, *inBatteryHighMode;
static NSString *INBatteryStatePath(void) {
 return [[INCustomCPUPlistPath() stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"com.doimty.insulation-battery-cycle-v1.plist"];
}
static NSString *INBatteryRevision(NSDictionary *intent) {
 id r=intent[@"revision"];return [r isKindOfClass:NSString.class] && [r length] ? r : nil;
}
static BOOL INBatterySave(INBatteryCycle s, NSString *revision, NSString *lowMode, NSString *highMode) {
 NSDictionary *d=@{@"version":@1,@"revision":revision ?: @"",@"low":@(s.low),@"high":@(s.high),@"lowThreshold":@(s.lowThreshold),@"highThreshold":@(s.highThreshold),@"lowMode":lowMode ?: @"",@"highMode":highMode ?: @""};
 return [d writeToFile:INBatteryStatePath() atomically:YES];
}
static void INBatteryStart(void) {
 NSDictionary *d=INReadDictionary(INBatteryStatePath());
 if ([d[@"version"] isEqual:@1] && [d[@"revision"] isKindOfClass:NSString.class]) {
  inBatteryRevision=d[@"revision"];
  inBatteryCycle=(INBatteryCycle){[d[@"low"] boolValue],[d[@"high"] boolValue],[d[@"lowThreshold"] intValue],[d[@"highThreshold"] intValue]};
  inBatteryLowMode=INCustomCPUValidMode(d[@"lowMode"]) ? d[@"lowMode"] : @"";
  inBatteryHighMode=INCustomCPUValidMode(d[@"highMode"]) ? d[@"highMode"] : @"";
 } else {
  inBatteryRevision=INBatteryRevision(INManualRead([INCustomCPUPlistPath() stringByDeletingLastPathComponent])) ?: @"";
  inBatteryLowMode=@"";inBatteryHighMode=@"";
  INBatterySave(inBatteryCycle,inBatteryRevision,inBatteryLowMode,inBatteryHighMode);
 }
}
static void INBatteryUpdate(NSDictionary *prefs, float level) {
 NSDictionary *intent=INManualRead([INCustomCPUPlistPath() stringByDeletingLastPathComponent]);
 NSString *revision=INBatteryRevision(intent);
 BOOL manual=revision && ![revision isEqual:inBatteryRevision];
 // A notification can arrive before UIDevice has a usable sample. Do not
 // acknowledge this durable event until its battery interval can be classified.
 BOOL known=isfinite(level) && level>=0 && level<=1;
 NSString *lowMode=INCustomCPUValidMode(prefs[INLowBatteryModeKey]) ? prefs[INLowBatteryModeKey] : @"";
 NSString *highMode=INCustomCPUValidMode(prefs[INBatteryModeKey]) ? prefs[INBatteryModeKey] : @"";
 INBatteryCycle next=inBatteryCycle;
 if (![lowMode isEqual:inBatteryLowMode])next.low=false;
 if (![highMode isEqual:inBatteryHighMode])next.high=false;
 INBatteryCycleStep(&next,[prefs[INCustomCPUEnabledKey] boolValue],lowMode.length>0,(int)INRuleThreshold(prefs,INLowBatteryThresholdKey),highMode.length>0,(int)INBatteryThreshold(prefs),level,manual);
 NSString *seen=(manual && !known) ? inBatteryRevision : (revision ?: inBatteryRevision);
 BOOL changed=next.low!=inBatteryCycle.low || next.high!=inBatteryCycle.high || next.lowThreshold!=inBatteryCycle.lowThreshold || next.highThreshold!=inBatteryCycle.highThreshold || ![seen isEqual:inBatteryRevision] || ![lowMode isEqual:inBatteryLowMode] || ![highMode isEqual:inBatteryHighMode];
 // Failed persistence never consumes the revision: next evaluation retries it.
 // Still honor suppression in memory rather than bouncing the manual selection.
 BOOL saved=(!changed && !inBatteryDirty) || INBatterySave(next,seen,lowMode,highMode);
 inBatteryDirty=!saved;
 inBatteryCycle=next;
 if (saved) { inBatteryRevision=seen;inBatteryLowMode=lowMode;inBatteryHighMode=highMode; }
}
