/*
 * Guest test: +[NSEvent doubleClickInterval] delegates to
 * [[NSDisplay currentDisplay] doubleClickInterval] and NSDisplay provides a
 * 0.5s default.
 */
#import <AppKit/AppKit.h>
#import <AppKit/NSDisplay.h>
#include <math.h>
#include <objc/runtime.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

static NSTimeInterval fakeDoubleClickInterval(id self, SEL _cmd) {
    (void)self;
    (void)_cmd;
    return 0.25;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];

    NSDisplay *display = [NSDisplay currentDisplay];
    NSTimeInterval displayInterval = [display doubleClickInterval];
    NSTimeInterval interval = [NSEvent doubleClickInterval];
    NSTimeInterval dotInterval = NSEvent.doubleClickInterval;

    expect(interval > 0.0 && interval <= 5.0,
           "+[NSEvent doubleClickInterval] returns a positive reasonable interval");
    expect(fabs(interval - displayInterval) < 1e-9,
           "+[NSEvent doubleClickInterval] matches [[NSDisplay currentDisplay] doubleClickInterval]");
    expect(fabs(dotInterval - displayInterval) < 1e-9,
           "NSEvent.doubleClickInterval dot syntax matches");

    Method baseMethod = class_getInstanceMethod([NSDisplay class], @selector(doubleClickInterval));
    IMP baseImp = baseMethod ? method_getImplementation(baseMethod) : NULL;
    NSTimeInterval baseDefault = baseImp ? ((NSTimeInterval (*)(id, SEL))baseImp)(display, @selector(doubleClickInterval)) : -1.0;
    expect(fabs(baseDefault - 0.5) < 1e-9,
           "-[NSDisplay doubleClickInterval] base default is 0.5");

    Class displayClass = [display class];
    Method displayMethod = class_getInstanceMethod(displayClass, @selector(doubleClickInterval));
    IMP origImp = displayMethod ? method_setImplementation(displayMethod, (IMP)fakeDoubleClickInterval) : NULL;
    NSTimeInterval overridden = [NSEvent doubleClickInterval];
    if (displayMethod && origImp)
        method_setImplementation(displayMethod, origImp);
    expect(fabs(overridden - 0.25) < 1e-9,
           "+[NSEvent doubleClickInterval] reflects NSDisplay override");

    id nilGlobal = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown
                                                          handler:nil];
    expect(nilGlobal == nil,
           "+[NSEvent addGlobalMonitorForEventsMatchingMask:handler:] returns nil for nil block");

    id globalMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown
                                                              handler:^(NSEvent *event) {
                                                                  (void)event;
                                                              }];
    expect(globalMonitor != nil,
           "+[NSEvent addGlobalMonitorForEventsMatchingMask:handler:] returns token for non-nil block");
    [NSEvent removeMonitor:globalMonitor];

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
