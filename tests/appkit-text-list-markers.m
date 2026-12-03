/*
Guest test: NSTextList builds the marker of an item and NSAttributedString finds the item number and the extent of a list.
Notes' bulleted, dashed and numbered lists, and its checklists, are NSTextList paragraph styles. Cocotron's
-[NSTextList markerForItemNumber:], -[NSAttributedString itemNumberInTextList:atIndex:] and rangeOfTextList:atIndex: raised
"unimplemented", so no list could be laid out. Format tokens and numbering follow the NSTextList documentation; the glyphs of
the bullet markers are a GUESS (rung 6).
Deletion probe: make markerForItemNumber: return its format unchanged and the marker checks report FAIL.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}
static NSString *marker(NSString *format, int number) {
    NSTextList *list = [[[NSTextList alloc] initWithMarkerFormat:format options:0] autorelease];
    return [list markerForItemNumber:number];
}

@interface NSTextList (TestMarker)
- (void)setMarkerTextAttachment:(id)attachment;
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        expect([marker(@"{decimal}.", 3) isEqualToString:@"3."], "decimal marker keeps the text around the token");
        expect([marker(@"{lower-alpha}", 1) isEqualToString:@"a"], "lower-alpha 1");
        expect([marker(@"{lower-alpha}", 27) isEqualToString:@"aa"], "lower-alpha 27 carries");
        expect([marker(@"{upper-latin}", 2) isEqualToString:@"B"], "upper-latin 2");
        expect([marker(@"{upper-roman}", 4) isEqualToString:@"IV"], "upper-roman 4");
        expect([marker(@"{lower-roman}", 1994) isEqualToString:@"mcmxciv"], "lower-roman 1994");
        expect([marker(@"{lower-hexadecimal}", 255) isEqualToString:@"ff"], "lower-hexadecimal 255");
        expect([marker(@"{octal}", 8) isEqualToString:@"10"], "octal 8");
        expect([marker(@"{disc}", 1) length] == 1 && ![[marker(@"{disc}", 1) description] isEqualToString:@"{disc}"], "disc is a single glyph");
        expect([marker(@"{hyphen}", 2) isEqualToString:marker(@"{hyphen}", 7)], "a bullet marker does not depend on the number");
        expect([marker(@"{unknown}", 1) isEqualToString:@"{unknown}"], "an unknown token is returned unchanged");
        expect([marker(@"plain", 1) isEqualToString:@"plain"], "a format without a token is returned unchanged");

        // "a\nb\nc\n" are items of one decimal list (one list object shared by the paragraphs), "plain\n" is not, "d\n" starts again in
        // a second list object, and "e\nf\n" directly after it is a third list with the same format, which restarts the numbering.
        NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:@"a\nb\nc\nplain\nd\ne\nf\n"];
        NSTextList *list = [[[NSTextList alloc] initWithMarkerFormat:@"{decimal}." options:0] autorelease];
        NSTextList *second = [[[NSTextList alloc] initWithMarkerFormat:@"{decimal}." options:0] autorelease];
        NSTextList *third = [[[NSTextList alloc] initWithMarkerFormat:@"{decimal}." options:0] autorelease];
        NSTextList *owners[] = {list, list, list, second, third, third};
        NSUInteger starts[] = {0, 2, 4, 12, 14, 16};
        for (int i = 0; i < 6; i++) {
            NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
            [style setTextLists:@[owners[i]]];
            [text addAttribute:NSParagraphStyleAttributeName value:style range:NSMakeRange(starts[i], 2)];
        }
        expect([text itemNumberInTextList:list atIndex:0] == 1, "first item is 1");
        expect([text itemNumberInTextList:list atIndex:5] == 3, "third item is 3");
        expect(NSEqualRanges([text rangeOfTextList:list atIndex:2], NSMakeRange(0, 6)), "the list spans its three paragraphs");
        expect([text itemNumberInTextList:list atIndex:8] == NSNotFound, "a paragraph outside the list has no item number");
        expect(NSEqualRanges([text rangeOfTextList:list atIndex:8], NSMakeRange(NSNotFound, 0)), "no range for a paragraph outside the list");
        expect([text itemNumberInTextList:second atIndex:12] == 1, "a list restarts after a plain paragraph");
        expect([text itemNumberInTextList:second atIndex:14] == NSNotFound, "an adjacent list with the same format is another list");
        expect([text itemNumberInTextList:third atIndex:14] == 1 && [text itemNumberInTextList:third atIndex:16] == 2,
               "and numbers its own items from 1");
        expect(NSEqualRanges([text rangeOfTextList:second atIndex:12], NSMakeRange(12, 2)), "the first list ends where the next list object starts");

        // Nested lists: "a" (decimal), "sub" (decimal, then lower-alpha inside it), "b" (decimal again). "sub2" nests a decimal list in a decimal list.
        NSTextList *(^decimal)(void) = ^NSTextList *{ return [[[NSTextList alloc] initWithMarkerFormat:@"{decimal}." options:0] autorelease]; };
        NSTextList *alpha = [[[NSTextList alloc] initWithMarkerFormat:@"{lower-alpha}." options:0] autorelease];
        NSTextList *innerDecimal = decimal();
        NSArray *styles[4];
        NSMutableAttributedString *nested = [[[NSMutableAttributedString alloc] initWithString:@"a\nsub\nb\nsub2\n"] autorelease];
        NSTextList *outer = decimal();
        styles[0] = @[outer]; styles[1] = @[outer, alpha]; styles[2] = @[outer]; styles[3] = @[outer, innerDecimal];
        NSUInteger nestedStarts[] = {0, 2, 6, 8};
        NSUInteger nestedLengths[] = {2, 4, 2, 5};
        for (int i = 0; i < 4; i++) {
            NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
            [style setTextLists:styles[i]];
            [nested addAttribute:NSParagraphStyleAttributeName value:style range:NSMakeRange(nestedStarts[i], nestedLengths[i])];
        }
        expect([nested itemNumberInTextList:outer atIndex:6] == 2, "an item after a nested item is number 2 of the outer list, not 3");
        expect([nested itemNumberInTextList:alpha atIndex:2] == 1, "the nested list numbers its own item 1");
        expect(NSEqualRanges([nested rangeOfTextList:outer atIndex:0], NSMakeRange(0, [nested length])), "the outer list's run goes through its nested items");
        expect(NSEqualRanges([nested rangeOfTextList:alpha atIndex:2], NSMakeRange(2, 4)), "the nested list's run is only its own paragraph");
        expect([nested itemNumberInTextList:innerDecimal atIndex:8] == 1, "a decimal list inside a decimal list is not merged with its parent");

        // Lists are told apart by instance (as on macOS), whatever their format and marker attachment; a hash that does not depend on the
        // attachment keeps a list findable in a set after the attachment is set.
        NSTextList *one = [[[NSTextList alloc] initWithMarkerFormat:@"x" options:0] autorelease];
        NSTextList *two = [[[NSTextList alloc] initWithMarkerFormat:@"x" options:0] autorelease];
        expect([one isEqual:one] && ![one isEqual:two], "a list equals itself, not another list with the same format");
        NSSet *set = [NSSet setWithObject:one];
        [(id) one setMarkerTextAttachment:[[[NSTextAttachment alloc] init] autorelease]];
        expect([set containsObject:one], "setting the marker attachment does not lose the list in a set");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
