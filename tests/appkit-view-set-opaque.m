#import <AppKit/AppKit.h>
#include <stdio.h>

// QUIRK test (inference tier): the private -setOpaque: makes the base -isOpaque answer what was set (NO until then); a
// subclass that overrides -isOpaque keeps its answer.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

@interface NSView (Probe)
- (void)setOpaque:(BOOL)f;
@end
@interface AlwaysOpaque : NSView
@end
@implementation AlwaysOpaque
- (BOOL)isOpaque { return YES; }
@end

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSView *v = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 5, 5)] autorelease];
        CHECK(![v isOpaque]);
        [v setOpaque:YES];
        CHECK([v isOpaque]);
        [v setOpaque:NO];
        CHECK(![v isOpaque]);
        AlwaysOpaque *a = [[[AlwaysOpaque alloc] initWithFrame:NSZeroRect] autorelease];
        [a setOpaque:NO];
        CHECK([a isOpaque]);
    }
    if (failures == 0) printf("PASS: NSView setOpaque\n");
    return failures ? 1 : 0;
}
