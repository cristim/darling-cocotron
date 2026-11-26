// System symbol images draw a glyph per name instead of the same rounded square for every name (Notes' toolbar
// buttons, folder icons and menu items all asked for symbols), keep the glyph across -imageWithSymbolConfiguration:,
// stay template images, and a name without a glyph still draws the generic placeholder.
#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>

enum { N = 40 };
static int failures;

static void expectThat(BOOL ok, NSString *what) {
    fprintf(stderr, "%s: %s\n", ok ? "PASS" : "FAIL", [what UTF8String]);
    if (!ok)
        failures++;
}

// The RGBA pixels (premultiplied, row 0 at the bottom) of the image drawn into an N x N bitmap.
static NSData *render(NSImage *image) {
    NSMutableData *pixels = [NSMutableData dataWithLength: N * N * 4];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef port = CGBitmapContextCreate([pixels mutableBytes], N, N, 8, N * 4, space,
                                              kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    [NSGraphicsContext setCurrentContext: [NSGraphicsContext graphicsContextWithGraphicsPort: port flipped: NO]];
    [image drawInRect: NSMakeRect(0, 0, N, N) fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1.0];
    [NSGraphicsContext setCurrentContext: nil];
    CGContextRelease(port);
    return pixels;
}

static unsigned alphaAt(NSData *pixels, int x, int y) {
    return ((const unsigned char *) [pixels bytes])[(y * N + x) * 4 + 3];
}

static int ink(NSData *pixels) {
    int count = 0;
    for (int y = 0; y < N; y++)
        for (int x = 0; x < N; x++)
            if (alphaAt(pixels, x, y) > 64)
                count++;
    return count;
}

static NSData *symbol(NSString *name) {
    return render([NSImage imageWithSystemSymbolName: name accessibilityDescription: nil]);
}

int main(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSApplicationLoad();
    NSData *generic = symbol(@"zz.no.such.symbol");
    expectThat(ink(generic) > 20, @"a name without a glyph draws the generic placeholder");

    NSString *names[] = {@"folder", @"folder.fill", @"folder.badge.plus", @"sidebar.left",
                         @"square.and.pencil", @"list.bullet", @"ellipsis", @"ellipsis.circle",
                         @"ellipsis.circle.fill", @"textformat.alt", @"checklist", @"tablecells",
                         @"square.grid.2x2", @"photo", @"photo.on.rectangle", @"document",
                         @"paperclip", @"trash", @"square.and.arrow.up", @"info.circle",
                         @"info.circle.fill", @"person.crop.circle.fill", @"plus.circle", @"arrow.up.arrow.down",
                         @"waveform", @"lock", @"link.badge.plus", @"calendar",
                         @"magnifyingglass", @"chevron.down", @"checkmark"};
    int count = sizeof names / sizeof names[0];
    NSMutableArray *drawn = [NSMutableArray array];
    for (int i = 0; i < count; i++) {
        NSImage *image = [NSImage imageWithSystemSymbolName: names[i] accessibilityDescription: @"d"];
        NSData *pixels = render(image);
        expectThat(ink(pixels) > 20, [NSString stringWithFormat: @"%@ draws ink", names[i]]);
        expectThat(![pixels isEqual: generic], [NSString stringWithFormat: @"%@ is not the placeholder", names[i]]);
        expectThat([image isTemplate] && image.size.width > 8 && image.size.width == image.size.height,
                   [NSString stringWithFormat: @"%@ is a square template image", names[i]]);
        for (int j = 0; j < i; j++)
            expectThat(![pixels isEqual: [drawn objectAtIndex: j]],
                       [NSString stringWithFormat: @"%@ differs from %@", names[i], names[j]]);
        [drawn addObject: pixels];
    }

    NSImage *folder = [NSImage imageWithSystemSymbolName: @"folder" accessibilityDescription: nil];
    NSImageSymbolConfiguration *large = [NSImageSymbolConfiguration configurationWithScale: NSImageSymbolScaleLarge];
    NSImage *large1 = [folder imageWithSymbolConfiguration: large];
    NSImage *unknownLarge = [[NSImage imageWithSystemSymbolName: @"zz.no.such.symbol" accessibilityDescription: nil]
            imageWithSymbolConfiguration: large];
    expectThat(large1.size.width > folder.size.width && ink(render(large1)) > 20, @"a configured symbol is larger");
    expectThat(![render(large1) isEqual: render(unknownLarge)], @"a configured symbol keeps its glyph");
    expectThat([large1 isTemplate], @"a configured symbol stays a template");

    // lockFocus and apps add representations after the symbol's own; the glyph must survive a configuration.
    NSImage *touched = [NSImage imageWithSystemSymbolName: @"folder" accessibilityDescription: nil];
    [touched lockFocus];
    [touched unlockFocus];
    NSBitmapImageRep *extra = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL pixelsWide: 4 pixelsHigh: 4
            bitsPerSample: 8 samplesPerPixel: 4 hasAlpha: YES isPlanar: NO colorSpaceName: NSDeviceRGBColorSpace
            bytesPerRow: 0 bitsPerPixel: 32] autorelease];
    [touched addRepresentation: extra];
    NSImage *touchedLarge = [touched imageWithSymbolConfiguration: large];
    expectThat([[touched representations] lastObject] == extra, @"the extra representation is the last one");
    expectThat(ink(render(touchedLarge)) > 20 && [render(touchedLarge) isEqual: render(large1)],
               @"a symbol keeps its glyph after lockFocus and an added representation");

    // Filled variants cut their details out of the disc: the middle dot of ellipsis.circle.fill is empty where the
    // outline variant has ink.
    NSData *outline = symbol(@"ellipsis.circle");
    NSData *disc = symbol(@"ellipsis.circle.fill");
    expectThat(alphaAt(outline, N / 2, N / 2) > 64, @"ellipsis.circle has a middle dot");
    expectThat(alphaAt(disc, N / 2, N / 2) < 20 && alphaAt(disc, N / 2, N / 4) > 200, @"the filled ellipsis cuts out its dot");
    expectThat(ink(disc) * 2 > ink(outline) * 3, @"ellipsis.circle.fill is a disc");

    NSData *tablecells = symbol(@"tablecells");
    NSData *tableEllipsis = symbol(@"tablecells.badge.ellipsis");
    expectThat(ink(tableEllipsis) > ink(tablecells) && ![tableEllipsis isEqual: symbol(@"zz.no.such.symbol")],
               @"tablecells.badge.ellipsis draws tablecells with an ellipsis badge");

    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
