/*
Guest test: -[NSTextView characterIndexForInsertionAtPoint:] answers the index a click at the point would insert at. A guest
application's text view sends it on a click; the unrecognized selector exception was raised for every mouse event.

Deletion probe: remove the method and the first call raises NSInvalidArgumentException.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSTextView *view = [[[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 100)] autorelease];
    [view setString:@"hello world"];
    NSLayoutManager *manager = [view layoutManager];
    [manager ensureLayoutForTextContainer:[view textContainer]];

    BOOL raised = NO;
    NSUInteger start = 99, end = 99, middle = 99, past = 99;
    @try {
        NSRect first = [manager boundingRectForGlyphRange:NSMakeRange(0, 1) inTextContainer:[view textContainer]];
        NSRect lastGlyph = [manager boundingRectForGlyphRange:NSMakeRange(10, 1) inTextContainer:[view textContainer]];
        NSSize inset = [view textContainerInset];
        start = [view characterIndexForInsertionAtPoint:NSMakePoint(NSMinX(first) + inset.width + 0.5, NSMidY(first) + inset.height)];
        middle = [view characterIndexForInsertionAtPoint:NSMakePoint(NSMidX(first) - 1 + inset.width, NSMidY(first) + inset.height)];
        end = [view characterIndexForInsertionAtPoint:NSMakePoint(NSMaxX(lastGlyph) - 0.5 + inset.width, NSMidY(lastGlyph) + inset.height)];
        past = [view characterIndexForInsertionAtPoint:NSMakePoint(290, NSMidY(lastGlyph) + inset.height)];
    } @catch (NSException *e) { raised = YES; }
    expect(!raised, "the method exists");
    expect(start == 0, "a click on the left edge of the first glyph inserts before it");
    expect(end == 11, "a click on the right half of the last glyph inserts after it");
    expect(past == 11, "a click past the last glyph inserts at the end");
    expect(middle <= 1, "a click inside the first glyph answers its own or the next index");
    NSTextView *empty = [[[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 100)] autorelease];
    expect([empty characterIndexForInsertionAtPoint:NSMakePoint(5, 5)] == 0, "an empty text view answers 0");
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
