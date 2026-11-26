/*
Guest test:
1. System symbol glyphs: "circle", "checkmark.circle", "checkmark.circle.fill" draw distinct non-placeholder glyphs.
2. NSColor -shadowWithLevel: works on RGB and catalog colors.
3. NSTextContentStorage -enumerateTextElementsFromLocation:options:usingBlock: (forward/reverse/stop)
   and NSTextLayoutManager -textLayoutFragmentForPosition:.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

static NSBitmapImageRep *renderSymbol(NSString *name) {
    NSImage *img = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:32 pixelsHigh:32
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
        bytesPerRow:0 bitsPerPixel:0] autorelease];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];
    [img drawInRect:NSMakeRect(0, 0, 32, 32) fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1.0];
    [NSGraphicsContext restoreGraphicsState];
    return rep;
}

static int inkPixels(NSBitmapImageRep *rep) {
    int count = 0;
    unsigned char *data = [rep bitmapData];
    NSInteger bpr = [rep bytesPerRow];
    for (int y = 0; y < 32; y++)
        for (int x = 0; x < 32; x++)
            if (data[y * bpr + x * 4 + 3] > 32)
                count++;
    return count;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];

        int circleInk = inkPixels(renderSymbol(@"circle"));
        int checkCircleInk = inkPixels(renderSymbol(@"checkmark.circle"));
        int checkFillInk = inkPixels(renderSymbol(@"checkmark.circle.fill"));
        expect(circleInk > 20 && checkCircleInk > circleInk && checkFillInk > checkCircleInk,
               "circle, checkmark.circle, and checkmark.circle.fill render distinct glyph weights");

        NSColor *darkRed = [[NSColor redColor] shadowWithLevel:0.5];
        CGFloat r = 0, g = 0, b = 0, a = 0;
        [[darkRed colorUsingColorSpaceName:NSCalibratedRGBColorSpace] getRed:&r green:&g blue:&b alpha:&a];
        expect(darkRed != nil && r > 0.4 && r < 0.6 && g < 0.05 && b < 0.05,
               "NSColor shadowWithLevel: darkens RGB color toward black");

        NSColor *catShadow = [[NSColor controlColor] shadowWithLevel:0.25];
        expect(catShadow != nil, "catalog NSColor responds to shadowWithLevel:");

        NSTextContentStorage *tcs = [[[NSTextContentStorage alloc] init] autorelease];
        NSTextLayoutManager *tlm = [[[NSTextLayoutManager alloc] init] autorelease];
        NSTextContainer *tc = [[[NSTextContainer alloc] initWithSize:NSMakeSize(200, 100)] autorelease];
        [tlm setTextContainer:tc];
        [tcs addTextLayoutManager:tlm];
        [tcs setAttributedString:[[[NSAttributedString alloc] initWithString:@"First line\nSecond line"] autorelease]];

        NSMutableArray *fwd = [NSMutableArray array];
        [tcs enumerateTextElementsFromLocation:nil options:0 usingBlock:^BOOL(NSTextElement *el) {
            [fwd addObject:[[(NSTextParagraph *)el attributedString] string]];
            return YES;
        }];
        expect([fwd count] == 2 && [[fwd objectAtIndex:0] isEqualToString:@"First line\n"] &&
               [[fwd objectAtIndex:1] isEqualToString:@"Second line"],
               "enumerateTextElementsFromLocation: enumerates paragraphs forward");

        id<NSTextLocation> secondLoc = [tcs locationFromLocation:[[tcs documentRange] location] withOffset:11];
        NSMutableArray *fromMid = [NSMutableArray array];
        [tcs enumerateTextElementsFromLocation:secondLoc options:0 usingBlock:^BOOL(NSTextElement *el) {
            [fromMid addObject:[[(NSTextParagraph *)el attributedString] string]];
            return YES;
        }];
        expect([fromMid count] == 1 && [[fromMid objectAtIndex:0] isEqualToString:@"Second line"],
               "enumerateTextElementsFromLocation: starts from non-nil location");

        NSMutableArray *rev = [NSMutableArray array];
        [tcs enumerateTextElementsFromLocation:nil options:NSTextContentManagerEnumerationOptionsReverse
                                    usingBlock:^BOOL(NSTextElement *el) {
            [rev addObject:[[(NSTextParagraph *)el attributedString] string]];
            return NO;
        }];
        expect([rev count] == 1 && [[rev objectAtIndex:0] isEqualToString:@"Second line"],
               "enumerateTextElementsFromLocation: supports reverse and stops when block returns NO");

        NSTextLayoutFragment *frag = nil;
        @autoreleasepool {
            frag = [[tlm textLayoutFragmentForPosition:NSMakePoint(10, 4)] retain];
        }
        NSInteger fragLen = frag ? [tlm offsetFromLocation:[[frag rangeInElement] location]
                                                toLocation:[[frag rangeInElement] endLocation]] : -1;
        expect(frag != nil && [frag textElement] != nil && fragLen == 11,
               "textLayoutFragmentForPosition: returns fragment with live textElement and first-paragraph range");
        [frag release];
        expect([tlm textLayoutFragmentForPosition:NSMakePoint(10, 500)] == nil,
               "textLayoutFragmentForPosition: returns nil outside laid-out text bounds");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
