#import <AppKit/AppKit.h>
#include <stdio.h>

// QUIRK test (inference tier): +imageWithPrivateSystemSymbolName:accessibilityDescription: answers like the public
// +imageWithSystemSymbolName:accessibilityDescription: (an image keeping the description; nil for nil, empty and unknown names).
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

@interface NSImage (PrivateProbe)
- (NSString *)_defaultAccessibilityDescription;
+ (id)imageWithPrivateSystemSymbolName:(NSString *)name accessibilityDescription:(NSString *)description;
@end

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSImage *image = [NSImage imageWithPrivateSystemSymbolName:@"gearshape" accessibilityDescription:@"Settings"];
        CHECK(image != nil && [image.accessibilityDescription isEqualToString:@"Settings"]);
        NSImage *pub = [NSImage imageWithSystemSymbolName:@"gearshape" accessibilityDescription:@"Settings"];
        CHECK(pub != nil && NSEqualSizes(image.size, pub.size));
        CHECK([NSImage imageWithPrivateSystemSymbolName:@"" accessibilityDescription:nil] == nil);
        CHECK([NSImage imageWithPrivateSystemSymbolName:nil accessibilityDescription:nil] == nil);
        CHECK([[image _defaultAccessibilityDescription] isEqualToString:@"gearshape"]);
        CHECK([[[[NSImage alloc] initWithSize:NSMakeSize(1, 1)] autorelease] _defaultAccessibilityDescription] == nil);
        CHECK([NSImage imageWithPrivateSystemSymbolName:@"no.such.symbol" accessibilityDescription:nil] == nil);
    }
    if (failures == 0) printf("PASS: private system symbol images\n");
    return failures ? 1 : 0;
}
