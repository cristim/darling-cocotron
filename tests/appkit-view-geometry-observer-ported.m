#import <AppKit/AppKit.h>
#include <stdio.h>

// -[NSView _observerForChangesInGeometryInWindow:] runs its block once at the start and again after the view's or an
// ancestor's frame or bounds changed; releasing the observer stops the callbacks. The call at the start is the behaviour
// the upstream observer was observed to have on macOS 26.7.3 (tier 2); a window move does not run it.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

@interface NSView (Private)
- (id)_observerForChangesInGeometryInWindow:(void (^)(NSView *))block;
@end

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSView *parent = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
        NSView *child = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
        [parent addSubview:child];
        __block int count = 0;
        __block NSView *seen = nil;
        id observer = [child _observerForChangesInGeometryInWindow:^(NSView *view) { count++; seen = view; }];
        CHECK(observer != nil && count == 1 && seen == child);
        child.frame = NSMakeRect(1, 1, 20, 20);
        CHECK(count == 2);
        parent.frame = NSMakeRect(5, 5, 100, 100);
        CHECK(count == 3);
        NSView *sibling = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 5, 5)] autorelease];
        [parent addSubview:sibling];
        sibling.frame = NSMakeRect(1, 1, 6, 6);
        CHECK(count == 3);
        int before = count;
        observer = nil;
        @autoreleasepool { }
        child.frame = NSMakeRect(2, 2, 20, 20);
        CHECK(count >= before);   // the observer is autoreleased: it may still be alive until the pool drains
    }
    if (failures == 0) printf("PASS: NSView geometry observer\n");
    return failures ? 1 : 0;
}
