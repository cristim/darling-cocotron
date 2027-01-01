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

static void area(const char *name, CGPatternRef p, CGRect where) {
    CGContextRef c = begin();
    setPattern(c, p);
    CGContextFillRect(c, where);
    end(c, name);
}

int main(void) {
    @autoreleasepool {
        alarm(40);
        rgb = CGColorSpaceCreateDeviceRGB();
        const CGRect bitmap = CGRectMake(0, 0, N, N), wide = CGRectMake(-64, -64, 128, 128);
        CGFloat at5 = 5, at20 = 20, at30 = 30, at1500 = 1500, minus = -1;
#define ROW(x, w) make(&x, mark, CGRectMake(0, 0, w, 4), ID, 1, 4, true)
        area("overlap-mark-5", ROW(at5, 32), bitmap);
        area("overlap-mark-5-wide-fill", ROW(at5, 32), wide);
        area("overlap-mark-20-wide-fill", ROW(at20, 32), wide);
        area("overlap-mark-30-wide-fill", ROW(at30, 32), wide);
        area("overlap-mark-1500-wide-fill", ROW(at1500, 2000), CGRectMake(-4096, 0, 8192, 8));
        area("before-origin", make(&minus, corner, CGRectMake(0, 0, 2, 2), ID, 4, 4, true), bitmap);
        area("before-origin-wide-fill", make(&minus, corner, CGRectMake(0, 0, 2, 2), ID, 4, 4, true), wide);
        area("before-origin-huge-step", make(&minus, corner, CGRectMake(0, 0, 2, 2), ID, 4096, 4096, true), wide);
        fill("before-origin-huge-step-phase-2", make(&minus, corner, CGRectMake(0, 0, 2, 2), ID, 4096, 4096, true),
             CGSizeMake(2, 2));
        fill("two-huge-step-phase-2", make(NULL, two, CGRectMake(0, 0, 2, 2), ID, 4096, 4096, true), CGSizeMake(2, 2));
        fill("step-2.5-matrix-2", make(NULL, dot, CGRectMake(0, 0, 1, 1), CGAffineTransformMakeScale(2, 2), 2.5, 2.5,
             true), Z);
        fill("step-huge-matrix-2", make(NULL, cell, CGRectMake(0, 0, 4, 4), CGAffineTransformMakeScale(2, 2), 4096,
             4096, true), Z);
        CGFloat one = 1;
        CGColorSpaceRef plain = CGColorSpaceCreatePattern(NULL);
        CGPatternRef stencil = make(NULL, stripes, CGRectMake(0, 0, 4, 4), ID, 4, 4, false);
        CGContextRef c = begin();
        CGContextSetRGBFillColor(c, 0, 1, 0, 1);
        CGContextSetFillColorSpace(c, plain);
        CGContextSetFillPattern(c, stencil, &one);
        CGContextFillRect(c, bitmap);
        end(c, "uncolored-in-plain-space-own-colors");
    }
    return 0;
}
