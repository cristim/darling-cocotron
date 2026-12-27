// CFLAGS: -framework AppKit -framework Foundation
// Proof only: the message of a bad visual format has the format, the index and the reason in their places.
#import <AppKit/AppKit.h>
#include <stdio.h>
int main(void) {
    @autoreleasepool {
        NSView *view = [[NSView alloc] initWithFrame: NSZeroRect];
        @try {
            [NSLayoutConstraint constraintsWithVisualFormat: @"H:[view(]" options: 0 metrics: nil
                                                      views: [NSDictionary dictionaryWithObject: view forKey: @"view"]];
        } @catch (NSException *e) {
            printf("%s: %s\n", [[e name] UTF8String], [[e reason] UTF8String]);
            NSString *start = @"The visual format \"H:[view(]\" cannot be used, index ";
            BOOL ok = [[e name] isEqualToString: NSInvalidArgumentException] && [[e reason] hasPrefix: start]
                && [[e reason] rangeOfString: @"expected"].location > [start length];
            puts(ok ? "PASS" : "FAIL");
            return !ok;
        }
    }
    puts("FAIL: no exception");
    return 1;
}
