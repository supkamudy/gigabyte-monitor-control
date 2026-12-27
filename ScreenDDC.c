// Apple Silicon, external GIGABYTE monitors. Only numeric DDC/CI queries and selected settings.
// The app serializes access and owns all user confirmations.
#include "ScreenDDC.h"

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>
#include <unistd.h>

// Private IOKit exports. Keep the app loadable if a future OS removes them.
#define OPTIONAL_API __attribute__((weak_import))
extern CFTypeRef IOAVServiceCreateWithService(CFAllocatorRef, io_service_t) OPTIONAL_API;
extern IOReturn IOAVServiceCopyEDID(CFTypeRef, CFDataRef *) OPTIONAL_API;
extern IOReturn IOAVServiceReadI2C(CFTypeRef, uint32_t, uint32_t, void *, uint32_t) OPTIONAL_API;
extern IOReturn IOAVServiceWriteI2C(CFTypeRef, uint32_t, uint32_t, const void *, uint32_t) OPTIONAL_API;

enum { monitorAddress = 0x37, hostAddress = 0x51, edidSize = 128, maxDisplays = 32 };
typedef struct {
    CFTypeRef av;
    uint64_t registryID;
    uint64_t identity;
    uint8_t base[edidSize];
    CFDataRef extensions;
    char name[14];
    bool extended;
} Target;

typedef struct {
    Target items[maxDisplays];
    int count;
} TargetList;

// Only the DDC queue mutates the published list. The desktop mode thread
// copies one identity under lock, then uses separate, temporary AV services.
static TargetList scanned;
static pthread_mutex_t scanLock = PTHREAD_MUTEX_INITIALIZER;
static uint64_t revision;
static uint64_t generation;
static Target *current;
// Nonzero only after a valid read in the current selection.
static uint8_t ceilings[256];

static bool matchesEDID(const uint8_t *bytes, size_t length) {
    static const uint8_t prefix[] = {
        0x00,0xff,0xff,0xff,0xff,0xff,0xff,0x00, 0x1c,0x54 // GBT
    };
    if (!bytes || length < edidSize || memcmp(bytes, prefix, sizeof prefix)) return false;
    uint8_t sum = 0;
    for (int i = 0; i < edidSize; ++i) sum += bytes[i];
    return sum == 0;
}

static uint32_t productID(const Target *t) {
    return t->base[10] | ((uint32_t)t->base[11] << 8);
}

// Only use a single display-name descriptor. Never expose the serial number
// or treat an arbitrary EDID text field as an extended model identifier.
static void identify(Target *t) {
    t->name[0] = 0;
    t->extended = false;
    const uint8_t *name = NULL;
    for (int start = 54; start <= 108; start += 18) {
        const uint8_t *d = t->base + start;
        if (d[0] || d[1] || d[2] || d[3] != 0xfc || d[4]) continue;
        if (name) return;
        name = d + 5;
    }
    if (!name) return;
    int end = 13;
    while (end && (name[end-1] == ' ' || name[end-1] == '\n' || name[end-1] == 0)) --end;
    for (int i = 0; i < end; ++i)
        if (name[i] < 0x20 || name[i] > 0x7e) return;
    memcpy(t->name, name, end);
    t->name[end] = 0;
    t->extended = productID(t) == 0x3219 && strcmp(t->name, "MO32U24") == 0;
}

static bool readIdentity(CFTypeRef av, Target *t) {
    CFDataRef data = NULL;
    IOReturn status = IOAVServiceCopyEDID(av, &data);
    bool ok = status == kIOReturnSuccess && data &&
              CFGetTypeID(data) == CFDataGetTypeID() &&
              matchesEDID(CFDataGetBytePtr(data), (size_t)CFDataGetLength(data));
    if (ok) {
        const uint8_t *bytes = CFDataGetBytePtr(data);
        memcpy(t->base, bytes, edidSize);
        CFIndex extra = CFDataGetLength(data) - edidSize;
        if (extra > 0) {
            t->extensions = CFDataCreate(NULL, bytes + edidSize, extra);
            if (!t->extensions) ok = false;
        }
    }
    if (data) CFRelease(data);
    return ok;
}

static void releaseTarget(Target *t) {
    if (t->av) CFRelease(t->av);
    if (t->extensions) CFRelease(t->extensions);
    *t = (Target){0};
}

static void releaseList(TargetList *list) {
    for (int i = 0; i < list->count; ++i) releaseTarget(&list->items[i]);
    list->count = 0;
}

static bool sameTarget(const Target *a, const Target *b) {
    return a && b && a->registryID == b->registryID &&
           !memcmp(a->base, b->base, edidSize) &&
           (a->extensions == b->extensions ||
            (a->extensions && b->extensions && CFEqual(a->extensions, b->extensions)));
}

static void deselect(void) {
    current = NULL;
    memset(ceilings, 0, sizeof ceilings);
}

// Withdraw the snapshot before touching the hardware. Keep the old EDIDs
// only until the next generation has been assigned.
static TargetList withdraw(void) {
    deselect();
    pthread_mutex_lock(&scanLock);
    TargetList old = scanned;
    scanned = (TargetList){0};
    ++revision;
    pthread_mutex_unlock(&scanLock);
    for (int i = 0; i < old.count; ++i) {
        if (old.items[i].av) CFRelease(old.items[i].av);
        old.items[i].av = NULL;
    }
    return old;
}

static void publish(TargetList *next, const TargetList *old) {
    for (int i = 0; i < next->count; ++i) {
        Target *item = &next->items[i];
        item->identity = 0;
        for (int j = 0; j < old->count; ++j) {
            if (sameTarget(item, &old->items[j])) {
                item->identity = old->items[j].identity;
                break;
            }
        }
        if (!item->identity) item->identity = ++generation;
    }
    pthread_mutex_lock(&scanLock);
    scanned = *next;
    next->count = 0; // transfer ownership
    pthread_mutex_unlock(&scanLock);
}

void DDCDisconnect(void) {
    TargetList old = withdraw();
    releaseList(&old);
}

static bool isExternal(io_service_t service) {
    CFTypeRef location = IORegistryEntryCreateCFProperty(service, CFSTR("Location"), NULL, 0);
    bool external = location && CFEqual(location, CFSTR("External"));
    if (location) CFRelease(location);
    return external;
}

// Keep the order stable across scans of the same connected devices. Equal
// model names are fine; duplicate registry entries are ambiguous.
static bool addTarget(TargetList *list, Target candidate) {
    if (list->count >= maxDisplays || !candidate.registryID) return false;
    int at = 0;
    while (at < list->count && list->items[at].registryID < candidate.registryID) ++at;
    if (at < list->count && list->items[at].registryID == candidate.registryID) return false;
    identify(&candidate);
    if (at < list->count)
        memmove(list->items + at + 1, list->items + at, (list->count - at) * sizeof(Target));
    list->items[at] = candidate;
    ++list->count;
    return true;
}

static int enumerate(TargetList *list) {
    if (!IOAVServiceCreateWithService || !IOAVServiceCopyEDID ||
        !IOAVServiceReadI2C || !IOAVServiceWriteI2C) return DDCUnavailable;

    io_iterator_t it = IO_OBJECT_NULL;
    CFMutableDictionaryRef match = IOServiceMatching("DCPAVServiceProxy");
    if (!match || IOServiceGetMatchingServices(kIOMainPortDefault, match, &it) != KERN_SUCCESS)
        return DDCNoMonitor;

    int status = 0;
    io_service_t service;
    while ((service = IOIteratorNext(it)) != IO_OBJECT_NULL) {
        Target candidate = {0};
        if (isExternal(service) &&
            IORegistryEntryGetRegistryEntryID(service, &candidate.registryID) == KERN_SUCCESS)
            candidate.av = IOAVServiceCreateWithService(NULL, service);
        IOObjectRelease(service);
        if (!candidate.av) continue;
        if (!readIdentity(candidate.av, &candidate)) {
            releaseTarget(&candidate);
            continue;
        }
        if (!addTarget(list, candidate)) {
            releaseTarget(&candidate);
            status = DDCAmbiguous;
            break;
        }
    }
    if (!IOIteratorIsValid(it)) status = DDCNoMonitor;
    IOObjectRelease(it);
    if (status) releaseList(list);
    return status ? status : list->count;
}

int DDCScan(void) {
    TargetList old = withdraw();
    TargetList next = {0};
    int count = enumerate(&next);
    if (count > 0) publish(&next, &old);
    releaseList(&old);
    return count;
}

static const Target *uniqueProduct(const TargetList *list, uint32_t product) {
    const Target *match = NULL;
    for (int i = 0; i < list->count; ++i) {
        if (productID(&list->items[i]) != product) continue;
        if (match) return NULL;
        match = &list->items[i];
    }
    return match;
}

static bool copyExpected(uint64_t registryID, uint32_t product, uint64_t identity,
                         Target *expected, uint64_t *version) {
    pthread_mutex_lock(&scanLock);
    const Target *item = uniqueProduct(&scanned, product);
    bool ok = item && identity && item->identity == identity && item->registryID == registryID;
    if (ok) {
        *expected = *item;
        expected->av = NULL;
        if (expected->extensions) CFRetain(expected->extensions);
        *version = revision;
    }
    pthread_mutex_unlock(&scanLock);
    return ok;
}

static bool matchesLive(const Target *expected, const TargetList *live, uint64_t version) {
    const Target *now = uniqueProduct(live, productID(expected));
    if (!sameTarget(expected, now)) return false;
    pthread_mutex_lock(&scanLock);
    bool ok = version == revision;
    pthread_mutex_unlock(&scanLock);
    return ok;
}

int DDCIsUniqueConnection(uint64_t registryID, uint32_t product, uint64_t identity) {
    Target expected;
    uint64_t version;
    if (!copyExpected(registryID, product, identity, &expected, &version)) return 0;
    TargetList live = {0};
    bool ok = enumerate(&live) > 0 && matchesLive(&expected, &live, version);
    releaseList(&live);
    releaseTarget(&expected);
    return ok;
}

static Target *atIndex(int index) {
    return index >= 0 && index < scanned.count ? &scanned.items[index] : NULL;
}

uint64_t DDCRegistryID(int index) {
    const Target *t = atIndex(index);
    return t ? t->registryID : 0;
}

uint64_t DDCIdentity(int index) {
    const Target *t = atIndex(index);
    return t ? t->identity : 0;
}

uint32_t DDCProductID(int index) {
    const Target *t = atIndex(index);
    return t ? productID(t) : 0;
}

const char *DDCModelName(int index) {
    const Target *t = atIndex(index);
    return t ? t->name : "";
}

int DDCExtended(int index) {
    const Target *t = atIndex(index);
    return t && t->extended;
}

// Recheck the *selected* proxy against the scan snapshot without ever
// searching for a replacement by name, product code or display order.
static int revalidate(void) {
    if (!current || !current->identity) {
        deselect();
        return DDCNoMonitor;
    }
    CFMutableDictionaryRef match = IORegistryEntryIDMatching(current->registryID);
    io_service_t service = match ? IOServiceGetMatchingService(kIOMainPortDefault, match) : 0;
    Target now = {0};
    bool ok = service && isExternal(service) &&
              IORegistryEntryGetRegistryEntryID(service, &now.registryID) == KERN_SUCCESS &&
              readIdentity(current->av, &now) && sameTarget(current, &now);
    releaseTarget(&now);
    if (service) IOObjectRelease(service);
    if (!ok) {
        pthread_mutex_lock(&scanLock);
        current->identity = 0;
        ++revision;
        pthread_mutex_unlock(&scanLock);
        deselect();
    }
    return ok ? 0 : DDCNoMonitor;
}

int DDCSelect(int index) {
    deselect();
    current = atIndex(index);
    return revalidate();
}

int DDCConnect(void) {
    int count = DDCScan();
    if (count < 0) return count;
    if (count == 0) return DDCNoMonitor;
    return count == 1 ? DDCSelect(0) : DDCAmbiguous;
}

static bool extendedWritable(int feature, int value) {
    if (value < 0 || value > 255) return false;
    if (feature >= 0xe073 && feature <= 0xe07e) return value <= 100;
    switch (feature) {
        case 0x10: case 0x12: case 0x62: case 0x16: case 0x18: case 0x1a:
        case 0xe004: case 0xe005: case 0xe006: return value <= 100;
        case 0x14: return value == 4 || value == 5 || value == 7 ||
                          value == 8 || value == 11;
        case 0x60: return value >= 0x0f && value <= 0x12;
        case 0x8d: return value == 1 || value == 2;
        case 0x87: case 0xe00b: case 0xe02c: return value <= 10;
        case 0xe002: return value <= 15;
        case 0xe008: return value <= 20;
        case 0xe003: case 0xe007: case 0xe02f: case 0xe030: return value <= 5;
        case 0xe00d: case 0xe037: return value <= 4;
        case 0xe00f: case 0xe015: case 0xe02d:
        case 0xe06b: case 0xe06c: return value <= 3;
        case 0xe00e: case 0xe014: case 0xe023:
        case 0xe02e: case 0xe031: return value <= 2;
        case 0xe00a: case 0xe00c: case 0xe013: case 0xe018: case 0xe019:
        case 0xe022: case 0xe027: case 0xe028: case 0xe069:
        case 0xe06a: return value <= 1;
        case 0xe010: case 0xe05f: case 0xe060: case 0xe061:
        case 0xe062: case 0xe063: return value == 1;
        case 0xe032: case 0xe033: case 0xe034: case 0xe035: return value <= 8;
        default: return false;
    }
}

static bool genericReadable(int feature) {
    switch (feature) {
        case 0x10: case 0x12: case 0x62: case 0x87: case 0x8d: case 0x60: return true;
        default: return false;
    }
}

// For generic panels, a positive protocol reply alone is insufficient.
// The input selector is informational and has no write ceiling.
static int genericReading(int feature, int value, int maximum) {
    if (!genericReadable(feature)) return DDCUnsupported;
    ceilings[feature] = 0;
    if (value < 0) return DDCUnsupported;
    if (feature == 0x60) return value;
    if (feature == 0x8d) {
        if (value != 1 && value != 2) return DDCUnsupported;
        ceilings[feature] = 2;
    } else {
        if (maximum < 1 || maximum > 100 || value > maximum) return DDCUnsupported;
        ceilings[feature] = (uint8_t)maximum;
    }
    return value;
}

static bool writable(const Target *target, int feature, int value) {
    if (!target) return false;
    if (target->extended) return extendedWritable(feature, value);
    return genericReadable(feature) && feature != 0x60 && ceilings[feature] &&
           value >= (feature == 0x8d ? 1 : 0) && value <= ceilings[feature];
}

static uint8_t checksum(uint8_t seed, const uint8_t *bytes, size_t count) {
    for (size_t i = 0; i < count; ++i) seed ^= bytes[i];
    return seed;
}

// IOAVService supplies the 7-bit target and host bytes separately. The DDC
// checksum still includes both the shifted target 0x6e and the sender 0x51.
static uint32_t packet(uint8_t *out, int feature, bool setting, int value) {
    uint32_t pos = 1;
    out[pos++] = setting ? 0x03 : 0x01;
    if (feature > 0xff) out[pos++] = 0xe0;
    out[pos++] = (uint8_t)feature;
    if (setting) {
        out[pos++] = (uint8_t)(value >> 8);
        out[pos++] = (uint8_t)value;
    }
    out[0] = (uint8_t)(0x80 | (pos - 1));
    out[pos] = checksum((monitorAddress << 1) ^ hostAddress, out, pos);
    return pos + 1;
}

static int number(const uint8_t *reply, size_t size, int feature, int *maximum) {
    if (size < 11 || reply[0] != 0x6e || reply[1] != 0x88 || reply[2] != 2 ||
        checksum(0x50, reply, 11) != 0) return DDCTransport;
    // Some panels resend a stale answer. Verify the entire echoed identifier.
    if (feature > 0xff ? (reply[4] != 0xe0 || reply[5] != (feature & 0xff))
                       : (reply[4] != feature)) return DDCTransport;
    if (reply[3] != 0) return DDCUnsupported;
    if (maximum) *maximum = (reply[6] << 8) | reply[7];
    return (reply[8] << 8) | reply[9];
}

static int acceptReply(const uint8_t *reply, size_t count, int feature, int *maximum) {
    int limit = 0;
    int value = number(reply, count, feature, &limit);
    if (value < 0) return value;
    if (!current->extended) {
        if (reply[5] != 0) return DDCUnsupported; // not a set parameter
        value = genericReading(feature, value, limit);
    }
    if (maximum && value >= 0) *maximum = limit;
    return value;
}

int DDCGet(int feature, int *maximum) {
    if (maximum) *maximum = 0;
    if (!((feature >= 0 && feature <= 0xff && feature != 0xe0) ||
          (feature >= 0xe000 && feature <= 0xe0ff))) return DDCInvalid;
    if (!current) return DDCNoMonitor;
    if (!current->extended) {
        if (!genericReadable(feature)) return DDCUnsupported;
        ceilings[feature] = 0;
    }
    uint8_t request[7];
    uint32_t length = packet(request, feature, false, 0);
    for (unsigned attempt = 0; attempt < 3; ++attempt) {
        uint8_t reply[38] = {0};
        uint32_t count = feature > 0xff ? sizeof reply : 11;
        usleep(45000);
        if (revalidate()) return DDCNoMonitor;
        if (IOAVServiceWriteI2C(current->av, monitorAddress, hostAddress, request, length))
            continue;
        usleep(55000 + 35000 * attempt);
        if (IOAVServiceReadI2C(current->av, monitorAddress, 0, reply, count)) continue;
        int value = acceptReply(reply, count, feature, maximum);
        if (value != DDCTransport) return value;
    }
    return DDCTransport;
}

int DDCSet(int feature, int value) {
    if (!current) return DDCNoMonitor;
    if (!writable(current, feature, value)) return DDCInvalid;
    uint8_t request[7];
    uint32_t length = packet(request, feature, true, value);
    usleep(45000);
    int status = revalidate();
    if (status) return status;
    IOReturn sent = IOAVServiceWriteI2C(current->av, monitorAddress, hostAddress, request, length);
    return sent == kIOReturnSuccess ? 0 : DDCTransport;
}
