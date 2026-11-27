/*
Guest test: an NSTextStorage delegate gets the public NSTextStorageDelegate methods
-textStorage:willProcessEditing:range:changeInLength: and -textStorage:didProcessEditing:range:changeInLength: (macOS 10.11 form) when
the storage processes an edit. Cocotron called only its own older notification forms, so a delegate that implements the public ones
(a note app learns about text changes this way) was never told: the note was not marked changed and was never saved.

Deletion probes: remove the two calls in -processEditing and the call log stays empty; remove the edited-mask guard in -endEditing and the empty begin/end calls the delegate with the none range.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface Recorder : NSObject <NSTextStorageDelegate> { @public NSMutableArray *log; NSUInteger mask; NSRange range; NSInteger delta; } @end
@implementation Recorder
- (id)init { if ((self = [super init])) log = [[NSMutableArray alloc] init]; return self; }
- (void)dealloc { [log release]; [super dealloc]; }
- (void)textStorage:(NSTextStorage *)s willProcessEditing:(NSUInteger)m range:(NSRange)r changeInLength:(NSInteger)d { [log addObject:@"will"]; }
- (void)textStorage:(NSTextStorage *)s didProcessEditing:(NSUInteger)m range:(NSRange)r changeInLength:(NSInteger)d { [log addObject:@"did"]; mask = m; range = r; delta = d; }
@end

@interface LegacyRecorder : NSObject { @public int will, did; } @end
@implementation LegacyRecorder
- (void)textStorageWillProcessEditing:(NSNotification *)n { will++; }
- (void)textStorageDidProcessEditing:(NSNotification *)n { did++; }
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSTextStorage *storage = [[NSTextStorage alloc] initWithString:@"hello"];
    Recorder *recorder = [[Recorder alloc] init];
    [storage setDelegate:recorder];
    [storage replaceCharactersInRange:NSMakeRange(5, 0) withString:@" world"];
    expect([recorder->log isEqualToArray:[NSArray arrayWithObjects:@"will", @"did", nil]], "an edit calls will then did");
    expect((recorder->mask & NSTextStorageEditedCharacters) != 0, "with the characters edited mask");
    expect(recorder->range.location == 5 && recorder->range.length == 6, "the edited range");
    expect(recorder->delta == 6, "and the change in length");
    [recorder->log removeAllObjects];
    [storage beginEditing];
    [storage endEditing];
    expect([recorder->log count] == 0, "beginEditing and endEditing with no edit call no delegate method");
    [storage beginEditing];
    [storage replaceCharactersInRange:NSMakeRange(0, 0) withString:@"ab"];
    [storage replaceCharactersInRange:NSMakeRange(2, 0) withString:@"cd"];
    expect([recorder->log count] == 0, "a grouped edit calls nothing before endEditing");
    expect([(id)storage _isEditing] == YES, "_isEditing is YES during beginEditing");
    [storage endEditing];
    expect([(id)storage _isEditing] == NO, "_isEditing is NO after endEditing");
    expect([recorder->log isEqualToArray:[NSArray arrayWithObjects:@"will", @"did", nil]], "and one will and did pair at endEditing");
    expect(recorder->range.location == 0 && recorder->range.length == 4 && recorder->delta == 4, "covering the whole grouped edit");
    [storage setDelegate:nil];

    LegacyRecorder *legacy = [[LegacyRecorder alloc] init];
    [storage setDelegate:legacy];
    [storage replaceCharactersInRange:NSMakeRange(0, 1) withString:@"J"];
    expect(legacy->will == 1 && legacy->did == 1, "a delegate with the older notification methods is still called");
    [storage setDelegate:nil];
    [legacy release];
    [recorder release];
    [storage release];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
