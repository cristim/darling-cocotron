// STAGE-ONLY TRACE (never upstream), lane qact. Part of DARLING_UI_TRACE=1 (see DarlingUITrace.inc).
//  QACT NIL lines: a nil returned by -[NSSearchFieldCell recentSearches], +[NSColor colorNamed:bundle:], +[NSImage imageNamed:] and
//  +[NSFont monospacedSystemFontOfSize:weight:] (with the requested name or size), each distinct case once;
//  QACT RECT lines: a NaN or infinite frame passed to initWithFrame:, setFrame:, setFrameSize: or setFrameOrigin: of NSView;
//  QACT VIEW lines: every NSView initWithFrame: while the "qamsglog on" window is open (class, frame, caller image offset).
// Commands (the uitrace.cmd timer): "qamsglog on|off TAG" switches the libobjc message log (instrumentObjcMessageSends, a
// documented runtime facility that writes receiver class, implementing class and selector of each message to /tmp/msgSends-<pid>
// of the guest); "qamenu Show_Quick_Actions TAG" performs the first main menu item whose title starts with the given text
// (underscores are spaces) the way a click on it does, logging any exception it raises with the image offsets of its return
// addresses; "qawin TAG" lists every window (class, title, frame, visibility, level, alpha, key/main state, controller class)
// through public AppKit API; "qaupd yes|no" sets the answer of the stage-only -[NSMenu _isUpdatedExcludingContentTypes:] below.
// That selector name was observed at run time as an unrecognized selector sent by the guest app; the method logs its argument
// (class and description) and caller image offset, and answers the qaupd value (default YES), nothing else.
#include <math.h>
#include <pthread.h>
extern void instrumentObjcMessageSends(BOOL flag);
static BOOL qactWindow;
static BOOL qactUpdatedAnswer = YES;

@implementation NSMenu (DarlingQactTrace)
- (BOOL) _isUpdatedExcludingContentTypes: (id) types {
    static int used;
    if (DarlingUITraceBudget(&used, 40))
        DarlingUITrace(@"QACT isUpdatedExcludingContentTypes menu='%@' arg=%@ %@ answer=%d caller %@", [self title],
            NSStringFromClass([types class]), uiClip(types), qactUpdatedAnswer ? 1 : 0,
            DarlingUITraceCaller(__builtin_return_address(0)));
    return qactUpdatedAnswer;
}
@end

void DarlingQactNil(const char *what, id arg) {
    if (!uiTraceOn())
        return;
    // Each distinct case once. The lock covers plain C only (a hash table), no Objective-C message is sent under it.
    static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
    static unsigned long seen[512];
    static int count;
    unsigned long h = [[NSString stringWithFormat: @"%s|%@", what, arg] hash] | 1;
    pthread_mutex_lock(&lock);
    for (int i = 0; i < count; i++)
        if (seen[i] == h) {
            pthread_mutex_unlock(&lock);
            return;
        }
    if (count < 512)
        seen[count++] = h;
    pthread_mutex_unlock(&lock);
    DarlingUITrace(@"QACT NIL %s %@", what, arg);
}

void DarlingQactNil2(const char *what, id name, id bundle) {
    if (uiTraceOn())
        DarlingQactNil(what, [NSString stringWithFormat: @"%@ bundle=%@", name, [bundle bundleIdentifier]]);
}

void DarlingQactNilFont(const char *what, double size, double weight) {
    if (uiTraceOn())
        DarlingQactNil(what, [NSString stringWithFormat: @"size=%g weight=%g", size, weight]);
}

void DarlingQactRect(const char *what, id obj, NSRect r, void *caller) {
    if (!uiTraceOn())
        return;
    BOOL bad = !isfinite(r.origin.x) || !isfinite(r.origin.y) || !isfinite(r.size.width) || !isfinite(r.size.height);
    static int views;
    if (bad)
        DarlingUITrace(@"QACT RECT non-finite %s %@ %@ caller %@", what, NSStringFromClass([obj class]), NSStringFromRect(r),
            DarlingUITraceCaller(caller));
    else if (qactWindow && views++ < 600 && strcmp(what, "initWithFrame:") == 0)
        DarlingUITrace(@"QACT VIEW %s %@ %@ caller %@", what, NSStringFromClass([obj class]), NSStringFromRect(r),
            DarlingUITraceCaller(caller));
}

static NSMenuItem *qactFindItem(NSMenu *menu, NSString *prefix) {
    for (NSMenuItem *item in [menu itemArray]) {
        if ([[item title] hasPrefix: prefix])
            return item;
        NSMenuItem *found = [item hasSubmenu] ? qactFindItem([item submenu], prefix) : nil;
        if (found != nil)
            return found;
    }
    return nil;
}

static BOOL qactCommand(NSArray *parts) {
    NSString *name = [parts objectAtIndex: 0];
    if ([name isEqualToString: @"qamsglog"]) {
        BOOL on = [[parts objectAtIndex: 1] isEqualToString: @"on"];
        qactWindow = on;
        DarlingUITrace(@"QACT msglog %@", on ? @"on" : @"off");
        instrumentObjcMessageSends(on);
        return YES;
    }
    if ([name isEqualToString: @"qamenu"]) {
        NSString *prefix = [[parts objectAtIndex: 1] stringByReplacingOccurrencesOfString: @"_" withString: @" "];
        NSMenuItem *item = qactFindItem([NSApp mainMenu], prefix);
        if (item == nil) {
            DarlingUITrace(@"QACT menu item '%@' not found", prefix);
            return YES;
        }
        NSMenu *menu = [item menu];
        DarlingUITrace(@"QACT menu perform '%@' in '%@' enabled=%d action=%s keyWindow=%@", [item title], [menu title],
            [item isEnabled] ? 1 : 0, sel_getName([item action]), NSStringFromClass([[NSApp keyWindow] class]));
        @try {
            [menu performActionForItemAtIndex: [menu indexOfItem: item]];
            DarlingUITrace(@"QACT menu perform returned");
        } @catch (NSException *e) {
            NSMutableString *frames = [NSMutableString string];
            for (NSNumber *a in [e callStackReturnAddresses])
                [frames appendFormat: @" %@", DarlingUITraceCaller((void *) [a unsignedLongValue])];
            DarlingUITrace(@"QACT menu perform raised %@: %@ frames:%@", [e name], [e reason], frames);
        }
        return YES;
    }
    if ([name isEqualToString: @"qaupd"]) {
        qactUpdatedAnswer = [[parts objectAtIndex: 1] isEqualToString: @"yes"];
        DarlingUITrace(@"QACT isUpdated answer now %d", qactUpdatedAnswer ? 1 : 0);
        return YES;
    }
    if ([name isEqualToString: @"qawin"]) {
        NSArray *windows = [NSApp windows];
        DarlingUITrace(@"QACT WIN %@ count=%lu key=%@ main=%@", [parts count] > 1 ? [parts objectAtIndex: 1] : @"",
            (unsigned long) [windows count], uiCls([NSApp keyWindow]), uiCls([NSApp mainWindow]));
        for (NSWindow *w in windows)
            DarlingUITrace(@"QACT WIN %p %@ title='%@' frame=%@ visible=%d level=%ld alpha=%g key=%d main=%d canKey=%d "
                @"released=%d delegate=%@ controller=%@ content=%@", w, uiCls(w), uiClip([w title]), NSStringFromRect([w frame]),
                [w isVisible] ? 1 : 0, (long) [w level], [w alphaValue], [w isKeyWindow] ? 1 : 0, [w isMainWindow] ? 1 : 0,
                [w canBecomeKeyWindow] ? 1 : 0, [w isReleasedWhenClosed] ? 1 : 0, uiCls([w delegate]),
                uiCls([w windowController]), uiCls([w contentView]));
        return YES;
    }
    return NO;
}
