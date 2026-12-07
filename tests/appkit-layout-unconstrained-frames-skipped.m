// Copyright (C) 2026 Lubos Dolezel
//
// A view that translates its autoresizing mask into constraints and that no constraint names is not modelled by the
// layout solver: an application that moves such views (a hand-laid-out editor, a toolbar) does not make the solver be
// built again, and a window whose new pane adds many constraints is solved once and then settles.
// The window has a split view with two panes. The editor pane is frame-based and holds 150 views that no constraint
// names. The inspector pane is added later and holds 60 rows laid out with constraints (required ones, and optional
// ones at three priorities). The checks:
//   - adding the inspector pane builds the solver at most twice (once for the pane, once for what it makes the
//     panes' frames), and its rows get the frames the constraints give;
//   - 30 further passes, in each of which the application moves every view of the editor pane, build it no more and
//     solve no priority again, and the rows stay where they are;
//   - a frame change of a view that a constraint names (the inspector pane) still lays out its rows again, with the
//     frames the constraints give for the new size;
//   - the views no constraint names keep the frames the application gave them, and an intrinsic size they invalidate
//     calls for no pass;
//   - a view that no constraint sizes keeps its width when its only mention is a subview's autoresizing constraint
//     (such a subview is not modelled, so it does not count as a constraint on its superview). Not observed on macOS
//     (tier 3), it follows from the kept size of a view with no subviews.
// The counters are a hook of this AppKit (DarlingLayoutSolveStatistics); a build without it fails the test.
// Build: clang -framework AppKit appkit-layout-unconstrained-frames-skipped.m (no ARC)
#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

enum { EditorViews = 150, InspectorRows = 60, RowHeight = 22, Gap = 4, Cycles = 30 };

typedef struct { uint64_t passes, rebuilds, tierSolves, unchanged; } SolveCounts;
typedef SolveCounts (*StatisticsFunction)(NSView *root, int kind);
static StatisticsFunction statistics;

static NSView *host, *editorPane, *inspectorPane;
static NSMutableArray *editorViews, *rows;

static SolveCounts counts(void) { return statistics(host, 0); }

static void settle(void) {
    [host setNeedsLayout: YES];
    [host layoutSubtreeIfNeeded];
}

static NSLayoutConstraint *prioritized(NSLayoutConstraint *constraint, NSLayoutPriority priority) {
    [constraint setPriority: priority];
    return constraint;
}

static NSView *constraintView(NSView *parent) {
    NSView *view = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 10, 10)] autorelease];
    [view setTranslatesAutoresizingMaskIntoConstraints: NO];
    [parent addSubview: view];
    return view;
}

// The inspector: rows that fill the pane's width, one under the other.
static void fillInspector(void) {
    NSMutableArray *all = [NSMutableArray array];
    NSView *previous = nil;
    for (int i = 0; i < InspectorRows; ++i) {
        NSView *row = constraintView(inspectorPane);
        [rows addObject: row];
        [all addObject: [[row leadingAnchor] constraintEqualToAnchor: [inspectorPane leadingAnchor] constant: 8]];
        [all addObject: [[row trailingAnchor] constraintEqualToAnchor: [inspectorPane trailingAnchor] constant: -8]];
        [all addObject: previous == nil ? [[row topAnchor] constraintEqualToAnchor: [inspectorPane topAnchor] constant: 8]
                                        : [[row topAnchor] constraintEqualToAnchor: [previous bottomAnchor] constant: Gap]];
        [all addObject: prioritized([[row heightAnchor] constraintEqualToConstant: RowHeight], 750)];
        [all addObject: prioritized([[row heightAnchor] constraintEqualToConstant: RowHeight + 6], 250)];
        [all addObject: prioritized([[row widthAnchor] constraintEqualToConstant: 400], 500)];
        previous = row;
    }
    [NSLayoutConstraint activateConstraints: all];
}

// Whether the rows have the frames the constraints give a pane of this width: full width less the margins, one
// RowHeight apart plus the gap.
static BOOL rowsFit(CGFloat paneWidth, CGFloat paneHeight) {
    for (int i = 0; i < InspectorRows; ++i) {
        NSRect frame = [[rows objectAtIndex: i] frame];
        CGFloat top = 8 + i * (RowHeight + Gap);
        NSRect expected = NSMakeRect(8, paneHeight - top - RowHeight, paneWidth - 16, RowHeight);
        if (fabs(frame.origin.x - expected.origin.x) > 1e-6 || fabs(frame.origin.y - expected.origin.y) > 1e-6 ||
            fabs(frame.size.width - expected.size.width) > 1e-6 || fabs(frame.size.height - expected.size.height) > 1e-6) {
            fprintf(stderr, "row %d is %g,%g,%g,%g, expected %g,%g,%g,%g\n", i, frame.origin.x, frame.origin.y, frame.size.width,
                    frame.size.height, expected.origin.x, expected.origin.y, expected.size.width, expected.size.height);
            return NO;
        }
    }
    return YES;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    statistics = (StatisticsFunction)dlsym(RTLD_DEFAULT, "DarlingLayoutSolveStatistics");
    if (statistics == NULL) {
        fprintf(stderr, "FAIL: this AppKit has no DarlingLayoutSolveStatistics\n");
        return 1;
    }

    // The window's content view is the layout root; the split view and its panes are frame-based.
    NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 1000, 600)
                                                   styleMask: NSWindowStyleMaskTitled
                                                     backing: NSBackingStoreBuffered
                                                       defer: YES];
    host = [window contentView];
    NSSplitView *split = [[[NSSplitView alloc] initWithFrame: [host bounds]] autorelease];
    [split setVertical: YES];
    [split setDividerStyle: NSSplitViewDividerStyleThin];
    [host addSubview: split];
    editorPane = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 700, 600)] autorelease];
    editorViews = [[NSMutableArray alloc] init];
    for (int i = 0; i < EditorViews; ++i) {
        NSView *view = [[[NSView alloc] initWithFrame: NSMakeRect((i % 10) * 60, (i / 10) * 30, 50, 24)] autorelease];
        [editorPane addSubview: view];
        [editorViews addObject: view];
    }
    [split addSubview: editorPane];
    [split setPosition: 700 ofDividerAtIndex: 0];
    settle();

    // Show the inspector: a pane whose rows are constrained to it.
    inspectorPane = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 300, 600)] autorelease];
    rows = [[NSMutableArray alloc] init];
    fillInspector();
    SolveCounts before = counts();
    [split addSubview: inspectorPane];
    [split adjustSubviews];
    settle();
    SolveCounts after = counts();
    NSRect pane = [inspectorPane frame];
    CHECK(pane.size.width > 100);
    CHECK(rowsFit(pane.size.width, pane.size.height));
    CHECK(after.rebuilds - before.rebuilds <= 2);

    // The application moves every view of the editor pane in each of the next passes, as a hand-laid-out editor does.
    NSMutableArray *expected = [NSMutableArray array];
    before = counts();
    for (int cycle = 1; cycle <= Cycles; ++cycle) {
        [expected removeAllObjects];
        for (int i = 0; i < EditorViews; ++i) {
            NSRect frame = NSMakeRect((i % 10) * 60 + cycle, (i / 10) * 30 + cycle, 50 + cycle % 3, 24);
            [[editorViews objectAtIndex: i] setFrame: frame];
            [expected addObject: [NSValue valueWithRect: frame]];
        }
        settle();
    }
    after = counts();
    CHECK(after.passes - before.passes == Cycles);
    CHECK(after.rebuilds - before.rebuilds == 0);
    CHECK(after.tierSolves - before.tierSolves == 0);
    CHECK(rowsFit(pane.size.width, pane.size.height));
    for (int i = 0; i < EditorViews; ++i)
        CHECK(NSEqualRects([[editorViews objectAtIndex: i] frame], [[expected objectAtIndex: i] rectValue]));

    // An intrinsic size that a view no constraint names invalidates is no input of a pass either.
    before = counts();
    for (int i = 0; i < 10; ++i) {
        [[editorViews objectAtIndex: i] invalidateIntrinsicContentSize];
        [host layoutSubtreeIfNeeded];
    }
    after = counts();
    CHECK(after.passes - before.passes == 0);

    // A view that a constraint names is an input: the rows follow the new size of the pane.
    before = counts();
    [split setPosition: 600 ofDividerAtIndex: 0];
    settle();
    after = counts();
    NSRect wider = [inspectorPane frame];
    CHECK(wider.size.width > pane.size.width);
    CHECK(rowsFit(wider.size.width, wider.size.height));
    CHECK(after.rebuilds - before.rebuilds <= 1);

    // A view that no constraint sizes keeps its width when the only other mention of it is the autoresizing constraint of
    // a subview that no constraint names.
    NSView *sizeless = constraintView(host);
    [sizeless setFrame: NSMakeRect(0, 0, 120, 80)];
    NSView *child = [[[NSView alloc] initWithFrame: NSMakeRect(10, 10, 100, 60)] autorelease];
    [child setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    [sizeless addSubview: child];
    [NSLayoutConstraint activateConstraints: [NSArray arrayWithObjects:
        [[sizeless leadingAnchor] constraintEqualToAnchor: [host leadingAnchor] constant: 10],
        [[sizeless bottomAnchor] constraintEqualToAnchor: [host bottomAnchor] constant: -10], nil]];
    settle();
    CHECK(fabs([sizeless frame].size.width - 120) < 1e-6);
    CHECK(fabs([sizeless frame].origin.x - 10) < 1e-6);

    [window release];
    [pool drain];
    if (failures) {
        fprintf(stderr, "%d failures\n", failures);
        return 1;
    }
    printf("ok\n");
    return 0;
}
