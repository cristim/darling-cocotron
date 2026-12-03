#include <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <stdio.h>

// Public CGColorSpace names (CGColorSpace.h) that were missing now create a space, and CGColorEqualToColor tells colors
// of different color spaces apart (same components, different space: not equal). QUIRK (inference): PQ and HLG variants
// count as HDR, and their prefixes do not change the model.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void) {
    int failures = 0;
    const char *names[] = {"kCGColorSpaceDisplayP3_PQ", "kCGColorSpaceDisplayP3_HLG", "kCGColorSpaceDisplayP3_PQ_EOTF", "kCGColorSpaceITUR_2020_PQ",
        "kCGColorSpaceITUR_2020_HLG", "kCGColorSpaceITUR_2020_PQ_EOTF", "kCGColorSpaceITUR_2020_sRGBGamma", "kCGColorSpaceITUR_709_PQ",
        "kCGColorSpaceITUR_709_HLG", "kCGColorSpaceCoreMedia709", "kCGColorSpaceROMMRGB", "kCGColorSpaceDCIP3", "kCGColorSpaceACESCGLinear"};
    for (size_t i = 0; i < sizeof names / sizeof names[0]; i++) {
        CFStringRef *name = dlsym(RTLD_DEFAULT, names[i]);
        if (!name || !*name) { printf("FAIL: %s is not exported\n", names[i]); failures++; continue; }
        CGColorSpaceRef space = CGColorSpaceCreateWithName(*name);
        if (!space) { printf("FAIL: no space for %s\n", names[i]); failures++; continue; }
        CHECK(CGColorSpaceGetModel(space) == kCGColorSpaceModelRGB && CGColorSpaceGetNumberOfComponents(space) == 3);
        CFStringRef got = CGColorSpaceCopyName(space);
        CHECK(got != NULL && CFEqual(got, *name));
        if (got) CFRelease(got);
        bool hdr = i < 3 || i == 3 || i == 4 || i == 5 || i == 7 || i == 8;
        CHECK(CGColorSpaceIsHDR(space) == hdr);
        CGColorSpaceRelease(space);
    }
    CGColorSpaceRef pq = CGColorSpaceCreateWithName(kCGColorSpaceITUR_2100_PQ), hlg = CGColorSpaceCreateWithName(kCGColorSpaceITUR_2100_HLG);
    CHECK(CGColorSpaceIsPQBased(pq) && !CGColorSpaceIsHLGBased(pq) && CGColorSpaceIsHLGBased(hlg) && !CGColorSpaceIsPQBased(hlg));

    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB), p3 = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
    CGColorSpaceRef srgb2 = CGColorSpaceCreateWithName(kCGColorSpaceSRGB), device = CGColorSpaceCreateDeviceRGB();
    CGFloat comps[4] = {0.25, 0.5, 0.75, 0.8};
    CGColorRef a = CGColorCreate(srgb, comps), b = CGColorCreate(p3, comps), c = CGColorCreate(srgb2, comps), d = CGColorCreate(device, comps);
    CHECK(CGColorEqualToColor(a, c));       // two sRGB spaces made separately
    CHECK(!CGColorEqualToColor(a, b));      // sRGB vs Display P3, same components
    CHECK(!CGColorEqualToColor(a, d));      // sRGB vs device RGB
    CHECK(CGColorEqualToColor(a, a));
    CGColorRef gray = CGColorCreateGenericGray(0.5, 1);
    CHECK(!CGColorEqualToColor(a, gray));
    if (failures == 0) printf("PASS: color space names and color equality\n");
    return failures ? 1 : 0;
}
