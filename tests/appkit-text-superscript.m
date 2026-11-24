/*
Guest test: superscript, subscript and baseline offset runs are drawn raised or lowered, superscript and subscript smaller.
Notes' Baseline > Superscript / Subscript commands set NSSuperscriptAttributeName (+1 / -1) on the run and leave the font alone;
Cocotron's layout ignored the attribute, so those runs looked like plain text (and a lowered run overprinted the next line).
NSBaselineOffsetAttributeName is raised the same way. Documented behaviour: positive raises, negative lowers. The 0.7 font scale
and the 0.3 shift are a GUESS (rung 6); the checks only ask for "higher", "lower", "smaller" and "the line makes room".
Deletion probe: remove the baselineShift lines in _drawGlyphsForSubGlyphRange and the raise/lower checks fail; remove the
baselineShift lines in the typesetter's fetchAttributes and the line height checks fail.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

// "XX" in the plain font followed by "XX" with the extra attributes, in one line.
static NSLayoutManager *layoutFor(NSDictionary *extra, NSTextStorage **storageOut) {
    NSDictionary *plain = @{NSFontAttributeName: [NSFont systemFontOfSize:20], NSForegroundColorAttributeName: [NSColor blackColor]};
    NSMutableDictionary *attrs = [NSMutableDictionary dictionaryWithDictionary:plain];
    [attrs addEntriesFromDictionary:extra];
    NSMutableAttributedString *text = [[[NSMutableAttributedString alloc] initWithString:@"XX" attributes:plain] autorelease];
    [text appendAttributedString:[[[NSAttributedString alloc] initWithString:@"XX" attributes:attrs] autorelease]];
    NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:text];
    NSLayoutManager *layout = [[NSLayoutManager alloc] init];
    NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(200, 120)];
    [container setLineFragmentPadding:0];
    [layout addTextContainer:container];
    [storage addLayoutManager:layout];
    [layout glyphRangeForTextContainer:container];
    *storageOut = storage;
    return layout;
}

// The first and last rows (from the top of the bitmap) holding ink in the plain "XX" (columns < 26) and in the extra "XX".
static void inkRows(NSDictionary *extra, int *plainTop, int *plainBottom, int *extraTop, int *extraBottom, CGFloat *height) {
    NSTextStorage *storage;
    NSLayoutManager *layout = layoutFor(extra, &storage);
    *height = [layout lineFragmentRectForGlyphAtIndex:0 effectiveRange:NULL].size.height;
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:200 pixelsHigh:120 bitsPerSample:8
        samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];
    [layout drawGlyphsForGlyphRange:NSMakeRange(0, [layout numberOfGlyphs]) atPoint:NSZeroPoint];
    [NSGraphicsContext restoreGraphicsState];
    *plainTop = *plainBottom = *extraTop = *extraBottom = -1;
    for (int y = 0; y < 120; y++)
        for (int x = 0; x < 200; x++)
            if ([rep bitmapData][y * [rep bytesPerRow] + x * 4 + 3] > 64) {
                if (x < 26) { if (*plainTop < 0) *plainTop = y; *plainBottom = y; }
                else if (x >= 29) { if (*extraTop < 0) *extraTop = y; *extraBottom = y; }
            }
    [rep release]; [storage release]; [layout release];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        int pt, pb, a, b;
        CGFloat none, sup, sub, off;
        inkRows(@{}, &pt, &pb, &a, &b, &none);
        expect(pt >= 0 && pb > pt && a >= 0, "plain text draws ink in both halves");
        expect(a == pt && b == pb, "an unchanged second half lines up with the first");

        int supTop, supBottom;
        inkRows(@{NSSuperscriptAttributeName: @1}, &pt, &pb, &supTop, &supBottom, &sup);
        expect(supBottom < pb, "superscript text sits higher than plain text");
        expect(supBottom - supTop < pb - pt, "superscript text is smaller than plain text");
        expect(sup >= none, "a line with a superscript is never shorter than the plain line");

        int subTop, subBottom;
        inkRows(@{NSSuperscriptAttributeName: @-1}, &pt, &pb, &subTop, &subBottom, &sub);
        expect(subBottom > pb, "subscript text sits lower than plain text");
        expect(sub >= none, "a line with a subscript is never shorter than the plain line");

        int offTop, offBottom;
        inkRows(@{NSBaselineOffsetAttributeName: @8}, &pt, &pb, &offTop, &offBottom, &off);
        expect(offBottom < pb && offBottom - offTop == pb - pt, "a baseline offset raises the run without resizing it");
        expect(off > none, "a baseline offset makes room above the line");
        // Runs of different sizes share one baseline (the X has no descender, so the bottoms of the ink line up).
        int smallTop, smallBottom;
        inkRows(@{NSFontAttributeName: [NSFont systemFontOfSize:12]}, &pt, &pb, &smallTop, &smallBottom, &none);
        expect(smallBottom == pb && smallTop > pt, "a smaller run in the line sits on the same baseline as the bigger text");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
