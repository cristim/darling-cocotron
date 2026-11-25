/*
Guest test: a TextKit 1 NSTextView answers textLayoutManager with a non-nil manager (Notes' block quote command returns early on nil),
and the container keeps no TextKit 2 manager, so the view's layout stays TextKit 1. The answer is stable across calls.
GUESS (rung 6): the bare manager is what Notes needs to continue; its exact behaviour is shown by the driven trace, not by this test.
Deletion probe: remove the stub branch in -textLayoutManager and the first check fails.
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
        NSTextLayoutManager *manager = [view textLayoutManager];
        expect(manager != nil, "text view textLayoutManager is non-nil");
        expect([view textLayoutManager] == manager, "textLayoutManager is the same object on each call");
        expect([[view textContainer] textLayoutManager] == nil, "the container keeps no TextKit 2 manager");
        expect([view textContentStorage] == nil, "textContentStorage stays nil for a TextKit 1 view");

        NSTextLayoutManager *real = [[[NSTextLayoutManager alloc] init] autorelease];
        [real setTextContainer:[view textContainer]];
        expect([view textLayoutManager] == real, "switches to container textLayoutManager when attached later");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
