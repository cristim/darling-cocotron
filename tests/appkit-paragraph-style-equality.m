/*
Guest test: NSParagraphStyle equality includes horizontalAlignment, and equal styles hash equal.
isEqual: ignored horizontalAlignment, so two styles that differ there were one attribute run to NSTextStorage; and without
-hash, equal styles landed in different buckets of a set or dictionary.
Deletion probe: remove the horizontalAlignment line of isEqual: or the -hash method and the matching check reports FAIL.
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
        NSMutableParagraphStyle *a = [[[NSMutableParagraphStyle alloc] init] autorelease];
        NSMutableParagraphStyle *b = [[a mutableCopy] autorelease];
        expect([a isEqual:b], "a copy is equal");
        expect([a hash] == [b hash], "equal styles hash equal");
        expect([[NSSet setWithObject:a] containsObject:b], "an equal style is found in a set");

        [b setAlignment:NSCenterTextAlignment];
        expect(![a isEqual:b], "different alignment is not equal");

        [b setAlignment:[a alignment]];
        [b setHorizontalAlignment:[a horizontalAlignment] + 1];
        expect(![a isEqual:b], "different horizontalAlignment is not equal");
        [b setHorizontalAlignment:[a horizontalAlignment]];
        expect([a isEqual:b] && [a hash] == [b hash], "equal again once the alignments match");

        [a setHeadIndent:0.0];
        [b setHeadIndent:-0.0];
        expect([a isEqual:b] && [a hash] == [b hash], "0.0 and -0.0 indents are equal and hash equal");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
