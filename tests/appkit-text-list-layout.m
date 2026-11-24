/*
Guest test: a paragraph in an NSTextList is indented and its marker is drawn in the gutter.
Notes' bulleted, dashed and numbered lists put an NSTextList (marker format "1.", an en dash, ...) on the paragraph and leave
headIndent at zero; Cocotron's layout drew the items as plain paragraphs, with no indent and no marker. The text starts one 22
point gutter in from the left margin and the marker is drawn right-aligned in the gutter (both a GUESS, rung 6: the documentation
does not give the metrics).
Paragraphs with their own indents or with the marker already in the text (TextKit 1 lists) get neither gutter nor marker.
Deletion probe: remove the list gutter from -_applyParagraphIndentsToScanRect and the indent check fails; remove
-_drawListMarkerForCharacterRange and the marker ink check fails; drop UIFParagraphUsesListGutter's tab test and the TextKit 1 checks fail.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

// Lays out "item" with the list (nil: plain), returns the text's left edge and counts ink pixels in the left 18 columns (the gutter,
// where only a marker draws ink when the text starts 22 points in).
static CGFloat layoutItem(NSTextList *list, int *gutterInk) {
    NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
    if (list != nil)
        [style setTextLists:@[list]];
    NSDictionary *attrs = @{NSFontAttributeName: [NSFont systemFontOfSize:13], NSParagraphStyleAttributeName: style,
                            NSForegroundColorAttributeName: [NSColor blackColor]};
    NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:
        [[[NSAttributedString alloc] initWithString:@"item\n" attributes:attrs] autorelease]];
    NSLayoutManager *layout = [[NSLayoutManager alloc] init];
    NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(200, 40)];
    [container setLineFragmentPadding:0];
    [layout addTextContainer:container];
    [storage addLayoutManager:layout];
    [layout glyphRangeForTextContainer:container];
    NSRect used = [layout lineFragmentUsedRectForGlyphAtIndex:0 effectiveRange:NULL];
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:200 pixelsHigh:40 bitsPerSample:8
        samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];
    [layout drawGlyphsForGlyphRange:NSMakeRange(0, [layout numberOfGlyphs]) atPoint:NSZeroPoint];
    [NSGraphicsContext restoreGraphicsState];
    *gutterInk = 0;
    for (int y = 0; y < 40; y++)
        for (int x = 0; x < 18; x++)
            if ([rep bitmapData][y * [rep bytesPerRow] + x * 4 + 3] > 64) (*gutterInk)++;
    [rep release]; [storage release]; [layout release]; [container release];
    return used.origin.x;
}

@interface NSTextList (TestMarker)
- (void)setMarkerTextAttachment:(id)attachment;
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        int plainInk, listInk, dashInk;
        CGFloat plainX = layoutItem(nil, &plainInk);
        CGFloat listX = layoutItem([[[NSTextList alloc] initWithMarkerFormat:@"1." options:0] autorelease], &listInk);
        CGFloat dashX = layoutItem([[[NSTextList alloc] initWithMarkerFormat:@"{disc}" options:0] autorelease], &dashInk);
        expect(plainX == 0, "a plain paragraph starts at the margin");
        expect(listX == 22 && dashX == 22, "a list item's text starts one gutter in");
        expect(listInk > 0, "a literal marker (\"1.\") is drawn in the gutter");
        expect(dashInk > 0, "a token marker ({disc}) is drawn in the gutter");

        // A marker attachment nothing can draw (no view provider, no image) is replaced by a bullet.
        NSTextList *bare = [[[NSTextList alloc] initWithMarkerFormat:@"\uFFFC" options:0] autorelease];
        [(id) bare setMarkerTextAttachment:[[[NSTextAttachment alloc] init] autorelease]];
        int bareInk;
        layoutItem(bare, &bareInk);
        expect(bareInk > 0, "an attachment marker with nothing to draw it is replaced by a bullet");

        // A TextKit 1 style list: the marker is text in the string ("\t\u2022\t") and the indents are set. It is laid out as text:
        // no gutter and no second marker on top.
        NSMutableParagraphStyle *tk1 = [[[NSMutableParagraphStyle alloc] init] autorelease];
        [tk1 setTextLists:@[[[[NSTextList alloc] initWithMarkerFormat:@"{disc}" options:0] autorelease]]];
        [tk1 setFirstLineHeadIndent:0];
        [tk1 setHeadIndent:0];
        NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:[[[NSAttributedString alloc] initWithString:@"\t\u2022\titem\n"
            attributes:@{NSFontAttributeName: [NSFont systemFontOfSize:13], NSParagraphStyleAttributeName: tk1}] autorelease]];
        NSLayoutManager *layout = [[NSLayoutManager alloc] init];
        NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(200, 40)];
        [container setLineFragmentPadding:0];
        [layout addTextContainer:container];
        [storage addLayoutManager:layout];
        [layout glyphRangeForTextContainer:container];
        expect([layout lineFragmentUsedRectForGlyphAtIndex:0 effectiveRange:NULL].origin.x == 0, "a paragraph that holds its marker as text gets no gutter");
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:200 pixelsHigh:40 bitsPerSample:8
            samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];
        [layout drawGlyphsForGlyphRange:NSMakeRange(0, [layout numberOfGlyphs]) atPoint:NSZeroPoint];
        [NSGraphicsContext restoreGraphicsState];
        int tabInk = 0;
        for (int y = 0; y < 40; y++)
            for (int x = 0; x < 20; x++) // the tab runs to 28, so nothing of the text is here; a drawn marker would be
                if ([rep bitmapData][y * [rep bytesPerRow] + x * 4 + 3] > 64) tabInk++;
        expect(tabInk == 0, "and no second marker is drawn");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
