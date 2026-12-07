#pragma once
#import <Foundation/Foundation.h>
#import <notify.h>
#include <time.h>
// appmode4 temporary numeric-only diagnostic transport. No paths, IDs or app names.
// notify state is advisory, unauthenticated and never feeds policy or configuration.
#define IN_DIAG_PREFIX "com.doimty.insulation.appmode4.diag."
static inline void INDiagSet(const char *role, const char *field, uint64_t value) {
    char name[160]; snprintf(name,sizeof(name),IN_DIAG_PREFIX "%s.%s",role,field);
    // Called only on the owning serial queue (Observer main, Runtime private).
    // Retain publisher tokens: canceling the last registration can discard state.
    static NSMutableDictionary *tokens;
    if (!tokens) tokens=[NSMutableDictionary dictionary];
    NSString *key=[NSString stringWithUTF8String:name];
    NSNumber *saved=tokens[key]; int token=saved ? saved.intValue : NOTIFY_TOKEN_INVALID;
    if (!saved) {
        if (tokens.count>=64 || notify_register_check(name,&token)!=NOTIFY_STATUS_OK) return;
        tokens[key]=@(token);
    }
    notify_set_state(token,value);
}
static inline void INDiagBeat(const char *role) { INDiagSet(role,"heartbeat",(uint64_t)time(NULL)); }
static inline NSString *INDiagReport(void) {
    NSMutableString *s=[NSMutableString stringWithFormat:@"Insulation appmode4 candidate — temporary diagnostic\nCollected: %.0f\nAdvisory notify snapshots, not authenticated; missing/stale = unknown.\nnotify_post OK means sent, NOT executed. No device acceptance claimed.\n",NSDate.date.timeIntervalSince1970];
    NSArray *fields=@[@"constructor",@"initialized",@"heartbeat",@"configReadable",@"enabled",@"reason",@"installed",@"attempts",@"rejection",@"wait",@"registerConfig",@"registerState",@"lease",@"stateGet",@"effective",@"publishTime",@"publishCode",@"publishSet",@"publishPost",@"applyTime",@"applyStatus",@"applySent",@"hookCalls",@"hookCaller",@"hookPath",@"hookReplacement"];
    for (NSString *role in @[@"runtime",@"observer"]) {
        int heartbeatToken=NOTIFY_TOKEN_INVALID; uint64_t heartbeat=0;
        NSString *heartbeatName=[NSString stringWithFormat:@IN_DIAG_PREFIX "%@.heartbeat",role];
        int heartbeatStatus=notify_register_check(heartbeatName.UTF8String,&heartbeatToken);
        if (!heartbeatStatus) { heartbeatStatus=notify_get_state(heartbeatToken,&heartbeat); notify_cancel(heartbeatToken); }
        time_t now=time(NULL);
        BOOL live=!heartbeatStatus && heartbeat && heartbeat-1<=(uint64_t)now && (uint64_t)now-(heartbeat-1)<12;
        [s appendFormat:@"\n[%@] response=%@\n",role,live ? @"recent (advisory)" : @"unknown (missing/stale)"];
        for (NSString *field in fields) {
            NSString *name=[NSString stringWithFormat:@IN_DIAG_PREFIX "%@.%@",role,field];
            int token=NOTIFY_TOKEN_INVALID; uint64_t value=0;
            int status=notify_register_check(name.UTF8String,&token);
            if (status==NOTIFY_STATUS_OK) { status=notify_get_state(token,&value); notify_cancel(token); }
            // Encode every numeric value as value+1, so absent zero is never success.
            if (status || !value || (!live && ![field isEqual:@"constructor"] && ![field isEqual:@"initialized"] && ![field isEqual:@"heartbeat"])) [s appendFormat:@"%@: unknown\n",field];
            else [s appendFormat:@"%@: %llu\n",field,(unsigned long long)(value-1)];
        }
    }
    [s appendString:@"\nTimes are Unix seconds. heartbeat older than 12s: stale/unknown. lease is packed timestamp<<32 | mode (0 follow,1 off,2 lowPower,3 fullPower).\nrejection: 1 header,2 UUID/text missing,3 UUID/subtype/layout,4 SHA256,5 selector stub,6 competing hook. wait: 1 image absent,2 unexpected IMP.\nDiagnostic purpose: isolate Observer → lease → install → hook → apply send. Remove temporary diagnostics after device qualification; no application inventory/credentials/device identifiers collected.\n"];
    return s;
}
// Reserve zero for unknown, including a real status of zero.
#define INDiagValue(role,field,value) INDiagSet(role,field,((uint64_t)(value))+1)
