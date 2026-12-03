/*
Guest test: -[NSTextStorage edited:range:changeInLength:] across batched edits, delegate exceptions, and reset state.
Deletion probe: restore the plain NSUnionRange in edited:range:changeInLength: and the shrink/shift checks fail.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface RecordingDelegate : NSObject <NSTextStorageDelegate> {
@public
    NSRange lastEditedRange;
    NSInteger lastDelta;
    BOOL shouldThrow;
    BOOL editInWillProcess;
    int didProcessCount;
}
@end

@implementation RecordingDelegate
- (void)textStorage:(NSTextStorage *)storage
 willProcessEditing:(NSUInteger)editedMask
              range:(NSRange)editedRange
     changeInLength:(NSInteger)delta {
    if (editInWillProcess) {
        editInWillProcess = NO;
        [storage addAttribute:NSUnderlineStyleAttributeName value:@1 range:NSMakeRange(0, 2)];
    }
}

- (void)textStorage:(NSTextStorage *)storage
  didProcessEditing:(NSUInteger)editedMask
              range:(NSRange)editedRange
     changeInLength:(NSInteger)delta {
    didProcessCount++;
    lastEditedRange = editedRange;
    lastDelta = delta;
    if (shouldThrow) {
        shouldThrow = NO;
        [NSException raise:@"TestDelegateException" format:@"delegate threw"];
    }
}
@end

int main(void) {
    @autoreleasepool {
        NSTextStorage *fresh = [[[NSTextStorage alloc] init] autorelease];
        expect([fresh editedRange].location == NSNotFound, "fresh storage starts with NSNotFound editedRange");

        NSTextStorage *storage = [[[NSTextStorage alloc] initWithString:@"0123456789abcdef"] autorelease];
        RecordingDelegate *delegate = [[[RecordingDelegate alloc] init] autorelease];
        [storage setDelegate:delegate];

        [storage beginEditing];
        [storage addAttribute:NSUnderlineStyleAttributeName value:@1 range:NSMakeRange(10, 6)];
        [storage deleteCharactersInRange:NSMakeRange(10, 6)];
        [storage endEditing];
        expect(NSMaxRange(delegate->lastEditedRange) <= [storage length],
               "batched attribute edit then tail delete keeps editedRange within length");
        expect(NSEqualRanges(delegate->lastEditedRange, NSMakeRange(10, 0)) && delegate->lastDelta == -6,
               "batched attribute edit then deleting that exact range yields {10, 0} and delta -6");
        expect([storage editedRange].location == NSNotFound && [storage changeInLength] == 0 && [storage editedMask] == 0,
               "edit state resets after processEditing");

        [storage setAttributedString:[[[NSAttributedString alloc] initWithString:@"0123456789"] autorelease]];
        [storage beginEditing];
        [storage addAttribute:NSUnderlineStyleAttributeName value:@1 range:NSMakeRange(6, 2)];
        [storage deleteCharactersInRange:NSMakeRange(1, 3)];
        [storage endEditing];
        expect(NSEqualRanges(delegate->lastEditedRange, NSMakeRange(1, 4)) && delegate->lastDelta == -3,
               "earlier deletion shifts later editedRange left to {1, 4}");

        [storage setAttributedString:[[[NSAttributedString alloc] initWithString:@"0123456789"] autorelease]];
        [storage beginEditing];
        [storage addAttribute:NSUnderlineStyleAttributeName value:@1 range:NSMakeRange(6, 2)];
        [storage replaceCharactersInRange:NSMakeRange(1, 0) withString:@"xyz"];
        [storage endEditing];
        expect(NSEqualRanges(delegate->lastEditedRange, NSMakeRange(1, 10)) && delegate->lastDelta == 3,
               "earlier insertion shifts later editedRange right to {1, 10}");

        [storage setAttributedString:[[[NSAttributedString alloc] initWithString:@"0123456789"] autorelease]];
        [storage beginEditing];
        [storage addAttribute:NSUnderlineStyleAttributeName value:@1 range:NSMakeRange(1, 4)];
        [storage deleteCharactersInRange:NSMakeRange(3, 4)];
        [storage endEditing];
        expect(NSEqualRanges(delegate->lastEditedRange, NSMakeRange(1, 2)) && delegate->lastDelta == -4,
               "overlapping tail deletion shrinks editedRange to {1, 2}");

        [storage setAttributedString:[[[NSAttributedString alloc] initWithString:@"0123456789"] autorelease]];
        [storage beginEditing];
        [storage addAttribute:NSUnderlineStyleAttributeName value:@1 range:NSMakeRange(1, 8)];
        [storage deleteCharactersInRange:NSMakeRange(4, 2)];
        [storage endEditing];
        expect(NSEqualRanges(delegate->lastEditedRange, NSMakeRange(1, 6)) && delegate->lastDelta == -2,
               "interior deletion shrinks editedRange to {1, 6}");

        // Clamped negative delta larger than range.length must not underflow NSUInteger.
        [storage setAttributedString:[[[NSAttributedString alloc] initWithString:@"0123456789"] autorelease]];
        [storage beginEditing];
        [storage edited:NSTextStorageEditedAttributes range:NSMakeRange(5, 2) changeInLength:0];
        [storage edited:NSTextStorageEditedCharacters range:NSMakeRange(4, 2) changeInLength:-5];
        NSRange clamped = [storage editedRange];
        if (!NSEqualRanges(clamped, NSMakeRange(4, 0)))
            fprintf(stderr, "  got clamped=%s\n", [NSStringFromRange(clamped) UTF8String]);
        expect(NSEqualRanges(clamped, NSMakeRange(4, 0)),
               "over-negative delta clamps editedRange end without underflow");
        [storage endEditing];

        // Edit during willProcessEditing: merges into the range seen by didProcessEditing:.
        [storage setAttributedString:[[[NSAttributedString alloc] initWithString:@"0123456789"] autorelease]];
        delegate->editInWillProcess = YES;
        [storage addAttribute:NSUnderlineStyleAttributeName value:@1 range:NSMakeRange(6, 2)];
        expect(NSEqualRanges(delegate->lastEditedRange, NSMakeRange(0, 8)),
               "edit in willProcessEditing: expands editedRange for didProcessEditing:");

        // Unbalanced endEditing must not wedge subsequent edits.
        [storage endEditing];
        int countBefore = delegate->didProcessCount;
        [storage replaceCharactersInRange:NSMakeRange(0, 1) withString:@"Z"];
        expect(delegate->didProcessCount == countBefore + 1,
               "unbalanced endEditing leaves subsequent unbatched edits working");

        // Delegate throw during batched endEditing must not wedge later edits.
        delegate->shouldThrow = YES;
        int before = delegate->didProcessCount;
        BOOL caught = NO;
        @try {
            [storage beginEditing];
            [storage replaceCharactersInRange:NSMakeRange(0, 1) withString:@"A"];
            [storage endEditing];
        } @catch (NSException *e) {
            caught = YES;
        }
        expect(caught, "batched delegate exception propagated");
        [storage beginEditing];
        [storage replaceCharactersInRange:NSMakeRange(0, 1) withString:@"B"];
        [storage endEditing];
        expect(delegate->didProcessCount == before + 2,
               "subsequent batch still triggers processEditing after batched exception");

        // Delegate throw during unbatched edited: must not wedge later edits.
        delegate->shouldThrow = YES;
        before = delegate->didProcessCount;
        caught = NO;
        @try {
            [storage replaceCharactersInRange:NSMakeRange(0, 1) withString:@"C"];
        } @catch (NSException *e) {
            caught = YES;
        }
        expect(caught, "unbatched delegate exception propagated");
        [storage replaceCharactersInRange:NSMakeRange(0, 1) withString:@"D"];
        expect(delegate->didProcessCount == before + 2,
               "subsequent unbatched edit still triggers processEditing after unbatched exception");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
