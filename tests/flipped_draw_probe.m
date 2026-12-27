// CFLAGS: -framework AppKit -framework Foundation -framework CoreGraphics -Wno-deprecated-declarations
// Geometry probe: where each drawing call lands, and which way up, in unflipped and flipped contexts.
// Canvas 100x100, row 0 is the top. Every item is at point (30,40), size 20x16.
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <string.h>

typedef void (^Draw)(void);

static CGContextRef cg(void) { return (CGContextRef)[[NSGraphicsContext currentContext] graphicsPort]; }
#define R NSMakeRect(30, 40, 20, 16)
#define P NSMakePoint(30, 40)
#define SRC NSCompositeSourceOver
#define HALF NSMakeRect(0, 0, 20, 8)

static NSBitmapImageRep *newRep(int w, int h) {
    return [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL pixelsWide: w pixelsHigh: h
                bitsPerSample: 8 samplesPerPixel: 4 hasAlpha: YES isPlanar: NO
                colorSpaceName: NSDeviceRGBColorSpace bytesPerRow: 0 bitsPerPixel: 0] autorelease];
}

// 20x16, top half red, bottom half blue, written straight into the pixels.
static NSBitmapImageRep *pixelRep(void) {
    NSBitmapImageRep *rep = newRep(20, 16);
    for (int y = 0; y < 16; y++) {
        unsigned char *p = [rep bitmapData] + y * [rep bytesPerRow];
        for (int x = 0; x < 20; x++, p += 4) {
            p[0] = y < 8 ? 255 : 0; p[1] = 0; p[2] = y < 8 ? 0 : 255; p[3] = 255;
        }
    }
    return rep;
}

static NSImage *pixelImage(void) {
    NSImage *image = [[[NSImage alloc] initWithSize: NSMakeSize(20, 16)] autorelease];
    [image addRepresentation: pixelRep()];
    return image;
}

static void halves(CGFloat redY, CGFloat blueY) {
    [[NSColor colorWithDeviceRed: 1 green: 0 blue: 0 alpha: 1] set];
    NSRectFill(NSMakeRect(0, redY, 20, 8));
    [[NSColor colorWithDeviceRed: 0 green: 0 blue: 1 alpha: 1] set];
    NSRectFill(NSMakeRect(0, blueY, 20, 8));
}

static NSImage *lockedImage(BOOL flipped) {
    NSImage *image = [[[NSImage alloc] initWithSize: NSMakeSize(20, 16)] autorelease];
    if (flipped)
        [image setFlipped: YES];
    [image lockFocus];
    halves(flipped ? 0 : 8, flipped ? 8 : 0); // red is meant to be on top
    [image unlockFocus];
    return image;
}

static NSImage *handlerImage(BOOL flipped) {
    return [NSImage imageWithSize: NSMakeSize(20, 16) flipped: flipped drawingHandler: ^BOOL(NSRect r) {
        halves(flipped ? 0 : 8, flipped ? 8 : 0);
        return YES;
    }];
}

static void red(void) {
    [[NSColor colorWithDeviceRed: 1 green: 0 blue: 0 alpha: 1] set];
}

static NSDictionary *textAttributes(void) {
    return [NSDictionary dictionaryWithObjectsAndKeys: [NSFont fontWithName: @"Helvetica" size: 12], NSFontAttributeName,
            [NSColor blackColor], NSForegroundColorAttributeName, nil];
}

static NSMutableArray *names, *draws;

static void add(NSString *name, Draw draw) {
    [names addObject: name];
    [draws addObject: [[draw copy] autorelease]];
}

static void addImageCases(NSString *prefix, NSImage *(^make)(void), BOOL all) {
#define ADD(n, ...) add([prefix stringByAppendingString: n], ^{ NSImage *i = make(); __VA_ARGS__; })
    ADD(@".drawAtPoint:fromRect:", [i drawAtPoint: P fromRect: NSZeroRect operation: SRC fraction: 1]);
    ADD(@".drawInRect:", [i drawInRect: R]);
    ADD(@".drawInRect:fromRect:", [i drawInRect: R fromRect: NSZeroRect operation: SRC fraction: 1]);
    ADD(@".respectFlipped:YES", [i drawInRect: R fromRect: NSZeroRect operation: SRC fraction: 1 respectFlipped: YES hints: nil]);
    ADD(@".compositeToPoint:", [i compositeToPoint: P operation: SRC]);
    if (all) {
        ADD(@".respectFlipped:NO", [i drawInRect: R fromRect: NSZeroRect operation: SRC fraction: 1 respectFlipped: NO hints: nil]);
        ADD(@".dissolveToPoint:", [i dissolveToPoint: P fraction: 1]);
        ADD(@".compositeToPoint:fromRect:", [i compositeToPoint: P fromRect: NSZeroRect operation: SRC]);
        ADD(@".drawAtPoint:bottomHalf", [i drawAtPoint: P fromRect: HALF operation: SRC fraction: 1]);
        ADD(@".drawInRect:bottomHalf", [i drawInRect: R fromRect: HALF operation: SRC fraction: 1]);
        ADD(@".compositeToPoint:bottomHalf", [i compositeToPoint: P fromRect: HALF operation: SRC]);
        ADD(@".dissolveToPoint:bottomHalf", [i dissolveToPoint: P fromRect: HALF fraction: 1]);
    }
#undef ADD
}

static void buildCases(void) {
    names = [NSMutableArray new];
    draws = [NSMutableArray new];
    addImageCases(@"bitmapImage", ^{ return pixelImage(); }, YES);
    addImageCases(@"lockFocus", ^{ return lockedImage(NO); }, NO);
    addImageCases(@"setFlipped+lockFocus", ^{ return lockedImage(YES); }, NO);
    addImageCases(@"handler(flipped:NO)", ^{ return handlerImage(NO); }, NO);
    addImageCases(@"handler(flipped:YES)", ^{ return handlerImage(YES); }, NO);
    add(@"rep.drawAtPoint:", ^{ [pixelRep() drawAtPoint: P]; });
    add(@"rep.drawInRect:", ^{ [pixelRep() drawInRect: R]; });
    add(@"rep.draw", ^{ [pixelRep() draw]; });
    add(@"NSRectFill", ^{ red(); NSRectFill(R); });
    add(@"NSRectFillUsingOperation.SourceOver", ^{ red(); NSRectFillUsingOperation(R, SRC); });
    add(@"NSRectFillUsingOperation.PlusDarker", ^{ red(); NSRectFillUsingOperation(R, NSCompositePlusDarker); });
    add(@"NSRectFillListWithColorsUsingOperation", ^{
        NSRect r = R;
        NSColor *c = [NSColor colorWithDeviceRed: 1 green: 0 blue: 0 alpha: 1];
        NSRectFillListWithColorsUsingOperation(&r, &c, 1, SRC);
    });
    add(@"NSBezierPath.fillRect:", ^{ red(); [NSBezierPath fillRect: R]; });
    add(@"bezierPathWithRect.fill", ^{ red(); [[NSBezierPath bezierPathWithRect: R] fill]; });
    add(@"NSFrameRect", ^{ red(); NSFrameRect(R); });
    add(@"CGContextFillRect.PlusDarker", ^{
        CGContextSetRGBFillColor(cg(), 1, 0, 0, 1);
        CGContextSetBlendMode(cg(), kCGBlendModePlusDarker);
        CGContextFillRect(cg(), NSRectToCGRect(R));
    });
    add(@"CGContextDrawImage", ^{ CGContextDrawImage(cg(), NSRectToCGRect(R), [pixelRep() CGImage]); });
    add(@"CGContextDrawLayerAtPoint", ^{
        CGLayerRef layer = CGLayerCreateWithContext(cg(), CGSizeMake(20, 16), NULL);
        CGContextRef c = CGLayerGetContext(layer);
        CGContextSetRGBFillColor(c, 1, 0, 0, 1);
        CGContextFillRect(c, CGRectMake(0, 8, 20, 8));
        CGContextSetRGBFillColor(c, 0, 0, 1, 1);
        CGContextFillRect(c, CGRectMake(0, 0, 20, 8));
        CGContextDrawLayerAtPoint(cg(), CGPointMake(30, 40), layer);
        CGLayerRelease(layer);
    });
    add(@"NSString.drawAtPoint:", ^{ [@"Hg" drawAtPoint: P withAttributes: textAttributes()]; });
    add(@"NSAttributedString.drawAtPoint:", ^{
        [[[[NSAttributedString alloc] initWithString: @"Hg" attributes: textAttributes()] autorelease] drawAtPoint: P];
    });
    add(@"NSAttributedString.drawInRect:", ^{
        [[[[NSAttributedString alloc] initWithString: @"Hg" attributes: textAttributes()] autorelease] drawInRect: R];
    });
}

static void white(NSRect r) {
    [[NSColor colorWithDeviceRed: 1 green: 1 blue: 1 alpha: 1] set];
    NSRectFill(r);
}

@interface ProbeView : NSView {
@public
    Draw draw;
    CGFloat offset;
}
@end
@implementation ProbeView
- (BOOL) isFlipped { return YES; }
- (void) paint {
    white([self bounds]);
    if (draw == nil)
        return;
    [NSGraphicsContext saveGraphicsState];
    CGContextTranslateCTM(cg(), 0, offset); // item stays at P while the view is scrolled by offset
    @try {
        draw();
    } @catch (NSException *e) {
        printf("  exception %s\n", [[e name] UTF8String]);
    }
    [NSGraphicsContext restoreGraphicsState];
}
- (void) drawRect: (NSRect) r { [self paint]; }
@end

static void report(NSString *name, const char *kind, NSBitmapImageRep *rep) {
    int minX = 1 << 20, minY = 1 << 20, maxX = -1, maxY = -1;
    double redSum = 0, blueSum = 0;
    long redCount = 0, blueCount = 0;
    if (rep == nil) {
        printf("%-52s %-9s no bitmap\n", [name UTF8String], kind);
        return;
    }
    int w = (int) [rep pixelsWide], h = (int) [rep pixelsHigh];
    int scale = w >= 200 ? w / 100 : 1;
    for (int y = 0; y < h; y++)
        for (int x = 0; x < w; x++) {
            NSUInteger px[5] = {0, 0, 0, 0, 0};
            [rep getPixel: px atX: x y: y];
            int a = ([rep bitmapFormat] & NSAlphaFirstBitmapFormat) ? 1 : 0;
            int r = (int) px[a], g = (int) px[a + 1], b = (int) px[a + 2];
            if ([rep samplesPerPixel] == 4 && px[a ? 0 : 3] == 0)
                continue;
            if (r > 215 && g > 215 && b > 215)
                continue;
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
            if (r > 150 && b < 110 && g < 110) { redSum += y; redCount++; }
            if (b > 150 && r < 110) { blueSum += y; blueCount++; }
        }
    if (maxX < 0) {
        printf("%-52s %-9s nothing\n", [name UTF8String], kind);
        return;
    }
    const char *up = "-";
    if (redCount && blueCount)
        up = redSum / redCount < blueSum / blueCount ? "red-up" : "blue-up";
    else if (redCount)
        up = "red-only";
    else if (blueCount)
        up = "blue-only";
    printf("%-52s %-9s rows %d-%d cols %d-%d %s\n", [name UTF8String], kind, minY / scale, (maxY + 1) / scale - 1,
           minX / scale, (maxX + 1) / scale - 1, up);
}

static void runBitmap(NSString *name, Draw draw, BOOL flipped) {
    NSBitmapImageRep *rep = newRep(100, 100);
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep: rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext: context];
    if (flipped) {
        CGContextRef c = cg();
        CGContextTranslateCTM(c, 0, 100);
        CGContextScaleCTM(c, 1, -1);
        context = [NSGraphicsContext graphicsContextWithCGContext: c flipped: YES];
        [NSGraphicsContext setCurrentContext: context];
    }
    white(NSMakeRect(0, 0, 100, 100));
    @try {
        draw();
    } @catch (NSException *e) {
        printf("  exception %s\n", [[e name] UTF8String]);
    }
    [context flushGraphics];
    [NSGraphicsContext restoreGraphicsState];
    report(name, flipped ? "flipped" : "unflipped", rep);
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        [NSApplication sharedApplication];
        buildCases();

        ProbeView *view = [[ProbeView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)];

        ProbeView *doc = [[ProbeView alloc] initWithFrame: NSMakeRect(0, 0, 100, 400)];
        doc->offset = 120;
        NSScrollView *scroll = [[NSScrollView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)];
        [scroll setBorderType: NSNoBorder];
        [scroll setDocumentView: doc];
        [[scroll contentView] scrollToPoint: NSMakePoint(0, 120)];
        [scroll reflectScrolledClipView: [scroll contentView]];
        NSRect visible = [[scroll contentView] bounds];
        printf("scrolled clip bounds origin y %d height %d\n", (int) visible.origin.y, (int) visible.size.height);

        NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 100, 100)
                                                       styleMask: NSBorderlessWindowMask
                                                         backing: NSBackingStoreBuffered
                                                           defer: NO];
        ProbeView *shown = [[ProbeView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)];
        [[window contentView] addSubview: shown];
        [window orderFrontRegardless];
        [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 1]];

        for (NSUInteger n = 0; n < [names count]; n++) {
            @autoreleasepool {
                NSString *name = [names objectAtIndex: n];
                Draw draw = [draws objectAtIndex: n];
                runBitmap(name, draw, NO);
                runBitmap(name, draw, YES);

                view->draw = draw;
                NSBitmapImageRep *rep = newRep(100, 100);
                [view cacheDisplayInRect: [view bounds] toBitmapImageRep: rep];
                report(name, "view", rep);

                doc->draw = draw;
                rep = newRep(100, 100);
                [scroll cacheDisplayInRect: [scroll bounds] toBitmapImageRep: rep];
                report(name, "scrolled", rep);

                shown->draw = draw;
                rep = nil;
                if ([shown lockFocusIfCanDraw]) {
                    [shown paint];
                    [[NSGraphicsContext currentContext] flushGraphics];
                    rep = [[[NSBitmapImageRep alloc] initWithFocusedViewRect: [shown bounds]] autorelease];
                    [shown unlockFocus];
                }
                report(name, "window", rep);

                // What the window's own display of the view (drawRect:) left in its backing.
                [shown display];
                rep = nil;
                if ([shown lockFocusIfCanDraw]) {
                    rep = [[[NSBitmapImageRep alloc] initWithFocusedViewRect: [shown bounds]] autorelease];
                    [shown unlockFocus];
                }
                report(name, "displayed", rep);
            }
        }
        printf("done %lu cases\n", (unsigned long) [names count]);
    }
    return 0;
}
