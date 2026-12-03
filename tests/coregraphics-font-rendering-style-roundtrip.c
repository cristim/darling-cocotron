#include <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>

// QUIRK test (inference tier, no public source): the private CGContextGet/SetFontRenderingStyle and
// CGContextGetFontSmoothingBackgroundColor store what was set on the context's graphics state and report it back.
// A new context reports style 0 and no background color; the values follow CGContextSaveGState/RestoreGState like
// the sibling font smoothing style does.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

extern uint32_t CGContextGetFontSmoothingStyle(CGContextRef);   // private

int main(void) {
    uint32_t (*getStyle)(CGContextRef) = (uint32_t (*)(CGContextRef)) dlsym(RTLD_DEFAULT, "CGContextGetFontRenderingStyle");
    void (*setStyle)(CGContextRef, uint32_t) = (void (*)(CGContextRef, uint32_t)) dlsym(RTLD_DEFAULT, "CGContextSetFontRenderingStyle");
    CGColorRef (*getBackground)(CGContextRef) = (CGColorRef (*)(CGContextRef)) dlsym(RTLD_DEFAULT, "CGContextGetFontSmoothingBackgroundColor");
    void (*setBackground)(CGContextRef, CGColorRef) = (void (*)(CGContextRef, CGColorRef)) dlsym(RTLD_DEFAULT, "CGContextSetFontSmoothingBackgroundColor");
    if (!getStyle || !setStyle || !getBackground || !setBackground) { printf("FAIL: the four functions are exported\n"); return 1; }

    int failures = 0;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, 4, 4, 8, 16, space, kCGImageAlphaPremultipliedLast);
    CHECK(context != NULL);

    CHECK(getStyle(context) == 0);
    CHECK(getBackground(context) == NULL);

    setStyle(context, 0x1234);
    CHECK(getStyle(context) == 0x1234);
    CHECK(CGContextGetFontSmoothingStyle(context) == 0x30);   // the smoothing style is separate state

    CGColorRef red = CGColorCreateGenericRGB(1, 0, 0, 1);
    setBackground(context, red);
    CHECK(getBackground(context) != NULL && CGColorEqualToColor(getBackground(context), red));

    CGContextSaveGState(context);
    setStyle(context, 7);
    setBackground(context, NULL);
    CHECK(getStyle(context) == 7);
    CHECK(getBackground(context) == NULL);
    CGContextRestoreGState(context);
    CHECK(getStyle(context) == 0x1234);
    CHECK(getBackground(context) != NULL && CGColorEqualToColor(getBackground(context), red));

    CGColorRelease(red);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    CHECK(getStyle(NULL) == 0);
    CHECK(getBackground(NULL) == NULL);
    if (failures == 0) printf("PASS: font rendering style and smoothing background color round trip\n");
    return failures ? 1 : 0;
}
