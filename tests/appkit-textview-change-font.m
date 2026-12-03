/*
Guest test: -[NSTextView changeFont:] with a selection that ends at the end of the text.
The loop asked the storage for the font at index == length, which raised between beginEditing and endEditing, so the storage
kept an open editing count and never processed another edit. A bold command on "select all" of a note hit it.
Deletion probe: restore `while (nextCharIndex <= maxCharIndex)` and the first check reports FAIL (the call raises).
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface ResizingSender : NSObject
@end
@implementation ResizingSender
- (NSFont *)convertFont:(NSFont *)font { return [NSFont fontWithName:[font fontName] size:[font pointSize] + 4]; }
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSTextView *view = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];
        [view setRichText:YES];
        [view setEditable:YES];
        NSFont *small = [NSFont systemFontOfSize:12];
        NSFont *big = [NSFont systemFontOfSize:20];
        NSMutableAttributedString *text = [[[NSMutableAttributedString alloc] initWithString:@"aaa bbb"
                                                                                  attributes:@{NSFontAttributeName : small}] autorelease];
        [text addAttribute:NSFontAttributeName value:big range:NSMakeRange(4, 3)];
        [[view textStorage] setAttributedString:text];

        BOOL raised = NO;
        [view setSelectedRange:NSMakeRange(0, [text length])];
        @try { [view changeFont:[[[ResizingSender alloc] init] autorelease]]; }
        @catch (NSException *e) { raised = YES; fprintf(stderr, "raised %s\n", [[e description] UTF8String]); }
        expect(!raised, "changeFont: over the whole text does not raise");

        NSFont *first = [[view textStorage] attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
        NSFont *last = [[view textStorage] attribute:NSFontAttributeName atIndex:6 effectiveRange:NULL];
        expect([first pointSize] == [small pointSize] + 4, "the first run grew by the converted amount");
        expect([last pointSize] == [big pointSize] + 4, "the last run grew by the converted amount");

        // The storage is not left in an open editing session: an edit after the command is processed.
        [[view textStorage] replaceCharactersInRange:NSMakeRange(0, 0) withString:@"x"];
        expect([[[view textStorage] string] isEqualToString:@"xaaa bbb"], "a later edit is applied");
        expect([[view layoutManager] numberOfGlyphs] == 8, "and reaches the layout");

        // A caret at the end of the text changes only the typing attributes and leaves the text alone.
        [view setSelectedRange:NSMakeRange([[view textStorage] length], 0)];
        raised = NO;
        @try { [view changeFont:[[[ResizingSender alloc] init] autorelease]]; }
        @catch (NSException *e) { raised = YES; fprintf(stderr, "raised %s\n", [[e description] UTF8String]); }
        expect(!raised, "changeFont: with the caret at the end of the text does not raise");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
