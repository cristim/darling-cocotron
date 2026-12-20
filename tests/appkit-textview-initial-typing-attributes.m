// Links AppKit. A text view starting out on an empty text storage does not ask the storage for attributes at index 0:
// a storage that rejects an index past its end (as the shared cache's does) would raise. The private
// -[NSTextView _copyInitialTypingAttributes] is what -initWithCoder: and the storage setter use for it.
#import <AppKit/AppKit.h>
#include <stdlib.h>

@interface StrictStorage : NSTextStorage {
    NSMutableAttributedString *backing;
}
@end

@implementation StrictStorage
- (id)init { backing = [[NSMutableAttributedString alloc] init]; return [super init]; }
- (NSString *)string { return [backing string]; }
- (NSDictionary *)attributesAtIndex:(NSUInteger)index effectiveRange:(NSRangePointer)range
{
    if (index >= [backing length])
        [NSException raise:NSRangeException format:@"index %lu beyond the end", (unsigned long)index];
    return [backing attributesAtIndex:index effectiveRange:range];
}
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string { [backing replaceCharactersInRange:range withString:string]; }
- (void)setAttributes:(NSDictionary *)attributes range:(NSRange)range { [backing setAttributes:attributes range:range]; }
@end

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

int main(void)
{
    @autoreleasepool
    {
        StrictStorage *storage = [[StrictStorage alloc] init];
        NSLayoutManager *layout = [[NSLayoutManager alloc] init];
        [storage addLayoutManager:layout];
        NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(100, 100)];
        [layout addTextContainer:container];
        NSTextView *view = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 100, 50) textContainer:container];

        SEL selector = NSSelectorFromString(@"_copyInitialTypingAttributes");
        expect([view respondsToSelector:selector], @"the helper exists");
        NSDictionary *empty = nil;
        @try {
            empty = [view performSelector:selector];
        } @catch (NSException *e) {
            expect(NO, @"an empty storage is not asked for attributes");
        }
        expect(empty != nil && [empty count] == 0, @"an empty storage gives no attributes");
        [empty release];
        NSLog(@"appkit-textview-initial-typing-attributes: ok");
    }
    return 0;
}
