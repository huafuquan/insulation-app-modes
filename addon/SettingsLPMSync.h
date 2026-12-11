#pragma once
// Target evidence: research/a34-battery-evidence/result.json.
// BatteryUIController cached PSSpecifier target/setter/getter, ABI v32@0:8@16@24.
// This is an interaction setter, NOT a global LPM state/notification hook.
static void (*INSettingsLPMOriginal)(id,SEL,id,id);
static BOOL INSettingsLPMBound(id self,id spec) {
 if(!spec || ![spec isKindOfClass:NSClassFromString(@"PSSpecifier")])return NO;
 Class c=object_getClass(spec);
 Ivar target=class_getInstanceVariable(c,"target"),setter=class_getInstanceVariable(c,"setter"),getter=class_getInstanceVariable(c,"getter");
 if(!target||!setter||!getter)return NO;
 // Read only the exact cached fields verified on target. Never generate specifiers.
 if(strcmp(ivar_getTypeEncoding(target),"@") || strcmp(ivar_getTypeEncoding(setter),":") || strcmp(ivar_getTypeEncoding(getter),":"))return NO;
 id t=object_getIvar(spec,target);
 SEL s=*(SEL *)((uint8_t *)(__bridge void *)spec+ivar_getOffset(setter));
 SEL g=*(SEL *)((uint8_t *)(__bridge void *)spec+ivar_getOffset(getter));
 return t==self && s==NSSelectorFromString(@"setBatterySaverMode:withSpecifier:") && g==NSSelectorFromString(@"getBatterySaverMode:");
}
static void INSettingsLPMSet(id self,SEL cmd,id value,id spec) {
 // Capture the explicit interaction value, never observe lowPowerModeEnabled.
 BOOL valid=[value isKindOfClass:NSNumber.class] && INSettingsLPMBound(self,spec);
 BOOL on=valid?[value boolValue]:NO;
 INSettingsLPMOriginal(self,cmd,value,spec);
 if(valid && !INCustomCPUUpdate(^(NSMutableDictionary *p){INLPMRecordManual(p,on);})) {
  // Fail closed: no delayed/stale retry can overwrite a later user action.
  NSLog(@"[InsulationHelper] Settings LPM intent save failed");
 }
}
static void INSettingsLPMInstall(void) {
 static BOOL installed; if(installed)return;
 Class c=NSClassFromString(@"BatteryUIController");if(!c)return;
 SEL s=NSSelectorFromString(@"setBatterySaverMode:withSpecifier:");
 Method m=class_getInstanceMethod(c,s);
 if(!m||strcmp(method_getTypeEncoding(m),"v32@0:8@16@24"))return;
 const char *image=class_getImageName(c);
 if(!image||!strstr(image,"/BatteryUsageUI.bundle/BatteryUsageUI"))return;
 INSettingsLPMOriginal=(void (*)(id,SEL,id,id))method_getImplementation(m);
 class_replaceMethod(c,s,(IMP)INSettingsLPMSet,method_getTypeEncoding(m));installed=YES;
}
