// CFLAGS: -framework ImageIO -framework CoreGraphics -framework CoreFoundation
// Guest test: an image destination of an unknown type is NULL, and one without an image does not finalize.
// The results are those of macOS 26.7.3 and 15.8.3.
#include <CoreGraphics/CoreGraphics.h>
#include <ImageIO/ImageIO.h>
#include <stdio.h>

static int failures;

static void check(const char *what, int ok) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", what);
    failures += !ok;
}

static CGImageDestinationRef create(CFStringRef type) {
    return CGImageDestinationCreateWithData(CFDataCreateMutable(NULL, 0), type, 1, NULL);
}

int main(void) {
    check("an unknown type gives no destination", create(CFSTR("x.unknown")) == NULL);

    CFStringRef types[] = {CFSTR("public.png"), CFSTR("public.tiff"), CFSTR("com.microsoft.bmp"), CFSTR("com.compuserve.gif"),
                           CFSTR("public.jpeg")};
    uint8_t pixels[4 * 4 * 4] = {0};
    CGContextRef context = CGBitmapContextCreate(pixels, 4, 4, 8, 16, CGColorSpaceCreateDeviceRGB(), kCGImageAlphaPremultipliedLast);
    CGImageRef image = CGBitmapContextCreateImage(context);
    for (size_t i = 0; i < sizeof(types) / sizeof(types[0]); i++) {
        CFShow(types[i]);
        CGImageDestinationRef destination = create(types[i]);
        check("a known type gives a destination", destination != NULL);
        check("without an image it does not finalize", !CGImageDestinationFinalize(destination));
        destination = create(types[i]);
        CGImageDestinationAddImage(destination, NULL, NULL);
        check("a NULL image counts as none", !CGImageDestinationFinalize(destination));
        destination = create(types[i]);
        CGImageDestinationAddImage(destination, image, NULL);
        check("with an image it finalizes", CGImageDestinationFinalize(destination));
    }
    return failures != 0;
}
