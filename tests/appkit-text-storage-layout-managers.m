/*
Guest test: a text storage subclass that is made with -init (an application's storage may call [super init] and none of the designated
initializers) still keeps its layout managers. NSTextStorage made its layout manager array only in -initWithString: and
-initWithCoder:, so for such a subclass -addLayoutManager: returned early (a message to a nil array answers 0, not NSNotFound): the
layout manager was never registered, never got the storage and was never told about edits.

Deletion probe: remove the lazy creation in -addLayoutManager: and the registration, storage and edit checks fail.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface InitStorage : NSTextStorage { NSMutableAttributedString *backing; } @end
@implementation InitStorage
- (id)init { if ((self = [super init])) backing = [[NSMutableAttributedString alloc] initWithString:@"text"]; return self; } // NSObject's -init: no layout manager array
- (void)dealloc { [backing release]; [super dealloc]; }
- (NSString *)string { return [backing string]; }
- (NSDictionary *)attributesAtIndex:(NSUInteger)i effectiveRange:(NSRangePointer)r { return [backing attributesAtIndex:i effectiveRange:r]; }
- (void)replaceCharactersInRange:(NSRange)r withString:(NSString *)str {
    [backing replaceCharactersInRange:r withString:str];
    [self edited:NSTextStorageEditedCharacters range:r changeInLength:(NSInteger)[str length] - (NSInteger)r.length];
}
- (void)setAttributes:(NSDictionary *)a range:(NSRange)r { [backing setAttributes:a range:r]; }
@end

@interface CountingLayoutManager : NSLayoutManager { @public int edits; } @end
@implementation CountingLayoutManager
- (void)textStorage:(NSTextStorage *)s edited:(NSUInteger)mask range:(NSRange)r changeInLength:(NSInteger)d invalidatedRange:(NSRange)inv { edits++; [super textStorage:s edited:mask range:r changeInLength:d invalidatedRange:inv]; }
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    InitStorage *storage = [[InitStorage alloc] init];
    expect([[storage layoutManagers] count] == 0, "a storage made with -init has no layout managers (an empty array, not nil)");
    CountingLayoutManager *manager = [[CountingLayoutManager alloc] init];
    [storage addLayoutManager:manager];
    expect([[storage layoutManagers] containsObject:manager], "-addLayoutManager: registers the layout manager");
    expect([manager textStorage] == storage, "and gives it the storage");
    [storage replaceCharactersInRange:NSMakeRange(0, 0) withString:@"x"];
    expect(manager->edits == 1, "an edit reaches the layout manager");
    [storage addLayoutManager:manager];
    expect([[storage layoutManagers] count] == 1, "adding it twice registers it once");
    [storage removeLayoutManager:manager];
    expect([[storage layoutManagers] count] == 0, "and it can be removed");
    [manager release];
    [storage release];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
