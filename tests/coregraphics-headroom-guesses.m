#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

// CGColorCreateWithContentHeadroom, CGColorGetContentHeadroom, CGImageGetContentHeadroom and
// CGContextSetEDRTargetHeadroom. The names, types and the failable creation are public (EXPECT_DOC); the numbers are
// not documented as function results, so they are GUESSes (EXPECT_GUESS, "not in the public documentation"): a color
// keeps the headroom it was made with, any other color has 0, a space that is not RGB gives NULL, every image answers
// the default 4.926 that Apple's HDR article gives for images without metadata, NULL answers 0, and an EDR target
// cannot be set (false, with a note on stderr). Names are looked up with dlsym: the stock link line of the harness
// does not export them.
typedef CGColorRef (*CreateFn)(float, CGColorSpaceRef, CGFloat, CGFloat, CGFloat, CGFloat);
typedef float (*ColorHeadroomFn)(CGColorRef);
typedef float (*ImageHeadroomFn)(CGImageRef);
typedef bool (*SetTargetFn)(CGContextRef, float);

static int failures;
#define EXPECT_DOC(condition, message) \
    do { if (!(condition)) { printf("FAIL (documented): %s\n", message); failures++; } } while (0)
#define EXPECT_GUESS(condition, message) \
    do { if (!(condition)) { printf("FAIL (GUESS, not in the public documentation): %s\n", message); failures++; } } while (0)

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    CreateFn create = (CreateFn) dlsym(RTLD_DEFAULT, "CGColorCreateWithContentHeadroom");
    ColorHeadroomFn colorHeadroom = (ColorHeadroomFn) dlsym(RTLD_DEFAULT, "CGColorGetContentHeadroom");
    ImageHeadroomFn imageHeadroom = (ImageHeadroomFn) dlsym(RTLD_DEFAULT, "CGImageGetContentHeadroom");
    SetTargetFn setTarget = (SetTargetFn) dlsym(RTLD_DEFAULT, "CGContextSetEDRTargetHeadroom");
    if (!create || !colorHeadroom || !imageHeadroom || !setTarget) { printf("FAIL: the four headroom functions are exported\n"); return 1; }
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGColorSpaceRef extended = CGColorSpaceCreateWithName(kCGColorSpaceExtendedSRGB);
    CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
    CGColorSpaceRef cmyk = CGColorSpaceCreateDeviceCMYK();
    if (!srgb || !gray) { printf("FAIL: setup\n"); return 1; }

    CGColorRef hdr = create(2.5f, srgb, 0.25, 0.5, 0.75, 1.0);
    EXPECT_DOC(hdr != NULL, "a color with headroom is created in an RGB space");
    if (hdr) {
        const CGFloat *c = CGColorGetComponents(hdr);
        EXPECT_DOC(CGColorGetNumberOfComponents(hdr) == 4 && c[0] == 0.25 && c[1] == 0.5 && c[2] == 0.75 && c[3] == 1.0, "its components are the ones given");
        EXPECT_DOC(CGColorGetColorSpace(hdr) == srgb || CGColorSpaceGetModel(CGColorGetColorSpace(hdr)) == kCGColorSpaceModelRGB, "its space is the one given");
        EXPECT_GUESS(colorHeadroom(hdr) == 2.5f, "the color keeps the headroom it was made with");
    }
    CGColorRef other = create(1.0f, extended ? extended : srgb, 1, 1, 1, 0.5);
    EXPECT_GUESS(other != NULL && colorHeadroom(other) == 1.0f && (!hdr || colorHeadroom(hdr) == 2.5f), "headroom belongs to each color separately");
    CGColorRef big = create(8.0f, srgb, 0, 0, 0, 1);
    EXPECT_GUESS(big != NULL && colorHeadroom(big) == 8.0f && colorHeadroom(hdr) == 2.5f, "a second color with another headroom does not disturb the first");

    CGColorRef plain = CGColorCreateGenericRGB(0.1, 0.2, 0.3, 1);
    EXPECT_GUESS(colorHeadroom(plain) == 0.0f, "a color made without headroom has headroom 0");
    EXPECT_GUESS(colorHeadroom(NULL) == 0.0f, "a NULL color has headroom 0");
    EXPECT_GUESS(create(2.0f, gray, 0.5, 0.5, 0.5, 1) == NULL, "a gray space gives NULL");
    if (cmyk) EXPECT_GUESS(create(2.0f, cmyk, 0, 0, 0, 1) == NULL, "a CMYK space gives NULL");
    EXPECT_DOC(create(2.0f, NULL, 0, 0, 0, 1) == NULL, "a NULL space gives NULL");

    // Image headroom.
    unsigned char pixels[16] = {0};
    CGContextRef bitmap = CGBitmapContextCreate(pixels, 2, 2, 8, 8, srgb, kCGImageAlphaPremultipliedLast);
    CGImageRef image = bitmap ? CGBitmapContextCreateImage(bitmap) : NULL;
    if (!image) { printf("FAIL: setup (image)\n"); return 1; }
    EXPECT_GUESS(imageHeadroom(image) > 4.92f && imageHeadroom(image) < 4.93f, "an image without metadata answers the documented default 4.926");
    EXPECT_GUESS(imageHeadroom(NULL) == 0.0f, "a NULL image answers 0");

    // EDR target.
    int fds[2]; pipe(fds); fflush(stdout);
    pid_t child = fork();
    if (child == 0) {
        dup2(fds[1], STDERR_FILENO); close(fds[0]); close(fds[1]);
        _exit(setTarget(bitmap, 3.0f) || setTarget(bitmap, 1.0f) ? 1 : 0);
    }
    close(fds[1]);
    char message[512] = {0}; size_t length = 0; ssize_t got;
    while ((got = read(fds[0], message + length, sizeof message - 1 - length)) > 0) length += (size_t) got;
    close(fds[0]);
    int status = 0; waitpid(child, &status, 0);
    EXPECT_GUESS(WIFEXITED(status) && WEXITSTATUS(status) == 0, "an EDR target headroom cannot be set (false for a bitmap context)");
    EXPECT_GUESS(strstr(message, "CGContextSetEDRTargetHeadroom") != NULL && strstr(message, "not in the public documentation") != NULL, "the refusal says so on stderr");

    CGImageRelease(image); CGContextRelease(bitmap);
    [pool release];
    if (failures) { printf("%d failure(s)\n", failures); return 1; }
    printf("PASS\n");
    return 0;
}
