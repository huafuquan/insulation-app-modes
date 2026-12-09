from pathlib import Path
import subprocess,tempfile
R=Path(__file__).resolve().parents[1]
old=(R/'tests/test_a32_lpm.py').read_text();head=old.split("head=r'''",1)[1].split("'''",1)[0]
helper=(R/'addon/CustomCPUPreferences.h').read_text().split('// Explicit interaction only.',1)[1].split('\n',1)[1]
policy=(R/'addon/LPMPolicy.h').read_text()
body=r'''
static NSMutableDictionary *p;
static void manual(BOOL on){INLPMRecordManual(p,on);}
static void evaluate(){prefs=[p copy];clockNow+=100;INLPMEvaluateSnapshot(prefs);}
int main(){@autoreleasepool{
 manager=[Manager new];p=[@{@"chargingRestoreDefault":@YES,@"lpmAlways":@YES} mutableCopy];
 UIDevice.currentDevice.batteryState=UIDeviceBatteryStateUnplugged;evaluate();assert(actual);
 UIDevice.currentDevice.batteryState=UIDeviceBatteryStateCharging;evaluate();assert(!actual);
 manual(YES);evaluate();assert(actual && inLPMChargingOverride);
 int n=calls;for(int i=0;i<30;i++)evaluate();assert(actual&&calls==n); // automatic events never create new intent
 actual=NO;evaluate();assert(actual); // external automatic OFF does not consume explicit ownership
 manual(NO);evaluate();assert(!actual&&inLPMChargingOverride);
 manual(YES);evaluate();assert(actual);
 UIDevice.currentDevice.batteryState=UIDeviceBatteryStateFull;evaluate();assert(actual); // same cycle
 UIDevice.currentDevice.batteryState=UIDeviceBatteryStateUnplugged;evaluate();assert(!inLPMChargingOverride);
 UIDevice.currentDevice.batteryState=UIDeviceBatteryStateCharging;evaluate();assert(!actual&&!inLPMChargingOverride);
 manual(YES);evaluate();assert(actual);
 p[@"lpmLock"]=@YES;evaluate();assert(!actual&&!inLPMChargingOverride); // changed rule revokes old ownership
 manual(YES);evaluate();assert(actual);
 p[@"chargingRestoreDefault"]=@NO;evaluate();assert(actual&&!inLPMChargingOverride);
 p[@"chargingRestoreDefault"]=@YES;evaluate();assert(!actual);
 // Startup baseline prevents old persisted interaction from becoming a new override.
 inLPMManualRevision=[p[@"lpmManualV1"][@"revision"] copy];inLPMChargingHit=NO;inLPMChargingOverride=NO;evaluate();assert(!actual);
 assert([p[@"chargingRestoreDefault"] boolValue]);
 puts("PASS a39 exact LPM resolver/helper: charging ON/OFF intent, automatic notifications, Full, unplug/replug, config ownership, restart stale revision; synchronous main-queue setter has no delayed stale task");
}}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'test.mm';p.write_text(head+helper+policy+body)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
