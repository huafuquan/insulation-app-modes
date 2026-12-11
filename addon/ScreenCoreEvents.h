#pragma once
// ScreenCore 1.1.6 arm64e method metadata, package-external evidence manifest.
// Lifecycle hints only: winner remains the original guarded FBScene collection.
// No claims that view-only visibility changes are fully covered by these hints.
static BOOL (*INSCTransitionOriginal)(id,SEL,NSInteger,NSInteger);
static void (*INSCDetachOriginal)(id,SEL);
static void (*INSCFinishOriginal)(id,SEL);
static void (*INSCGeometryOriginal)(id,SEL,id,id);
static BOOL INSCTransition(id s,SEL c,NSInteger from,NSInteger to) {
 BOOL result=INSCTransitionOriginal(s,c,from,to);INQueueEvaluation();return result;
}
static void INSCDetach(id s,SEL c){INSCDetachOriginal(s,c);INQueueEvaluation();}
static void INSCFinish(id s,SEL c){INSCFinishOriginal(s,c);INQueueEvaluation();}
static void INSCGeometry(id s,SEL c,id manager,id session){INSCGeometryOriginal(s,c,manager,session);INQueueEvaluation();}
static void INInstallScreenCoreEvents(void) {
 typedef void (*Hook)(Class,SEL,IMP,IMP *);
 Hook hook=(Hook)dlsym(RTLD_DEFAULT,"MSHookMessageEx");if(!hook)return;
 static BOOL sessionInstalled,managerInstalled;
 Class c=NSClassFromString(@"SCFloatingSceneSession");
 if(c && !sessionInstalled) {
  SEL t=NSSelectorFromString(@"sc_transitionFromState:toState:"),d=NSSelectorFromString(@"sc_detachHostedScene"),f=NSSelectorFromString(@"sc_finishClosing");
  Method tm=class_getInstanceMethod(c,t),dm=class_getInstanceMethod(c,d),fm=class_getInstanceMethod(c,f);
  if(tm && dm && fm && !strcmp(method_getTypeEncoding(tm),"B32@0:8q16q24") && !strcmp(method_getTypeEncoding(dm),"v16@0:8") && !strcmp(method_getTypeEncoding(fm),"v16@0:8")) {
   hook(c,t,(IMP)INSCTransition,(IMP *)&INSCTransitionOriginal);
   hook(c,d,(IMP)INSCDetach,(IMP *)&INSCDetachOriginal);
   hook(c,f,(IMP)INSCFinish,(IMP *)&INSCFinishOriginal);sessionInstalled=YES;
  }
 }
 c=NSClassFromString(@"SCFloatingSceneManager");
 if(c && !managerInstalled) {
  SEL g=NSSelectorFromString(@"sc_floatingDockManager:didChangeGeometryForSession:");Method gm=class_getInstanceMethod(c,g);
  if(gm && !strcmp(method_getTypeEncoding(gm),"v32@0:8@16@24")) {
   hook(c,g,(IMP)INSCGeometry,(IMP *)&INSCGeometryOriginal);managerInstalled=YES;
  }
 }
}
