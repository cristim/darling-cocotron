// CFLAGS: -framework Foundation -framework AppKit -framework QuartzCore
// The sublayers of a layer-backed superview follow its subviews: the view that is last in -subviews has the last
// sublayer. That also holds for a view that gets its layer after the views that follow it did: through -setWantsLayer:
// (a layer is made for it) and through -setLayer: (the application supplies one). Reverse order of the layers' creation
// is the case: a view added first gets its layer last.
// Prints PASS or FAIL lines, then ALL PASSED or FAILED n. Needs no pixel reading; a display or window server is needed
// for the window.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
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

static NSInteger indexOfLayer(NSView *superview, NSView *view)
{
    return (NSInteger) [[[superview layer] sublayers] indexOfObjectIdenticalTo: [view layer]];
}

static BOOL inOrder(NSView *superview, NSView *a, NSView *b, NSView *c)
{
    NSInteger ia = indexOfLayer(superview, a), ib = indexOfLayer(superview, b), ic = indexOfLayer(superview, c);
    return ia >= 0 && ib >= 0 && ic >= 0 && ia < ib && ib < ic;
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 100, 100)
                                                       styleMask: NSWindowStyleMaskBorderless
                                                         backing: NSBackingStoreBuffered
                                                           defer: NO];

        NSView *parent = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)];
        [[window contentView] addSubview: parent];
        [parent setWantsLayer: YES];
        NSView *a = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)];
        NSView *b = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)];
        NSView *c = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)];
        [parent addSubview: a];
        [parent addSubview: b];
        [parent addSubview: c];
        [c setWantsLayer: YES];
        [b setWantsLayer: YES];
        [a setWantsLayer: YES];
        expect(inOrder(parent, a, b, c), "layers made for the subviews in reverse order are in the order of the subviews");

        NSView *parent2 = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)];
        [[window contentView] addSubview: parent2];
        [parent2 setWantsLayer: YES];
        NSView *d = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)];
        NSView *e = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)];
        NSView *f = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)];
        [parent2 addSubview: d];
        [parent2 addSubview: e];
        [parent2 addSubview: f];
        [f setLayer: [CALayer layer]];
        [e setLayer: [CALayer layer]];
        [d setLayer: [CALayer layer]];
        expect(inOrder(parent2, d, e, f), "layers the application supplies in reverse order are in the order of the subviews");

        NSView *parent3 = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)];
        [[window contentView] addSubview: parent3];
        [parent3 setWantsLayer: YES];
        NSView *g = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)];
        NSView *h = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)];
        NSView *i = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)];
        [parent3 addSubview: g];
        [parent3 addSubview: h];
        [parent3 addSubview: i];
        [g setWantsLayer: YES];
        [h setWantsLayer: YES];
        [i setWantsLayer: YES];
        expect(inOrder(parent3, g, h, i), "layers made in the order of the subviews stay in that order");
    }
    if (failures == 0) {
        printf("ALL PASSED\n");
        return 0;
    }
    printf("FAILED %d\n", failures);
    return 1;
}
