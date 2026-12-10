#pragma once
// Explicit interaction only. UUID ownership matches CPU manual-intent semantics.
static inline void INLPMRecordManual(NSMutableDictionary *p, BOOL on) {
 UIDevice.currentDevice.batteryMonitoringEnabled=YES;
 p[@"lpmAlways"]=@(on);
 p[@"lpmManualV1"]=@{@"revision":NSUUID.UUID.UUIDString,@"on":@(on),@"charging":@(UIDevice.currentDevice.batteryState==UIDeviceBatteryStateCharging || UIDevice.currentDevice.batteryState==UIDeviceBatteryStateFull)};
}
