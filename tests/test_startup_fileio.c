#include <assert.h>
#include <stdlib.h>
#include <stdio.h>
#include "../addon/StartupFileIO.h"
int main(void) {
 char name[]="/tmp/insulation-save-XXXXXX"; int fd=mkstemp(name); assert(fd>=0);
 assert(fchmod(fd,0640)==0); struct stat before,after; assert(fstat(fd,&before)==0);
 int observer=open(name,O_RDONLY); assert(observer>=0);
 assert(INStartupWriteBytes(fd,"original-long",13));
 assert(INStartupWriteBytes(fd,"new",3));
 char bytes[4]={0}; assert(INStartupReadBytes(observer,bytes,3)); assert(strcmp(bytes,"new")==0);
 assert(fstat(fd,&after)==0); assert(after.st_ino==before.st_ino && after.st_dev==before.st_dev);
 assert(after.st_uid==before.st_uid && after.st_gid==before.st_gid && (after.st_mode&07777)==0640 && after.st_size==3);
 assert(!INStartupWriteBytes(observer,"bad",3)); assert(!INStartupReadBytes(observer,bytes,4));
 assert(flock(fd,LOCK_EX|LOCK_NB)==0); int competing=open(name,O_RDWR); assert(competing>=0); assert(flock(competing,LOCK_EX|LOCK_NB)!=0);
 close(competing); close(observer); close(fd); unlink(name);
 puts("PASS production file IO: truncate, readback through original FD, inode/uid/gid/mode, read-only failure, short-read failure, competing lock"); return 0;
}
