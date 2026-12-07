#pragma once
#include <stdint.h>
#include <time.h>
// Observer publishes every <=3 seconds, and immediately on foreground/config change.
// Single atomic Darwin notify state: high 32 bits Unix publish seconds, low byte mode.
// 0=follow original global; 1=off; 2=lowPower; 3=fullPower. Reserved bits must be zero.
#define IN_RUNTIME_NOTIFY "com.doimty.insulation.custom.runtime.v1"
#define IN_RUNTIME_TTL 12u
static inline uint64_t INRuntimePack(uint32_t unixSeconds, unsigned mode) {
    return ((uint64_t)unixSeconds << 32) | (mode <= 3 ? mode : 0);
}
static inline unsigned INRuntimeMode(uint64_t state, uint32_t now) {
    uint32_t stamp = (uint32_t)(state >> 32);
    if ((state & 0xfffffffcULL) || stamp > now || now - stamp >= IN_RUNTIME_TTL) return 0;
    return (unsigned)(state & 3);
}
