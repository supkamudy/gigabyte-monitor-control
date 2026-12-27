#ifndef SCREEN_DDC_H
#define SCREEN_DDC_H
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Serialize every call except DDCIsUniqueConnection on one queue.
// Values and maxima are raw DDC units.
enum {
    DDCNoMonitor = -1,
    DDCAmbiguous = -2,
    DDCUnavailable = -3,
    DDCInvalid = -4,
    DDCUnsupported = -5,
    DDCTransport = -6
};

// A scan clears the selected display and its read history. Returns the
// number of external GBT displays, zero if absent, or a negative error.
// Indices and name pointers expire at the next scan or disconnect.
int DDCScan(void);
uint64_t DDCRegistryID(int index);
// Nonzero process-local generation. Changes after a missing scan or EDID change.
uint64_t DDCIdentity(int index);
// Thread-safe, read-only check for desktop mode changes. Returns zero on
// ambiguity, invalidation, or a concurrent scan. Does not change selection.
int DDCIsUniqueConnection(uint64_t registryID, uint32_t product, uint64_t identity);
uint32_t DDCProductID(int index);
const char *DDCModelName(int index);  // Empty if the EDID has no usable name.
int DDCExtended(int index);
int DDCSelect(int index);            // 0 on success, negative on error.
int DDCConnect(void);                // Scan and select only if unique.
void DDCDisconnect(void);

int DDCGet(int feature, int *maximum);
// Generic writes require a valid read of this feature on this selection.
// Success means a single request was sent. Read back settings after the
// display settles. Never automatically replay a button action.
int DDCSet(int feature, int value);

#ifdef __cplusplus
}
#endif
#endif
