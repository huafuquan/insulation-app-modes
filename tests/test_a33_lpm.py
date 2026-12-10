from pathlib import Path
import subprocess,tempfile
R=Path(__file__).resolve().parents[1]
old=(R/'tests/test_a32_lpm.py').read_text()
# Keep historical test intact. Reuse its real transport double, not a model policy.
head=old.split("head=r'''",1)[1].split("'''",1)[0]
policy=(R/'addon/LPMPolicy.h').read_text()
end=r'''
int main(){@autoreleasepool{
manager=[Manager new];clockNow=100;UIDevice.currentDevice.batteryState=UIDeviceBatteryStateUnplugged;native=@{@"thermalPowerMode":@"fullPower"};
for(NSDictionary *p in @[@{},@{@"lpmLock":@YES},@{@"lpmLowMode":@YES},@{@"lpmLock":@YES,@"lpmLowMode":@YES}]){
prefs=p;locked=NO;actual=YES;inLPMAutomationWasActive=NO;inLPMReleasePending=NO;int n=calls;
for(int i=0;i<10;i++){clockNow++;INLPMEvaluateSnapshot(prefs);assert(actual&&calls==n);}actual=NO;INLPMEvaluateSnapshot(prefs);assert(!actual&&calls==n);
}
prefs=@{@"lpmLock":@YES,@"lpmLowMode":@YES};locked=YES;INLPMEvaluateSnapshot(prefs);assert(actual);locked=NO;native=@{@"thermalPowerMode":@"lowPower"};INLPMEvaluateSnapshot(prefs);assert(actual);native=@{@"thermalPowerMode":@"fullPower"};INLPMEvaluateSnapshot(prefs);assert(!actual&&!inLPMReleasePending);actual=YES;int n=calls;for(int i=0;i<5;i++)INLPMEvaluateSnapshot(prefs);assert(actual&&calls==n);
// Release failure is retried; inactive manual ON is released only after OFF ACK.
locked=YES;INLPMEvaluateSnapshot(prefs);locked=NO;failSetter=YES;clockNow+=100;INLPMEvaluateSnapshot(prefs);assert(actual&&inLPMReleasePending);n=calls;INLPMEvaluateSnapshot(prefs);assert(calls==n);clockNow+=100;failSetter=NO;INLPMEvaluateSnapshot(prefs);assert(!actual);INLPMEvaluateSnapshot(prefs);actual=YES;n=calls;INLPMEvaluateSnapshot(prefs);assert(actual&&calls==n);
prefs=@{@"lpmAlways":@YES,@"chargingRestoreDefault":@YES};UIDevice.currentDevice.batteryState=UIDeviceBatteryStateCharging;INLPMEvaluateSnapshot(prefs);assert(!actual);actual=YES;INLPMEvaluateSnapshot(prefs);assert(!actual);UIDevice.currentDevice.batteryState=UIDeviceBatteryStateFull;actual=YES;INLPMEvaluateSnapshot(prefs);assert(!actual);UIDevice.currentDevice.batteryState=UIDeviceBatteryStateUnplugged;INLPMEvaluateSnapshot(prefs);assert(actual);actual=NO;INLPMEvaluateSnapshot(prefs);assert(actual);
puts("PASS a33 production LPM: noncharging manual ON survives no rules/unmatched lock/low/both; entry ON, combined OR, falling edge OFF, ACK release, failed release retry/backoff; charging/full highest OFF; Always ON");
}}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'test.mm';p.write_text(head+policy+end)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
