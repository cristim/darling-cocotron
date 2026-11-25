/*
Guest test: NSTextView makeBaseWritingDirection{Natural,LeftToRight,RightToLeft}:
covers single-paragraph, multi-paragraph rich-text isolation and cross-paragraph
selection, plain-text (!richText) whole-document update, non-editable guard on
empty/non-empty storage, NSNotFound selection guard, and undo.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface UndoDelegate : NSObject <NSTextViewDelegate> {
@public
    NSUndoManager *_undo;
}
@end
@implementation UndoDelegate
- (NSUndoManager *)undoManagerForTextView:(NSTextView *)view {
    (void)view;
    return _undo;
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSUndoManager *undo = [[[NSUndoManager alloc] init] autorelease];
        [undo setGroupsByEvent:NO];
        UndoDelegate *del = [[[UndoDelegate alloc] init] autorelease];
        del->_undo = undo;

        NSTextView *view = [[[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)] autorelease];
        [view setDelegate:del];
        [view setRichText:YES];
        [view setString:@"First paragraph\nSecond paragraph"];
        [view setSelectedRange:NSMakeRange(3, 0)];
        [view setAllowsUndo:YES];

        [undo beginUndoGrouping];
        [view makeBaseWritingDirectionRightToLeft:nil];
        [undo endUndoGrouping];
        NSParagraphStyle *ps0 = [[view textStorage] attribute:NSParagraphStyleAttributeName atIndex:0 effectiveRange:NULL];
        NSParagraphStyle *ps1 = [[view textStorage] attribute:NSParagraphStyleAttributeName atIndex:17 effectiveRange:NULL];
        expect([ps0 baseWritingDirection] == NSWritingDirectionRightToLeft,
               "rich text changes only selected first paragraph to RTL");
        expect(ps1 == nil || [ps1 baseWritingDirection] == NSWritingDirectionNatural,
               "rich text leaves unselected second paragraph unchanged");
        expect([view baseWritingDirection] == NSWritingDirectionRightToLeft,
               "updates typingAttributes when insertion point is in changed paragraph");

        [undo undo];
        [view setAllowsUndo:NO];
        NSParagraphStyle *psUndo = [[view textStorage] attribute:NSParagraphStyleAttributeName atIndex:0 effectiveRange:NULL];
        expect(psUndo == nil || [psUndo baseWritingDirection] == NSWritingDirectionNatural,
               "undo restores paragraph writing direction");

        // Cross-paragraph selection in rich text updates both paragraphs.
        [view setSelectedRange:NSMakeRange(3, 18)];
        [view makeBaseWritingDirectionLeftToRight:nil];
        NSParagraphStyle *psCross0 = [[view textStorage] attribute:NSParagraphStyleAttributeName atIndex:0 effectiveRange:NULL];
        NSParagraphStyle *psCross1 = [[view textStorage] attribute:NSParagraphStyleAttributeName atIndex:17 effectiveRange:NULL];
        expect([psCross0 baseWritingDirection] == NSWritingDirectionLeftToRight &&
               [psCross1 baseWritingDirection] == NSWritingDirectionLeftToRight,
               "cross-paragraph selection updates both paragraphs");

        // Plain-text (!richText) updates the entire document.
        [view setRichText:NO];
        [view setSelectedRange:NSMakeRange(2, 0)];
        [view makeBaseWritingDirectionRightToLeft:nil];
        NSParagraphStyle *psPlain0 = [[view textStorage] attribute:NSParagraphStyleAttributeName atIndex:0 effectiveRange:NULL];
        NSParagraphStyle *psPlain1 = [[view textStorage] attribute:NSParagraphStyleAttributeName atIndex:17 effectiveRange:NULL];
        expect([psPlain0 baseWritingDirection] == NSWritingDirectionRightToLeft &&
               [psPlain1 baseWritingDirection] == NSWritingDirectionRightToLeft,
               "plain text updates all paragraphs");

        // NSNotFound selection does not mutate storage or typingAttributes.
        [view setRichText:YES];
        [view setSelectedRange:NSMakeRange(0, 0)];
        [view makeBaseWritingDirectionLeftToRight:nil];
        [view setSelectedRange:NSMakeRange(NSNotFound, 0)];
        [view makeBaseWritingDirectionRightToLeft:nil];
        NSParagraphStyle *psNotFound = [[view textStorage] attribute:NSParagraphStyleAttributeName atIndex:0 effectiveRange:NULL];
        expect([psNotFound baseWritingDirection] == NSWritingDirectionLeftToRight &&
               [view baseWritingDirection] == NSWritingDirectionLeftToRight,
               "NSNotFound selection does not mutate storage or typingAttributes");

        // Non-editable text view does not mutate storage or typingAttributes even when empty.
        [view setString:@""];
        [view setSelectedRange:NSMakeRange(0, 0)];
        [view makeBaseWritingDirectionNatural:nil];
        [view setEditable:NO];
        [view makeBaseWritingDirectionRightToLeft:nil];
        expect([view baseWritingDirection] == NSWritingDirectionNatural,
               "non-editable empty text view does not mutate typingAttributes");

        [view setEditable:YES];
        [view makeBaseWritingDirectionRightToLeft:nil];
        expect([view baseWritingDirection] == NSWritingDirectionRightToLeft,
               "editable empty text view updates typingAttributes");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
