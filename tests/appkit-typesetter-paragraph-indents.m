/*
Guest test: the typesetter honours NSParagraphStyle firstLineHeadIndent, headIndent and tailIndent.
Notes builds lists, block quotes and the Indentation command out of paragraph styles that carry these indents, and Cocotron's
typesetter ignored them, so every paragraph started at the left margin. Behaviour per the NSParagraphStyle documentation
(indents measured from the left margin; a positive tailIndent is the right edge from the left margin, a non-positive one the
distance from the right margin).
Deletion probe: remove -_applyParagraphIndentsToScanRect and the first/other-line and tail checks report FAIL.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

static NSLayoutManager *layoutFor(NSParagraphStyle *style, NSString *text, NSTextStorage **storageOut) {
    NSFont *font = [NSFont systemFontOfSize:13];
    NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:
        [[[NSAttributedString alloc] initWithString:text
            attributes:@{NSFontAttributeName: font, NSParagraphStyleAttributeName: style}] autorelease]];
    NSLayoutManager *layout = [[NSLayoutManager alloc] init];
    NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(200, 1000)];
    [container setLineFragmentPadding:0];
    [layout addTextContainer:container];
    [storage addLayoutManager:layout];
    [layout glyphRangeForTextContainer:container];
    *storageOut = storage;
    return layout;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSString *text = @"alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigma tau";

        NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
        NSTextStorage *storage;
        NSLayoutManager *layout = layoutFor(style, text, &storage);
        NSRect plain = [layout lineFragmentUsedRectForGlyphAtIndex:0 effectiveRange:NULL];
        expect(plain.origin.x == 0, "no indent: the first line starts at the left margin");

        [style setFirstLineHeadIndent:30];
        [style setHeadIndent:50];
        layout = layoutFor(style, text, &storage);
        NSRange firstRange;
        NSRect first = [layout lineFragmentUsedRectForGlyphAtIndex:0 effectiveRange:&firstRange];
        NSRect second = [layout lineFragmentUsedRectForGlyphAtIndex:NSMaxRange(firstRange) effectiveRange:NULL];
        expect(first.origin.x == 30, "the first line starts at firstLineHeadIndent");
        expect(second.origin.x == 50, "the next line starts at headIndent");
        // The indents narrow each line; a trailing space may overhang (a few points) as it does without indents.
        expect(first.size.width <= 170 + 8 && second.size.width <= 150 + 8, "indented lines are narrowed by their indents");

        [style setTailIndent:-40];
        layout = layoutFor(style, text, &storage);
        first = [layout lineFragmentUsedRectForGlyphAtIndex:0 effectiveRange:NULL];
        expect(NSMaxX(first) <= 160, "a negative tailIndent keeps the line off the right margin");

        [style setTailIndent:120];
        layout = layoutFor(style, text, &storage);
        first = [layout lineFragmentUsedRectForGlyphAtIndex:0 effectiveRange:NULL];
        expect(NSMaxX(first) <= 120, "a positive tailIndent is the right edge from the left margin");

        // The second paragraph's first line is a first line again.
        [style setTailIndent:0];
        layout = layoutFor(style, @"one\ntwo", &storage);
        NSRect line2 = [layout lineFragmentUsedRectForGlyphAtIndex:4 effectiveRange:NULL];
        expect(line2.origin.x == 30, "the first line of a later paragraph uses firstLineHeadIndent");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
