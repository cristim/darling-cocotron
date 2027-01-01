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

// red everywhere, then a blue unit at (15, 15)
static void top(void *info, CGContextRef c) {
    rect(c, 1, 0, 0, CGRectMake(-32, -32, 64, 64));
    rect(c, 0, 0, 1, CGRectMake(15, 15, 1, 1));
}

int main(void) {
    @autoreleasepool {
        alarm(40);
        rgb = CGColorSpaceCreateDeviceRGB();
        fill("same-16-top-phase-4", make(NULL, top, CGRectMake(0, 0, 16, 16), ID, 16, 16, true), CGSizeMake(4, 4));
        fill("same-4-top-two", make(NULL, two, CGRectMake(0, 0, 4, 4), ID, 4, 4, true), CGSizeMake(1, 1));
    }
    return 0;
}
