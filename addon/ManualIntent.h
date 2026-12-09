#pragma once
#import <Foundation/Foundation.h>
#import "UnifiedStore.h"
#import <notify.h>
#include <sys/file.h>
#include <fcntl.h>
#include <unistd.h>
// Durable configuration, not runtime telemetry. Only explicit manual entry points write.
static const char *INManualNotify = "com.doimty.insulation.manual-intent.v1";
static inline NSDictionary *INManualSnapshot(NSDictionary *snapshot) {
 NSDictionary *d=snapshot[@"manualIntentV1"];
 if (![d isKindOfClass:NSDictionary.class] || ![d[@"version"] isEqual:@1] || ![@[@"off",@"lowPower",@"fullPower"] containsObject:d[@"mode"] ?: @""] || ![d[@"time"] isKindOfClass:NSNumber.class] || [d[@"time"] doubleValue]<=0) return nil;
 return d;
}
static inline NSDictionary *INManualRead(NSString *directory) {
 return INManualSnapshot(INStoreRead(directory));
}
static BOOL INManualWrite(NSString *directory, NSString *mode, NSString *source) {
 if (![@[@"off",@"lowPower",@"fullPower"] containsObject:mode ?: @""]) return NO;
 BOOL ok=INStoreTransaction(directory,^(NSMutableDictionary *store){
  NSMutableDictionary *merged=[store[@"manualIntentV1"] isKindOfClass:NSDictionary.class]?[store[@"manualIntentV1"] mutableCopy]:[NSMutableDictionary dictionary];
  merged[@"version"]=@1;merged[@"mode"]=mode;merged[@"time"]=@(NSDate.date.timeIntervalSince1970);merged[@"source"]=source;merged[@"revision"]=NSUUID.UUID.UUIDString;
  store[@"manualIntentV1"]=merged;
 });
 if(ok)notify_post(INManualNotify);
 return ok;
}
