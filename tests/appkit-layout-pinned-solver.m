/*
Guest test: DarlingLayout pinned-dimension substitution across pinned/margin/free views, resizes, split panes, and flipped roots.
Deletion probe: break Dim::fix, Placement::Margins, or NSSplitView pane pinning in DarlingLayout.mm and frames fail.
*/
#import <AppKit/AppKit.h>
#import <Foundation/NSLayoutAnchor.h>
#include <math.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

static BOOL rectNear(NSRect a, NSRect b) {
    BOOL ok = fabs(a.origin.x - b.origin.x) < 0.01 &&
              fabs(a.origin.y - b.origin.y) < 0.01 &&
              fabs(a.size.width - b.size.width) < 0.01 &&
              fabs(a.size.height - b.size.height) < 0.01;
    if (!ok)
        fprintf(stderr, "  got (%.2f, %.2f, %.2f, %.2f) expected (%.2f, %.2f, %.2f, %.2f)\n",
                a.origin.x, a.origin.y, a.size.width, a.size.height,
                b.origin.x, b.origin.y, b.size.width, b.size.height);
    return ok;
}

@interface FlippedRootView : NSView
@end
@implementation FlippedRootView
- (BOOL)isFlipped { return YES; }
@end

int main(void) {
    @autoreleasepool {
        // Non-flipped root: pinned sibling with MinXMargin|HeightSizable, asymmetric Margins child, guide, and Free sibling.
        NSView *root = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)] autorelease];
        NSView *pinned = [[[NSView alloc] initWithFrame:NSMakeRect(10, 20, 100, 260)] autorelease];
        [pinned setAutoresizingMask:NSViewMinXMargin | NSViewHeightSizable];
        [root addSubview:pinned];

        // Asymmetric margins inside pinned (100x260): left=5, right=15, bottom=12, top=18.
        NSView *fill = [[[NSView alloc] initWithFrame:NSMakeRect(5, 12, 80, 230)] autorelease];
        [fill setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
        [pinned addSubview:fill];

        NSView *freeView = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        [freeView setTranslatesAutoresizingMaskIntoConstraints:NO];
        [root addSubview:freeView];

        NSLayoutGuide *guide = [[[NSLayoutGuide alloc] init] autorelease];
        [root addLayoutGuide:guide];

        // Constrain freeView against fill's trailing/top and pinned's bottom so pinned & margins y/height feed the solver.
        [NSLayoutConstraint activateConstraints:@[
            [[guide leadingAnchor] constraintEqualToAnchor:[fill trailingAnchor] constant:15],
            [[guide widthAnchor] constraintEqualToConstant:20],
            [[guide topAnchor] constraintEqualToAnchor:[fill topAnchor]],
            [[guide heightAnchor] constraintEqualToConstant:40],
            [[freeView leadingAnchor] constraintEqualToAnchor:[guide trailingAnchor] constant:10],
            [[freeView trailingAnchor] constraintEqualToAnchor:[root trailingAnchor] constant:-20],
            [[freeView topAnchor] constraintEqualToAnchor:[fill topAnchor] constant:10],
            [[freeView bottomAnchor] constraintEqualToAnchor:[pinned bottomAnchor] constant:-5],
        ]];

        [root layoutSubtreeIfNeeded];
        // fill in root: x=15..95, y=32..262 (top=38 from top). guide: x=110..130.
        // freeView: x=140..380 (w=240), y=25..252 (h=227).
        expect(rectNear([pinned frame], NSMakeRect(10, 20, 100, 260)), "pinned view keeps initial frame");
        expect(rectNear([fill frame], NSMakeRect(5, 12, 80, 230)), "asymmetric margins child keeps initial frame");
        expect(rectNear([freeView frame], NSMakeRect(140, 25, 240, 227)),
               "free view solved accurately against pinned bottom and margins child top/trailing");

        // Resize root 400x300 -> 500x400: pinned shifts x: 10->110, h: 260->360; fill h: 230->330.
        [root setFrameSize:NSMakeSize(500, 400)];
        [root layoutSubtreeIfNeeded];
        // fill in root: x=115..195, y=32..362. guide: x=210..230. freeView: x=240..480 (w=240), y=25..352 (h=327).
        expect(rectNear([pinned frame], NSMakeRect(110, 20, 100, 360)), "pinned view shifts x and grows height on resize");
        expect(rectNear([fill frame], NSMakeRect(5, 12, 80, 330)), "margins child grows with resized pinned superview");
        expect(rectNear([freeView frame], NSMakeRect(240, 25, 240, 327)),
               "free view updates against moved pinned sibling and resized margins child");

        // Unfixed Free container with asymmetric Margins child resized via constraint constant (not resizeWithOldSuperviewSize:).
        NSView *box = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 120, 100)] autorelease];
        [box setTranslatesAutoresizingMaskIntoConstraints:NO];
        [box setAutoresizesSubviews:NO];
        [root addSubview:box];
        NSView *boxChild = [[[NSView alloc] initWithFrame:NSMakeRect(6, 8, 100, 80)] autorelease];
        [boxChild setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
        [box addSubview:boxChild];
        NSLayoutConstraint *boxW = [[box widthAnchor] constraintEqualToConstant:120];
        NSLayoutConstraint *boxH = [[box heightAnchor] constraintEqualToConstant:100];
        [NSLayoutConstraint activateConstraints:@[
            [[box leadingAnchor] constraintEqualToAnchor:[root leadingAnchor] constant:10],
            [[box bottomAnchor] constraintEqualToAnchor:[root bottomAnchor] constant:10],
            boxW, boxH,
        ]];
        [root layoutSubtreeIfNeeded];
        [boxW setConstant:200];
        [boxH setConstant:150];
        [root layoutSubtreeIfNeeded];
        // Margins inside box were left=6, right=14, bottom=8, top=12 -> at 200x150, child is (6, 8, 180, 130).
        expect(rectNear([boxChild frame], NSMakeRect(6, 8, 180, 130)),
               "margins child tracks unfixed constraint-resized container with asymmetric margins");

        // NSSplitView panes stay pinned even when translatesAutoresizingMaskIntoConstraints is NO.
        NSSplitView *split = [[[NSSplitView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)] autorelease];
        [split setVertical:YES];
        NSView *leftPane = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 200)] autorelease];
        NSView *rightPane = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 199, 200)] autorelease];
        [leftPane setTranslatesAutoresizingMaskIntoConstraints:NO];
        [rightPane setTranslatesAutoresizingMaskIntoConstraints:NO];
        [split addSubview:leftPane];
        [split addSubview:rightPane];
        [split adjustSubviews];
        NSRect rightBefore = [rightPane frame];

        NSView *paneChild = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        [paneChild setTranslatesAutoresizingMaskIntoConstraints:NO];
        [rightPane addSubview:paneChild];
        [NSLayoutConstraint activateConstraints:@[
            [[paneChild leadingAnchor] constraintEqualToAnchor:[rightPane leadingAnchor] constant:10],
            [[paneChild trailingAnchor] constraintEqualToAnchor:[rightPane trailingAnchor] constant:-15],
            [[paneChild topAnchor] constraintEqualToAnchor:[rightPane topAnchor] constant:20],
            [[paneChild bottomAnchor] constraintEqualToAnchor:[rightPane bottomAnchor] constant:-30],
        ]];
        [split layoutSubtreeIfNeeded];
        expect(rectNear([rightPane frame], rightBefore) && rightBefore.size.width > 50,
               "split view pane stays pinned rather than collapsing");
        expect(rectNear([paneChild frame], NSMakeRect(10, 30, rightBefore.size.width - 25, rightBefore.size.height - 50)),
               "constrained child inside pinned split pane solves accurately");

        // Flipped root with non-zero pinned y/height feeding vertical constraints.
        FlippedRootView *flipped = [[[FlippedRootView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)] autorelease];
        NSView *fPinned = [[[NSView alloc] initWithFrame:NSMakeRect(10, 25, 80, 120)] autorelease];
        [fPinned setAutoresizingMask:NSViewHeightSizable];
        [flipped addSubview:fPinned];
        NSView *fFree = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        [fFree setTranslatesAutoresizingMaskIntoConstraints:NO];
        [flipped addSubview:fFree];
        [NSLayoutConstraint activateConstraints:@[
            [[fFree leadingAnchor] constraintEqualToAnchor:[fPinned trailingAnchor] constant:20],
            [[fFree trailingAnchor] constraintEqualToAnchor:[flipped trailingAnchor] constant:-10],
            [[fFree topAnchor] constraintEqualToAnchor:[fPinned topAnchor] constant:5],
            [[fFree bottomAnchor] constraintEqualToAnchor:[fPinned bottomAnchor] constant:-15],
        ]];
        [flipped layoutSubtreeIfNeeded];
        expect(rectNear([fFree frame], NSMakeRect(110, 30, 180, 100)),
               "flipped root solves horizontal and vertical constraints against non-zero pinned sibling");

        // Flipped subview inside unflipped root with asymmetric Margins child (exercises isFlipped margin swap).
        NSView *uRoot = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)] autorelease];
        FlippedRootView *fBox = [[[FlippedRootView alloc] initWithFrame:NSMakeRect(20, 30, 120, 140)] autorelease];
        [uRoot addSubview:fBox];
        NSView *fFill = [[[NSView alloc] initWithFrame:NSMakeRect(5, 10, 80, 90)] autorelease];
        [fFill setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
        [fBox addSubview:fFill];
        NSView *uFree = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        [uFree setTranslatesAutoresizingMaskIntoConstraints:NO];
        [uRoot addSubview:uFree];
        [NSLayoutConstraint activateConstraints:@[
            [[uFree leadingAnchor] constraintEqualToAnchor:[fFill trailingAnchor] constant:15],
            [[uFree trailingAnchor] constraintEqualToAnchor:[uRoot trailingAnchor] constant:-20],
            [[uFree topAnchor] constraintEqualToAnchor:[fFill topAnchor]],
            [[uFree bottomAnchor] constraintEqualToAnchor:[fFill bottomAnchor]],
        ]];
        [uRoot layoutSubtreeIfNeeded];
        // fFill in uRoot: x=25..105, top=40 from top -> y=70..160 (h=90); uFree: x=120..280 (w=160), y=70, h=90.
        expect(rectNear([fFill frame], NSMakeRect(5, 10, 80, 90)),
               "asymmetric margins child inside flipped subview keeps frame");
        expect(rectNear([uFree frame], NSMakeRect(120, 70, 160, 90)),
               "free sibling solves accurately against margins child inside flipped subview");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
