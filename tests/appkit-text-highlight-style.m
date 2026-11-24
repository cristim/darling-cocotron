/*
Guest test: NSLayoutManager paints a text highlight. Notes' Highlight command sets NSTextHighlightStyle (value
NSTextHighlightStyleDefault) and NSTextHighlightColorScheme (NSTextHighlightColorSchemePurple) on the range, and no background
colour; Cocotron only painted NSBackgroundColor, so the highlighted word looked like plain text. Names and values are the
strings the app wrote (rung 4); that the layout manager draws a tinted background for them is the documented macOS 15
behaviour, the tint itself a GUESS (rung 6).
Deletion probe: remove the highlight branch in drawBackgroundForGlyphRange and "highlighted text has a background" fails.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

// Draws the background of "XXXXXXXX" with `attrs` into a 200x60 bitmap; returns the alpha and the rgb at (20,10) of the flipped view.
static void paint(NSDictionary *attrs, int *alpha, int *red, int *blue) {
    NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:
        [[[NSAttributedString alloc] initWithString:@"XXXXXXXX" attributes:attrs] autorelease]];
    NSLayoutManager *layout = [[NSLayoutManager alloc] init];
    NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(200, 60)];
    [layout addTextContainer:container];
    [storage addLayoutManager:layout];
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:200 pixelsHigh:60 bitsPerSample:8
        samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:context];
    [layout drawBackgroundForGlyphRange:NSMakeRange(0, [layout numberOfGlyphs]) atPoint:NSZeroPoint];
    [NSGraphicsContext restoreGraphicsState];
    // The text is about 14 pt tall, so the row 8 from the top of the line, 20 px in, is inside the first glyphs' rects.
    NSUInteger bytesPerRow = [rep bytesPerRow];
    int best = 0, bestRed = 0, bestBlue = 0;
    for (int y = 0; y < 60; y++) {
        unsigned char *p = [rep bitmapData] + y * bytesPerRow + 20 * 4;
        if (p[3] > best) { best = p[3]; bestRed = p[0]; bestBlue = p[2]; }
    }
    *alpha = best; *red = bestRed; *blue = bestBlue;
    [rep release]; [storage release]; [layout release]; [container release];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSFont *font = [NSFont systemFontOfSize:13];
        int alpha, red, blue;
        paint(@{NSFontAttributeName: font}, &alpha, &red, &blue);
        expect(alpha == 0, "plain text has no background");

        paint(@{NSFontAttributeName: font, NSTextHighlightStyleAttributeName: NSTextHighlightStyleDefault,
                NSTextHighlightColorSchemeAttributeName: NSTextHighlightColorSchemePurple}, &alpha, &red, &blue);
        expect(alpha > 0, "highlighted text has a background");
        expect(blue > red, "the purple scheme tints blue over red");

        int pinkAlpha, pinkRed, pinkBlue;
        paint(@{NSFontAttributeName: font, NSTextHighlightStyleAttributeName: NSTextHighlightStyleDefault,
                NSTextHighlightColorSchemeAttributeName: NSTextHighlightColorSchemeOrange}, &pinkAlpha, &pinkRed, &pinkBlue);
        expect(pinkAlpha > 0 && pinkRed > pinkBlue, "the orange scheme tints red over blue");

        int bgAlpha, bgRed, bgBlue;
        paint(@{NSFontAttributeName: font, NSBackgroundColorAttributeName: [NSColor yellowColor]}, &bgAlpha, &bgRed, &bgBlue);
        expect(bgAlpha > 0, "an explicit background colour still paints");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
