#pragma once
// Evidence: RuntimeBrowser iOS16 FBScene header, retained outside package.
// Observe mutations after original; never mutate scenes or manufacture hosts.
// These entry points cover FBScene settings/activation/invalidation, NOT an
// asserted universal ScreenCore visibility signal (see RELEASE37 limitations).
static void (*INSceneUpdateOriginal)(id,SEL,id,id,id);
static void (*INSceneActivateOriginal)(id,SEL,id,id);
static void (*INSceneDeactivateOriginal)(id,SEL,id);
static void (*INSceneInvalidateOriginal)(id,SEL);
static void INSceneUpdate(id s,SEL c,id settings,id context,id completion) {
 INSceneUpdateOriginal(s,c,settings,context,completion); INQueueEvaluation();
}
static void INSceneActivate(id s,SEL c,id context,id completion) {
 INSceneActivateOriginal(s,c,context,completion); INQueueEvaluation();
}
static void INSceneDeactivate(id s,SEL c,id context) {
 INSceneDeactivateOriginal(s,c,context); INQueueEvaluation();
}
static void INSceneInvalidate(id s,SEL c) {
 INSceneInvalidateOriginal(s,c); INQueueEvaluation();
}
static BOOL INSceneSignature(Method m,unsigned count) {
 if(!m || method_getNumberOfArguments(m)!=count) return NO;
 char *r=method_copyReturnType(m);BOOL ok=r && !strcmp(INType(r),"v");free(r);
 for(unsigned i=2;ok && i<count;i++) {char *a=method_copyArgumentType(m,i);ok=a && INType(a)[0]=='@';free(a);}
 return ok;
}
static void INInstallSceneEvents(void) {
 static BOOL installed;
 if(installed) return;
 Class c=NSClassFromString(@"FBScene");if(!c)return;
 // Use the existing injection library's chaining API, not replacement that
 // would overwrite later hooks. No new link dependency; absent => fail closed.
 typedef void (*Hook)(Class,SEL,IMP,IMP *);
 Hook hook=(Hook)dlsym(RTLD_DEFAULT,"MSHookMessageEx");if(!hook)return;
 SEL u=NSSelectorFromString(@"updateSettings:withTransitionContext:completion:");
 SEL a=NSSelectorFromString(@"activateWithTransitionContext:completion:");
 SEL d=NSSelectorFromString(@"deactivateWithTransitionContext:");
 SEL i=NSSelectorFromString(@"invalidate");
 Method um=class_getInstanceMethod(c,u),am=class_getInstanceMethod(c,a),dm=class_getInstanceMethod(c,d),im=class_getInstanceMethod(c,i);
 if(!INSceneSignature(um,5)||!INSceneSignature(am,4)||!INSceneSignature(dm,3)||!INSceneSignature(im,2))return;
 hook(c,u,(IMP)INSceneUpdate,(IMP *)&INSceneUpdateOriginal);
 hook(c,a,(IMP)INSceneActivate,(IMP *)&INSceneActivateOriginal);
 hook(c,d,(IMP)INSceneDeactivate,(IMP *)&INSceneDeactivateOriginal);
 hook(c,i,(IMP)INSceneInvalidate,(IMP *)&INSceneInvalidateOriginal);
 installed=YES;
}
