// Public API only: draws our own patterns into small bitmaps and prints the pixels.
#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#define N 8
static unsigned char px[N * N * 4];
static CGColorSpaceRef rgb;

static CGContextRef begin(void) {
    memset(px, 0, sizeof(px));
    return CGBitmapContextCreate(px, N, N, 8, N * 4, rgb, kCGImageAlphaPremultipliedLast);
}

// rows from the top; . clear, R G B W K pure opaque, else [rrggbbaa]
static void show(const char *name, const unsigned char *data, int w, int h) {
    printf("%s:", name);
    for (int y = 0; y < h; y++) {
        printf(" ");
        for (int x = 0; x < w; x++) {
            const unsigned char *p = data + (y * w + x) * 4;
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
    fflush(stdout);
}

static void end(CGContextRef c, const char *name) {
    show(name, px, N, N);
    CGContextRelease(c);
}

static void rect(CGContextRef c, CGFloat r, CGFloat g, CGFloat b, CGRect where) {
    CGContextSetRGBFillColor(c, r, g, b, 1);
    CGContextFillRect(c, where);
}
static int calls;
// blue 4x4, red 2x1 at the origin, green 1x1 at (0,3)
static void cell(void *info, CGContextRef c) {
    calls++;
    rect(c, 0, 0, 1, CGRectMake(0, 0, 4, 4));
    rect(c, 1, 0, 0, CGRectMake(0, 0, 2, 1));
    rect(c, 0, 1, 0, CGRectMake(0, 3, 1, 1));
}
// one red unit at x = *info
static void mark(void *info, CGContextRef c) {
    calls++;
    rect(c, 1, 0, 0, CGRectMake(*(CGFloat *) info, 0, 1, 1));
}
// one red unit at (*info, *info)
static void corner(void *info, CGContextRef c) {
    calls++;
    rect(c, 1, 0, 0, CGRectMake(*(CGFloat *) info, *(CGFloat *) info, 1, 1));
}
// red everywhere, then a blue unit at the origin
static void two(void *info, CGContextRef c) {
    calls++;
    rect(c, 1, 0, 0, CGRectMake(-32, -32, 64, 64));
    rect(c, 0, 0, 1, CGRectMake(0, 0, 1, 1));
}
// 1 unit stripes red, green, blue around x = 2992
static void stripes(void *info, CGContextRef c) {
    rect(c, 0, 0, 0, CGRectMake(0, 0, 3000, 4));
    for (int x = 2992; x < 3000; x++)
        rect(c, x % 3 == 0, x % 3 == 1, x % 3 == 2, CGRectMake(x, x & 1, 1, 2));
}
static void dot(void *info, CGContextRef c) {
    rect(c, 1, 0, 0, CGRectMake(0, 0, 1, 1));
}

static CGPatternRef make(void *info, void (*draw)(void *, CGContextRef), CGRect bounds, CGAffineTransform m,
                         CGFloat xs, CGFloat ys, bool colored) {
    CGPatternCallbacks cb = {0, draw, NULL};
    return CGPatternCreate(info, bounds, m, xs, ys, kCGPatternTilingConstantSpacing, colored, &cb);
}

static void setPattern(CGContextRef c, CGPatternRef p) {
    CGFloat alpha = 1;
    CGColorSpaceRef s = CGColorSpaceCreatePattern(NULL);
    CGContextSetFillColorSpace(c, s);
    CGContextSetFillPattern(c, p, &alpha);
    CGColorSpaceRelease(s);
    CGPatternRelease(p);
}

static void fill(const char *name, CGPatternRef p, CGSize phase) {
    CGContextRef c = begin();
    CGContextSetPatternPhase(c, phase);
    setPattern(c, p);
    CGContextFillRect(c, CGRectMake(0, 0, N, N));
    end(c, name);
}

#define ID CGAffineTransformIdentity
#define Z CGSizeZero
#define CELL(xs, ys) make(NULL, cell, CGRectMake(0, 0, 4, 4), ID, xs, ys, true)

static int released;
static void release(void *info) { released++; }

static void steps(const char *name, CGFloat xs, CGFloat ys) {
    char label[64];
    fill(name, CELL(xs, ys), Z);
    snprintf(label, sizeof(label), "%s-phase-2-1", name);
    fill(label, CELL(xs, ys), CGSizeMake(2, 1));
    snprintf(label, sizeof(label), "%s-phase-minus-2-1", name);
    fill(label, CELL(xs, ys), CGSizeMake(-2, -1));
}

static void alone(const char *which) {
    CGFloat xs = 4, ys = 4, bad = strncmp(which, "nan", 3) == 0 ? NAN : strncmp(which, "inf", 3) == 0 ? INFINITY : 0;
    if (strstr(which, "-x") || strstr(which, "-both")) xs = bad;
    if (strstr(which, "-y") || strstr(which, "-both")) ys = bad;
    CGPatternRef p = CELL(xs, ys);
    printf("%s created=%d\n", which, p != NULL);
    fflush(stdout);
    if (p == NULL)
        return;
    CGContextRef c = begin();
    CGContextSetRGBFillColor(c, 0, 1, 0, 1);
    setPattern(c, p);
    CGContextFillRect(c, CGRectMake(0, 0, N, N));
    end(c, which);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        alarm(40);
        rgb = CGColorSpaceCreateDeviceRGB();
        if (argc > 1) {
            alone(argv[1]);
            return 0;
        }
        steps("step-4096", 4096, 4096);
        steps("step-32768", 32768, 32768);
        steps("step-4194304", 4194304, 4194304);
        steps("step-wide-x", 4194304, 4);
        steps("step-wide-y", 4, 4194304);
        steps("step-max", CGFLOAT_MAX, CGFLOAT_MAX);

        fill("large-cell", make(NULL, stripes, CGRectMake(0, 0, 3000, 4), ID, 3000, 4, true), CGSizeMake(-2992, 0));
        fill("large-cell-matrix-2", make(NULL, stripes, CGRectMake(0, 0, 3000, 4),
             CGAffineTransformMakeScale(2, 2), 3000, 4, true), CGSizeMake(-5984, 0));

        CGFloat at30 = 30, at62 = 62, at98 = 98, six = 6;
        calls = 0;
        fill("overlap-32-step-1", make(&at30, mark, CGRectMake(0, 0, 32, 4), ID, 1, 4, true), Z);
        printf("overlap-32-step-1 calls>100=%d\n", calls > 100);
        fill("overlap-64-step-1", make(&at62, mark, CGRectMake(0, 0, 64, 4), ID, 1, 4, true), Z);
        fill("overlap-100x100-step-1", make(&at98, corner, CGRectMake(0, 0, 100, 100), ID, 1, 1, true), Z);

        fill("same-bounds-outside", make(&six, corner, CGRectMake(0, 0, 4, 4), ID, 4, 4, true), Z);
        fill("big-bounds-outside", make(&six, corner, CGRectMake(0, 0, 5, 5), ID, 4, 4, true), Z);
        fill("big-bounds-two", make(NULL, two, CGRectMake(0, 0, 8, 8), ID, 4, 4, true), Z);
        fill("x-small-y-same-two", make(NULL, two, CGRectMake(0, 0, 2, 4), ID, 4, 4, true), Z);
        fill("x-same-y-small-two", make(NULL, two, CGRectMake(0, 0, 4, 2), ID, 4, 4, true), Z);
        fill("small-bounds-far", make(&six, corner, CGRectMake(0, 0, 2, 2), ID, 4, 4, true), Z);

        fill("rotate-45", make(NULL, cell, CGRectMake(0, 0, 4, 4), CGAffineTransformMakeRotation(M_PI_4), 4, 4, true), Z);
        fill("step-fraction-2.5", make(NULL, dot, CGRectMake(0, 0, 1, 1), ID, 2.5, 2.5, true), Z);
        fill("step-fraction-3.5", CELL(3.5, 3.5), Z);

        CGColorSpaceRef based = CGColorSpaceCreatePattern(rgb), plain = CGColorSpaceCreatePattern(NULL);
        CGFloat comps[4] = {0, 1, 0, 1}, one = 1;
        CGPatternRef p = CELL(4, 4);
        CGContextRef c = begin();
        CGContextSetRGBFillColor(c, 0, 1, 0, 1);
        CGContextSetFillColorSpace(c, based);
        CGContextFillRect(c, CGRectMake(0, 0, N, N));
        end(c, "based-space-no-pattern");
        c = begin();
        CGContextSetFillColorSpace(c, based);
        CGContextSetFillPattern(c, p, comps);
        CGContextFillRect(c, CGRectMake(0, 0, N, N));
        end(c, "colored-pattern-in-based-space");
        CGColorRef color = CGColorCreateWithPattern(based, p, comps);
        printf("colored-in-based-color created=%d\n", color != NULL);
        if (color != NULL) {
            c = begin();
            CGContextSetFillColorWithColor(c, color);
            CGContextFillRect(c, CGRectMake(0, 0, N, N));
            end(c, "colored-in-based-color");
            CGColorRelease(color);
        }
        CGPatternRef stencil = make(NULL, dot, CGRectMake(0, 0, 4, 4), ID, 4, 4, false);
        c = begin();
        CGContextSetRGBFillColor(c, 0, 1, 0, 1);
        CGContextSetFillColorSpace(c, plain);
        CGContextSetFillPattern(c, stencil, &one);
        CGContextFillRect(c, CGRectMake(0, 0, N, N));
        end(c, "uncolored-pattern-in-plain-space");
        CGPatternRelease(stencil);
        CGPatternRelease(p);

        @autoreleasepool {
            CGPatternCallbacks cb = {0, cell, release};
            CGPatternRef q = CGPatternCreate(NULL, CGRectMake(0, 0, 4, 4), ID, 4, 4,
                                             kCGPatternTilingConstantSpacing, true, &cb);
            CGColorRef k = CGColorCreateWithPattern(plain, q, &one);
            c = begin();
            CGContextSetFillColorWithColor(c, k);
            CGContextFillRect(c, CGRectMake(0, 0, N, N));
            CGContextSetFillPattern(c, q, &one);
            CGContextFillRect(c, CGRectMake(0, 0, N, N));
            CGPatternRelease(q);
            CGColorRelease(k);
            printf("released-while-in-context=%d\n", released);
            CGContextRelease(c);
        }
        printf("released-after=%d\n", released);

        // a layer
        c = begin();
        CGLayerRef layer = CGLayerCreateWithContext(c, CGSizeMake(6, 6), NULL);
        CGContextRef inside = CGLayerGetContext(layer);
        setPattern(inside, CELL(4, 4));
        CGContextFillRect(inside, CGRectMake(0, 0, 6, 6));
        CGContextDrawLayerAtPoint(c, CGPointMake(1, 1), layer);
        CGLayerRelease(layer);
        end(c, "layer-6-at-1-1");

        // a bitmap of 8x8 pixels that is 4x4 points
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL pixelsWide: N pixelsHigh: N
                bitsPerSample: 8 samplesPerPixel: 4 hasAlpha: YES isPlanar: NO
                colorSpaceName: NSDeviceRGBColorSpace bytesPerRow: N * 4 bitsPerPixel: 32];
        [rep setSize: NSMakeSize(4, 4)];
        memset([rep bitmapData], 0, N * N * 4);
        NSGraphicsContext *g = [NSGraphicsContext graphicsContextWithBitmapImageRep: rep];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext: g];
        setPattern([g CGContext], CELL(4, 4));
        CGContextFillRect([g CGContext], CGRectMake(0, 0, 4, 4));
        [g flushGraphics];
        [NSGraphicsContext restoreGraphicsState];
        show("rep-scale-2", [rep bitmapData], N, N);

        // NSColor with a 2x2 image, in that bitmap and in a plain context
        static const unsigned char d[16] = {255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255};
        CFDataRef data = CFDataCreate(NULL, d, 16);
        CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
        CGImageRef image = CGImageCreate(2, 2, 8, 32, 8, rgb, kCGImageAlphaPremultipliedLast, provider, NULL, false,
                                         kCGRenderingIntentDefault);
        NSImage *img = [[NSImage alloc] initWithCGImage: image size: NSMakeSize(2, 2)];
        memset([rep bitmapData], 0, N * N * 4);
        g = [NSGraphicsContext graphicsContextWithBitmapImageRep: rep];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext: g];
        [[NSColor colorWithPatternImage: img] setFill];
        CGContextFillRect([g CGContext], CGRectMake(0, 0, 4, 4));
        [g flushGraphics];
        [NSGraphicsContext restoreGraphicsState];
        show("ns-rep-scale-2", [rep bitmapData], N, N);

        c = begin();
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext: [NSGraphicsContext graphicsContextWithCGContext: c flipped: NO]];
        [[NSColor colorWithPatternImage: img] set];
        NSRectFill(NSMakeRect(0, 0, N, N));
        [NSGraphicsContext restoreGraphicsState];
        end(c, "ns-rectfill");
    }
    return 0;
}
