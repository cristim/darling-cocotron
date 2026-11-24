/*
Guest test: justified text does not stretch the last line of a paragraph.
Notes' Justify command set justified alignment on "Justified line"; Cocotron's typesetter spread that last line over the whole
width ("Justified" at the left margin, "line" at the right margin). A line that ends a paragraph keeps its natural spacing, a
wrapped line is stretched to the full width (documented NSTextAlignmentJustified behaviour).
Deletion probe: drop the !_paragraphBreak test and "the last line of a paragraph keeps its spacing" fails.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
        [style setAlignment:NSJustifiedTextAlignment];
        NSDictionary *attrs = @{NSFontAttributeName: [NSFont systemFontOfSize:13], NSParagraphStyleAttributeName: style};
        NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:
            [[[NSAttributedString alloc] initWithString:@"alpha beta\nx" attributes:attrs] autorelease]];
        NSLayoutManager *layout = [[NSLayoutManager alloc] init];
        NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(300, 1000)];
        [container setLineFragmentPadding:0];
        [layout addTextContainer:container];
        [storage addLayoutManager:layout];
        [layout glyphRangeForTextContainer:container];
        NSRect beta = [layout lineFragmentUsedRectForGlyphAtIndex:6 effectiveRange:NULL];
        expect(NSMaxX(beta) < 120, "the last line of a paragraph keeps its spacing");

        NSTextStorage *wrapped = [[NSTextStorage alloc] initWithAttributedString:
            [[[NSAttributedString alloc] initWithString:@"alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigma tau"
                                              attributes:attrs] autorelease]];
        NSLayoutManager *layout2 = [[NSLayoutManager alloc] init];
        NSTextContainer *container2 = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(150, 1000)];
        [container2 setLineFragmentPadding:0];
        [layout2 addTextContainer:container2];
        [wrapped addLayoutManager:layout2];
        [layout2 glyphRangeForTextContainer:container2];
        NSRange firstLine;
        NSRect first = [layout2 lineFragmentRectForGlyphAtIndex:0 effectiveRange:&firstLine];
        NSRect lastOfFirst = [layout2 lineFragmentUsedRectForGlyphAtIndex:NSMaxRange(firstLine) - 1 effectiveRange:NULL];
        expect(NSMaxX(lastOfFirst) > 0.9 * NSMaxX(first), "a wrapped line is still stretched to the full width");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
