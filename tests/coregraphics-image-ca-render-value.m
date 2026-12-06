// LOCAL WORKAROUND test, not for upstream: a CGImage answers -CA_copyRenderValueWithColorspace: and returns
// itself retained, whatever colour space it is given (including nil). Needs no window or display server.
// Exits 1 on any failure.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>

static int failures;
#define CHECK(cond, ...) do { if (!(cond)) { failures++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

int main(void) {
    @autoreleasepool {
        unsigned char bytes[4] = {255, 0, 0, 255};
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, 4, NULL);
        CGImageRef image = CGImageCreate(1, 1, 8, 32, 4, space, kCGImageAlphaPremultipliedLast, provider, NULL, NO,
                                         kCGRenderingIntentDefault);
        CHECK(image != NULL, "image not created");
        SEL sel = NSSelectorFromString(@"CA_copyRenderValueWithColorspace:");
        CHECK([(id) image respondsToSelector:sel], "the image does not respond to the selector");
        CFIndex before = CFGetRetainCount(image);
        id value = [(id) image performSelector:sel withObject:(id) space];
        CHECK(value == (id) image, "returned %p, expected the receiver %p", value, image);
        CHECK(CFGetRetainCount(image) == before + 1, "retain count %ld, expected %ld", (long) CFGetRetainCount(image), (long) before + 1);
        CFRelease(image);
        id nilValue = [(id) image performSelector:sel withObject:nil];
        CHECK(nilValue == (id) image, "nil colour space: returned %p", nilValue);
        CFRelease(image);
        CGImageRelease(image);
        CGDataProviderRelease(provider);
        CGColorSpaceRelease(space);
    }
    printf("failures=%d\n", failures);
    return failures ? 1 : 0;
}
