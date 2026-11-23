// CFLAGS: -framework Foundation -framework AppKit
//
// -[NSWindow selectNextKeyView:] and -selectPreviousKeyView: search for a
// candidate in a documented order and make the first one found the first
// responder: the current first responder's next (previous) valid key view; the
// initial first responder, if it accepts first responder status; otherwise the
// initial first responder's next (previous) valid key view. If there is none
// the first responder stays. So a window that is its own first responder (as
// after -makeFirstResponder:nil) starts from -initialFirstResponder, and a
// view at the end of a chain that is not a loop is followed by the initial
// first responder.
//
// The program passes unchanged on macOS.
// Prints PASS or FAIL lines, then ALL PASSED or FAILED n.
#import <AppKit/AppKit.h>
#include <stdarg.h>
#include <stdio.h>

static int failures;
static void expect(BOOL ok, const char *format, ...) __attribute__((format(printf, 2, 3)));
static void expect(BOOL ok, const char *format, ...)
{
    va_list ap;
    va_start(ap, format);
    printf("%s ", ok ? "PASS" : "FAIL");
    vprintf(format, ap);
    printf("\n");
    va_end(ap);
    if (!ok)
        failures++;
}

@interface KeyView : NSView {
  @public
    BOOL accepts;
}
@end
@implementation KeyView
- (BOOL) acceptsFirstResponder {
    return accepts;
}
@end

static KeyView *makeView(NSWindow *window, BOOL accepts)
{
    KeyView *view = [[[KeyView alloc] initWithFrame: NSMakeRect(0, 0, 10, 10)] autorelease];
    view->accepts = accepts;
    [[window contentView] addSubview: view];
    return view;
}

static NSWindow *makeWindow(void)
{
    NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 200, 200)
                                                   styleMask: NSWindowStyleMaskTitled
                                                     backing: NSBackingStoreBuffered
                                                       defer: YES];
    [window setAutorecalculatesKeyViewLoop: NO];
    return window;
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [NSApplication sharedApplication];

    // A loop a -> b -> c -> a, initial first responder b.
    NSWindow *window = makeWindow();
    KeyView *a = makeView(window, YES), *b = makeView(window, YES), *c = makeView(window, YES);
    [a setNextKeyView: b];
    [b setNextKeyView: c];
    [c setNextKeyView: a];
    [window setInitialFirstResponder: b];

    [window makeFirstResponder: nil];
    expect([window firstResponder] == window, "the window is its own first responder");
    [window selectNextKeyView: nil];
    expect([window firstResponder] == b, "next from the window: the initial first responder");

    [window makeFirstResponder: nil];
    [window selectPreviousKeyView: nil];
    expect([window firstResponder] == b, "previous from the window: the initial first responder");

    // The initial first responder is only the fallback: the view's own next one wins.
    [window setInitialFirstResponder: c];
    [window makeFirstResponder: a];
    [window selectNextKeyView: nil];
    expect([window firstResponder] == b, "next from a view: its next valid key view");
    [window selectPreviousKeyView: nil];
    expect([window firstResponder] == a, "previous from a view: its previous valid key view");

    // The chain a -> b -> c is not a loop: nothing follows c.
    [c setNextKeyView: nil];
    [window setInitialFirstResponder: a];
    [window makeFirstResponder: c];
    [window selectNextKeyView: nil];
    expect([window firstResponder] == a, "next after the end of a chain: the initial first responder");
    [window makeFirstResponder: a];
    [a setNextKeyView: nil];
    [window selectNextKeyView: nil];
    expect([window firstResponder] == a, "a view with no valid next key view that is the initial first responder keeps focus");

    // No initial first responder: nothing to start from.
    window = makeWindow();
    a = makeView(window, YES);
    b = makeView(window, YES);
    [a setNextKeyView: b];
    [b setNextKeyView: a];
    [window makeFirstResponder: nil];
    [window selectNextKeyView: nil];
    expect([window firstResponder] == window, "next from the window without an initial first responder: unchanged");
    [window selectPreviousKeyView: nil];
    expect([window firstResponder] == window, "previous from the window without an initial first responder: unchanged");
    [window makeFirstResponder: b];
    [b setNextKeyView: nil];
    [window selectNextKeyView: nil];
    expect([window firstResponder] == b, "no candidate at all: the first responder is kept");

    // An initial first responder that refuses first responder status is only
    // the place to start from: n -> a -> b -> n with initial first responder n.
    window = makeWindow();
    KeyView *n = makeView(window, NO);
    a = makeView(window, YES);
    b = makeView(window, YES);
    [n setNextKeyView: a];
    [a setNextKeyView: b];
    [b setNextKeyView: n];
    [window setInitialFirstResponder: n];
    [window makeFirstResponder: nil];
    [window selectNextKeyView: nil];
    expect([window firstResponder] == a, "next from the window: the next valid key view of a refusing initial first responder");
    [window makeFirstResponder: nil];
    [window selectPreviousKeyView: nil];
    expect([window firstResponder] == b, "previous from the window: the previous valid key view of a refusing initial first responder");

    if (failures == 0)
        puts("ALL PASSED");
    else
        printf("FAILED %d\n", failures);
    [pool drain];
    return failures != 0;
}
