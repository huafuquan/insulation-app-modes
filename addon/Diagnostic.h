#pragma once
#import <Foundation/Foundation.h>
// appmode4: old appmode3 root-owned file channel removed. Numeric-only notify
// state is collected from Settings. No logs or private bootstrap paths emitted.
static inline void INDiagnosticStart(void) {}
static inline void INDiagnosticEmit(__unused NSString *message) {}
#import "DiagnosticState.h"
static inline void INDiagnosticState(unsigned slot, NSString *message) {
    if (slot!=3 || ![message hasPrefix:@"observer reason="]) return;
    NSArray *reasons=@[@"disabled",@"locked",@"lock-capability-unknown",@"enumerator-absent-or-ABI-mismatch",@"no-custom-visible-app",@"published",@"too-many-scenes",@"scene-valid-capability-unknown",@"scene-system-capability-unknown",@"scene-owner-capability-unknown",@"scene-screen-capability-unknown",@"scene-visible-capability-unknown",@"scene-occluded-capability-unknown",@"bundle-unknown",@"effective-mode-unknown",@"exception:"];
    NSUInteger reason=0;
    for (NSUInteger i=0;i<reasons.count;i++) if ([message hasPrefix:[@"observer reason=" stringByAppendingString:reasons[i]]]) { reason=i+1; break; }
    INDiagValue("observer","reason",reason);
}
static inline NSString *INDiagnosticSymbol(__unused void *p) { return @"not-collected"; }
static inline void INDiagnosticPrefs(__unused NSString *context) {}
