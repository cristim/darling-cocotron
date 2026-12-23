// CFLAGS: -DDARLING=1 -framework CoreGraphics -framework CoreFoundation
// Leave -DDARLING=1 out on a Mac.
// Copyright (C) 2026 Lubos Dolezel
//
// The display gamma calls of Quartz Display Services and CGDisplayGetDrawingContext. The only table loaded is the one
// just read. On a Mac CGDisplayRestoreColorSyncSettings is not called, as it would drop a ramp that another program
// (a night light tool) has set.
//
// The rows under DARLING state what Darling does, which loads no gamma ramp, and are built with -DDARLING=1 only.
// The other rows state what macOS 26.7.3 printed on a virtual display
// (https://github.com/cristim/darling/actions/runs/51370776872 and
// https://github.com/cristim/darling/actions/runs/51424944108); a calibrated display has another ramp.
#include <CoreGraphics/CoreGraphics.h>
#include <math.h>
#include <stdio.h>

static int failures;

static void expect(int ok, const char *what)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
    failures += !ok;
}

// The entries of all three tables are spread evenly from 0 to 1.
static int isRamp(const CGGammaValue *red, const CGGammaValue *green, const CGGammaValue *blue, uint32_t count)
{
    for (uint32_t i = 0; i < count; i++) {
        if (!(fabsf(red[i] - (float) i / (count - 1)) < 1e-5f))
            return 0;
        if (!(green[i] == red[i] && blue[i] == red[i]))
            return 0;
    }
    return 1;
}

int main(void)
{
    CGDirectDisplayID display = CGMainDisplayID();
    CGGammaValue red[1024], green[1024], blue[1024];
    uint32_t capacity = CGDisplayGammaTableCapacity(display);
    uint32_t count = 0;
    expect(capacity == 256, "the main display's table has 256 entries");
    expect(CGDisplayGammaTableCapacity(0xdeadbeef) == 0, "an unknown display has no table");
    if (failures)
        return 1;

    expect(CGDisplayGetDrawingContext(display) == NULL, "no drawing context without a capture");
    expect(CGDisplayGetDrawingContext(0xdeadbeef) == NULL, "no drawing context for an unknown display");

#ifdef DARLING
    // The values are written, and the result says that no ramp can be loaded.
    const CGError readResult = kCGErrorNotImplemented;
#else
    const CGError readResult = kCGErrorSuccess;
#endif
    CGGammaValue small[3][100];
    const uint32_t rooms[] = {100, 16, 2};
    for (int r = 0; r < 3; r++) {
        uint32_t given = 0;
        CGError result = CGGetDisplayTransferByTable(display, rooms[r], small[0], small[1], small[2], &given);
        expect(result == readResult && given == rooms[r] && isRamp(small[0], small[1], small[2], given),
               "a smaller table holds the whole ramp");
    }

    // More room than the table needs.
    CGError error = CGGetDisplayTransferByTable(display, 1024, red, green, blue, &count);
    expect(error == readResult && count == 256, "the table is read");
    if (error != readResult || count != 256)
        return 1;
    expect(isRamp(red, green, blue, count), "the table is the identity ramp");

    CGGammaValue v[9] = {-1, -1, -1, -1, -1, -1, -1, -1, -1};
    error = CGGetDisplayTransferByFormula(display, &v[0], &v[1], &v[2], &v[3], &v[4], &v[5], &v[6], &v[7], &v[8]);
    expect(error == readResult, "the formula is read");
    for (int c = 0; c < 9; c += 3)
        expect(v[c] == 0 && v[c + 1] == 1 && v[c + 2] == 1, "the formula read is the identity");
    expect(CGGetDisplayTransferByFormula(0xdeadbeef, &v[0], &v[1], &v[2], &v[3], &v[4], &v[5], &v[6], &v[7], &v[8]) ==
               kCGErrorIllegalArgument,
           "the formula of an unknown display");

    expect(CGGetDisplayTransferByTable(display, 0, red, green, blue, &count) == kCGErrorIllegalArgument,
           "no room for a table");
    expect(CGGetDisplayTransferByTable(0xdeadbeef, 256, red, green, blue, &count) == kCGErrorIllegalArgument,
           "reading an unknown display");

    error = CGSetDisplayTransferByTable(display, count, red, green, blue);
#ifdef DARLING
    expect(error == kCGErrorNotImplemented, "setting a table says that it failed");
    CGGammaValue one[3] = {-1, -1, -1};
    uint32_t given = 0;
    expect(CGGetDisplayTransferByTable(display, 1, &one[0], &one[1], &one[2], &given) == readResult && given == 1 &&
               one[0] == 0 && one[1] == 0 && one[2] == 0,
           "a table of one entry");

    uint8_t bytes[2] = {0, 255};
    expect(CGSetDisplayTransferByByteTable(display, 2, bytes, bytes, bytes) == kCGErrorNotImplemented,
           "setting a byte table says that it failed");
    expect(CGSetDisplayTransferByFormula(display, 0, 1, 1, 0, 1, 1, 0, 1, 1) == kCGErrorNotImplemented,
           "setting a formula says that it failed");

    expect(CGSetDisplayTransferByTable(display, 0, red, green, blue) == kCGErrorIllegalArgument, "an empty table");
    expect(CGSetDisplayTransferByTable(display, count, red, NULL, blue) == kCGErrorIllegalArgument, "a NULL table");
    expect(CGSetDisplayTransferByFormula(display, 0, 1, 0, 0, 1, 1, 0, 1, 1) == kCGErrorIllegalArgument,
           "an exponent of 0");
    expect(CGSetDisplayTransferByFormula(display, 0, 1, 1, 1, 0, 1, 0, 1, 1) == kCGErrorIllegalArgument,
           "a minimum above the maximum");
    expect(CGGetDisplayTransferByTable(display, 2, red, green, blue, NULL) == kCGErrorIllegalArgument,
           "no sample count");
    expect(CGSetDisplayTransferByTable(0xdeadbeef, 2, red, green, blue) == kCGErrorIllegalArgument,
           "setting an unknown display");

    expect(CGDisplayCapture(display) == kCGErrorSuccess && CGDisplayGetDrawingContext(display) == NULL,
           "no drawing context for a captured display either");
    CGDisplayRelease(display);
    CGDisplayRestoreColorSyncSettings();
#else
    expect(error == kCGErrorSuccess, "the table just read is set");
#endif

    printf(failures ? "FAILED\n" : "PASS\n");
    return failures != 0;
}
