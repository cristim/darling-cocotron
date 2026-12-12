/*
 Licensed under the MIT license, the same as the rest of this project.
*/
// On Wayland a window that an inactive application orders in is visible to AppKit but is not given to the
// compositor until the application is active (mapping it would take the keyboard focus from another client). That
// deferral is logged when DARLING_WAYLAND_DEBUG is set. Needs DARLING_APPKIT_BACKEND=wayland and a compositor.
//
//   1. a window is ordered in and the application is active
//   2. the focus leaves: the application resigns
//   3. a second window is ordered front: it is visible, not mapped, held back, and the log says so
//   4. the focus returns: the application is active, the window is mapped, and the log says so
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

@interface NSWindow (BackendCallbacks)
- (id) platformWindow;
- (void) platformWindowActivated: (id) window displayIfNeeded: (BOOL) displayIfNeeded;
- (void) platformWindowDeactivated: (id) window checkForAppDeactivation: (BOOL) check;
@end
@interface NSObject (WaylandWindowFixture)
- (BOOL) isMapped;
- (BOOL) isMapDeferred;
@end

static char logPath[] = "/tmp/inactive-map-XXXXXX";
static int failures;

static void expect(BOOL ok, const char *what) {
    if (!ok)
        failures++;
    printf("CHECK %s %s\n", ok ? "PASS" : "FAIL", what);
    fflush(stdout);
}

static BOOL logHas(const char *needle) {
    NSString *log = [NSString stringWithContentsOfFile: [NSString stringWithUTF8String: logPath]
                                              encoding: NSUTF8StringEncoding error: NULL];
    return [log rangeOfString: [NSString stringWithUTF8String: needle]].location != NSNotFound;
}

static void spin(NSTimeInterval seconds) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow: seconds];
    while ([end timeIntervalSinceNow] > 0) {
        NSEvent *e = [NSApp nextEventMatchingMask: NSAnyEventMask
                                        untilDate: [NSDate dateWithTimeIntervalSinceNow: 0.05]
                                           inMode: NSDefaultRunLoopMode dequeue: YES];
        if (e != nil)
            [NSApp sendEvent: e];
    }
}

static NSWindow *makeWindow(CGFloat x) {
    NSWindow *w = [[NSWindow alloc] initWithContentRect: NSMakeRect(x, 100, 300, 200)
                                              styleMask: NSWindowStyleMaskTitled
                                                backing: NSBackingStoreBuffered defer: NO];
    [w setReleasedWhenClosed: NO];
    return w;
}

@interface Driver : NSObject
@end
@implementation Driver
- (void) run: (NSTimer *) timer {
    NSWindow *first = makeWindow(100), *second = makeWindow(450);
    [first makeKeyAndOrderFront: nil];
    for (int i = 0; i < 100 && !([[first platformWindow] isMapped] && [NSApp isActive]); i++)
        spin(0.1);
    expect([[first platformWindow] isMapped] && [NSApp isActive], "the first window is mapped and the application active");

    [first platformWindowDeactivated: nil checkForAppDeactivation: NO];
    spin(0.3);
    expect(![NSApp isActive], "the application resigned when the focus left");

    [second orderFront: nil];
    spin(0.3);
    expect([second isVisible], "the window ordered in by an inactive application is visible");
    expect(![[second platformWindow] isMapped] && [[second platformWindow] isMapDeferred],
           "it is held back from the compositor");
    expect(logHas("is ordered in but not mapped"), "the deferral is logged");

    [first platformWindowActivated: nil displayIfNeeded: NO];
    for (int i = 0; i < 50 && ![[second platformWindow] isMapped]; i++)
        spin(0.1);
    expect([NSApp isActive] && [[second platformWindow] isMapped], "it is mapped once the application is active");
    expect(logHas("is mapped after being held back"), "the mapping after the deferral is logged");

    printf("RESULT failures=%d\n", failures);
    fflush(stdout);
    unlink(logPath);
    exit(failures != 0);
}
@end

int main(void) {
    @autoreleasepool {
        int fd = mkstemp(logPath);
        if (fd < 0)
            return 2;
        dup2(fd, 2);
        setenv("DARLING_WAYLAND_DEBUG", "1", 1);
        [NSApplication sharedApplication];
        Driver *driver = [Driver new];
        [NSTimer scheduledTimerWithTimeInterval: 0.5 target: driver selector: @selector(run:)
                                       userInfo: nil repeats: NO];
        [NSApp run];
    }
    return 1;
}
