// STAGE-ONLY TRACE (never upstream), lane qact. Part of DARLING_UI_TRACE=1 (see DarlingUITrace.inc).
//  QACT NIL lines: a nil returned by -[NSSearchFieldCell recentSearches], +[NSColor colorNamed:bundle:], +[NSImage imageNamed:] and
//  +[NSFont monospacedSystemFontOfSize:weight:] (with the requested name or size), each distinct case once;
//  QACT RECT lines: a NaN or infinite frame passed to initWithFrame:, setFrame:, setFrameSize: or setFrameOrigin: of NSView;
//  QACT VIEW lines: every NSView initWithFrame: while the "qamsglog on" window is open (class, frame, caller image offset).
// Commands (the uitrace.cmd timer): "qamsglog on|off TAG" switches the libobjc message log (instrumentObjcMessageSends, a
// documented runtime facility that writes receiver class, implementing class and selector of each message to /tmp/msgSends-<pid>
// of the guest); "qamenu Show_Quick_Actions TAG" performs the first main menu item whose title starts with the given text
// (underscores are spaces) the way a click on it does.
#include <math.h>
#include <pthread.h>
extern void instrumentObjcMessageSends(BOOL flag);
static BOOL qactWindow;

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
        [menu performActionForItemAtIndex: [menu indexOfItem: item]];
        DarlingUITrace(@"QACT menu perform returned");
        return YES;
    }
    return NO;
}
