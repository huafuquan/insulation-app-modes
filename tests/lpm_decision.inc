static int INLPMDecision(NSDictionary *p, BOOL external, BOOL locked, BOOL low) {
 if ([p[INChargingDefaultKey] boolValue] && external) return 0;
 if ([p[@"lpmAlways"] boolValue]) return 1;
 BOOL lock=[p[@"lpmLock"] boolValue], mode=[p[@"lpmLowMode"] boolValue];
 if (!lock && !mode) return -1;
 return (lock && locked) || (mode && low);
}
