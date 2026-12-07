// Copyright (C) 2026 Lubos Dolezel
//
// A frame that an application sets again at every layout pass, with a difference in its last digits, does not make
// the layout solver be built again and is not overwritten with the solver's own result. A view that no constraint
// sizes or places on the vertical axis keeps its frame in a pass (its origin, width and height are the view's own); an
// application that computes such a frame from floating-point results hands the next pass a frame that differs from the
// last by a few ulps.
//   - 30 passes, in each of which the frame of that view moves by under a nanopoint: no rebuild, no priority solved
//     again, and the frame is the application's;
//   - a frame that moves by a point is an input: the solver is built again and the view is where the application put it.
// The counters are a hook of this AppKit (DarlingLayoutSolveStatistics); a build without it fails the test.
// Build: clang -framework AppKit appkit-layout-frame-jitter-settles.m (no ARC)
#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

typedef struct { uint64_t passes, rebuilds, tierSolves, unchanged; } SolveCounts;
typedef SolveCounts (*StatisticsFunction)(NSView *root, int kind);

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    StatisticsFunction statistics = (StatisticsFunction)dlsym(RTLD_DEFAULT, "DarlingLayoutSolveStatistics");
    if (statistics == NULL) {
        fprintf(stderr, "FAIL: this AppKit has no DarlingLayoutSolveStatistics\n");
        return 1;
    }

    NSView *host = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 600, 400)] autorelease];
    // A view whose horizontal position a constraint gives and nothing else: the rest of its frame is the view's own.
    NSView *hosted = [[[NSView alloc] initWithFrame: NSMakeRect(40, 25.5, 210.25, 60.75)] autorelease];
    [hosted setTranslatesAutoresizingMaskIntoConstraints: NO];
    [host addSubview: hosted];
    // Views the solver sizes around it, so that the pass has something to solve.
    NSView *previous = nil;
    NSMutableArray *constraints = [NSMutableArray array];
    [constraints addObject: [[hosted leadingAnchor] constraintEqualToAnchor: [host leadingAnchor] constant: 40]];
    for (int i = 0; i < 20; ++i) {
        NSView *row = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 10, 10)] autorelease];
        [row setTranslatesAutoresizingMaskIntoConstraints: NO];
        [host addSubview: row];
        [constraints addObject: [[row leadingAnchor] constraintEqualToAnchor: [host leadingAnchor] constant: 300]];
        [constraints addObject: [[row trailingAnchor] constraintEqualToAnchor: [host trailingAnchor] constant: -10]];
        [constraints addObject: previous == nil ? [[row topAnchor] constraintEqualToAnchor: [host topAnchor] constant: 10]
                                                : [[row topAnchor] constraintEqualToAnchor: [previous bottomAnchor] constant: 4]];
        NSLayoutConstraint *height = [[row heightAnchor] constraintEqualToConstant: 16];
        [height setPriority: 750];
        [constraints addObject: height];
        previous = row;
    }
    [NSLayoutConstraint activateConstraints: constraints];
    [host setNeedsLayout: YES];
    [host layoutSubtreeIfNeeded];
    NSRect start = [hosted frame];
    CHECK(fabs(start.origin.x - 40) < 1e-9);
    CHECK(fabs(start.origin.y - 25.5) < 1e-9);
    CHECK(fabs(start.size.width - 210.25) < 1e-9);

    SolveCounts before = statistics(host, 0);
    for (int pass = 0; pass < 30; ++pass) {
        double jitter = (pass % 2 ? 1 : -1) * 4e-10 * (pass + 1);
        NSRect frame = NSMakeRect(40, 25.5 + jitter, 210.25 - jitter, 60.75 + jitter);
        [hosted setFrame: frame];
        [host setNeedsLayout: YES];
        [host layoutSubtreeIfNeeded];
        CHECK(NSEqualRects([hosted frame], frame));
    }
    SolveCounts after = statistics(host, 0);
    CHECK(after.passes - before.passes == 30);
    CHECK(after.rebuilds - before.rebuilds == 0);
    CHECK(after.tierSolves - before.tierSolves == 0);

    before = statistics(host, 0);
    [hosted setFrame: NSMakeRect(40, 26.5, 210.25, 60.75)];
    [host setNeedsLayout: YES];
    [host layoutSubtreeIfNeeded];
    after = statistics(host, 0);
    CHECK(after.rebuilds - before.rebuilds == 1);
    CHECK(fabs([hosted frame].origin.y - 26.5) < 1e-9);

    [pool drain];
    if (failures) {
        fprintf(stderr, "%d failures\n", failures);
        return 1;
    }
    printf("ok\n");
    return 0;
}
