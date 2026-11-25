/*
Guest test: -[NSTextView rectsForCharacterRange:] returns NSValue-wrapped NSRects
in view coordinates (offset by textContainerOrigin), handles multi-line ranges,
clamps partially out-of-bounds ranges, and returns an empty array for empty,
out-of-bounds, NSNotFound, empty-storage, and nil-container cases.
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
        NSTextView *view = [[[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)] autorelease];
        [view setTextContainerInset:NSMakeSize(10, 5)];
        [view setString:@"Line one\nLine two"];

        NSArray *firstLine = [(id)view rectsForCharacterRange:NSMakeRange(0, 8)];
        expect([firstLine count] == 1, "single-line range returns one rect");
        NSRect r0 = [[firstLine objectAtIndex:0] rectValue];
        expect(r0.origin.x >= 10.0 && r0.origin.y >= 5.0 && r0.size.width > 0 && r0.size.height > 0,
               "rect includes textContainerInset and non-empty size");

        NSArray *bothLines = [(id)view rectsForCharacterRange:NSMakeRange(0, 17)];
        expect([bothLines count] >= 2, "multi-line range returns at least two rects");

        NSArray *zeroAtStart = [(id)view rectsForCharacterRange:NSMakeRange(0, 0)];
        expect(zeroAtStart != nil && [zeroAtStart count] == 0,
               "zero-length range at valid index returns empty array");

        NSArray *zeroAtEnd = [(id)view rectsForCharacterRange:NSMakeRange(17, 0)];
        expect(zeroAtEnd != nil && [zeroAtEnd count] == 0,
               "zero-length range at end returns empty array");

        NSArray *clamped = [(id)view rectsForCharacterRange:NSMakeRange(9, 100)];
        expect([clamped count] >= 1, "partially out-of-bounds range clamps and returns rects");

        NSArray *clampedMax = [(id)view rectsForCharacterRange:NSMakeRange(5, NSUIntegerMax)];
        expect([clampedMax count] >= 1, "NSUIntegerMax length clamps without overflow");

        NSArray *oob = [(id)view rectsForCharacterRange:NSMakeRange(999, 5)];
        expect(oob != nil && [oob count] == 0, "out-of-bounds range returns empty array");

        NSArray *notFound = [(id)view rectsForCharacterRange:NSMakeRange(NSNotFound, 0)];
        expect(notFound != nil && [notFound count] == 0, "NSNotFound range returns empty array");

        [view setString:@""];
        NSArray *emptyStorage = [(id)view rectsForCharacterRange:NSMakeRange(0, 1)];
        expect(emptyStorage != nil && [emptyStorage count] == 0,
               "empty textStorage returns empty array");

        [view setTextContainer:nil];
        NSArray *nilContainer = [(id)view rectsForCharacterRange:NSMakeRange(0, 1)];
        expect(nilContainer != nil && [nilContainer count] == 0,
               "nil textContainer returns empty array");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
