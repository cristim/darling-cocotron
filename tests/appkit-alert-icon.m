// Copyright (C) 2026 Lubos Dolezel
//
// An alert without an icon of its own shows the application icon, not a caution sign: -[NSAlert icon] answers it for
// the warning and informational styles, a critical alert adds a caution badge to it (an image of its own, 64 points
// square), and setting an icon and then nil goes back to the default. Public documentation of NSAlert.icon (nil resets
// to the default) and NSAlert.alertStyle.
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSImage *caution = [NSImage imageNamed: @"NSAlertPanelExclamation"];
        NSImage *application = [NSImage imageNamed: NSImageNameApplicationIcon];
        CHECK(application != nil);

        NSAlert *alert = [[NSAlert alloc] init];
        CHECK([alert icon] != nil);
        CHECK([alert icon] != caution);
        CHECK(NSEqualSizes([[alert icon] size], [application size]));
        [alert setAlertStyle: NSInformationalAlertStyle];
        CHECK([alert icon] != caution && NSEqualSizes([[alert icon] size], [application size]));

        [alert setAlertStyle: NSCriticalAlertStyle];
        CHECK([alert icon] != nil && [alert icon] != application && [alert icon] != caution);
        CHECK(NSEqualSizes([[alert icon] size], NSMakeSize(64, 64)));

        NSImage *own = [[NSImage alloc] initWithSize: NSMakeSize(10, 10)];
        [alert setIcon: own];
        CHECK(NSEqualSizes([[alert icon] size], NSMakeSize(10, 10)));
        [alert setIcon: nil];
        CHECK(NSEqualSizes([[alert icon] size], NSMakeSize(64, 64)));
        [alert setAlertStyle: NSWarningAlertStyle];
        CHECK(NSEqualSizes([[alert icon] size], [application size]));
    }
    puts(failures ? "FAILED" : "PASSED");
    return failures != 0;
}
