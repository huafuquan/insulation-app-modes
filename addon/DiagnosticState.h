#pragma once
#import <Foundation/Foundation.h>
#import <notify.h>
#include <time.h>
#define IN_DIAG_PREFIX "com.doimty.insulation.appmode6.diag."
static inline void INDiagValue(const char *field,uint64_t value) {
 char name[160];snprintf(name,sizeof(name),IN_DIAG_PREFIX "%s",field);
 static NSMutableDictionary *tokens;if(!tokens)tokens=[NSMutableDictionary dictionary];
 NSString *key=[NSString stringWithUTF8String:name];NSNumber *saved=tokens[key];int t=saved?saved.intValue:NOTIFY_TOKEN_INVALID;
 if(!saved){if(tokens.count>=24||notify_register_check(name,&t))return;tokens[key]=@(t);}notify_set_state(t,value+1);
}
static inline uint64_t INDiagRead(NSString *field) {
 NSString *name=[@IN_DIAG_PREFIX stringByAppendingString:field];int t;uint64_t v=0;
 if(notify_register_check(name.UTF8String,&t))return 0;if(notify_get_state(t,&v))v=0;notify_cancel(t);return v;
}
static inline NSString *INDiagReport(void) {
 uint64_t beat=INDiagRead(@"heartbeat"),now=(uint64_t)time(NULL);BOOL live=beat&&beat-1<=now&&now-(beat-1)<12;
 NSMutableString *s=[NSMutableString stringWithFormat:@"Insulation appmode6 — a2 global-switch candidate\nObserver response=%@\n",live?@"recent (advisory)":@"unknown (missing/stale)"];
 for(NSString *f in @[@"heartbeat",@"defaultMode",@"desiredMode",@"defaultReady",@"writeStatus",@"notifyStatus",@"submittedAt",@"failures"]){uint64_t v=live?INDiagRead(f):0;[s appendFormat:@"%@: %@\n",f,v?[NSString stringWithFormat:@"%llu",(unsigned long long)(v-1)]:@"unknown"];}
 [s appendString:@"Mode 1=off,2=lowPower,3=fullPower. writeStatus 0=verified readback,1=unreadable,2=write failed,3=mismatch. notifyStatus 0=libnotify OK. CF execute/restart has no ACK; not hardware confirmation. No files/logs/device identifiers collected.\n"];return s;
}
