// STAGE-ONLY TRACE (never upstream), lane runbtn. DARLING_UI_TRACE=1 logs "UITRACE" lines to stderr.
// Around a click on a toolbar button it records: the view that receives -mouseDown: and its class chain, the NSControl/NSButton
// action, target and enabled state, -[NSApplication sendAction:to:from:] (target resolution, responder chain with
// respondsToSelector, result, exceptions), toolbar item validation answers, and the names of notifications containing
// Build, Run, Scheme or Destination. With DARLING_UI_TRACE_DIR a one second timer on the main run loop reads
// <dir>/uitrace.cmd: "arm TAG" starts the click-time logging, "toolbar TAG" dumps every window's toolbar items and the view
// tree of its top 130 points with frames (window-relative, top-left origin, the coordinates the harness clicks at).
// Only our own AppKit state and the class and selector names of the running application are read (black-box guest observation).
#import <AppKit/NSToolbar.h>
#import <AppKit/NSToolbarItem.h>
#import <AppKit/NSControl.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSApplication.h>
#import <Foundation/NSNotification.h>
#include <dlfcn.h>
#include <sys/time.h>
#include <time.h>

static BOOL uiArmed;
static int uiTraceKeyDepth;

BOOL DarlingUITraceOn(void) {
    static int on = -1;
    if (on < 0)
        on = getenv("DARLING_UI_TRACE") != NULL;
    return on;
}

BOOL DarlingUITraceActive(void) {
    return DarlingUITraceOn() && (uiArmed || uiTraceKeyDepth > 0);
}

void DarlingUITrace(NSString *format, ...) {
    va_list ap;
    va_start(ap, format);
    NSString *s = [[NSString alloc] initWithFormat: format arguments: ap];
    va_end(ap);
    struct timeval tv;
    gettimeofday(&tv, NULL);
    struct tm tmv;
    localtime_r(&tv.tv_sec, &tmv);
    fprintf(stderr, "UITRACE %02d:%02d:%02d.%03d %s\n", tmv.tm_hour, tmv.tm_min, tmv.tm_sec, (int) (tv.tv_usec / 1000), [s UTF8String]);
    fflush(stderr);
    [s release];
}

static NSString *uiCls(id o) {
    return o == nil ? @"nil" : NSStringFromClass([o class]);
}

NSString *DarlingUITraceClassChain(id o) {
    if (o == nil)
        return @"nil";
    NSMutableArray *names = [NSMutableArray array];
    for (Class c = [o class]; c != Nil && [names count] < 16; c = class_getSuperclass(c))
        [names addObject: NSStringFromClass(c)];
    return [names componentsJoinedByString: @">"];
}

static NSString *uiActionName(SEL a) {
    return a == NULL ? @"NULL" : NSStringFromSelector(a);
}

// Window-relative, top-left origin rect of a view (what the harness clicks at).
static NSString *uiTopLeftRect(NSView *v) {
    NSWindow *w = [v window];
    NSView *frameView = [[w contentView] superview];
    NSRect r = [v convertRect: [v bounds] toView: nil];
    CGFloat H = NSHeight(frameView != nil ? [frameView bounds] : [w frame]);
    return [NSString stringWithFormat: @"x=%.0f y=%.0f w=%.0f h=%.0f center=%.0f,%.0f", NSMinX(r), H - NSMaxY(r), NSWidth(r), NSHeight(r),
        NSMidX(r), H - NSMidY(r)];
}

NSString *DarlingUITraceViewChain(NSView *v) {
    NSMutableString *s = [NSMutableString string];
    int n = 0;
    for (NSView *a = v; a != nil && n < 14; a = [a superview], n++)
        [s appendFormat: @"%@%@[%@]", n ? @" <- " : @"", uiCls(a), NSStringFromRect([a frame])];
    return s;
}

static NSString *uiBindings(NSControl *c) {
    NSMutableString *s = [NSMutableString string];
    for (NSString *key in @[@"enabled", @"enabled2", @"hidden", @"value", @"title", @"target", @"argument"]) {
        NSDictionary *info = [c infoForBinding: key];
        if ([info count]) {
            id observed = [info objectForKey: NSObservedObjectKey];
            NSString *path = [info objectForKey: NSObservedKeyPathKey];
            NSString *value = @"?";
            @try {
                id v = [observed valueForKeyPath: path];
                NSString *d = v == nil ? @"nil" : [v description];
                value = [NSString stringWithFormat: @"%@:%@", uiCls(v), [d length] > 60 ? [[d substringToIndex: 60] stringByAppendingString: @"..."] : d];
            } @catch (NSException *e) {
                value = [NSString stringWithFormat: @"raised %@", [e name]];
            }
            [s appendFormat: @" binding[%@]=%@.%@ (value %@)", key, uiCls(observed), path, value];
        }
    }
    return s;
}

static NSString *uiControlInfo(id v) {
    if (![v isKindOfClass: [NSControl class]])
        return @"(not an NSControl)";
    NSControl *c = v;
    return [NSString stringWithFormat: @"enabled=%d action=%@ target=%@ cell=%@ hidden=%d%@", [c isEnabled] ? 1 : 0, uiActionName([c action]),
        uiCls([c target]), uiCls([c cell]), [c isHidden] ? 1 : 0, uiBindings(c)];
}

// Image basename and offset of a return address (no symbol names; offsets in other images only tell call sites apart).
static NSString *uiCaller(void *address) {
    Dl_info info;
    if (address == NULL || !dladdr(address, &info) || info.dli_fname == NULL)
        return @"?";
    const char *base = strrchr(info.dli_fname, '/');
    return [NSString stringWithFormat: @"%s+0x%lx", base ? base + 1 : info.dli_fname, (unsigned long) ((char *) address - (char *) info.dli_fbase)];
}

// Enabled state changes of cells whose class or control view class names mention Run, Delayed or Toolbar.
void DarlingUITraceCellEnabled(NSCell *cell, BOOL flag, void *caller) {
    if (!DarlingUITraceOn())
        return;
    static int budget = 80;
    NSString *cellName = NSStringFromClass([cell class]);
    NSString *viewName = NSStringFromClass([[cell controlView] class]);
    NSString *both = [cellName stringByAppendingString: viewName];
    if (budget <= 0 || ([both rangeOfString: @"Run"].location == NSNotFound && [both rangeOfString: @"Delayed"].location == NSNotFound &&
        [both rangeOfString: @"Toolbar"].location == NSNotFound))
        return;
    budget--;
    DarlingUITrace(@"CELL setEnabled:%d cell=%@ controlView=%@ caller=%@ thread=%s", flag ? 1 : 0, cellName, viewName, uiCaller(caller),
        [NSThread isMainThread] ? "main" : "other");
}

void DarlingUITraceMouseDown(NSView *hit, NSEvent *event) {
    if (!DarlingUITraceActive())
        return;
    NSWindow *w = [event window];
    NSPoint p = [event locationInWindow];
    DarlingUITrace(@"MOUSEDOWN window=%@ locationInWindow=%@ clickCount=%ld hitView=%@ hitChain=%@ | %@ | ancestors %@", uiCls(w),
        NSStringFromPoint(p), (long) [event clickCount], uiCls(hit), DarlingUITraceClassChain(hit), uiControlInfo(hit),
        DarlingUITraceViewChain(hit));
}

NSString *DarlingUITraceChain(SEL action) {
    NSMutableString *s = [NSMutableString string];
    NSWindow *kw = [NSApp keyWindow], *mw = [NSApp mainWindow];
    [s appendFormat: @"keyWindow=%@ mainWindow=%@ chain:", uiCls(kw), uiCls(mw)];
    NSWindow *w = kw != nil ? kw : mw;
    int n = 0;
    for (NSResponder *r = [w firstResponder]; r != nil && n < 40; r = [r nextResponder], n++)
        [s appendFormat: @" %@%@", uiCls(r), (action && [r respondsToSelector: action]) ? @"(+)" : @""];
    id wc = [w windowController];
    id doc = [wc document];
    id del = [NSApp delegate];
    [s appendFormat: @" | windowController=%@%@ document=%@%@ app=%@%@ appDelegate=%@%@", uiCls(wc),
        (action && [wc respondsToSelector: action]) ? @"(+)" : @"", uiCls(doc),
        (action && [doc respondsToSelector: action]) ? @"(+)" : @"", uiCls(NSApp),
        (action && [NSApp respondsToSelector: action]) ? @"(+)" : @"", uiCls(del),
        (action && [del respondsToSelector: action]) ? @"(+)" : @""];
    return s;
}

// ---- toolbar and view tree dump ----

static void uiDumpTree(NSString *tag, NSView *v, int depth, CGFloat topLimit) {
    NSRect r = [v convertRect: [v bounds] toView: nil];
    NSView *frameView = [[[v window] contentView] superview];
    CGFloat H = NSHeight(frameView != nil ? [frameView bounds] : [[v window] frame]);
    CGFloat top = H - NSMaxY(r);
    if (top < topLimit) {
        DarlingUITrace(@"[%@] VIEW %*s%@ chain=%@ %@ hidden=%d %@", tag, depth * 2, "", uiCls(v), DarlingUITraceClassChain(v),
            uiTopLeftRect(v), [v isHidden] ? 1 : 0, uiControlInfo(v));
    }
    if (depth >= 12)
        return;
    for (NSView *sub in [v subviews])
        uiDumpTree(tag, sub, depth + 1, topLimit);
}

static NSString *uiValidation(NSToolbarItem *item) {
    SEL action = [item action];
    if (action == NULL)
        return @"action=NULL (a view item without action is always enabled)";
    id explicit = [item target];
    id target = [NSApp targetForAction: action to: explicit from: nil];
    NSMutableString *s = [NSMutableString stringWithFormat: @"explicitTarget=%@ resolvedTarget=%@ resolvedResponds=%d", uiCls(explicit),
        uiCls(target), [target respondsToSelector: action] ? 1 : 0];
    if (target == nil)
        return s;
    BOOL vt = [target respondsToSelector: @selector(validateToolbarItem:)];
    BOOL vu = [target respondsToSelector: @selector(validateUserInterfaceItem:)];
    [s appendFormat: @" validateToolbarItem=%d validateUserInterfaceItem=%d", vt ? 1 : 0, vu ? 1 : 0];
    @try {
        if (vt)
            [s appendFormat: @" -> validateToolbarItem answers %d", [target validateToolbarItem: item] ? 1 : 0];
        else if (vu)
            [s appendFormat: @" -> validateUserInterfaceItem answers %d", [target validateUserInterfaceItem: (id) item] ? 1 : 0];
    } @catch (NSException *e) {
        [s appendFormat: @" -> validate raised %@: %@", [e name], [e reason]];
    }
    return s;
}

static void uiDumpToolbars(NSString *tag) {
    for (NSWindow *w in [NSApp windows]) {
        NSToolbar *tb = [w toolbar];
        DarlingUITrace(@"[%@] WINDOW %@ chain=%@ title='%@' visible=%d key=%d main=%d frame=%@ toolbar=%@ windowController=%@ delegate=%@", tag, uiCls(w),
            DarlingUITraceClassChain(w), [w title], [w isVisible] ? 1 : 0, [w isKeyWindow] ? 1 : 0, [w isMainWindow] ? 1 : 0,
            NSStringFromRect([w frame]), uiCls(tb), uiCls([w windowController]), uiCls([w delegate]));
        if (tb != nil) {
            DarlingUITrace(@"[%@] TOOLBAR identifier=%@ visible=%d displayMode=%ld delegate=%@ items=%lu visibleItems=%lu", tag, [tb identifier],
                [tb isVisible] ? 1 : 0, (long) [tb displayMode], uiCls([tb delegate]), (unsigned long) [[tb items] count],
                (unsigned long) [[tb visibleItems] count]);
            for (NSToolbarItem *item in [tb items]) {
                NSView *iv = [item view];
                DarlingUITrace(@"[%@] ITEM id=%@ class=%@ label='%@' enabled=%d visibleItem=%d action=%@ view=%@ viewChain=%@ %@ %@ | %@", tag,
                    [item itemIdentifier], uiCls(item), [item label], [item isEnabled] ? 1 : 0,
                    [[tb visibleItems] containsObject: item] ? 1 : 0, uiActionName([item action]), uiCls(iv),
                    DarlingUITraceClassChain(iv), iv != nil ? uiTopLeftRect(iv) : @"", uiControlInfo(iv), uiValidation(item));
            }
        }
        if ([w isVisible])
            uiDumpTree(tag, [[w contentView] superview], 0, 130);
    }
}

// ---- toolbar item validation answers, logged when they change ----

void DarlingUITraceToolbarValidation(NSToolbarItem *item, id target, BOOL enabled) {
    if (!DarlingUITraceOn())
        return;
    static NSMutableDictionary *last;
    static int budget = 200;
    if (last == nil)
        last = [NSMutableDictionary new];
    NSString *key = [NSString stringWithFormat: @"%p", item];
    NSString *state = [NSString stringWithFormat: @"%d|%@|%@", enabled ? 1 : 0, uiCls(target), uiActionName([item action])];
    if ([[last objectForKey: key] isEqualToString: state] || budget <= 0)
        return;
    budget--;
    [last setObject: state forKey: key];
    DarlingUITrace(@"VALIDATE toolbar item id=%@ class=%@ action=%@ explicitTarget=%@ resolvedTarget=%@ -> enabled=%d", [item itemIdentifier],
        uiCls(item), uiActionName([item action]), uiCls([item target]), uiCls(target), enabled ? 1 : 0);
}

static NSString *uiLastCmd;

static void uiPoll(void) {
    const char *dir = getenv("DARLING_UI_TRACE_DIR");
    if (dir == NULL)
        return;
    NSString *path = [NSString stringWithFormat: @"%s/uitrace.cmd", dir];
    NSString *cmd = [[NSString stringWithContentsOfFile: path encoding: NSUTF8StringEncoding error: NULL]
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([cmd length] == 0 || [cmd isEqualToString: uiLastCmd])
        return;
    uiLastCmd = [cmd copy];
    NSArray *parts = [cmd componentsSeparatedByString: @" "];
    NSString *verb = [parts objectAtIndex: 0];
    NSString *tag = [parts count] > 1 ? [parts objectAtIndex: 1] : @"x";
    @try {
        if ([verb isEqualToString: @"arm"]) {
            uiArmed = YES;
            DarlingUITrace(@"[%@] armed; windows=%lu key=%@ main=%@", tag, (unsigned long) [[NSApp windows] count], uiCls([NSApp keyWindow]),
                uiCls([NSApp mainWindow]));
        } else if ([verb isEqualToString: @"toolbar"]) {
            uiDumpToolbars(tag);
        }
    } @catch (NSException *e) {
        DarlingUITrace(@"[%@] %@ raised %@: %@", tag, verb, [e name], [e reason]);
    }
}

static BOOL uiNotificationInteresting(NSString *name) {
    if ([name rangeOfString: @"Run"].location != NSNotFound)
        return YES;
    for (NSString *k in @[@"build", @"scheme", @"destination"])
        if ([name rangeOfString: k options: NSCaseInsensitiveSearch].location != NSNotFound)
            return YES;
    return NO;
}

void DarlingUITraceStart(void) {
    if (!DarlingUITraceOn())
        return;
    DarlingUITrace(@"trace on, dir=%s", getenv("DARLING_UI_TRACE_DIR") ?: "(none)");
    NSTimer *timer = [NSTimer timerWithTimeInterval: 1.0 repeats: YES block: ^(NSTimer *t) { uiPoll(); }];
    [[NSRunLoop mainRunLoop] addTimer: timer forMode: NSRunLoopCommonModes];
    __block int budget = 1200;
    [[NSNotificationCenter defaultCenter] addObserverForName: nil object: nil queue: nil usingBlock: ^(NSNotification *n) {
        if (!uiArmed || budget <= 0 || !uiNotificationInteresting([n name]))
            return;
        budget--;
        DarlingUITrace(@"NOTIFICATION %@ object=%@ thread=%s", [n name], uiCls([n object]), [NSThread isMainThread] ? "main" : "other");
    }];
}
