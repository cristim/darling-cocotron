/*
Guest test: underline and strikethrough are not drawn across a trailing line break.
Notes' Strikethrough command with no selection left the strike on the typing attributes; the paragraph's newline then carried
it, and a newline's rect runs to the end of the line, so a long line was drawn from the end of the text to the right margin
(screenshot of a driven Notes run). Behaviour per macOS: line breaks are not struck or underlined.
Deletion probe: remove -_characterRangeWithoutLineBreaks from the two draw methods and "no strike beyond the text" fails.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

// Draws `text` (all of it struck) and returns the rightmost x with ink and whether anything at all was drawn.
static int rightmostInk(NSString *text, NSString *attributeName, int *anyInk) {
    NSDictionary *attrs = @{NSFontAttributeName: [NSFont systemFontOfSize:13], attributeName: @(NSUnderlineStyleSingle),
                            NSForegroundColorAttributeName: [NSColor blackColor]};
    NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:
        [[[NSAttributedString alloc] initWithString:text attributes:attrs] autorelease]];
    NSLayoutManager *layout = [[NSLayoutManager alloc] init];
    NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(300, 60)];
    [container setLineFragmentPadding:0];
    [layout addTextContainer:container];
    [storage addLayoutManager:layout];
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:300 pixelsHigh:60 bitsPerSample:8
        samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:context];
    [layout drawGlyphsForGlyphRange:NSMakeRange(0, [layout numberOfGlyphs]) atPoint:NSZeroPoint];
    [NSGraphicsContext restoreGraphicsState];
    int right = -1;
    *anyInk = 0;
    for (int y = 0; y < 60; y++)
        for (int x = 0; x < 300; x++)
            if ([rep bitmapData][y * [rep bytesPerRow] + x * 4 + 3] != 0) { *anyInk = 1; if (x > right) right = x; }
    [rep release]; [storage release]; [layout release]; [container release];
    return right;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        int ink;
        int withBreak = rightmostInk(@"abc\n", NSStrikethroughStyleAttributeName, &ink);
        int withoutBreak = rightmostInk(@"abc", NSStrikethroughStyleAttributeName, &ink);
        expect(ink && withoutBreak > 0 && withoutBreak < 60, "struck text draws ink within the text width");
        expect(withBreak == withoutBreak, "no strike beyond the text when the run ends with a newline");
        int underBreak = rightmostInk(@"abc\n", NSUnderlineStyleAttributeName, &ink);
        int underNoBreak = rightmostInk(@"abc", NSUnderlineStyleAttributeName, &ink);
        expect(ink && underBreak == underNoBreak, "no underline beyond the text when the run ends with a newline");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
