// A layout pass whose constraints cannot all hold breaks the conflicting one and still lays out the rest of the window.
// Before the fix one unsatisfiable required constraint made the whole pass raise and no view in the window was placed.
//
// Deletion probe: remove the catch in -[Layout add:] and the checks fail.
#import <AppKit/AppKit.h>
#import <Foundation/NSLayoutAnchor.h>
#include <math.h>
#include <stdio.h>

static int failures;
static void expectTrue(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}
static BOOL approx(CGFloat a, CGFloat b) { return fabs(a - b) < .01; }

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSView *root = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)] autorelease];
    NSView *a = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
    NSView *b = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
    for (NSView *v in @[a, b]) { [v setTranslatesAutoresizingMaskIntoConstraints:NO]; [root addSubview:v]; }
    // a is given two incompatible widths; b depends only on sound constraints.
    [NSLayoutConstraint activateConstraints:@[
        [[a widthAnchor] constraintEqualToConstant:100],
        [[a widthAnchor] constraintEqualToConstant:150],
        [[a heightAnchor] constraintEqualToConstant:20],
        [[a leftAnchor] constraintEqualToAnchor:[root leftAnchor]],
        [[a topAnchor] constraintEqualToAnchor:[root topAnchor]],
        [[b leftAnchor] constraintEqualToAnchor:[root leftAnchor] constant:30],
        [[b rightAnchor] constraintEqualToAnchor:[root rightAnchor] constant:-30],
        [[b topAnchor] constraintEqualToAnchor:[root topAnchor] constant:50],
        [[b bottomAnchor] constraintEqualToAnchor:[root bottomAnchor] constant:-50]]];
    [root layoutSubtreeIfNeeded];
    NSRect fb = [b frame];
    expectTrue(approx(fb.origin.x, 30) && approx(fb.size.width, 340) && approx(fb.origin.y, 50) && approx(fb.size.height, 200),
          "a conflict on one view does not stop the rest of the window from being laid out");
    NSRect fa = [a frame];
    expectTrue(approx(fa.size.width, 100) || approx(fa.size.width, 150), "the conflicted view keeps one of its widths");
    expectTrue(approx(fa.size.height, 20) && approx(fa.origin.x, 0), "the sound constraints on the conflicted view apply");

    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
