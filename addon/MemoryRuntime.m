#import "CustomCPUPreferences.h"
#import "memory/AdmissionPolicy.h"
#import <mach/mach.h>
#import <malloc/malloc.h>
#import <spawn.h>
#import <sys/wait.h>
#import <sys/stat.h>
#import <signal.h>
#import <time.h>
#import <limits.h>
#import <sys/file.h>
#import <fcntl.h>
#import <unistd.h>
@interface INMemoryFeedbackCapsule : UIVisualEffectView
@end
@implementation INMemoryFeedbackCapsule
- (void)layoutSubviews{[super layoutSubviews];self.layer.cornerRadius=CGRectGetHeight(self.bounds)/2;self.clipsToBounds=YES;self.contentView.layer.cornerRadius=CGRectGetHeight(self.bounds)/2;self.contentView.clipsToBounds=YES;}
@end
static dispatch_queue_t mq;static NSDictionary *ms;static BOOL mbusy,mvisible,mlocked,mlockUsed;static uint64_t generation,lockGeneration;static double lastEnd;static pid_t child;static dispatch_source_t sampler;static NSUInteger subscribers;static NSUInteger thresholdLatched;static int st=-1;
static const char *statusName="hua.insulationhelper.memory.status";
static double Now(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec/1e9;}
static uint64_t Number(NSDictionary *p,NSString *k,uint64_t def){id n=p[k];if(![n isKindOfClass:NSNumber.class]||!isfinite([n doubleValue])||[n doubleValue]<0)return def;return MIN(1000000,[n unsignedLongLongValue]);}
static uint64_t Minutes(NSDictionary *p,NSString *key,NSString *old,uint64_t def){if(p[key])return Number(p,key,def);if(p[old])return (Number(p,old,0)+59)/60;return def;}
static NSString *Root(void){Dl_info info={0};if(!dladdr((void *)&Root,&info)||!info.dli_fname)return nil;NSString *p=@(info.dli_fname);for(int i=0;i<4;i++)p=[p stringByDeletingLastPathComponent];return p;}
static NSString *StatePath(void){return [[INCustomCPUPlistPath() stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"hua.insulationhelper.memory-status.plist"];}
static void Publish(NSDictionary *add){NSMutableDictionary *n=[ms mutableCopy]?:[NSMutableDictionary new];[n addEntriesFromDictionary:add];ms=[n copy];[ms writeToFile:StatePath() atomically:YES];notify_post(statusName);}
static NSDictionary *Metrics(void){NSMutableDictionary *d=[NSMutableDictionary new];vm_statistics64_data_t v={0};mach_msg_type_number_t count=HOST_VM_INFO64_COUNT;vm_size_t page=0;mach_port_t host=mach_host_self();if(!host_page_size(host,&page)&&!host_statistics64(host,HOST_VM_INFO64,(host_info64_t)&v,&count))d[@"availableBytes"]=@((uint64_t)v.free_count*page);mach_port_deallocate(mach_task_self(),host);task_vm_info_data_t task={0};count=TASK_VM_INFO_COUNT;if(!task_info(mach_task_self(),TASK_VM_INFO,(task_info_t)&task,&count))d[@"sbPhysBytes"]=@(task.phys_footprint);return d;}
static void Sample(void){NSMutableDictionary *n=[ms mutableCopy]?:[NSMutableDictionary new];[n removeObjectForKey:@"availableBytes"];[n removeObjectForKey:@"sbPhysBytes"];[n addEntriesFromDictionary:Metrics()];ms=n;Publish(@{});}
// Render in the process owning the foreground UI. Never create a private overlay window.
static const char *feedbackName="hua.insulationhelper.memory.feedback";
static const char *feedbackAckName="hua.insulationhelper.memory.feedback.ack";
// A shared, locked claim makes the Preferences/SpringBoard race atomic. Fail closed.
static BOOL ClaimFeedback(uint64_t ticket){
 NSString *path=[[StatePath() stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"hua.insulationhelper.memory-feedback.claim"];
 int fd=open(path.fileSystemRepresentation,O_RDWR|O_CREAT|O_NOFOLLOW|O_CLOEXEC,0600);
 if(fd<0)return NO;
 struct stat st={0};BOOL claimed=NO;
 if(!fstat(fd,&st)&&S_ISREG(st.st_mode)&&st.st_uid==getuid()&&!(st.st_mode&0022)&&!flock(fd,LOCK_EX|LOCK_NB)){
  uint64_t recent[64]={0};ssize_t n=pread(fd,recent,sizeof(recent),0);
  BOOL duplicate=NO;for(NSUInteger i=0;i<64;i++)if(recent[i]==ticket)duplicate=YES;
  if(n>=0&&n%sizeof(uint64_t)==0&&!duplicate){
   // Keep prior batches too: a delayed fallback must not replay after a newer batch.
   memmove(recent+1,recent,sizeof(recent)-sizeof(uint64_t));recent[0]=ticket;
   // A write is visible to the other process before unlock; no main-thread fsync.
   claimed=pwrite(fd,recent,sizeof(recent),0)==sizeof(recent);
  }
  flock(fd,LOCK_UN);
 }
 close(fd);return claimed;
}
static UIVisualEffectView *activeFeedbackToast;
static BOOL NotificationsEnabled(void){id n=INCustomCPURead()[@"memoryNotify"];return !n||[n boolValue];}
static UIWindow *FeedbackWindow(void){
 UIApplication *app=UIApplication.sharedApplication;
 NSMutableArray<UIWindow *> *windows=[NSMutableArray new];
 if(@available(iOS 13.0,*)){for(UIScene *scene in app.connectedScenes)if([scene isKindOfClass:UIWindowScene.class]&&scene.activationState==UISceneActivationStateForegroundActive)[windows addObjectsFromArray:((UIWindowScene *)scene).windows];}
 if(!windows.count)[windows addObjectsFromArray:app.windows];
 UIWindow *best=nil;
 for(UIWindow *w in windows){if(w.hidden||w.alpha<=0||w.windowLevel!=UIWindowLevelNormal||!w.rootViewController)continue;if(!best||w.isKeyWindow)best=w;}
 return best;
}
static BOOL ShowFeedback(NSDictionary *event){
 NSCAssert(NSThread.isMainThread,@"Feedback must run on main");
 uint64_t ticket=[event[@"feedbackID"] unsignedLongLongValue];
 if(!ticket||!NotificationsEnabled())return NO;
 UIWindow *w=FeedbackWindow();if(!w)return NO;
 // Root-controller coordinates rotate with its scene; a UIWindow subview does not.
 UIView *host=w.rootViewController.view;if(!host.window)return NO;
 if(!ClaimFeedback(ticket))return NO;
 // Retire the old instance before cancelling animations; stale callbacks cannot own the new toast.
 UIVisualEffectView *previous=activeFeedbackToast;activeFeedbackToast=nil;
 [previous.layer removeAllAnimations];[previous removeFromSuperview];
 UINotificationFeedbackGenerator *h=[UINotificationFeedbackGenerator new];[h notificationOccurred:[event[@"feedbackError"] boolValue]?UINotificationFeedbackTypeError:UINotificationFeedbackTypeSuccess];
 UIVisualEffectView *toast=[[INMemoryFeedbackCapsule alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
 toast.userInteractionEnabled=NO;toast.layer.cornerRadius=12;toast.clipsToBounds=YES;toast.translatesAutoresizingMaskIntoConstraints=NO;
 UILabel *l=[UILabel new];l.text=event[@"feedbackMessage"];l.font=[UIFont systemFontOfSize:13 weight:UIFontWeightMedium];l.textColor=UIColor.labelColor;l.numberOfLines=2;l.textAlignment=NSTextAlignmentCenter;l.translatesAutoresizingMaskIntoConstraints=NO;
 [toast.contentView addSubview:l];[host addSubview:toast];[host bringSubviewToFront:toast];activeFeedbackToast=toast;
 [NSLayoutConstraint activateConstraints:@[[toast.centerXAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.centerXAnchor],[toast.topAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.topAnchor constant:8],[toast.widthAnchor constraintLessThanOrEqualToAnchor:host.safeAreaLayoutGuide.widthAnchor constant:-32],[toast.widthAnchor constraintLessThanOrEqualToConstant:320],[l.leadingAnchor constraintEqualToAnchor:toast.contentView.leadingAnchor constant:20],[l.trailingAnchor constraintEqualToAnchor:toast.contentView.trailingAnchor constant:-20],[l.topAnchor constraintEqualToAnchor:toast.contentView.topAnchor constant:9],[l.bottomAnchor constraintEqualToAnchor:toast.contentView.bottomAnchor constant:-9]]];
 // Layout once before animating; rotation only updates constraints, never replays entry.
 [host layoutIfNeeded];
 BOOL reduceMotion=UIAccessibilityIsReduceMotionEnabled();
 toast.alpha=0;toast.transform=reduceMotion?CGAffineTransformIdentity:CGAffineTransformMakeScale(.88,.88);
 [UIView animateWithDuration:.20 delay:0 options:UIViewAnimationOptionCurveEaseOut|UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowUserInteraction animations:^{toast.alpha=1;toast.transform=CGAffineTransformIdentity;} completion:nil];
 // Preserve the existing three-second dismissal deadline, independent of entry completion.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC),dispatch_get_main_queue(),^{
  if(activeFeedbackToast!=toast)return;
  BOOL reduceMotionNow=UIAccessibilityIsReduceMotionEnabled();
  [UIView animateWithDuration:.16 delay:0 options:UIViewAnimationOptionCurveEaseIn|UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowUserInteraction animations:^{toast.alpha=0;toast.transform=reduceMotionNow?CGAffineTransformIdentity:CGAffineTransformMakeScale(.9,.9);} completion:^(BOOL finished){
   (void)finished;if(activeFeedbackToast!=toast)return;
   activeFeedbackToast=nil;[toast removeFromSuperview];
  }];
 });return YES;
}
static void Feedback(NSString *message,BOOL error){
 if(!NotificationsEnabled())return;
 uint64_t ticket=(uint64_t)(NSDate.date.timeIntervalSince1970*1e9);
 NSDictionary *event=@{@"feedbackID":@(ticket),@"feedbackMessage":message,@"feedbackError":@(error)};
 Publish(event);notify_post(feedbackName);
 // Preferences acknowledges only after rendering; otherwise SpringBoard owns the single result.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
 int token=-1;uint64_t acknowledged=0;
 if(notify_register_check(feedbackAckName,&token)==NOTIFY_STATUS_OK){notify_get_state(token,&acknowledged);notify_cancel(token);}
 if(acknowledged!=ticket)ShowFeedback(event);
 });
}
static void Admit(NSUInteger mask,BOOL manual);
static void Reconfigure(void);
static void Run(NSUInteger mask,BOOL lockSource){NSDictionary *before=Metrics();__block BOOL failed=NO;uint64_t ticket=generation;NSUInteger stages=__builtin_popcount((unsigned)mask);dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{NSUInteger stage=0;for(NSUInteger i=0;i<3;i++){if(!(mask&(1u<<i)))continue;if(ticket!=__atomic_load_n(&generation,__ATOMIC_RELAXED)){failed=YES;break;}NSString *helper=[Root() stringByAppendingPathComponent:@"usr/libexec/insulation-memory-worker"];struct stat sb={0};if(!helper||lstat(helper.fileSystemRepresentation,&sb)||!S_ISREG(sb.st_mode)||sb.st_uid!=0||(sb.st_mode&0022)||!(sb.st_mode&S_ISUID)){failed=YES;break;}int fds[2];if(pipe(fds)){failed=YES;break;}posix_spawn_file_actions_t actions;posix_spawn_file_actions_init(&actions);posix_spawn_file_actions_adddup2(&actions,fds[1],STDOUT_FILENO);posix_spawn_file_actions_addclose(&actions,fds[0]);posix_spawn_file_actions_addclose(&actions,fds[1]);const char *mode=i==0?"normal":i==1?"deep":"sb";char *args[]={(char *)helper.fileSystemRepresentation,(char *)mode,NULL};char *env[]={"PATH=/usr/bin:/bin",NULL};pid_t pid=0;int error=posix_spawn(&pid,args[0],&actions,NULL,args,env);posix_spawn_file_actions_destroy(&actions);close(fds[1]);if(error){close(fds[0]);failed=YES;break;}dispatch_sync(mq,^{child=pid;if(ticket!=generation)kill(pid,SIGTERM);});FILE *stream=fdopen(fds[0],"r");if(stream){char *line=NULL;size_t length=0;while(getline(&line,&length,stream)>0){NSData *data=[NSData dataWithBytes:line length:strlen(line)];NSDictionary *json=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];if([json isKindOfClass:NSDictionary.class]&&json[@"outcome"]){NSDictionary *record=[json copy];dispatch_async(mq,^{Publish(@{@"lastWorkerResult":record});});}if([json isKindOfClass:NSDictionary.class]&&[json[@"event"] isEqual:@"progress"]){double progress=(stage+MIN(.99,MAX(0,[json[@"progress"] doubleValue])))/stages;dispatch_async(mq,^{if(ticket==generation)Publish(@{@"progress":@(progress)});});}}free(line);fclose(stream);}else close(fds[0]);int result=0;pid_t waited;do{waited=waitpid(pid,&result,0);}while(waited<0&&errno==EINTR);if(waited<0)failed=YES;dispatch_sync(mq,^{child=0;});if(!WIFEXITED(result)||WEXITSTATUS(result)!=0)failed=YES;stage++;if(failed)break;}
 dispatch_async(mq,^{mbusy=NO;lastEnd=Now();Sample();Publish(@{@"busy":@NO,@"manual":@NO,@"progress":@0});if(ticket!=generation)failed=YES;NSNumber *a=before[@"availableBytes"],*b=ms[@"availableBytes"];NSString *result=failed?@"优化未完成":(a&&b?(a.unsignedLongLongValue==b.unsignedLongLongValue?@"优化完成：+0MB":[NSString stringWithFormat:@"优化完成：%+.3fMB",(b.doubleValue-a.doubleValue)/1048576.0]):@"优化结束，内存指标不可用");if(!a||!b)failed=YES;Publish(@{@"lastResult":result,@"lastError":@(failed)});if(!lockSource)Feedback(result,failed);Reconfigure();});});}
static void AdmitFromSource(NSUInteger mask,BOOL manual,BOOL lockSource){mask&=7;if(!mask||mbusy)return;NSDictionary *p=INCustomCPURead();double cooldown=(!p[@"memoryCooldownEnabled"]||[p[@"memoryCooldownEnabled"] boolValue])?Minutes(p,@"memoryCooldownMinutes",@"memoryCooldown",1)*60.0:0;if(!INMemoryCanAdmit((unsigned)mask,mbusy,manual,lastEnd,Now(),cooldown))return;mbusy=YES;__atomic_add_fetch(&generation,1,__ATOMIC_RELAXED);Publish(@{@"busy":@YES,@"manual":@(manual),@"progress":@0});Publish(@{@"source":lockSource?@"lock":(manual?@"manual":@"threshold")});Run(mask,lockSource);}
static void Admit(NSUInteger mask,BOOL manual){AdmitFromSource(mask,manual,NO);}
static void Tick(void){if(mbusy)return;Sample();NSDictionary *p=INCustomCPURead();NSUInteger mask=0;uint64_t available=Number(p,@"memoryAvailableMB",0),sb=Number(p,@"memorySBMB",0);if(available&&ms[@"availableBytes"]&&[ms[@"availableBytes"] unsignedLongLongValue]<available*1048576ULL)mask|=Number(p,@"memoryAvailableMask",0)&7;if(sb&&ms[@"sbPhysBytes"]&&[ms[@"sbPhysBytes"] unsignedLongLongValue]>sb*1048576ULL)mask|=Number(p,@"memorySBMask",0)&7;NSUInteger fresh=mask&~thresholdLatched;thresholdLatched=mask;Admit(fresh,NO);}
static void Reconfigure(void){NSDictionary *p=INCustomCPURead();BOOL thresholds=(Number(p,@"memoryAvailableMB",0)&&(Number(p,@"memoryAvailableMask",0)&7))||(Number(p,@"memorySBMB",0)&&(Number(p,@"memorySBMask",0)&7));BOOL needed=subscribers||thresholds;if(sampler){dispatch_source_cancel(sampler);sampler=nil;}if(needed){sampler=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,mq);uint64_t seconds=subscribers?5:15;dispatch_source_set_timer(sampler,dispatch_time(DISPATCH_TIME_NOW,seconds*NSEC_PER_SEC),seconds*NSEC_PER_SEC,NSEC_PER_SEC);dispatch_source_set_event_handler(sampler,^{Tick();});dispatch_resume(sampler);} }
void INMemoryRequest(NSUInteger mask){if(mask<1||mask>7)return;int t=-1;if(notify_register_check("hua.insulationhelper.memory.manual",&t)==NOTIFY_STATUS_OK){notify_set_state(t,mask);notify_post("hua.insulationhelper.memory.manual");notify_cancel(t);}}
NSDictionary *INMemoryStatus(void){NSDictionary *d=[NSDictionary dictionaryWithContentsOfFile:StatePath()];return [d isKindOfClass:NSDictionary.class]?d:@{};}
void INMemorySetUIVisible(BOOL visible){mvisible=visible;notify_post(visible?"hua.insulationhelper.memory.ui.open":"hua.insulationhelper.memory.ui.close");}
__attribute__((constructor)) static void InstallMemory(void){@autoreleasepool{BOOL spring=[NSProcessInfo.processInfo.processName isEqual:@"SpringBoard"];if(!spring){if([NSProcessInfo.processInfo.processName isEqual:@"Preferences"]){
 notify_register_dispatch(statusName,&st,dispatch_get_main_queue(),^(int token){(void)token;if(mvisible)[[NSNotificationCenter defaultCenter] postNotificationName:@"INMemoryStatusChanged" object:nil];});
 static int feedbackToken=-1;
 notify_register_dispatch(feedbackName,&feedbackToken,dispatch_get_main_queue(),^(int t){(void)t;
 if(UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
 NSDictionary *event=INMemoryStatus();
 // Ignore stale/coalesced results; no launch-time replay.
 uint64_t ticket=[event[@"feedbackID"] unsignedLongLongValue],now=(uint64_t)(NSDate.date.timeIntervalSince1970*1e9);
 if(!ticket||now<ticket||now-ticket>300*NSEC_PER_MSEC)return;
 if(ShowFeedback(event)){int ack=-1;if(notify_register_check(feedbackAckName,&ack)==NOTIFY_STATUS_OK){notify_set_state(ack,ticket);notify_cancel(ack);}}
 });}return;}mq=dispatch_queue_create("hua.insulationhelper.memory",DISPATCH_QUEUE_SERIAL);ms=@{};
 static int manual=-1,lock=-1,prefs=-1,open=-1,closeToken=-1,phase=-1,final=-1,ack=-1,finalAck=-1;
 notify_register_check("hua.insulationhelper.memory.sb.ack",&ack);notify_register_check("hua.insulationhelper.memory.sb.final.ack",&finalAck);
 void(^cache)(BOOL,int)=^(BOOL initial,int token){dispatch_async(dispatch_get_main_queue(),^{@try{if(initial)[NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidReceiveMemoryWarningNotification object:UIApplication.sharedApplication];[NSURLCache.sharedURLCache removeAllCachedResponses];int(*releaseSQLite)(int)=dlsym(RTLD_DEFAULT,"sqlite3_release_memory");if(releaseSQLite)releaseSQLite(INT_MAX);malloc_zone_pressure_relief(NULL,0);notify_set_state(token,(uint64_t)(Now()*1e9));}@catch(NSException *e){(void)e;}});};
 notify_register_dispatch("hua.insulationhelper.memory.sb.request",&phase,mq,^(int t){(void)t;if(mbusy)cache(YES,ack);});notify_register_dispatch("hua.insulationhelper.memory.sb.final.request",&final,mq,^(int t){(void)t;if(mbusy)cache(NO,finalAck);});
 notify_register_dispatch("hua.insulationhelper.memory.manual",&manual,mq,^(int t){uint64_t mask=0;if(!notify_get_state(t,&mask)&&mask<=7)Admit(mask,YES);});
 notify_register_dispatch(INCustomCPUNotification,&prefs,mq,^(int t){(void)t;Reconfigure();});
 notify_register_dispatch("hua.insulationhelper.memory.ui.open",&open,mq,^(int t){(void)t;subscribers=1;Sample();Reconfigure();});notify_register_dispatch("hua.insulationhelper.memory.ui.close",&closeToken,mq,^(int t){(void)t;subscribers=0;Reconfigure();});
 notify_register_dispatch("com.apple.springboard.lockstate",&lock,mq,^(int t){uint64_t state=0;if(notify_get_state(t,&state))return;BOOL locked=state!=0;if(locked==mlocked)return;mlocked=locked;lockGeneration++;if(!locked){mlockUsed=NO;if(mbusy){__atomic_add_fetch(&generation,1,__ATOMIC_RELAXED);if(child)kill(child,SIGTERM);}notify_post("hua.insulationhelper.memory.cancel");return;}NSDictionary *p=INCustomCPURead();uint64_t minutes=Minutes(p,@"memoryLockMinutes",@"memoryLockSeconds",0),ticket=lockGeneration;if(!minutes||!(Number(p,@"memoryLockMask",0)&7))return;dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)minutes*60*NSEC_PER_SEC),mq,^{if(!mlocked||mlockUsed||ticket!=lockGeneration)return;mlockUsed=YES;AdmitFromSource(Number(INCustomCPURead(),@"memoryLockMask",0)&7,NO,YES);});});
 dispatch_async(mq,^{uint64_t state=0;notify_get_state(lock,&state);mlocked=state!=0;mlockUsed=mlocked;Sample();Reconfigure();});}}
