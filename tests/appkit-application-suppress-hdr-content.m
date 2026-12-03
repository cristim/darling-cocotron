#import <AppKit/AppKit.h>
#include <stdio.h>

// QUIRK test (inference tier): the private -applicationShouldSuppressHDRContent exists on NSApplication (and subclasses) and
// answers NO: no notification asking to suppress HDR content is ever posted here.
@interface NSApplication (Private)
- (BOOL)applicationShouldSuppressHDRContent;
@end
@interface MyApp : NSApplication
@end
@implementation MyApp
@end

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSApplication *app = [MyApp sharedApplication];
        if (![app respondsToSelector:@selector(applicationShouldSuppressHDRContent)]) { printf("FAIL: not implemented\n"); failures++; }
        else if ([app applicationShouldSuppressHDRContent]) { printf("FAIL: answered YES\n"); failures++; }
    }
    if (failures == 0) printf("PASS: applicationShouldSuppressHDRContent\n");
    return failures ? 1 : 0;
}
