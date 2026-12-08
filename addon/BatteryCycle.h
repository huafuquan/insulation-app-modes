#pragma once
#include <stdbool.h>
#include <math.h>
// Pure production transition, shared verbatim by Observer and native tests.
typedef struct { bool low, high; int lowThreshold, highThreshold; } INBatteryCycle;
static inline void INBatteryCycleStep(INBatteryCycle *s, bool enabled,
 bool lowValid, int low, bool highValid, int high, float level, bool manual) {
 bool known=isfinite(level) && level>=0 && level<=1;
 bool lowHit=enabled && lowValid && low>0 && known && level<(float)low/100.0f;
 // Strict high interval; equality exits suppression just like a lower level.
 bool highHit=enabled && highValid && high>0 && known && level>(float)high/100.0f;
 if (!enabled || !lowValid || low<=0 || s->lowThreshold!=low || (known && !lowHit)) s->low=false;
 if (!enabled || !highValid || high<=0 || s->highThreshold!=high || (known && !highHit)) s->high=false;
 s->lowThreshold=low; s->highThreshold=high;
 // Unknown is not an observed exit: retain existing suppression, suppress no new rule.
 if (manual) { if(lowHit)s->low=true; if(highHit)s->high=true; }
}
