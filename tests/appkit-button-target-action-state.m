#import <AppKit/AppKit.h>
#include <stdio.h>

// QUIRK test (inference tier): the UIKit-style target/action registrations SwiftUI's button makes are kept and removed by
// exact match (nil target or NULL action match any); the cautionary flag reads back as set, NO until then.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

@interface NSButton (Private)
- (void)addTarget:(id)t action:(SEL)a forControlEvents:(NSUInteger)e; - (void)removeTarget:(id)t action:(SEL)a forControlEvents:(NSUInteger)e;
- (NSUInteger)_darlingTargetActionCountForControlEvents:(NSUInteger)e;
- (BOOL)_usesCautionaryAppearanceWhenActionIsDestructive; - (void)_setUsesCautionaryAppearanceWhenActionIsDestructive:(BOOL)v;
@end

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSButton *button = [[[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 50, 20)] autorelease];
        id a = [NSObject new], b = [NSObject new];
        CHECK([button _darlingTargetActionCountForControlEvents:~0UL] == 0);
        [button addTarget:a action:@selector(description) forControlEvents:64];
        [button addTarget:b action:@selector(hash) forControlEvents:64 | 8192];
        CHECK([button _darlingTargetActionCountForControlEvents:64] == 2 && [button _darlingTargetActionCountForControlEvents:8192] == 1);
        [button removeTarget:a action:@selector(hash) forControlEvents:64];
        CHECK([button _darlingTargetActionCountForControlEvents:64] == 2);
        [button removeTarget:a action:@selector(description) forControlEvents:64];
        CHECK([button _darlingTargetActionCountForControlEvents:64] == 1);
        [button removeTarget:nil action:NULL forControlEvents:8192];
        CHECK([button _darlingTargetActionCountForControlEvents:~0UL] == 0);
        CHECK(![button _usesCautionaryAppearanceWhenActionIsDestructive]);
        [button _setUsesCautionaryAppearanceWhenActionIsDestructive:YES];
        CHECK([button _usesCautionaryAppearanceWhenActionIsDestructive]);
        [a release]; [b release];
    }
    if (failures == 0) printf("PASS: NSButton target action state\n");
    return failures ? 1 : 0;
}
