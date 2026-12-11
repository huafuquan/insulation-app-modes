#ifndef IN_MEMORY_ADMISSION_POLICY_H
#define IN_MEMORY_ADMISSION_POLICY_H
#include <stdbool.h>
// lastEnd is updated by every completed batch, including manual batches.
// Busy always wins; only automatic requests observe the elapsed-time gate.
static inline bool INMemoryCanAdmit(unsigned mask, bool busy, bool manual,
                                   double lastEnd, double now, double cooldown) {
    if (!(mask & 7u) || busy) return false;
    return manual || lastEnd <= 0 || now - lastEnd >= cooldown;
}
#endif
