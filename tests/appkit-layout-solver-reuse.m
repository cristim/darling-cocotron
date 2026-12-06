// Copyright (C) 2026 Lubos Dolezel
//
// A layout pass over constraints that did not change does not solve them again, and a pass that changed a few
// solves only what depends on them. The view tree has 401 views whose required constraints give every view one
// frame, and optional constraints that cannot all be met at several priorities: a row height (900) and a width
// (500) that contradict required constraints, a cell height (600), a cell width that the priority above it already
// fixes (250). Layout meets a priority only after the ones above it, so a priority that is unmet is not an
// obstacle to keeping the solver from one pass to the next.
//   - 50 passes that change nothing: the frames stay as they were and the solver is not rebuilt;
//   - 50 passes that move one optional constraint's constant between two values: each frame equals what a view tree
//     built with that value and laid out once gets, and the solver is rebuilt at most once;
//   - the root's size changing (a required input) gives the frames of a view tree of that size laid out once.
// The counters are a hook of this AppKit (DarlingLayoutSolveStatistics); a build without it fails the test.
// Build: clang -framework AppKit appkit-layout-solver-reuse.m (no ARC)
#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

enum { Rows = 20, Cells = 19, RowHeight = 40, CellWidth = 40, Gap = 2, HostHeight = 900 };
enum { MovingRow = 5 };

typedef struct { uint64_t passes, rebuilds, tierSolves, unchanged; } SolveCounts;
typedef SolveCounts (*StatisticsFunction)(NSView *root, int kind);
static StatisticsFunction statistics;

static SolveCounts counts(NSView *host) { return statistics(host, 0); }

@interface Tree : NSObject {
@public
    NSView *host;
    NSLayoutConstraint *moving; // the width of one cell, at 750
    NSMutableArray *views;      // every view below the host, in creation order
}
@end
@implementation Tree
- (void) dealloc { [host release]; [views release]; [super dealloc]; }
@end

static NSView *makeView(NSView *parent, Tree *tree) {
    NSView *view = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 10, 10)] autorelease];
    [view setTranslatesAutoresizingMaskIntoConstraints: NO];
    [parent addSubview: view];
    [tree->views addObject: view];
    return view;
}

static NSLayoutConstraint *prioritized(NSLayoutConstraint *constraint, NSLayoutPriority priority) {
    [constraint setPriority: priority];
    return constraint;
}

// The tree for a host `width` points wide; `movingConstant` is the width the cell of the MovingRow's first cell asks
// for at priority 750 (the others ask for CellWidth).
static Tree *makeTree(CGFloat width, CGFloat movingConstant) {
    Tree *tree = [[[Tree alloc] init] autorelease];
    tree->host = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, width, HostHeight)];
    tree->views = [[NSMutableArray alloc] init];
    NSMutableArray *all = [NSMutableArray array];
    NSView *previousRow = nil;
    for (int r = 0; r < Rows; ++r) {
        NSView *row = makeView(tree->host, tree);
        [all addObject: [[row leadingAnchor] constraintEqualToAnchor: [tree->host leadingAnchor]]];
        [all addObject: [[row trailingAnchor] constraintEqualToAnchor: [tree->host trailingAnchor]]];
        [all addObject: previousRow == nil ? [[row topAnchor] constraintEqualToAnchor: [tree->host topAnchor]]
                                           : [[row topAnchor] constraintEqualToAnchor: [previousRow bottomAnchor]]];
        [all addObject: [[row heightAnchor] constraintEqualToConstant: RowHeight]];
        [all addObject: prioritized([[row heightAnchor] constraintEqualToConstant: 100], 900)];
        [all addObject: prioritized([[row widthAnchor] constraintEqualToConstant: 2000], 500)];
        NSView *previousCell = nil;
        for (int c = 0; c < Cells; ++c) {
            NSView *cell = makeView(row, tree);
            BOOL last = c == Cells - 1;
            [all addObject: [[cell topAnchor] constraintEqualToAnchor: [row topAnchor]]];
            [all addObject: [[cell bottomAnchor] constraintEqualToAnchor: [row bottomAnchor]]];
            [all addObject: previousCell == nil ? [[cell leadingAnchor] constraintEqualToAnchor: [row leadingAnchor]]
                                                : [[cell leadingAnchor] constraintEqualToAnchor: [previousCell trailingAnchor] constant: Gap]];
            [all addObject: prioritized([[cell heightAnchor] constraintEqualToConstant: 100], 600)];
            if (last) {
                [all addObject: [[cell trailingAnchor] constraintEqualToAnchor: [row trailingAnchor]]];
                [all addObject: [[cell widthAnchor] constraintGreaterThanOrEqualToConstant: 0]];
            } else {
                BOOL isMoving = r == MovingRow && c == 0;
                NSLayoutConstraint *fixed = prioritized(
                    [[cell widthAnchor] constraintEqualToConstant: isMoving ? movingConstant : CellWidth], 750);
                if (isMoving) tree->moving = fixed;
                [all addObject: fixed];
                [all addObject: prioritized([[cell widthAnchor] constraintEqualToConstant: CellWidth + 5], 250)];
            }
            previousCell = cell;
        }
        previousRow = row;
    }
    [NSLayoutConstraint activateConstraints: all];
    return tree;
}

static void settle(Tree *tree) {
    [tree->host setNeedsLayout: YES];
    [tree->host layoutSubtreeIfNeeded];
}

static NSRect frameOf(Tree *tree, NSUInteger index) { return [[tree->views objectAtIndex: index] frame]; }

// Whether every view of `tree` has the frame the corresponding view of `reference` has; a mismatch is reported
// when `step` names the step.
static BOOL sameFrames(Tree *tree, Tree *reference, const char *step) {
    if ([tree->views count] != [reference->views count]) return NO;
    for (NSUInteger i = 0; i < [tree->views count]; ++i) {
        NSRect a = frameOf(tree, i), b = frameOf(reference, i);
        if (fabs(a.origin.x - b.origin.x) > 1e-6 || fabs(a.origin.y - b.origin.y) > 1e-6 ||
            fabs(a.size.width - b.size.width) > 1e-6 || fabs(a.size.height - b.size.height) > 1e-6) {
            if (step != NULL)
                fprintf(stderr, "FAIL step %s: view %lu is %g,%g,%g,%g, expected %g,%g,%g,%g\n", step, (unsigned long)i,
                        a.origin.x, a.origin.y, a.size.width, a.size.height, b.origin.x, b.origin.y, b.size.width, b.size.height);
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

    Tree *tree = makeTree(1200, CellWidth);
    CHECK([tree->views count] == Rows * (1 + Cells));
    settle(tree);

    // The layout is the one the constraints describe: unmet optional constraints leave the required ones alone.
    NSUInteger firstRow = 0, firstCell = 1;
    CHECK(NSEqualRects(frameOf(tree, firstRow), NSMakeRect(0, HostHeight - RowHeight, 1200, RowHeight)));
    CHECK(NSEqualRects(frameOf(tree, firstCell), NSMakeRect(0, 0, CellWidth, RowHeight)));
    NSUInteger lastCell = Cells;
    CHECK(NSEqualRects(frameOf(tree, lastCell), NSMakeRect((Cells - 1) * (CellWidth + Gap), 0, 1200 - (Cells - 1) * (CellWidth + Gap), RowHeight)));
    CHECK(counts(tree->host).rebuilds == 1);

    Tree *start = makeTree(1200, CellWidth);
    settle(start);
    CHECK(sameFrames(tree, start, "first pass"));

    // Passes that change nothing.
    SolveCounts before = counts(tree->host);
    for (int pass = 0; pass < 50; ++pass) {
        settle(tree);
        if (!sameFrames(tree, start, "unchanged passes")) break;
    }
    SolveCounts after = counts(tree->host);
    CHECK(after.passes - before.passes == 50);
    CHECK(after.rebuilds - before.rebuilds == 0);
    CHECK(after.tierSolves - before.tierSolves == 0);
    CHECK(after.unchanged - before.unchanged == 50);

    // Passes that move one constant. A solver that is rebuilt on each of them is too slow to run 50 of them here.
    Tree *wide = makeTree(1200, CellWidth + 1);
    settle(wide);
    CHECK(!sameFrames(start, wide, NULL));
    int movingPasses = after.rebuilds - before.rebuilds == 0 ? 50 : 4;
    before = counts(tree->host);
    for (int pass = 0; pass < movingPasses; ++pass) {
        BOOL up = pass % 2 == 0;
        [tree->moving setConstant: up ? CellWidth + 1 : CellWidth];
        settle(tree);
        if (!sameFrames(tree, up ? wide : start, up ? "constant up" : "constant down")) break;
    }
    after = counts(tree->host);
    CHECK(after.passes - before.passes == (uint64_t)movingPasses);
    CHECK(after.rebuilds - before.rebuilds <= 1);
    CHECK(after.tierSolves - before.tierSolves <= (uint64_t)movingPasses * 4);

    // The root's size is required input: the solver is made again, with the frames of a tree of that size.
    Tree *narrow = makeTree(1190, CellWidth);
    settle(narrow);
    before = counts(tree->host);
    [tree->host setFrameSize: NSMakeSize(1190, HostHeight)];
    settle(tree);
    CHECK(sameFrames(tree, narrow, "narrower"));
    [tree->host setFrameSize: NSMakeSize(1200, HostHeight)];
    settle(tree);
    CHECK(sameFrames(tree, start, "back to the first size"));
    after = counts(tree->host);
    CHECK(after.rebuilds - before.rebuilds == 2);

    [pool drain];
    if (failures) {
        fprintf(stderr, "%d failures\n", failures);
        return 1;
    }
    printf("ok\n");
    return 0;
}
