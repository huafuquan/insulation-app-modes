#pragma once
#import <Foundation/Foundation.h>
#import <notify.h>
#include <time.h>
// Numeric advisory snapshots only. Zero means missing, all values encoded +1.
#define IN_DIAG_PREFIX "com.doimty.insulation.appmode5.diag."
static inline void INDiagValue(const char *role,const char *field,uint64_t value) {
    char name[160]; snprintf(name,sizeof(name),IN_DIAG_PREFIX "%s.%s",role,field);
    static NSMutableDictionary *tokens;
    if (!tokens) tokens=[NSMutableDictionary dictionary];
    NSString *key=[NSString stringWithUTF8String:name]; NSNumber *saved=tokens[key];
    int token=saved ? saved.intValue : NOTIFY_TOKEN_INVALID;
    if (!saved) {
        if (tokens.count>=32 || notify_register_check(name,&token)!=NOTIFY_STATUS_OK) return;
        tokens[key]=@(token);
    }
    notify_set_state(token,value+1);
}
static inline uint64_t INDiagRead(NSString *name) {
    int t=NOTIFY_TOKEN_INVALID; uint64_t v=0;
    if (notify_register_check(name.UTF8String,&t)!=NOTIFY_STATUS_OK) return 0;
    if (notify_get_state(t,&v)!=NOTIFY_STATUS_OK) v=0;
    notify_cancel(t); return v;
}
static inline NSString *INDiagReport(void) {
    NSMutableString *s=[NSMutableString stringWithString:@"Insulation appmode5 — a2 baseline candidate\nNumeric advisory snapshots; no device acceptance. notify OK means sent, not executed.\n"];
    for (NSString *role in @[@"runtime",@"observer"]) {
        NSString *prefix=[NSString stringWithFormat:@IN_DIAG_PREFIX "%@.",role];
        uint64_t beat=INDiagRead([prefix stringByAppendingString:@"heartbeat"]), now=(uint64_t)time(NULL);
        BOOL live=beat && beat-1<=now && now-(beat-1)<12;
        [s appendFormat:@"\n[%@] response=%@\n",role,live ? @"recent (advisory)" : @"unknown (missing/stale)"];
        NSArray *fields=[role isEqual:@"runtime"] ? @[@"heartbeat",@"installed",@"attempts",@"rejected",@"effective",@"applyStatus",@"hookCalls",@"hookCaller",@"hookPath",@"hookReplacement"] : @[@"heartbeat",@"publishCode"];
        for (NSString *field in fields) {
            uint64_t v=live ? INDiagRead([prefix stringByAppendingString:field]) : 0;
            [s appendFormat:@"%@: %@\n",field,v ? [NSString stringWithFormat:@"%llu",(unsigned long long)(v-1)] : @"unknown"];
        }
    }
    [s appendString:@"\ninstalled=1 verified hook installed, NOT hardware confirmation. rejected=1 integrity/competing hook gate. Counters are cumulative: calls → caller → path → replacement. Mode 0=follow,1=off,2=lowPower,3=fullPower. No runtime response: check one-time daemon loading; do not repeatedly restart on app switches.\n"];
    return s;
}
