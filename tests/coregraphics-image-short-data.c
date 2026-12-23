// CFLAGS: -framework CoreGraphics -framework CoreFoundation
// Guest test: images and masks over data that is too short. The results are those of macOS 26.7.3 and 15.8.3.
#include <CoreGraphics/CoreGraphics.h>
#include <stdio.h>

static int failures;

static void check(const char *what, int number, int ok) {
    printf("%s %s: %d\n", ok ? "PASS" : "FAIL", what, number);
    failures += !ok;
}

static CGDataProviderRef zeros(size_t length) {
    static const UInt8 bytes[64];
    return CGDataProviderCreateWithCFData(CFDataCreate(NULL, bytes, length));
}

int main(void) {
    CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray(), rgb = CGColorSpaceCreateDeviceRGB();
    // 4 rows of 6 pixels and 2 bytes of padding
    for (int length = 16; length <= 32; length++) {
        CGImageRef image = CGImageCreate(6, 4, 8, 8, 8, gray, kCGImageAlphaNone, zeros(length), NULL, false, kCGRenderingIntentDefault);
        check("an image needs all pixels, bytes", length, (image != NULL) == (length >= 30));
        check("a mask does not, bytes", length, CGImageMaskCreate(6, 4, 8, 8, 8, zeros(length), NULL, false) != NULL);
    }
    check("a row shorter than the width gives no image, bytes", 5,
          CGImageCreate(6, 4, 8, 8, 5, gray, kCGImageAlphaNone, zeros(32), NULL, false, kCGRenderingIntentDefault) == NULL);
    // A mask of 8 x 4 with its last two rows missing paints the first two only.
    for (int bits = 1; bits <= 8; bits *= 2) {
        CGImageRef mask = CGImageMaskCreate(8, 4, bits, bits, bits, zeros(2 * bits), NULL, false);
        UInt8 out[4 * 32] = {0};
        CGContextRef context = CGBitmapContextCreate(out, 8, 4, 8, 32, rgb, kCGImageAlphaPremultipliedLast);
        CGContextSetRGBFillColor(context, 1, 0, 0, 1);
        CGContextDrawImage(context, CGRectMake(0, 0, 8, 4), mask);
        printf("alpha of the rows: %d %d %d %d\n", out[3], out[35], out[67], out[99]);
        check("a mask paints nothing in missing rows, bits", bits, out[3] == 255 && out[35] == 255 && out[67] == 0 && out[99] == 0);
    }
    return failures != 0;
}
