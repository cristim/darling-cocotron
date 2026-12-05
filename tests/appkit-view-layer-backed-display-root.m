// Copyright (C) 2026 Lubos Dolezel
// Invalidating a subview does not turn into a display pass of the window's root view when the subview has a layer of
// its own: it draws only into that layer, which keeps its contents and is composited over what is behind it, so only
// the subview is displayed. A subview that draws into the window (no layer) is still displayed with the opaque
// ancestor behind it, and in a window that has none (a clear window, as a popup or a menu has) with the root, so what
// is behind it is drawn again (QUIRK: see -setNeedsDisplay: in NSView.m).
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdio.h>

static int g_failures;
#define CHECK(cond) do { \
        if (!(cond)) { printf("FAIL %d: %s\n", __LINE__, #cond); g_failures++; } \
    } while (0)

static NSView *g_counted;
static int g_rootPasses;
static IMP g_original;

static void countedDisplay(id self, SEL _cmd, NSRect rect)
{
    if (self == g_counted)
        g_rootPasses++;
    ((void (*)(id, SEL, NSRect)) g_original)(self, _cmd, rect);
}

@interface Probe : NSView {
@public
    int draws;
    int needed;
    int gapNeeded;
}
@end

@implementation Probe
- (void) drawRect: (NSRect) rect
{
    draws++;
    if ([self needsToDrawRect: rect])
        needed++;
    if (NSEqualRects(rect, NSMakeRect(0, 0, 22, 10)))
        gapNeeded = [self needsToDrawRect: NSMakeRect(10.5, 0, 1, 10)];
}
@end

static NSWindow *makeWindow(BOOL layered, BOOL clear, Probe **deep, NSView **root)
{
    NSWindow *window = [[[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 400, 300)
                                                    styleMask: NSWindowStyleMaskTitled
                                                      backing: NSBackingStoreBuffered
                                                        defer: NO] autorelease];
    if (clear) {
        [window setOpaque: NO];
        [window setBackgroundColor: [NSColor clearColor]];
    }
    NSView *content = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 400, 300)] autorelease];
    if (layered)
        [content setWantsLayer: YES];
    [window setContentView: content];
    NSView *middle = [[[NSView alloc] initWithFrame: NSMakeRect(10, 10, 300, 200)] autorelease];
    [content addSubview: middle];
    Probe *leaf = [[[Probe alloc] initWithFrame: NSMakeRect(20, 20, 100, 40)] autorelease];
    [middle addSubview: leaf];
    [window orderFront: nil];
    [window displayIfNeeded];
    *deep = leaf;
    *root = [content superview];
    return window;
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        Method method = class_getInstanceMethod([NSView class], @selector(displayRectIgnoringOpacity:));
        g_original = method_getImplementation(method);
        method_setImplementation(method, (IMP) countedDisplay);

        Probe *leaf;
        NSView *root;

        // A subview with a layer of its own: only it is displayed.
        NSWindow *layeredWindow = makeWindow(YES, NO, &leaf, &root);
        CHECK([leaf layer] != nil);
        g_counted = root;
        leaf->draws = 0;
        g_rootPasses = 0;
        for (int i = 0; i < 5; i++)
            [leaf setNeedsDisplay: YES];
        [leaf setNeedsDisplayInRect: NSMakeRect(0, 0, 10, 10)];
        CHECK([leaf needsDisplay]);
        CHECK(![root needsDisplay]);
        CHECK(![[leaf superview] needsDisplay]);
        [layeredWindow displayIfNeeded];
        CHECK(leaf->draws == 1);
        CHECK(g_rootPasses == 0);
        CHECK(![leaf needsDisplay]);

        // A view displayed in the pass of a dirty ancestor is asked to draw all of the rect it is cleared in, whether
        // it is clean or partly invalid itself.
        NSView *middle = [leaf superview];
        leaf->draws = 0;
        leaf->needed = 0;
        [middle setNeedsDisplay: YES];
        [layeredWindow displayIfNeeded];
        CHECK(leaf->draws == 1 && leaf->needed == 1);
        leaf->draws = 0;
        leaf->needed = 0;
        [leaf setNeedsDisplayInRect: NSMakeRect(0, 0, 10, 10)];
        [middle setNeedsDisplay: YES];
        [layeredWindow displayIfNeeded];
        CHECK(leaf->draws >= 1 && leaf->needed == leaf->draws);
        CHECK(g_rootPasses == 0);

        // Two invalid rects of its own, close enough to be displayed as their union: what is between them is kept.
        leaf->gapNeeded = -1;
        [leaf setNeedsDisplayInRect: NSMakeRect(0, 0, 10, 10)];
        [leaf setNeedsDisplayInRect: NSMakeRect(12, 0, 10, 10)];
        [layeredWindow displayIfNeeded];
        CHECK(leaf->gapNeeded == 0);

        // A subview without a layer: the opaque ancestor is invalidated and displayed with it, as before.
        NSWindow *plainWindow = makeWindow(NO, NO, &leaf, &root);
        CHECK([leaf layer] == nil);
        g_counted = root;
        leaf->draws = 0;
        g_rootPasses = 0;
        [leaf setNeedsDisplay: YES];
        CHECK([root needsDisplay]);
        [plainWindow displayIfNeeded];
        CHECK(leaf->draws >= 1);
        CHECK(g_rootPasses >= 1);
        CHECK(![leaf needsDisplay]);

        // A window without an opaque ancestor (a popup or a menu window): the root is displayed, so the view is drawn.
        NSWindow *clearWindow = makeWindow(NO, YES, &leaf, &root);
        CHECK(![root isOpaque]);
        g_counted = root;
        leaf->draws = 0;
        g_rootPasses = 0;
        [leaf setNeedsDisplay: YES];
        CHECK([root needsDisplay]);
        [clearWindow displayIfNeeded];
        CHECK(leaf->draws >= 1);
        CHECK(g_rootPasses >= 1);
    }
    if (g_failures == 0)
        printf("PASS\n");
    return g_failures != 0;
}
