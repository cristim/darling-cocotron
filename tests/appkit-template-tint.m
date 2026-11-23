// A template image (a system symbol) takes the control's contentTintColor in an image view and a button, stays
// black without one, and a button dims the tinted image when disabled. A non-template image is never tinted.
#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>

@interface NSImage (Private)
- (NSImage *) _imageTintedWithColor: (NSColor *) color size: (NSSize) size;
@end

enum { N = 40 };
static int failures;

static void expectThat(BOOL ok, NSString *what) {
    fprintf(stderr, "%s: %s\n", ok ? "PASS" : "FAIL", [what UTF8String]);
    if (!ok)
        failures++;
}

typedef struct {
    int opaque, red, black, maxAlpha;
} Census;

// Draws through the block into an N x N bitmap and counts what came out.
static Census draw(void (^block)(void)) {
    unsigned char pixels[N * N * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef port = CGBitmapContextCreate(pixels, N, N, 8, N * 4, space, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    [NSGraphicsContext setCurrentContext: [NSGraphicsContext graphicsContextWithGraphicsPort: port flipped: NO]];
    block();
    [NSGraphicsContext setCurrentContext: nil];
    CGContextRelease(port);
    Census census = {0, 0, 0, 0};
    for (int i = 0; i < N * N; i++) {
        unsigned char *p = pixels + i * 4;
        if (p[3] > census.maxAlpha)
            census.maxAlpha = p[3];
        if (p[3] < 200)
            continue;
        census.opaque++;
        if (p[0] > 150 && p[1] < 80 && p[2] < 80)
            census.red++;
        if (p[0] < 40 && p[1] < 40 && p[2] < 40)
            census.black++;
    }
    return census;
}

static void info(const char *name, Census c) {
    fprintf(stderr, "INFO %s opaque=%d red=%d black=%d maxAlpha=%d\n", name, c.opaque, c.red, c.black, c.maxAlpha);
}

int main(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSApplicationLoad();
    NSImage *symbol = [NSImage imageWithSystemSymbolName: @"folder" accessibilityDescription: nil];
    NSRect bounds = NSMakeRect(0, 0, N, N);

    // The image view scales the 16 point symbol up to the whole frame, so the strokes are several pixels wide.
    NSImageView *view = [[[NSImageView alloc] initWithFrame: bounds] autorelease];
    [view setImageScaling: NSImageScaleProportionallyUpOrDown];
    [view setImage: symbol];
    Census plain = draw(^{ [[view cell] drawInteriorWithFrame: bounds inView: view]; });
    info("plain", plain);
    expectThat(plain.opaque > 20 && plain.black == plain.opaque, @"an untinted template image view draws black");

    [view setContentTintColor: [NSColor redColor]];
    Census tinted = draw(^{ [[view cell] drawInteriorWithFrame: bounds inView: view]; });
    info("tinted", tinted);
    expectThat(tinted.opaque > 20 && tinted.red == tinted.opaque, @"a tinted image view draws the glyph red");

    NSImage *flatSymbol = [NSImage imageWithSystemSymbolName: @"folder" accessibilityDescription: nil];
    [flatSymbol setTemplate: NO];
    [view setImage: flatSymbol];
    Census flat = draw(^{ [[view cell] drawInteriorWithFrame: bounds inView: view]; });
    info("flat", flat);
    expectThat(flat.opaque > 20 && flat.red == 0, @"a non-template image is not tinted");

    NSButton *button = [[[NSButton alloc] initWithFrame: bounds] autorelease];
    [button setBordered: NO];
    NSButtonCell *plainCell = [button cell];
    Census untinted = draw(^{ [plainCell drawImage: symbol withFrame: bounds inView: button]; });
    info("untinted", untinted);
    expectThat(untinted.opaque > 20 && untinted.black == untinted.opaque, @"an untinted template button draws black");
    [button setContentTintColor: [NSColor redColor]];
    NSButtonCell *cell = [button cell];
    Census red = draw(^{ [cell drawImage: symbol withFrame: bounds inView: button]; });
    info("red", red);
    expectThat(red.opaque > 20 && red.red == red.opaque, @"a tinted button draws the glyph red");

    [cell setImageDimsWhenDisabled: YES];
    [button setEnabled: NO];
    Census dim = draw(^{ [cell drawImage: symbol withFrame: bounds inView: button]; });
    info("dim", dim);
    expectThat(dim.maxAlpha > 100 && dim.maxAlpha < 160, @"a disabled tinted button dims the glyph");

    // The tinted image is kept per color and size, and dropped when the representations change.
    NSImage *mask = [NSImage imageWithSystemSymbolName: @"folder" accessibilityDescription: nil];
    NSImage *first = [mask _imageTintedWithColor: [NSColor redColor] size: NSMakeSize(N, N)];
    expectThat(first != mask && [first size].width == N, @"a template image answers a tinted image of the size asked");
    expectThat([mask _imageTintedWithColor: [NSColor redColor] size: NSMakeSize(N, N)] == first, @"the tinted image is cached");
    expectThat([mask _imageTintedWithColor: [NSColor blueColor] size: NSMakeSize(N, N)] != first, @"the cache is keyed by color");
    expectThat([mask _imageTintedWithColor: [NSColor redColor] size: NSMakeSize(N / 2, N / 2)] != first, @"the cache is keyed by size");
    [mask addRepresentation: [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL pixelsWide: 2 pixelsHigh: 2
            bitsPerSample: 8 samplesPerPixel: 4 hasAlpha: YES isPlanar: NO colorSpaceName: NSDeviceRGBColorSpace
            bytesPerRow: 0 bitsPerPixel: 32] autorelease]];
    expectThat([mask _imageTintedWithColor: [NSColor redColor] size: NSMakeSize(N, N)] != first, @"a new representation empties the cache");
    expectThat([flatSymbol _imageTintedWithColor: [NSColor redColor] size: NSMakeSize(N, N)] == flatSymbol, @"a non-template image is returned as it is");

    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
