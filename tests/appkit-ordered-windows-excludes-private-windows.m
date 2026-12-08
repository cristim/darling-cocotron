// -[NSApplication orderedWindows] is the application's windows, front to back, and leaves out panels. The
// application's own helper windows (the menu bar window, drag image windows) are not windows of the program: they
// are left out too, while -windows keeps listing every window. Needs a window server (DARLING_APPKIT_BACKEND=
// wayland in a compositor, or x11).
// guess: the documentation does not say that private helper windows are left out of -orderedWindows; they are kept
// out because a program that looks its own window up in the list (to find the frontmost window of a document) must not
// find a helper window, and the helper windows are not scriptable windows.
#import <AppKit/AppKit.h>
#include <stdio.h>

// The private window style bit AppKit gives its helper windows (AppKit/NSWindow-Private.h).
#define PrivateWindowBit 0x8000000

static int failures;
static void expect(BOOL condition, const char *message) {
    if (!condition) {
        printf("FAIL %s\n", message);
        failures++;
    } else {
        printf("PASS %s\n", message);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];

        NSWindow *ordinary = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 200, 100)
                                                         styleMask:NSWindowStyleMaskTitled
                                                           backing:NSBackingStoreBuffered
                                                             defer:NO];
        [ordinary setReleasedWhenClosed:NO];
        NSWindow *helper = [[NSWindow alloc] initWithContentRect:NSMakeRect(400, 100, 200, 100)
                                                       styleMask:NSWindowStyleMaskBorderless | PrivateWindowBit
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        [helper setReleasedWhenClosed:NO];
        NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(700, 100, 200, 100)
                                                    styleMask:NSWindowStyleMaskTitled
                                                      backing:NSBackingStoreBuffered
                                                        defer:NO];
        [panel setReleasedWhenClosed:NO];

        [helper orderFront:nil];
        [panel orderFront:nil];
        [ordinary orderFront:nil];

        expect([ordinary isVisible] && [helper isVisible], "the ordinary window and the helper window are ordered in");
        NSArray *ordered = [NSApp orderedWindows];
        expect([ordered containsObject:ordinary], "-orderedWindows lists the ordinary window");
        expect(![ordered containsObject:panel], "-orderedWindows leaves out the panel");
        expect(![ordered containsObject:helper], "-orderedWindows leaves out the helper window");
        NSArray *all = [NSApp windows];
        expect([all containsObject:ordinary] && [all containsObject:helper] && [all containsObject:panel],
               "-windows still lists the ordinary window, the helper window and the panel");

        [ordinary orderOut:nil];
        [helper orderOut:nil];
        [panel orderOut:nil];
        printf("%s\n", failures ? "FAIL" : "PASS");
    }
    return failures ? 1 : 0;
}
