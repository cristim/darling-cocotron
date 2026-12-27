// CFLAGS: -framework AppKit -framework Foundation -framework CoreGraphics -Wno-deprecated-declarations
// Prints where and in which colour NSFrameRect and NSFrameRectWithWidth paint into a 40x40 bitmap.
#import <AppKit/AppKit.h>
#include <stdio.h>

static NSBitmapImageRep *rep;

static void show(const char *name, void (^draw)(void)) {
    rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL pixelsWide: 40 pixelsHigh: 40 bitsPerSample: 8
        samplesPerPixel: 4 hasAlpha: YES isPlanar: NO colorSpaceName: NSDeviceRGBColorSpace bytesPerRow: 160 bitsPerPixel: 32];
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep: rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext: context];
    CGContextRef cg = [context graphicsPort];
    CGContextSetRGBFillColor(cg, 1, 1, 1, 1);
    CGContextFillRect(cg, CGRectMake(0, 0, 40, 40));
    draw();
    [context flushGraphics];
    [NSGraphicsContext restoreGraphicsState];
    unsigned char *p = [rep bitmapData];
    long row = [rep bytesPerRow];
    int minx = 40, miny = 40, maxx = -1, maxy = -1, count = 0;
    for (int y = 0; y < 40; y++)
        for (int x = 0; x < 40; x++) {
            unsigned char *q = p + y * row + x * 4;
            if (q[0] == 255 && q[1] == 255 && q[2] == 255 && q[3] == 255) continue;
            count++;
            if (x < minx) minx = x;
            if (x > maxx) maxx = x;
            if (y < miny) miny = y;
            if (y > maxy) maxy = y;
        }
    printf("%-34s", name);
    if (!count) { printf(" nothing\n"); return; }
    // the top left corner, the middle of the left edge, one pixel further in, and the centre
    int px[4][2] = {{minx, miny}, {minx, (miny + maxy) / 2}, {minx + 1, (miny + maxy) / 2}, {(minx + maxx) / 2, (miny + maxy) / 2}};
    printf(" cols %d-%d rows %d-%d painted %d", minx, maxx, miny, maxy, count);
    for (int i = 0; i < 4; i++) {
        unsigned char *q = p + px[i][1] * row + px[i][0] * 4;
        printf(" %02x%02x%02x%02x", q[0], q[1], q[2], q[3]);
    }
    printf("\n");
}

static void colors(CGFloat alpha) {
    [[NSColor colorWithDeviceRed: 1 green: 0 blue: 0 alpha: alpha] setFill];
    [[NSColor colorWithDeviceRed: 0 green: 0 blue: 1 alpha: alpha] setStroke];
}

int main(void) {
    @autoreleasepool {
        NSRect r = NSMakeRect(10, 8, 12, 9);
        show("frame", ^{ colors(1); NSFrameRect(r); });
        show("frame width 1", ^{ colors(1); NSFrameRectWithWidth(r, 1); });
        show("frame half alpha", ^{ colors(0.5); NSFrameRect(r); });
        show("frame width 1 half alpha", ^{ colors(0.5); NSFrameRectWithWidth(r, 1); });
        show("frame clear", ^{ colors(0); NSFrameRect(r); });
        show("frame fractional", ^{ colors(1); NSFrameRect(NSMakeRect(10.5, 8.5, 12, 9)); });
        show("frame width 1 fractional", ^{ colors(1); NSFrameRectWithWidth(NSMakeRect(10.5, 8.5, 12, 9), 1); });
        show("frame quarter offset", ^{ colors(1); NSFrameRect(NSMakeRect(10.25, 8.25, 12, 9)); });
        show("frame width 3", ^{ colors(1); NSFrameRectWithWidth(r, 3); });
        show("frame width 7", ^{ colors(1); NSFrameRectWithWidth(r, 7); });
        show("frame width 0", ^{ colors(1); NSFrameRectWithWidth(r, 0); });
        show("frame 1x9", ^{ colors(1); NSFrameRect(NSMakeRect(10, 8, 1, 9)); });
        show("frame 2x2", ^{ colors(1); NSFrameRect(NSMakeRect(10, 8, 2, 2)); });
        show("frame 0x9", ^{ colors(1); NSFrameRect(NSMakeRect(10, 8, 0, 9)); });
        show("frame scaled 2x", ^{
            colors(1);
            CGContextScaleCTM([[NSGraphicsContext currentContext] graphicsPort], 2, 2);
            NSFrameRect(NSMakeRect(5, 4, 6, 5));
        });
        show("frame scaled 1.5x", ^{
            colors(1);
            CGContextScaleCTM([[NSGraphicsContext currentContext] graphicsPort], 1.5, 1.5);
            NSFrameRect(NSMakeRect(5, 4, 6, 5));
        });
        show("frame, stroke width 4 set", ^{
            colors(1);
            CGContextSetLineWidth([[NSGraphicsContext currentContext] graphicsPort], 4);
            NSFrameRect(r);
        });
    }
    return 0;
}
