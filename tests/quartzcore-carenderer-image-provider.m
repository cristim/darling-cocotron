// CARenderer with the contents an image provider and a layer can hand it:
// 1. an image made by CGImageCreateWithImageProvider (a version 2 provider of the private image provider SPI,
//    declared in the open-source header Source/WebCore/PAL/pal/spi/cg/CoreGraphicsSPI.h of WebKit, BSD-2-clause)
//    has a data provider with its pixels, and CARenderer draws them;
// 2. an image whose data provider holds no data (CGDataProviderCreateWithCFData(NULL)) is drawn as nothing;
// 3. contents that are not an image (an NSString, a plain object): -[CALayer setContents:] keeps any object, and
//    CARenderer draws nothing for it instead of reading an image and a data provider out of it.
// The data checks need no display; the render checks draw into an offscreen framebuffer, so they need a GL display
// (Wayland or X11). Exits 1 on the first failure.
#define GL_GLEXT_PROTOTYPES
#import <AppKit/AppKit.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/gl.h>
#import <OpenGL/glext.h>
#import <QuartzCore/QuartzCore.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef void *CGImageProviderRef;
typedef struct CGImageBlock *CGImageBlockRef;
typedef struct CGImageBlockSet *CGImageBlockSetRef;

typedef struct {
    unsigned version;
    CGImageBlockSetRef (*copyImageBlockSet)(void *info, CGImageProviderRef provider, CGRect sourceRect,
                                            CGSize destinationSize, CFDictionaryRef options);
    void *(*copyIOSurface)(void *info, CGImageProviderRef provider, CFDictionaryRef options);
    void (*releaseInfo)(void *info);
} CallbacksVersion2;

typedef struct { unsigned version; void (*release)(void *info); } BlockCallbacks;
typedef struct { unsigned version; void (*releaseInfo)(void *info); } BlockSetCallbacks;

extern CGImageProviderRef CGImageProviderCreate(CGSize, uint32_t, CGColorSpaceRef, void *info, const void *callbacks,
                                                CFDictionaryRef aux);
extern CGImageRef CGImageCreateWithImageProvider(CGImageProviderRef, const CGFloat *decode, bool interpolate,
                                                 CGColorRenderingIntent);
extern CGImageBlockRef CGImageBlockCreate(const void *data, CGRect, size_t bytesPerRow, void *info,
                                          const BlockCallbacks *);
extern CGImageBlockSetRef CGImageBlockSetCreate(CGImageProviderRef, CGSize, CGRect, size_t count,
                                                const CGImageBlockRef blocks[], void *info, const BlockSetCallbacks *);

enum { kSize = 16, kImage = 4 };

static void expect(BOOL condition, const char *message)
{
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", message);
        exit(1);
    }
}

// 4 x 4 pixels BGRA, premultiplied, opaque red (the layout CGImageCreateWithImageProvider uses without a bitmap info).
static const uint8_t redPixels[kImage * kImage * 4] = {
    0, 0, 255, 255, 0, 0, 255, 255, 0, 0, 255, 255, 0, 0, 255, 255,
    0, 0, 255, 255, 0, 0, 255, 255, 0, 0, 255, 255, 0, 0, 255, 255,
    0, 0, 255, 255, 0, 0, 255, 255, 0, 0, 255, 255, 0, 0, 255, 255,
    0, 0, 255, 255, 0, 0, 255, 255, 0, 0, 255, 255, 0, 0, 255, 255,
};

static CGImageBlockSetRef copyBlockSet(void *info, CGImageProviderRef provider, CGRect sourceRect,
                                       CGSize destinationSize, CFDictionaryRef options)
{
    CGImageBlockRef block = CGImageBlockCreate(redPixels, CGRectMake(0, 0, kImage, kImage), kImage * 4, NULL, NULL);
    return CGImageBlockSetCreate(provider, destinationSize, CGRectMake(0, 0, kImage, kImage), 1, &block, NULL, NULL);
}

static CGImageRef imageFromProvider(void)
{
    CallbacksVersion2 callbacks = {2, copyBlockSet, NULL, NULL};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGImageProviderRef provider = CGImageProviderCreate(CGSizeMake(kImage, kImage), 1, space, NULL, &callbacks, NULL);
    CGColorSpaceRelease(space);
    expect(provider != NULL, "CGImageProviderCreate gives a version 2 provider");
    CGImageRef image = CGImageCreateWithImageProvider(provider, NULL, false, kCGRenderingIntentDefault);
    CFRelease(provider);
    expect(image != NULL, "CGImageCreateWithImageProvider gives an image");
    return image;
}

static CGImageRef imageWithoutData(void)
{
    CGDataProviderRef empty = CGDataProviderCreateWithCFData(NULL);
    if (empty == NULL)
        return NULL;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGImageRef image = CGImageCreate(kImage, kImage, 8, 32, kImage * 4, space, kCGImageAlphaPremultipliedLast, empty,
                                     NULL, false, kCGRenderingIntentDefault);
    CGColorSpaceRelease(space);
    CGDataProviderRelease(empty);
    return image;
}

static void checkProviderData(CGImageRef image)
{
    CGDataProviderRef data = CGImageGetDataProvider(image);
    expect(data != NULL, "an image made from an image provider has a data provider");
    CFDataRef copy = CGDataProviderCopyData(data);
    expect(copy != NULL && CFDataGetLength(copy) == (CFIndex) sizeof(redPixels) &&
           memcmp(CFDataGetBytePtr(copy), redPixels, sizeof(redPixels)) == 0,
           "the data provider of an image made from an image provider holds the blocks' pixels");
    CFRelease(copy);

    CGImageRef noData = imageWithoutData();
    if (noData != NULL) {
        CGDataProviderRef none = CGImageGetDataProvider(noData);
        expect(none == NULL || CGDataProviderCopyData(none) == NULL,
               "a data provider made from no data copies no data");
        CGImageRelease(noData);
    }
}

static CALayer *layerWithFrame(CGRect frame, CGFloat r, CGFloat g, CGFloat b)
{
    CALayer *layer = [CALayer layer];
    CGColorRef color = CGColorCreateGenericRGB(r, g, b, 1);

    layer.anchorPoint = CGPointZero;
    layer.position = frame.origin;
    layer.bounds = CGRectMake(0, 0, frame.size.width, frame.size.height);
    layer.backgroundColor = color;
    CGColorRelease(color);
    return layer;
}

static BOOL isColor(const GLubyte *p, int r, int g, int b)
{
    return abs(p[0] - r) < 8 && abs(p[1] - g) < 8 && abs(p[2] - b) < 8;
}

// Renders a blue root with a 8 x 8 red-backed (green) child showing contents, and returns the centre pixel.
static void renderContents(CARenderer *renderer, id contents, GLubyte centre[4])
{
    CALayer *root = layerWithFrame(CGRectMake(0, 0, kSize, kSize), 0, 0, 1);
    CALayer *child = layerWithFrame(CGRectMake(4, 4, 8, 8), 0, 1, 0);
    child.magnificationFilter = kCAFilterNearest;
    child.contents = contents;
    [root addSublayer: child];

    glClearColor(0, 0, 0, 0);
    glClear(GL_COLOR_BUFFER_BIT);
    glMatrixMode(GL_PROJECTION);
    glLoadIdentity();
    glOrtho(0, kSize, 0, kSize, -1, 1);
    renderer.layer = root;
    [renderer render];
    glFinish();
    glReadPixels(kSize / 2, kSize / 2, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, centre);
}

static void checkRenderer(CGImageRef provided)
{
    [NSApplication sharedApplication]; // registers the window system's display with CGL

    CGLPixelFormatAttribute attributes[] = {0};
    CGLPixelFormatObj format;
    GLint screens;
    CGLContextObj context;

    expect(CGLChoosePixelFormat(attributes, &format, &screens) == kCGLNoError, "CGLChoosePixelFormat");
    expect(CGLCreateContext(format, NULL, &context) == kCGLNoError, "CGLCreateContext");
    expect(CGLSetCurrentContext(context) == kCGLNoError, "surfaceless CGLSetCurrentContext");

    GLuint framebuffer, colorbuffer;
    glGenFramebuffers(1, &framebuffer);
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
    glGenRenderbuffers(1, &colorbuffer);
    glBindRenderbuffer(GL_RENDERBUFFER, colorbuffer);
    glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8, kSize, kSize);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, colorbuffer);
    expect(glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE, "offscreen framebuffer");
    glViewport(0, 0, kSize, kSize);

    CARenderer *renderer = [CARenderer rendererWithCGLContext: context options: nil];
    renderer.bounds = CGRectMake(0, 0, kSize, kSize);
    GLubyte centre[4];

    renderContents(renderer, (id) provided, centre);
    expect(isColor(centre, 255, 0, 0), "an image made from an image provider is drawn with its pixels");

    // Not an image: nothing is drawn, so the layer's own green background shows.
    NSObject *plain = [[NSObject alloc] init];
    NSString *text = [NSString stringWithFormat: @"not an image %d", 1];
    renderContents(renderer, plain, centre);
    expect(isColor(centre, 0, 255, 0), "contents that are a plain object are not drawn");
    renderContents(renderer, text, centre);
    expect(isColor(centre, 0, 255, 0), "contents that are a string are not drawn");
    [plain release];

    CGImageRef noData = imageWithoutData();
    if (noData != NULL) {
        renderContents(renderer, (id) noData, centre);
        expect(isColor(centre, 0, 255, 0), "an image whose data provider holds no data is not drawn");
        CGImageRelease(noData);
    }

    CGLSetCurrentContext(NULL);
}

int main(void)
{
    @autoreleasepool {
        CGImageRef provided = imageFromProvider();
        checkProviderData(provided);
        checkRenderer(provided);
        CGImageRelease(provided);
    }
    puts("PASS: CARenderer draws images made from image providers and skips contents that are not images");
    return 0;
}
