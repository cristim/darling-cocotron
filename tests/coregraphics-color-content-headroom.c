#include <CoreGraphics/CoreGraphics.h>
#include <stdio.h>

// CGColorCreateWithContentHeadroom / CGColorGetContentHeadroom (macOS 26, CGColor.h): NULL for a space that is neither HDR nor
// extended range RGB, for a headroom between 0 and 1 and for a NULL space; 0 stays 0 for an extended range space and
// becomes the default headroom for an HDR space; an ordinary color reports 0; the headroom survives a copy with alpha.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)
extern float CGColorGetContentHeadroom(CGColorRef);
extern CGColorRef CGColorCreateWithContentHeadroom(float, CGColorSpaceRef, CGFloat, CGFloat, CGFloat, CGFloat);
extern float kCGDefaultHDRImageContentHeadroom;

int main(void) {
    int failures = 0;
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB), ext = CGColorSpaceCreateWithName(kCGColorSpaceExtendedSRGB);
    CGColorSpaceRef pq = CGColorSpaceCreateWithName(kCGColorSpaceITUR_2100_PQ), gray = CGColorSpaceCreateWithName(kCGColorSpaceExtendedGray);
    CHECK(CGColorCreateWithContentHeadroom(2, srgb, 1, 0, 0, 1) == NULL);
    CHECK(CGColorCreateWithContentHeadroom(2, NULL, 1, 0, 0, 1) == NULL);
    CHECK(CGColorCreateWithContentHeadroom(2, gray, 1, 0, 0, 1) == NULL);
    CHECK(CGColorCreateWithContentHeadroom(0.5f, ext, 1, 0, 0, 1) == NULL);
    CGColorRef e = CGColorCreateWithContentHeadroom(3, ext, 1.5, 0, 0, 1);
    CHECK(e != NULL && CGColorGetContentHeadroom(e) == 3 && CGColorGetNumberOfComponents(e) == 4 && CGColorGetComponents(e)[0] == 1.5);
    CGColorRef unknown = CGColorCreateWithContentHeadroom(0, ext, 1, 1, 1, 1);
    CHECK(unknown != NULL && CGColorGetContentHeadroom(unknown) == 0);
    CGColorRef h = CGColorCreateWithContentHeadroom(0, pq, 1, 1, 1, 1);
    CHECK(h != NULL && CGColorGetContentHeadroom(h) == kCGDefaultHDRImageContentHeadroom);
    CGColorRef half = CGColorCreateCopyWithAlpha(e, 0.5);
    CHECK(half != NULL && CGColorGetContentHeadroom(half) == 3 && CGColorGetAlpha(half) == 0.5);
    CGColorRef plain = CGColorCreateSRGB(0.1, 0.2, 0.3, 1);
    CHECK(CGColorGetContentHeadroom(plain) == 0 && CGColorGetContentHeadroom(NULL) == 0);
    if (failures == 0) printf("PASS: CGColor content headroom\n");
    return failures ? 1 : 0;
}
