#pragma once
// Original 0.1.43.3 CC evidence: buttonTapped cycles modeValues using the
// on-disk current mode; _handleActionTapped resolves modeForMenuItemView:.
// No generic prefs/runtime notification is interpreted as a manual action.
static void (*INCCButtonOriginal)(id,SEL,id,id);
static void (*INCCActionOriginal)(id,SEL,id);
static void INCCSave(id mode) {
 if (INCustomCPUValidMode(mode)) INManualWrite([INCustomCPUPlistPath() stringByDeletingLastPathComponent],mode,@"original-cc");
}
static void INCCButton(id self,SEL cmd,id sender,id event) {
 id values=INGet(self,@"modeValues");
 if ([values isKindOfClass:NSArray.class] && [values count]) {
  NSUInteger index=[values indexOfObject:INReadDictionary(INGlobalPath())[@"thermalPowerMode"] ?: @""];
  NSUInteger next=(index==NSNotFound ? 1 : index+1)%[values count];
  INCCSave(values[next]);
 }
 INCCButtonOriginal(self,cmd,sender,event);
}
static void INCCAction(id self,SEL cmd,id sender) {
 SEL resolve=NSSelectorFromString(@"modeForMenuItemView:");
 if ([self respondsToSelector:resolve]) INCCSave(((id(*)(id,SEL,id))objc_msgSend)(self,resolve,sender));
 INCCActionOriginal(self,cmd,sender);
}
static void INInstallManualCC(void) {
 static BOOL installed;
 if(installed)return;
 Class c=NSClassFromString(@"InsulationCCModuleViewController");
 Method b=class_getInstanceMethod(c,NSSelectorFromString(@"buttonTapped:forEvent:"));
 Method a=class_getInstanceMethod(c,NSSelectorFromString(@"_handleActionTapped:"));
 Method resolve=class_getInstanceMethod(c,NSSelectorFromString(@"modeForMenuItemView:"));
 if(!c||!b||!a||!resolve||!class_getInstanceMethod(c,NSSelectorFromString(@"modeValues")))return;
 if(method_getNumberOfArguments(b)!=4||method_getNumberOfArguments(a)!=3||method_getNumberOfArguments(resolve)!=3)return;
 if(strcmp(method_getTypeEncoding(b),"v32@0:8@16@24") || strcmp(method_getTypeEncoding(a),"v24@0:8@16") || strcmp(method_getTypeEncoding(resolve),"@24@0:8@16") || strcmp(method_getTypeEncoding(class_getInstanceMethod(c,NSSelectorFromString(@"modeValues"))),"@16@0:8"))return;
 INCCButtonOriginal=(void(*)(id,SEL,id,id))method_getImplementation(b);
 INCCActionOriginal=(void(*)(id,SEL,id))method_getImplementation(a);
 class_replaceMethod(c,NSSelectorFromString(@"buttonTapped:forEvent:"),(IMP)INCCButton,method_getTypeEncoding(b));
 class_replaceMethod(c,NSSelectorFromString(@"_handleActionTapped:"),(IMP)INCCAction,method_getTypeEncoding(a));
 installed=YES;
}
