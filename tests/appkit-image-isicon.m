#import <AppKit/AppKit.h>
#include <stdio.h>

// QUIRK test (inference tier): -[NSImage initWithISIcon:] gives a 32 by 32 template placeholder (the icon is not rendered,
// any object or nil is accepted), -_isSymbolImage is YES for it, for symbol images and for their copies, NO for others.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

@interface NSImage (Private)
- (instancetype)initWithISIcon:(id)icon;
- (BOOL)_isSymbolImage;
@end

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSImage *image = [[[NSImage alloc] initWithISIcon:[NSObject new]] autorelease];
        CHECK(image != nil && NSEqualSizes(image.size, NSMakeSize(32, 32)) && image.isTemplate);
        CHECK([image _isSymbolImage]);
        CHECK([[image copy] _isSymbolImage]);
        CHECK([[[[NSImage alloc] initWithISIcon:nil] autorelease] _isSymbolImage]);
        CHECK(![[[[NSImage alloc] initWithSize:NSMakeSize(4, 4)] autorelease] _isSymbolImage]);
        NSImage *symbol = [NSImage imageWithSystemSymbolName:@"gearshape" accessibilityDescription:nil];
        CHECK([symbol _isSymbolImage] && [[symbol copy] _isSymbolImage]);
    }
    if (failures == 0) printf("PASS: NSImage initWithISIcon\n");
    return failures ? 1 : 0;
}
