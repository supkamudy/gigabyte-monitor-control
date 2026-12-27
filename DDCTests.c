// Standalone test translation unit. Build without a second copy of ScreenDDC.c.
// clang -O2 -Wall -Wextra DDCTests.c -framework IOKit -framework CoreFoundation -o ddc-tests
// ./ddc-tests              -- offline unit tests, no device access
// ./ddc-tests --read       -- additionally query the physical monitor
//
// No test calls DDCSet. Packet fixtures are checked in memory only.
#include <assert.h>
#include <stdio.h>
#include "ScreenDDC.c"

static void repair(uint8_t *base) {
    base[127] = 0;
    for (int i = 0; i < 127; ++i) base[127] -= base[i];
}

static Target fixture(uint64_t id, uint16_t product, const char *name) {
    Target t = { .registryID = id, .base = {
        0x00,0xff,0xff,0xff,0xff,0xff,0xff,0x00, 0x1c,0x54
    }};
    t.base[10] = product & 0xff;
    t.base[11] = product >> 8;
    if (name) {
        assert(strlen(name) <= 13);
        t.base[111] = 0xfc;
        memcpy(t.base + 113, name, strlen(name));
    }
    repair(t.base);
    assert(matchesEDID(t.base, sizeof t.base));
    identify(&t);
    return t;
}

static void identityTests(void) {
    Target mo = fixture(10, 0x3219, "MO32U24\n     ");
    assert(mo.extended && !strcmp(mo.name, "MO32U24"));
    uint8_t *base = mo.base;
    assert(!matchesEDID(NULL, 128) && !matchesEDID(base, 127));
    base[20] ^= 1;
    assert(!matchesEDID(base, 128));
    base[8] ^= 2;
    repair(base);
    assert(!matchesEDID(base, 128));
    base[8] ^= 2;
    base[0] ^= 1;
    repair(base);
    assert(!matchesEDID(base, 128));
    assert(!fixture(10, 0x1234, "MO32U24").extended);
    assert(!fixture(10, 0x3219, "MO32U24A").extended);
    assert(!fixture(10, 0x3219, NULL).extended);
    assert(!fixture(10, 0x3219, "MO32U24\nABC").extended);
    assert(!fixture(10, 0x3219, "MO32U24\001").name[0]);
    assert(!fixture(10, 0x3219, "MO32U24\xff").name[0]);
    mo = fixture(10, 0x3219, "MO32U24");
    mo.base[111] = 0xff; // serial descriptor, never a model
    repair(mo.base);
    identify(&mo);
    assert(!mo.extended && !mo.name[0]);
    mo.base[111] = 0xfc;
    mo.base[57] = 0xfc; // conflicting name descriptors
    repair(mo.base);
    identify(&mo);
    assert(!mo.extended && !mo.name[0]);
}

static void selectionTests(void) {
    Target a = fixture(10, 0x3219, "MO32U24");
    Target b = fixture(30, 0x1234, "M32U");
    Target c = fixture(20, 0x1234, "M32U");
    assert(addTarget(&scanned, b) && addTarget(&scanned, a) && addTarget(&scanned, c));
    assert(scanned.count == 3 && !addTarget(&scanned, b));
    assert(DDCRegistryID(0) == 10 && DDCExtended(0));
    assert(DDCRegistryID(1) == 20 && !DDCExtended(1));
    assert(DDCRegistryID(2) == 30 && !DDCExtended(2));
    assert(DDCProductID(1) == 0x1234 && !strcmp(DDCModelName(1), "M32U"));
    assert(!DDCRegistryID(3) && !DDCProductID(-1) && !DDCModelName(3)[0]);
    assert(sameTarget(atIndex(1), &c));
    assert(!sameTarget(atIndex(1), &b)); // same EDID, different port
    c.base[12] ^= 1;
    repair(c.base);
    assert(!sameTarget(atIndex(1), &c)); // new EDID on same port
    current = atIndex(1);
    assert(DDCGet(0xe02d, NULL) == DDCUnsupported); // rejected before any I/O
    assert(genericReading(0x10, 10, 50) == 10 && writable(current, 0x10, 50));
    assert(DDCSelect(-1) == DDCNoMonitor && !current && !ceilings[0x10]);
    assert(DDCSelect(3) == DDCNoMonitor && !current);
    DDCDisconnect();
    assert(!DDCRegistryID(0) && !scanned.count);
    for (int i = maxDisplays; i > 0; --i) {
        c.registryID = (uint64_t)i;
        assert(addTarget(&scanned, c));
    }
    c.registryID = maxDisplays + 1;
    assert(!addTarget(&scanned, c));
    assert(DDCRegistryID(0) == 1 && DDCRegistryID(maxDisplays - 1) == maxDisplays);
    DDCDisconnect();
}

static void simulateScan(TargetList *next) {
    TargetList old = withdraw();
    publish(next, &old);
    releaseList(&old);
}

static Target withExtension(uint64_t port, uint8_t value) {
    Target t = fixture(port, 0x1234, "M32U");
    uint8_t extra[128] = {0x02, 0x03, value};
    repair(extra);
    t.extensions = CFDataCreate(NULL, extra, sizeof extra);
    assert(t.extensions);
    return t;
}

static void generationTests(void) {
    TargetList next = {0};
    assert(addTarget(&next, withExtension(10, 1)));
    simulateScan(&next);
    uint64_t first = DDCIdentity(0);
    assert(first && !DDCIdentity(-1) && !DDCIdentity(1));
    assert(!DDCIsUniqueConnection(11, 0x1234, first));
    assert(!DDCIsUniqueConnection(10, 0x1234, first + 1));
    assert(!DDCIsUniqueConnection(10, 0x4321, first));
    Target expected;
    uint64_t version;
    assert(copyExpected(10, 0x1234, first, &expected, &version));
    assert(addTarget(&next, withExtension(10, 1)));
    assert(addTarget(&next, fixture(5, 0x3219, "MO32U24")));
    assert(matchesLive(&expected, &next, version));
    simulateScan(&next);
    assert(DDCIdentity(1) == first); // same display, different index
    assert(!matchesLive(&expected, &scanned, version)); // scan raced the live check
    releaseTarget(&expected);
    assert(copyExpected(10, 0x1234, first, &expected, &version));
    assert(addTarget(&next, withExtension(10, 1)));
    assert(addTarget(&next, withExtension(20, 1)));
    assert(!matchesLive(&expected, &next, version)); // ambiguous product
    simulateScan(&next);
    assert(!DDCIsUniqueConnection(10, 0x1234, first));
    assert(DDCIdentity(0) == first && DDCIdentity(1) != first);
    releaseTarget(&expected);
    assert(addTarget(&next, withExtension(10, 2))); // only extension changed
    simulateScan(&next);
    uint64_t changed = DDCIdentity(0);
    assert(changed && changed != first);
    assert(copyExpected(10, 0x1234, changed, &expected, &version));
    assert(addTarget(&next, withExtension(10, 2)));
    next.items[0].base[12] ^= 1;
    repair(next.items[0].base);
    assert(!matchesLive(&expected, &next, version));
    simulateScan(&next);
    assert(DDCIdentity(0) != changed); // only base EDID changed
    releaseTarget(&expected);
    simulateScan(&next); // absent for one scan
    assert(!DDCIdentity(0));
    assert(addTarget(&next, withExtension(10, 2)));
    simulateScan(&next);
    assert(DDCIdentity(0) && DDCIdentity(0) != changed);
    uint64_t last = DDCIdentity(0);
    DDCDisconnect();
    assert(!DDCIdentity(0) && !DDCIsUniqueConnection(10, 0x1234, last));
    assert(addTarget(&next, withExtension(10, 2)));
    simulateScan(&next);
    assert(DDCIdentity(0) && DDCIdentity(0) != last);
    DDCDisconnect();
}

static void packetTests(void) {
    uint8_t bytes[7] = {0};
    const uint8_t get[] = {0x82,0x01,0x10,0xac};
    const uint8_t getSource[] = {0x83,0x01,0xe0,0x2d,0x70};
    const uint8_t set[] = {0x84,0x03,0x10,0x00,0x56,0xfe};
    const uint8_t press[] = {0x85,0x03,0xe0,0x5f,0x00,0x01,0x07};
    assert(packet(bytes, 0x10, false, 0) == sizeof get && !memcmp(bytes, get, sizeof get));
    assert(packet(bytes, 0xe02d, false, 0) == sizeof getSource &&
           !memcmp(bytes, getSource, sizeof getSource));
    assert(packet(bytes, 0x10, true, 86) == sizeof set && !memcmp(bytes, set, sizeof set));
    assert(packet(bytes, 0xe05f, true, 1) == sizeof press && !memcmp(bytes, press, sizeof press));
}

static void replyTests(void) {
    uint8_t light[] = {0x6e,0x88,2,0,0x10,0,0,100,0,87,0x97};
    uint8_t source[] = {0x6e,0x88,2,0,0xe0,0x2d,0,3,0,3,0x79};
    uint8_t model[] = {0x6e,0x8c,2,0,0xe0,0x5e,0xff,'M','O','3','2','U','2','4',0xa1};
    int m = -1;
    assert(number(light, sizeof light, 0x10, &m) == 87 && m == 100);
    assert(number(source, sizeof source, 0xe02d, &m) == 3 && m == 3);
    assert(number(source, sizeof source, 0xe02d, NULL) == 3);
    assert(number(light, sizeof light, 0x12, &m) == DDCTransport);
    assert(number(source, sizeof source, 0xe02c, &m) == DDCTransport);
    assert(number(source, 10, 0xe02d, NULL) == DDCTransport);
    assert(number(model, sizeof model, 0xe05e, NULL) == DDCTransport);
    light[3] = 1;
    assert(number(light, sizeof light, 0x10, &m) == DDCTransport);
    light[10] ^= 1;
    assert(number(light, sizeof light, 0x10, &m) == DDCUnsupported);

    Target generic = fixture(101, 0x1234, "M32U");
    current = &generic;
    // An input code is not a slider position. Keep the raw selector even
    // when its code exceeds the reported number of ports.
    uint8_t input[] = {0x6e,0x88,2,0,0x60,0,0,3,0,16,0};
    input[10] = checksum(0x50, input, 10);
    assert(acceptReply(input, sizeof input, 0x60, &m) == 16 && m == 3);
    assert(!writable(current, 0x60, 16));
    uint8_t control[] = {0x6e,0x88,2,0,0x62,1,0,50,0,25,0};
    control[10] = checksum(0x50, control, 10);
    assert(acceptReply(control, sizeof control, 0x62, &m) == DDCUnsupported);
    assert(!writable(current, 0x62, 30)); // momentary features are not sliders
    control[5] = 0;
    control[10] = checksum(0x50, control, 10);
    assert(acceptReply(control, sizeof control, 0x62, &m) == 25 && m == 50);
    assert(writable(current, 0x62, 50) && !writable(current, 0x62, 51));
    control[9] = 60;
    control[10] = checksum(0x50, control, 10);
    assert(acceptReply(control, sizeof control, 0x62, &m) == DDCUnsupported);
    assert(!writable(current, 0x62, 30)); // invalid reading revokes previous range
    deselect();
}

static void limitsTests(void) {
    assert(extendedWritable(0x10, 0) && extendedWritable(0x10, 100) && !extendedWritable(0x10, 101));
    assert(extendedWritable(0xe030, 5) && !extendedWritable(0xe030, 15));
    assert(extendedWritable(0xe05f, 1) && !extendedWritable(0xe05f, 0));
    assert(extendedWritable(0xe02d, 3) && !extendedWritable(0xe02d, 4));
    assert(!extendedWritable(0xe002, -1) && !extendedWritable(0xe002, 16));
    const int banned[] = {0x04,0x05,0x06,0x08,0xca,0xd6,0xe0,0xe04c,0xe0d0,0xe0ff,0x10010};
    for (size_t i = 0; i < sizeof banned / sizeof banned[0]; ++i)
        for (int value = 0; value <= 255; ++value)
            assert(!extendedWritable(banned[i], value));
    assert(DDCGet(0xe0, NULL) == DDCInvalid);
    assert(DDCGet(-1, NULL) == DDCInvalid);
    assert(DDCGet(0x10, NULL) == DDCNoMonitor);
}

static void genericTests(void) {
    Target generic = fixture(10, 0xabcd, "G27Q");
    Target mo = fixture(20, 0x3219, "MO32U24");
    const int controls[] = {0x10, 0x12, 0x62, 0x87};
    for (size_t i = 0; i < sizeof controls / sizeof controls[0]; ++i) {
        int code = controls[i];
        assert(!writable(&generic, code, 10));
        assert(genericReading(code, 0, 0) == DDCUnsupported);
        assert(genericReading(code, 99, 101) == DDCUnsupported);
        assert(genericReading(code, 51, 50) == DDCUnsupported);
        assert(!writable(&generic, code, 10));
        assert(genericReading(code, 50, 50) == 50);
        assert(writable(&generic, code, 0) && writable(&generic, code, 50));
        assert(!writable(&generic, code, -1) && !writable(&generic, code, 51));
        assert(genericReading(code, 1, 1) == 1 && !writable(&generic, code, 2));
        assert(genericReading(code, 100, 100) == 100 && writable(&generic, code, 100));
        assert(genericReading(code, 8, 0) == DDCUnsupported);
        assert(!writable(&generic, code, 1));
    }
    assert(genericReading(0x8d, 0, 2) == DDCUnsupported);
    assert(!writable(&generic, 0x8d, 1));
    assert(genericReading(0x8d, 1, 0) == 1);
    assert(writable(&generic, 0x8d, 1) && writable(&generic, 0x8d, 2));
    assert(!writable(&generic, 0x8d, 0) && !writable(&generic, 0x8d, 3));
    assert(genericReading(0x8d, 3, 3) == DDCUnsupported);
    assert(!writable(&generic, 0x8d, 1));
    assert(genericReading(0x60, 0x11, 0) == 0x11);
    assert(!writable(&generic, 0x60, 0x11));
    for (int code = -1; code <= 0x10000; ++code) {
        bool supported = code == 0x10 || code == 0x12 || code == 0x62 ||
                         code == 0x87 || code == 0x8d || code == 0x60;
        assert(genericReadable(code) == supported);
        if (!supported) {
            assert(genericReading(code, 1, 100) == DDCUnsupported);
            assert(!writable(&generic, code, 1));
        }
    }
    assert(writable(&mo, 0xe05f, 1) && !writable(&generic, 0xe05f, 1));
    assert(writable(&mo, 0xe02d, 3) && !writable(&generic, 0xe02d, 3));
    deselect();
}

static int readTest(void) {
    int count = DDCScan();
    if (count <= 0) {
        fprintf(stderr, "No available display (%d)\n", count);
        return 1;
    }
    int status = 0;
    for (int index = 0; index < count; ++index) {
        printf("Display %d: %s (GBT %04x, %s)\n", index + 1, DDCModelName(index),
               (unsigned)DDCProductID(index), DDCExtended(index) ? "extended" : "standard");
        if (DDCSelect(index)) {
            fprintf(stderr, "Selection changed. Rescan.\n");
            status = 1;
            continue;
        }
        const int codes[] = {0x10,0x12,0x60,0x62,0x87,0x8d,0xe02d,0xe069,0xe02c};
        int successes = 0;
        for (size_t i = 0; i < sizeof codes / sizeof codes[0]; ++i) {
            if (!DDCExtended(index) && !genericReadable(codes[i])) continue;
            int m = 0;
            int value = DDCGet(codes[i], &m);
            printf("0x%04x %d/%d\n", codes[i], value, m);
            if (value >= 0) ++successes;
        }
        if (!successes || revalidate()) status = 1;
    }
    DDCDisconnect();
    return status;
}

int main(int argc, char **argv) {
    identityTests();
    selectionTests();
    generationTests();
    packetTests();
    replyTests();
    limitsTests();
    genericTests();
    puts("EDID, target isolation, DDC framing, replies and feature limits passed.");
    return argc == 2 && strcmp(argv[1], "--read") == 0 ? readTest() : 0;
}
