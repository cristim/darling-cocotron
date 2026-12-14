// Copyright (C) 2026 Lubos Dolezel
//
// A frame that a host gives a view no constraint sizes (translatesAutoresizingMaskIntoConstraints = NO, a pane pinned to its
// edges, content held up by a >= 200 x 200 minimum) in -viewWillDraw is not solved back to the minimum by the layout passes
// that follow, while the host is not laid out again. This is the shape of Xcode's editor area: a structured layout view
// frames an NSSplitView subclass that no constraint names (its height decided by nothing but the pane's content minimum) in
// -viewWillDraw, and the split view ended 200 points tall in a 900 point host.
// Measured on macOS 26.1 and 26.7.3 for the other ways a host frames such a view (appkit-layout-superview-layout-after-solve,
// appkit-split-view-no-translate-keeps-size): set from outside layout, or in -setFrameSize:, the next pass solves it back to
// 200 x 200; a host that frames it in -layout keeps it. The -viewWillDraw case is INFERRED, not measured: the frame stands
// until the host is laid out again (its size changes), which solves the view back, after which -viewWillDraw frames it again.
// Build: clang -framework AppKit appkit-layout-view-will-draw-frame.m (no ARC)
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
#define CHECK_SIZE(step, actual, w, h) do { NSSize a_ = (actual); if (a_.width != (w) || a_.height != (h)) { \
    fprintf(stderr, "FAIL line %d: step %s: %g x %g expected %g x %g\n", __LINE__, step, a_.width, a_.height, (double)(w), (double)(h)); \
    failures++; } } while (0)

@interface DrawHost : NSView {
@public
    NSView *split;
    BOOL frames;
    int willDraws;
}
@end
@implementation DrawHost
- (void) viewWillDraw {
    willDraws++;
    if (frames && split != nil)
        [split setFrame: NSMakeRect(0, 0, NSWidth([self bounds]), NSHeight([self bounds]) - 224)];
    [super viewWillDraw];
}
@end

static void drawNow(DrawHost *host) {
    host->frames = YES;
    [host setNeedsDisplay: YES];
    [host displayIfNeeded];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 1300, 1200) styleMask: NSWindowStyleMaskTitled
                                                          backing: NSBackingStoreBuffered defer: NO];
        [window setReleasedWhenClosed: NO];
        DrawHost *host = [[[DrawHost alloc] initWithFrame: NSMakeRect(0, 0, 1188, 1124)] autorelease];
        [host setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        [[window contentView] addSubview: host];

        NSSplitView *split = [[[NSSplitView alloc] initWithFrame: NSMakeRect(0, 0, 1188, 1124)] autorelease];
        [split setVertical: YES];
        [split setTranslatesAutoresizingMaskIntoConstraints: NO];
        NSView *pane = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 1188, 1124)] autorelease];
        [pane setTranslatesAutoresizingMaskIntoConstraints: NO];
        NSView *content = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)] autorelease];
        [content setTranslatesAutoresizingMaskIntoConstraints: NO];
        [pane addSubview: content];
        [NSLayoutConstraint activateConstraints: @[
            [[content leadingAnchor] constraintEqualToAnchor: [pane leadingAnchor]],
            [[content trailingAnchor] constraintEqualToAnchor: [pane trailingAnchor]],
            [[content topAnchor] constraintEqualToAnchor: [pane topAnchor]],
            [[content bottomAnchor] constraintEqualToAnchor: [pane bottomAnchor]],
            [[content widthAnchor] constraintGreaterThanOrEqualToConstant: 200],
            [[content heightAnchor] constraintGreaterThanOrEqualToConstant: 200]]];
        [split addArrangedSubview: pane];
        host->split = split;
        [host addSubview: split];

        [window layoutIfNeeded];
        CHECK_SIZE("first pass", [split frame].size, 200, 200);

        // The host frames the split view in -viewWillDraw, after the pass of the display cycle.
        drawNow(host);
        if (host->willDraws == 0)
            fprintf(stderr, "FAIL: the host was not sent -viewWillDraw\n"), failures++;
        CHECK_SIZE("framed", [split frame].size, 1188, 900);

        for (int i = 0; i < 3; i++)
            [window layoutIfNeeded];
        CHECK_SIZE("after idle passes", [split frame].size, 1188, 900);

        // Something else changes (the pane's content gets a bigger minimum): the pass runs and the split view keeps its frame.
        [[content heightAnchor] constraintGreaterThanOrEqualToConstant: 300].active = YES;
        [window layoutIfNeeded];
        CHECK_SIZE("after another constraint", [split frame].size, 1188, 900);

        // The host is laid out again (it resizes): the split view is solved back, and -viewWillDraw frames it again.
        host->frames = NO;
        [host setFrame: NSMakeRect(0, 0, 1288, 1224)];
        [window layoutIfNeeded];
        CHECK_SIZE("host resized", [split frame].size, 200, 300);
        drawNow(host);
        [window layoutIfNeeded];
        CHECK_SIZE("framed after resize", [split frame].size, 1288, 1000);
        [window close];
    }
    printf(failures ? "FAILED %d\n" : "ALL PASSED\n", failures);
    return failures != 0;
}
