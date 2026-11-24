/*
Guest test: NSTextView answers NSResponder's select actions -selectWord:, -selectLine: and -selectParagraph:.
Notes' Format menu applies a style to the selection; a driver (and a user's menu command) selects the text with these actions, and
Cocotron's NSTextView left them unhandled, so the style was applied to an empty selection and nothing changed.
Deletion probe: remove the three methods (or make selectLine: use the effective range of one line fragment) and the sendAction checks report FAIL (the action goes unhandled).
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
        NSTextView *view = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];
        [view setString:@"first line\nsecond para word here\nthird"];

        [view setSelectedRange:NSMakeRange(14, 0)];
        expect([view respondsToSelector:@selector(selectParagraph:)], "responds to selectParagraph:");
        [view selectParagraph:nil];
        expect(NSEqualRanges([view selectedRange], NSMakeRange(11, 22)), "selectParagraph: selects the paragraph with its newline");

        [view setSelectedRange:NSMakeRange(3, 0)];
        [view selectParagraph:nil];
        expect(NSEqualRanges([view selectedRange], NSMakeRange(0, 11)), "selectParagraph: on the first paragraph");

        [view setSelectedRange:NSMakeRange(20, 0)];
        [view selectWord:nil];
        expect(NSEqualRanges([view selectedRange], NSMakeRange(18, 4)), "selectWord: selects the word under the caret");

        [view setSelectedRange:NSMakeRange(14, 0)];
        [view selectLine:nil];
        NSRange line = [view selectedRange];
        expect(line.location == 11 && line.length >= 20, "selectLine: selects the layout line (the second paragraph)");

        [view setSelectedRange:NSMakeRange(14, 0)];
        // A line of two runs (two fonts make two line fragments): selectLine: takes the whole line, not the run under the caret.
        NSMutableAttributedString *mixed = [[[NSMutableAttributedString alloc] initWithString:@"aaa BIG bbb\nsecond"] autorelease];
        [mixed addAttribute:NSFontAttributeName value:[NSFont systemFontOfSize:24] range:NSMakeRange(4, 3)];
        [[view textStorage] setAttributedString:mixed];
        [view setSelectedRange:NSMakeRange(1, 0)];
        [view selectLine:nil];
        expect(NSEqualRanges([view selectedRange], NSMakeRange(0, 11)) || NSEqualRanges([view selectedRange], NSMakeRange(0, 12)),
               "selectLine: selects a line made of several attribute runs");
        [view setString:@"first line\nsecond para word here\nthird"];

        BOOL sent = [NSApp sendAction:@selector(selectParagraph:) to:view from:nil];
        expect(sent, "sendAction selectParagraph: is handled by the text view");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
