// Production state machine. Pure C, shared verbatim by the native harness.
#ifndef IN_WIFI_STATE_H
#define IN_WIFI_STATE_H
#include <stdbool.h>
#include <stdint.h>
typedef struct {
 bool enabled, dirty, pending;
 uint64_t generation;
 unsigned phase;
 int wanted;
} INWiFiState;
enum { INWiFiNone, INWiFiSettle, INWiFiWrite, INWiFiVerify, INWiFiVerified, INWiFiFailed };
static inline void INWiFiStateEnable(INWiFiState *s, bool enabled) {
 ++s->generation; s->enabled=enabled; s->dirty=false; s->pending=false; s->phase=0;
}
static inline uint64_t INWiFiStateEvent(INWiFiState *s) {
 if(!s->enabled)return 0;
 ++s->generation; s->dirty=true; s->pending=true; s->phase=0;
 return s->generation;
}
static inline bool INWiFiStateValid(INWiFiState *s,uint64_t ticket) {
 return s->enabled && s->pending && ticket==s->generation;
}
// One trailing-edge snapshot after every latest event. No first/second-sample
// mismatch exit: the latest authoritative sample determines the final target.
static inline int INWiFiStateSettle(INWiFiState *s,uint64_t ticket,int wifi,int data) {
 if(!INWiFiStateValid(s,ticket) || s->phase)return INWiFiNone;
 s->dirty=false;
 if((wifi!=0 && wifi!=1) || (data!=0 && data!=1)){s->pending=false;return INWiFiNone;}
 s->wanted=wifi?0:1;
 if(s->wanted==data){s->pending=false;return INWiFiVerified;}
 s->phase=1; return INWiFiWrite;
}
// Exactly two bounded readbacks; never rewrite blindly or start periodic polling.
static inline int INWiFiStateReadback(INWiFiState *s,uint64_t ticket,int wifi,int data) {
 if(!INWiFiStateValid(s,ticket) || !s->phase)return INWiFiNone;
 if(wifi<0 || wifi>1 || (wifi?0:1)!=s->wanted){s->pending=false;return INWiFiFailed;}
 if(data==s->wanted){s->pending=false;return INWiFiVerified;}
 if(s->phase++<2)return INWiFiVerify;
 s->pending=false;return INWiFiFailed;
}
#endif
