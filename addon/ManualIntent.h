#pragma once
#import <Foundation/Foundation.h>
#import <notify.h>
#include <sys/file.h>
#include <fcntl.h>
#include <unistd.h>
// Durable configuration, not runtime telemetry. Only explicit manual entry points write.
static const char *INManualNotify = "com.doimty.insulation.manual-intent.v1";
static NSString *INManualPath(NSString *directory) { return [directory stringByAppendingPathComponent:@"com.doimty.insulation-manual-intent-v1.plist"]; }
static NSDictionary *INManualRead(NSString *directory) {
 NSDictionary *d=[NSDictionary dictionaryWithContentsOfFile:INManualPath(directory)];
 if (![d isKindOfClass:NSDictionary.class] || ![d[@"version"] isEqual:@1] || ![@[@"off",@"lowPower",@"fullPower"] containsObject:d[@"mode"] ?: @""] || ![d[@"time"] isKindOfClass:NSNumber.class] || [d[@"time"] doubleValue]<=0) return nil;
 return d;
}
static BOOL INManualWrite(NSString *directory, NSString *mode, NSString *source) {
 if (![@[@"off",@"lowPower",@"fullPower"] containsObject:mode ?: @""]) return NO;
 NSString *path=INManualPath(directory);
 int fd=open([[path stringByAppendingString:@".lock"] fileSystemRepresentation],O_CREAT|O_RDWR,0600);
 if(fd<0)return NO;
 if(flock(fd,LOCK_EX)!=0){close(fd);return NO;}
 id raw=[NSDictionary dictionaryWithContentsOfFile:path];
 BOOL valid=![[NSFileManager defaultManager] fileExistsAtPath:path] || [raw isKindOfClass:NSDictionary.class];
 NSMutableDictionary *merged=raw?[raw mutableCopy]:[NSMutableDictionary dictionary];
 if(valid){merged[@"version"]=@1;merged[@"mode"]=mode;merged[@"time"]=@(NSDate.date.timeIntervalSince1970);merged[@"source"]=source;merged[@"revision"]=NSUUID.UUID.UUIDString;}
 BOOL ok=valid && [merged writeToFile:path atomically:YES] && [INManualRead(directory)[@"revision"] isEqual:merged[@"revision"]];
 flock(fd,LOCK_UN);close(fd);
 if(ok)notify_post(INManualNotify);
 return ok;
}
