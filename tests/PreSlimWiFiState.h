// Production state machine. Pure C, shared verbatim by the native harness.
#ifndef OldIN_WIFI_STATE_H
#define OldIN_WIFI_STATE_H
#include <stdbool.h>
#include <stdint.h>
typedef struct {
 bool enabled, dirty, pending;
 uint64_t generation;
 unsigned phase;
 int wanted;
} OldINWiFiState;
enum { OldINWiFiNone, OldINWiFiSettle, OldINWiFiWrite, OldINWiFiVerify, OldINWiFiVerified, OldINWiFiFailed };
static inline void OldINWiFiStateEnable(OldINWiFiState *s, bool enabled) {
 ++s->generation; s->enabled=enabled; s->dirty=false; s->pending=false; s->phase=0;
}
static inline uint64_t OldINWiFiStateEvent(OldINWiFiState *s) {
 if(!s->enabled)return 0;
 ++s->generation; s->dirty=true; s->pending=true; s->phase=0;
 return s->generation;
}
static inline bool OldINWiFiStateValid(OldINWiFiState *s,uint64_t ticket) {
 return s->enabled && s->pending && ticket==s->generation;
}
// One trailing-edge snapshot after every latest event. No first/second-sample
// mismatch exit: the latest authoritative sample determines the final target.
static inline int OldINWiFiStateSettle(OldINWiFiState *s,uint64_t ticket,int wifi,int data) {
 if(!OldINWiFiStateValid(s,ticket) || s->phase)return OldINWiFiNone;
 s->dirty=false;
 if((wifi!=0 && wifi!=1) || (data!=0 && data!=1)){s->pending=false;return OldINWiFiNone;}
 s->wanted=wifi?0:1;
 if(s->wanted==data){s->pending=false;return OldINWiFiVerified;}
 s->phase=1; return OldINWiFiWrite;
}
// Exactly two bounded readbacks; never rewrite blindly or start periodic polling.
static inline int OldINWiFiStateReadback(OldINWiFiState *s,uint64_t ticket,int wifi,int data) {
 if(!OldINWiFiStateValid(s,ticket) || !s->phase)return OldINWiFiNone;
 if(wifi<0 || wifi>1 || (wifi?0:1)!=s->wanted){s->pending=false;return OldINWiFiFailed;}
 if(data==s->wanted){s->pending=false;return OldINWiFiVerified;}
 if(s->phase++<2)return OldINWiFiVerify;
 s->pending=false;return OldINWiFiFailed;
}
#endif
