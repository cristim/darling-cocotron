/*
Guest test: the NSTextView alignment commands (alignCenter:, alignRight:, ...) on paragraphs and carets.
They selected the whole line after the command (a caret became a selection that the next keystroke replaced), copied the first
paragraph's whole style onto every selected paragraph (lists and indents of unrelated paragraphs were overwritten), and read the
style at the selection start, which raised for the empty last paragraph (index == length).
Deletion probe: restore the setSelectedRange: of the line range, or the copy of the first style, and the matching checks report FAIL.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

static NSParagraphStyle *styleAt(NSTextView *view, NSUInteger index) {
    return [[view textStorage] attribute:NSParagraphStyleAttributeName atIndex:index effectiveRange:NULL];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSTextView *view = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];
        [view setRichText:YES];
        [view setEditable:YES];
        [view setString:@"first\nsecond\nthird"];

        NSTextList *list = [[[NSTextList alloc] initWithMarkerFormat:@"{disc}" options:0] autorelease];
        NSMutableParagraphStyle *indented = [[[NSMutableParagraphStyle alloc] init] autorelease];
        [indented setHeadIndent:20];
        [indented setTextLists:@[list]];
        [[view textStorage] addAttribute:NSParagraphStyleAttributeName value:indented range:NSMakeRange(0, 6)];

        // Two paragraphs selected: both are aligned, each keeps the rest of its own style, the third is untouched.
        [view setSelectedRange:NSMakeRange(0, 10)];
        [view alignCenter:nil];
        expect([styleAt(view, 0) alignment] == NSCenterTextAlignment && [styleAt(view, 7) alignment] == NSCenterTextAlignment,
               "both selected paragraphs are centered");
        expect([styleAt(view, 0) headIndent] == 20 && [[styleAt(view, 0) textLists] count] == 1, "the first keeps its indent and list");
        expect([styleAt(view, 7) headIndent] == 0 && [[styleAt(view, 7) textLists] count] == 0,
               "the second does not get the first one's indent and list");
        expect([[view textStorage] attribute:NSParagraphStyleAttributeName atIndex:15 effectiveRange:NULL] == nil ||
                       [styleAt(view, 15) alignment] != NSCenterTextAlignment,
               "the paragraph outside the selection is not aligned");
        expect(NSEqualRanges([view selectedRange], NSMakeRange(0, 10)), "the selection is kept");

        // A caret stays a caret.
        [view setSelectedRange:NSMakeRange(8, 0)];
        [view alignRight:nil];
        expect(NSEqualRanges([view selectedRange], NSMakeRange(8, 0)), "a caret stays a caret");
        expect([styleAt(view, 8) alignment] == NSRightTextAlignment, "and its paragraph is aligned");

        // The empty last paragraph: nothing to style, the typing attributes carry the alignment.
        [view setString:@"abc\n"];
        [view setSelectedRange:NSMakeRange(4, 0)];
        BOOL raised = NO;
        @try { [view alignCenter:nil]; } @catch (NSException *e) { raised = YES; fprintf(stderr, "raised %s\n", [[e description] UTF8String]); }
        expect(!raised, "aligning the empty last paragraph does not raise");
        expect(NSEqualRanges([view selectedRange], NSMakeRange(4, 0)), "the caret stays in it");
        NSParagraphStyle *typing = [[view typingAttributes] objectForKey:NSParagraphStyleAttributeName];
        expect([typing alignment] == NSCenterTextAlignment, "typing there is centered");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
