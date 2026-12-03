#import <AppKit/AppKit.h>
#include <stdio.h>

// NSTextField contentType and lineBreakStrategy (public): stored as set; nil and 0 until then.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

@interface NSTextField (Probe)
- (NSString *)contentType; - (void)setContentType:(NSString *)t; - (NSUInteger)lineBreakStrategy; - (void)setLineBreakStrategy:(NSUInteger)s;
@end

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSTextField *f = [[[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 50, 20)] autorelease];
        CHECK([f contentType] == nil && [f lineBreakStrategy] == 0);
        [f setContentType:NSTextContentTypeUsername]; [f setLineBreakStrategy:3];
        CHECK([[f contentType] isEqualToString:NSTextContentTypeUsername] && [f lineBreakStrategy] == 3);
        [f setContentType:nil];
        CHECK([f contentType] == nil);
    }
    if (failures == 0) printf("PASS: NSTextField stored properties\n");
    return failures ? 1 : 0;
}
