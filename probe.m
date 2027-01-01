// Public API only: draws our own patterns into small bitmaps and prints the pixels.
#import <AppKit/AppKit.h>
#include <stdio.h>

#define N 8
static unsigned char px[N * N * 4];
static CGColorSpaceRef rgb;

static CGContextRef begin(void) {
    memset(px, 0, sizeof(px));
    return CGBitmapContextCreate(px, N, N, 8, N * 4, rgb, kCGImageAlphaPremultipliedLast);
}

// rows from the top; . clear, R G B W K pure opaque, else [rrggbbaa]
static void end(CGContextRef c, const char *name) {
    printf("%s:", name);
    for (int y = 0; y < N; y++) {
        printf(" ");
        for (int x = 0; x < N; x++) {
            const unsigned char *p = px + (y * N + x) * 4;
            unsigned v = (unsigned) p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3];
            if (v == 0) printf(".");
            else if (v == 0xff0000ff) printf("R");
            else if (v == 0x00ff00ff) printf("G");
            else if (v == 0x0000ffff) printf("B");
            else if (v == 0xffffffff) printf("W");
            else if (v == 0x000000ff) printf("K");
            else printf("[%08x]", v);
        }
    }
    printf("\n");
    CGContextRelease(c);
}

static CGImageRef image(void) { // top row red green, bottom row blue white
    static const unsigned char d[16] = {255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255};
    CFDataRef data = CFDataCreate(NULL, d, 16);
    CGDataProviderRef p = CGDataProviderCreateWithCFData(data);
    CGImageRef i = CGImageCreate(2, 2, 8, 32, 8, rgb, kCGImageAlphaPremultipliedLast, p, NULL, false,
                                 kCGRenderingIntentDefault);
    CGDataProviderRelease(p);
    CFRelease(data);
    return i;
}

// blue 4x4, red 2x1 at the origin, green 1x1 at (0,3)
static void cell(void *info, CGContextRef c) {
    CGContextSetRGBFillColor(c, 0, 0, 1, 1);
    CGContextFillRect(c, CGRectMake(0, 0, 4, 4));
    CGContextSetRGBFillColor(c, 1, 0, 0, 1);
    CGContextFillRect(c, CGRectMake(0, 0, 2, 1));
    CGContextSetRGBFillColor(c, 0, 1, 0, 1);
    CGContextFillRect(c, CGRectMake(0, 3, 1, 1));
}
static void everywhere(void *info, CGContextRef c) {
    CGContextSetRGBFillColor(c, 1, 0, 0, 1);
    CGContextFillRect(c, CGRectMake(-16, -16, 32, 32));
}
static void stencil(void *info, CGContextRef c) {
    CGContextFillRect(c, CGRectMake(0, 0, 2, 1));
}
static void stencilColored(void *info, CGContextRef c) {
    CGContextSetRGBFillColor(c, 1, 0, 0, 1);
    CGContextFillRect(c, CGRectMake(0, 0, 2, 1));
}
static void pictured(void *info, CGContextRef c) {
    CGImageRef i = image();
    CGContextDrawImage(c, CGRectMake(0, 0, 2, 2), i);
    CGImageRelease(i);
}

static CGPatternRef make(void (*draw)(void *, CGContextRef), CGRect bounds, CGAffineTransform m, CGFloat xs,
                         CGFloat ys, bool colored) {
    CGPatternCallbacks cb = {0, draw, NULL};
    return CGPatternCreate(NULL, bounds, m, xs, ys, kCGPatternTilingConstantSpacing, colored, &cb);
}

static void setPattern(CGContextRef c, CGPatternRef p, CGFloat alpha) {
    CGColorSpaceRef s = CGColorSpaceCreatePattern(NULL);
    CGContextSetFillColorSpace(c, s);
    CGContextSetFillPattern(c, p, &alpha);
    CGColorSpaceRelease(s);
    CGPatternRelease(p);
}

static void fill(const char *name, CGPatternRef p, CGAffineTransform ctm, CGSize phase, CGFloat alpha) {
    CGContextRef c = begin();
    CGContextConcatCTM(c, ctm);
    CGContextSetPatternPhase(c, phase);
    setPattern(c, p, alpha);
    CGContextFillRect(c, CGRectApplyAffineTransform(CGRectMake(0, 0, N, N), CGAffineTransformInvert(ctm)));
    end(c, name);
}

#define ID CGAffineTransformIdentity
#define T(x, y) CGAffineTransformMakeTranslation(x, y)
#define S(x, y) CGAffineTransformMakeScale(x, y)
#define CELL(m, xs, ys) make(cell, CGRectMake(0, 0, 4, 4), m, xs, ys, true)
#define Z CGSizeZero

static void uncolored(const char *name, void (*draw)(void *, CGContextRef)) {
    CGContextRef c = begin();
    CGColorSpaceRef s = CGColorSpaceCreatePattern(rgb);
    CGPatternRef p = make(draw, CGRectMake(0, 0, 4, 4), ID, 4, 4, false);
    CGContextSetFillColorSpace(c, s);
    CGFloat green[4] = {0, 1, 0, 1};
    CGContextSetFillPattern(c, p, green);
    CGContextFillRect(c, CGRectMake(0, 0, N, N));
    CGPatternRelease(p);
    CGColorSpaceRelease(s);
    end(c, name);
}

static void nsfill(const char *name, CGAffineTransform ctm, BOOL flipped, NSPoint phase) {
    CGContextRef c = begin();
    CGImageRef i = image();
    NSImage *img = [[NSImage alloc] initWithCGImage: i size: NSMakeSize(2, 2)];
    CGImageRelease(i);
    CGContextConcatCTM(c, ctm);
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext: [NSGraphicsContext graphicsContextWithCGContext: c flipped: flipped]];
    [[NSGraphicsContext currentContext] setPatternPhase: phase];
    [[NSColor colorWithPatternImage: img] setFill];
    CGContextFillRect(c, CGRectApplyAffineTransform(CGRectMake(0, 0, N, N), CGAffineTransformInvert(ctm)));
    [NSGraphicsContext restoreGraphicsState];
    end(c, name);
}

static void tiled(const char *name, CGFloat scale, CGRect rect) {
    CGContextRef c = begin();
    CGImageRef i = image();
    CGContextScaleCTM(c, scale, scale);
    CGContextDrawTiledImage(c, rect, i);
    CGImageRelease(i);
    end(c, name);
}

static void straddle(void *info, CGContextRef c) {
    CGContextSetRGBFillColor(c, 1, 0, 0, 1);
    CGContextFillRect(c, CGRectMake(1, 1, 2, 2));
}
static void two(void *info, CGContextRef c) {
    everywhere(info, c);
    CGContextSetRGBFillColor(c, 0, 0, 1, 1);
    CGContextFillRect(c, CGRectMake(0, 0, 1, 1));
}
static void nocolor(void *info, CGContextRef c) {
    CGContextFillRect(c, CGRectMake(0, 0, 2, 1));
}
static void stencilStroke(void *info, CGContextRef c) {
    CGContextStrokeRect(c, CGRectMake(0.5, 0.5, 2, 2));
}

int main(void) {
    @autoreleasepool {
        rgb = CGColorSpaceCreateDeviceRGB();
        fill("clip-straddle", make(straddle, CGRectMake(0, 0, 2, 2), ID, 4, 4, true), ID, Z, 1);
        fill("clip-two", make(two, CGRectMake(0, 0, 2, 2), ID, 4, 4, true), ID, Z, 1);
        fill("clip-two-same-step", make(two, CGRectMake(0, 0, 4, 4), ID, 4, 4, true), ID, Z, 1);
        fill("no-color", make(nocolor, CGRectMake(0, 0, 4, 4), ID, 4, 4, true), ID, Z, 1);
        uncolored("uncolored-stroke", stencilStroke);

        CGContextRef c = begin();
        CGContextSetRGBFillColor(c, 0, 1, 0, 1);
        setPattern(c, make(nocolor, CGRectMake(0, 0, 4, 4), ID, 4, 4, true), 1);
        CGContextFillRect(c, CGRectMake(0, 0, N, N));
        end(c, "no-color-after-green");

        c = begin();
        CGContextSetAlpha(c, 0.5);
        setPattern(c, CELL(ID, 4, 4), 0.5);
        CGContextFillRect(c, CGRectMake(0, 0, N, N));
        end(c, "alpha-half-twice");

        c = begin();
        CGContextSetRGBFillColor(c, 1, 1, 1, 1);
        CGContextFillRect(c, CGRectMake(0, 0, N, N));
        CGColorSpaceRef s = CGColorSpaceCreatePattern(NULL);
        CGContextSetFillColorSpace(c, s);
        CGContextFillRect(c, CGRectMake(0, 0, 4, 4));
        CGColorSpaceRelease(s);
        end(c, "space-without-pattern");
    }
    return 0;
}
