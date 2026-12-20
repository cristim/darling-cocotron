#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

// GUESS (not in the public documentation, not observed): five private CoreGraphics queries (Photos, TV and ColorSync
// Utility import them). CGContextGetType's enumerators come from WebKit's CoreGraphicsSPI.h (Unknown 0, PDF 1,
// PostScript 2, Window 3, Bitmap 4 ...); CGColorSpaceEqualToColorSpace's prototype is WebKit's too. All answers and
// the other prototypes are guesses, and every EXPECT message says GUESS so that a real Mac that answers
// differently names what to change.
typedef CGFloat (*AlphaFn)(CGContextRef);
typedef int (*TypeFn)(CGContextRef);
typedef bool (*HasAlphaFn)(CGImageRef);
typedef bool (*EqualFn)(CGColorSpaceRef, CGColorSpaceRef);
typedef CGColorSpaceModel (*ModelFn)(CGColorSpaceRef);

// Onyx2D's own initializers make the two classes of space that Cocotron has no public creator for (the same way as
// tests/coregraphics-colorspace-indexed-output.m).
@interface NSObject (OnyxColorSpaces)
- (id)initWithColorSpace:(CGColorSpaceRef)base hival:(size_t)hival bytes:(const unsigned char *)bytes;
- (id)initWithComponentNames:(const char **)names alternateSpace:(CGColorSpaceRef)alternate tintTransform:(void *)tint;
@end

static int failures;
#define EXPECT(condition, message) \
    do { if (!(condition)) { printf("FAIL (GUESS): %s\n", message); failures++; } } while (0)

// Calls model(space) in a child; returns 1 when it aborted with a message that names the function.
static int aborts(ModelFn model, CGColorSpaceRef space) {
    int fds[2];
    pipe(fds);
    fflush(stdout);
    pid_t child = fork();
    if (child == 0) {
        dup2(fds[1], STDERR_FILENO); close(fds[0]); close(fds[1]);
        setrlimit(RLIMIT_CORE, &(struct rlimit){ 0, 0 });
        model(space);
        _exit(0);
    }
    close(fds[1]);
    char message[256] = {0}; size_t length = 0; ssize_t got;
    while ((got = read(fds[0], message + length, sizeof message - 1 - length)) > 0) length += (size_t) got;
    close(fds[0]);
    int status = 0; waitpid(child, &status, 0);
    return WIFSIGNALED(status) && WTERMSIG(status) == SIGABRT && strstr(message, "CGColorSpaceGetProcessColorModel") != NULL;
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    AlphaFn getAlpha = (AlphaFn) dlsym(RTLD_DEFAULT, "CGContextGetAlpha");
    TypeFn getType = (TypeFn) dlsym(RTLD_DEFAULT, "CGContextGetType");
    HasAlphaFn hasAlpha = (HasAlphaFn) dlsym(RTLD_DEFAULT, "CGImageHasAlpha");
    EqualFn equal = (EqualFn) dlsym(RTLD_DEFAULT, "CGColorSpaceEqualToColorSpace");
    ModelFn processModel = (ModelFn) dlsym(RTLD_DEFAULT, "CGColorSpaceGetProcessColorModel");
    if (!getAlpha || !getType || !hasAlpha || !equal || !processModel) { printf("FAIL: the private queries are exported\n"); return 1; }

    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB(), rgb2 = CGColorSpaceCreateDeviceRGB();
    CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray(), cmyk = CGColorSpaceCreateDeviceCMYK();
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB), srgb2 = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGColorSpaceRef p3 = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
    CGContextRef bitmap = CGBitmapContextCreate(NULL, 4, 4, 8, 16, rgb, kCGImageAlphaPremultipliedLast);
    if (!bitmap || !srgb || !p3) { printf("FAIL: setup\n"); return 1; }

    // CGContextGetAlpha: the pair of CGContextSetAlpha, part of the graphics state.
    EXPECT(getAlpha(bitmap) == 1.0, "GUESS: a new context has alpha 1");
    CGContextSetAlpha(bitmap, 0.25);
    EXPECT(getAlpha(bitmap) == 0.25, "GUESS: the alpha is what CGContextSetAlpha set");
    CGContextSaveGState(bitmap);
    CGContextSetAlpha(bitmap, 0.5);
    EXPECT(getAlpha(bitmap) == 0.5, "GUESS: the alpha follows a change after a save");
    CGContextRestoreGState(bitmap);
    EXPECT(getAlpha(bitmap) == 0.25, "GUESS: a restore brings the saved alpha back, it is graphics state");
    EXPECT(getAlpha(NULL) == 0.0, "GUESS: a NULL context has alpha 0");

    // CGContextGetType: enumerator values of WebKit's CGContextType.
    EXPECT(getType(bitmap) == 4, "GUESS: a bitmap context is kCGContextTypeBitmap (4)");
    CFMutableDataRef pdfData = CFDataCreateMutable(NULL, 0);
    CGDataConsumerRef consumer = CGDataConsumerCreateWithCFData(pdfData);
    CGRect page = CGRectMake(0, 0, 100, 100);
    CGContextRef pdf = CGPDFContextCreate(consumer, &page, NULL);
    EXPECT(pdf != NULL && getType(pdf) == 1, "GUESS: a PDF context is kCGContextTypePDF (1)");
    EXPECT(getType(NULL) == 0, "GUESS: a NULL context is kCGContextTypeUnknown (0)");

    // CGImageHasAlpha: by the alpha info of the image.
    struct { CGImageAlphaInfo info; bool expected; const char *name; } kinds[] = {
        { kCGImageAlphaPremultipliedLast, true, "premultiplied last" },
        { kCGImageAlphaPremultipliedFirst, true, "premultiplied first" },
        { kCGImageAlphaNoneSkipLast, false, "none, skip last" },
        { kCGImageAlphaNoneSkipFirst, false, "none, skip first" },
    };
    for (size_t i = 0; i < sizeof kinds / sizeof kinds[0]; i++) {
        CGContextRef c = CGBitmapContextCreate(NULL, 2, 2, 8, 8, rgb, kinds[i].info);
        CGImageRef image = c ? CGBitmapContextCreateImage(c) : NULL;
        if (!image) { printf("SKIP: no image for %s\n", kinds[i].name); continue; }
        char message[96];
        snprintf(message, sizeof message, "GUESS: an image with alpha info '%s' has alpha %d", kinds[i].name, kinds[i].expected);
        EXPECT(hasAlpha(image) == kinds[i].expected, message);
        CGImageRelease(image); CGContextRelease(c);
    }
    // Images made by CGImageCreate: no alpha, and alpha only.
    static unsigned char pixels[2 * 2 * 3];
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, pixels, sizeof pixels, NULL);
    CGImageRef rgbNone = CGImageCreate(2, 2, 8, 24, 6, rgb, kCGImageAlphaNone, provider, NULL, false, kCGRenderingIntentDefault);
    CGImageRef grayNone = CGImageCreate(2, 2, 8, 8, 2, gray, kCGImageAlphaNone, provider, NULL, false, kCGRenderingIntentDefault);
    CGImageRef alphaOnly = CGImageCreate(2, 2, 8, 8, 2, gray, kCGImageAlphaOnly, provider, NULL, false, kCGRenderingIntentDefault);
    EXPECT(rgbNone != NULL && !hasAlpha(rgbNone), "GUESS: an RGB image with alpha info None has no alpha");
    EXPECT(grayNone != NULL && !hasAlpha(grayNone), "GUESS: a gray image with alpha info None has no alpha");
    EXPECT(alphaOnly != NULL && hasAlpha(alphaOnly), "GUESS: an image with alpha info AlphaOnly has alpha");
    EXPECT(!hasAlpha(NULL), "GUESS: a NULL image has no alpha");

    // CGColorSpaceEqualToColorSpace.
    EXPECT(equal(rgb, rgb), "GUESS: a space equals itself");
    EXPECT(equal(rgb, rgb2), "GUESS: two device RGB spaces are equal");
    EXPECT(equal(srgb, srgb2), "GUESS: two sRGB spaces are equal");
    EXPECT(!equal(rgb, srgb), "GUESS: device RGB is not sRGB");
    EXPECT(!equal(srgb, p3), "GUESS: sRGB is not Display P3");
    EXPECT(!equal(rgb, gray) && !equal(gray, cmyk), "GUESS: spaces of different models are not equal");
    // Indexed and DeviceN spaces carry parameters Onyx2D cannot compare: the same object is equal to itself, two
    // different objects of the same parameters are reported not equal (GUESS: a false negative is harmless).
    static const unsigned char palette[6] = { 255, 0, 0, 0, 0, 255 };
    Class indexedClass = NSClassFromString(@"O2ColorSpace_indexed"), deviceNClass = NSClassFromString(@"O2ColorSpace_DeviceN");
    if (indexedClass == Nil || deviceNClass == Nil) { printf("FAIL: Onyx2D's indexed and DeviceN classes exist\n"); return 1; }
    CGColorSpaceRef indexed1 = (CGColorSpaceRef) [[indexedClass alloc] initWithColorSpace:rgb hival:1 bytes:palette];
    CGColorSpaceRef indexed2 = (CGColorSpaceRef) [[indexedClass alloc] initWithColorSpace:rgb hival:1 bytes:palette];
    const char *names[3] = { "Spot A", "Spot B", NULL };  // Onyx2D counts names up to the NULL
    CGColorSpaceRef deviceN1 = (CGColorSpaceRef) [[deviceNClass alloc] initWithComponentNames:names alternateSpace:rgb tintTransform:NULL];
    CGColorSpaceRef deviceN2 = (CGColorSpaceRef) [[deviceNClass alloc] initWithComponentNames:names alternateSpace:rgb tintTransform:NULL];
    EXPECT(indexed1 && indexed2 && deviceN1 && deviceN2, "the indexed and DeviceN spaces were made");
    EXPECT(equal(indexed1, indexed1), "GUESS: an indexed space equals itself");
    EXPECT(!equal(indexed1, indexed2), "GUESS: two different indexed space objects are reported not equal, their palettes are not compared");
    EXPECT(!equal(indexed1, rgb) && !equal(rgb, indexed1), "GUESS: an indexed space does not equal its base");
    EXPECT(equal(deviceN1, deviceN1), "GUESS: a DeviceN space equals itself");
    EXPECT(!equal(deviceN1, deviceN2), "GUESS: two different DeviceN space objects are reported not equal, their tint transforms are not compared");
    EXPECT(equal(NULL, NULL), "GUESS: NULL equals NULL");
    EXPECT(!equal(rgb, NULL) && !equal(NULL, rgb), "GUESS: a space does not equal NULL");

    // CGColorSpaceGetProcessColorModel.
    EXPECT(processModel(rgb) == kCGColorSpaceModelRGB, "GUESS: the process model of RGB is RGB");
    EXPECT(processModel(srgb) == kCGColorSpaceModelRGB, "GUESS: the process model of sRGB is RGB");
    EXPECT(processModel(gray) == kCGColorSpaceModelMonochrome, "GUESS: the process model of gray is monochrome");
    EXPECT(processModel(cmyk) == kCGColorSpaceModelCMYK, "GUESS: the process model of CMYK is CMYK");
    EXPECT(processModel(NULL) == kCGColorSpaceModelUnknown, "GUESS: the process model of NULL is unknown");
    CGColorSpaceRef pattern = CGColorSpaceCreatePattern(NULL);
    EXPECT(pattern != NULL && aborts(processModel, pattern), "GUESS: a pattern space aborts loudly, naming the function");

    if (failures == 0) printf("PASS: the private getter guesses\n");
    return failures ? 1 : 0;
}
