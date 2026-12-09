#pragma once
#import <Foundation/Foundation.h>
#include <sys/file.h>
#include <fcntl.h>
#include <unistd.h>
// Lock the stable Preferences directory, never the atomically replaced plist inode.
static NSString *INStorePath(NSString *dir) { return [dir stringByAppendingPathComponent:@"hua.insulationhelper.plist"]; }
static NSDictionary *INStoreDisk(NSString *path, BOOL *ok) {
 NSData *data=[NSData dataWithContentsOfFile:path];
 id d=data?[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL]:nil;
 *ok=(!data && ![[NSFileManager defaultManager] fileExistsAtPath:path]) || [d isKindOfClass:NSDictionary.class];
 return [d isKindOfClass:NSDictionary.class]?[d copy]:@{};
}
static BOOL INStoreTransactionChanged(NSString *dir, void (^mutation)(NSMutableDictionary *), BOOL *changed) {
 if(changed)*changed=NO;
 int fd=open(dir.fileSystemRepresentation,O_RDONLY); if(fd<0)return NO;
 if(flock(fd,LOCK_EX)!=0){close(fd);return NO;}
 BOOL ok=NO;
 @try {
  BOOL valid; NSDictionary *disk=INStoreDisk(INStorePath(dir),&valid);
  if(valid){
   NSMutableDictionary *next=[disk mutableCopy];
   // New final configuration wins. Legacy dictionaries and unknown keys survive.
   NSArray *names=@[@"com.doimty.insulation-customcpu.plist",@"com.doimty.insulation-appmode6-state.plist",@"com.doimty.insulation-battery-cycle-v1.plist",@"com.doimty.insulation-manual-intent-v1.plist"];
   NSArray *keys=@[@"",@"appmode6State",@"batteryCycleV1",@"manualIntentV1"];
   BOOL migrationValid=YES;
   if(![next[@"insulationHelperStoreProtocol"] isEqual:@31]) for(NSUInteger i=0;i<names.count;i++){
    NSString *old=[dir stringByAppendingPathComponent:names[i]];
    if(![[NSFileManager defaultManager] fileExistsAtPath:old])continue;
    BOOL good; NSDictionary *legacy=INStoreDisk(old,&good);
    if(!good){migrationValid=NO;continue;}
    if(i==0){for(id key in legacy)if(!next[key])next[key]=legacy[key];}
    else if(!next[keys[i]])next[keys[i]]=legacy;
   }
   // Never destroy legacy files here: d78/old injected writers may still exist.
   // Cleanup is a separate, explicitly quiesced paired-upgrade operation.
   if(migrationValid)next[@"insulationHelperStoreProtocol"]=@31;
   mutation(next);
   if([next isEqual:disk]) { ok=YES; }
   else {
   ok=[next writeToFile:INStorePath(dir) atomically:YES];
   if(ok){BOOL good; NSDictionary *readback=INStoreDisk(INStorePath(dir),&good);ok=good && [readback isEqual:next];}
   if(ok && changed)*changed=YES;
   }
  }
 } @finally {flock(fd,LOCK_UN);close(fd);}
 return ok;
}
static BOOL INStoreTransaction(NSString *dir, void (^mutation)(NSMutableDictionary *)) {
 return INStoreTransactionChanged(dir,mutation,NULL);
}
static NSDictionary *INStoreRead(NSString *dir) {
 // Atomic replacement makes a successfully parsed, migrated file an immutable snapshot.
 // Never acquire a writer lock or rewrite a valid protocol-31 snapshot.
 BOOL valid; NSDictionary *disk=INStoreDisk(INStorePath(dir),&valid);
 if(!valid)return nil; // Never overwrite a corrupt or unreadable final file.
 if([disk[@"insulationHelperStoreProtocol"] isEqual:@31])return disk;
 if(!INStoreTransaction(dir,^(NSMutableDictionary *d){(void)d;}))return nil;
 disk=INStoreDisk(INStorePath(dir),&valid);return valid?disk:nil;
}
