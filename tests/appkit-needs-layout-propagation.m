/*
Guest test: a view that needs layout marks the views above it, because a layout pass starts at the window's root view and skips a
view that does not need it. Constraints activated on a view deep in a hierarchy were never solved: -layoutSubtreeIfNeeded on the
root returned at once. A nib's constraints, installed after the root was laid out, left their views at the size of the nib.

Deletion probes: remove the loop in -_markNeedsLayout and the child keeps its old frame; remove the check in -_setSuperview: and a view joined with pending layout is not marked.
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

// A view whose -layout does not call super.
@interface NoSuperLayoutView : NSView @end
@implementation NoSuperLayoutView
- (void)layout {}
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSView *root = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 300)] autorelease];
    NSView *container = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200)] autorelease];
    NSView *child = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
    [root addSubview:container];
    [container addSubview:child];
    [child setTranslatesAutoresizingMaskIntoConstraints:NO];
    [root layoutSubtreeIfNeeded];
    expect(![root needsLayout] && ![container needsLayout], "the views are laid out");
    [NSLayoutConstraint activateConstraints:@[
        [[child widthAnchor] constraintEqualToConstant:60],
        [[child heightAnchor] constraintEqualToConstant:40],
        [[child leadingAnchor] constraintEqualToAnchor:[container leadingAnchor]],
        [[child topAnchor] constraintEqualToAnchor:[container topAnchor]]]];
    expect([root needsLayout], "activating constraints deep in the hierarchy marks the root");
    [root layoutSubtreeIfNeeded];
    expect(fabs([child frame].size.width - 60) < .01 && fabs([child frame].size.height - 40) < .01, "and a layout pass from the root solves them");
    // Constraints activated while the view has no superview: the hierarchy it joins is marked when it is added.
    NSView *detached = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    NSView *inner = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
    [detached addSubview:inner];
    [inner setTranslatesAutoresizingMaskIntoConstraints:NO];
    [NSLayoutConstraint activateConstraints:@[
        [[inner widthAnchor] constraintEqualToConstant:50],
        [[inner heightAnchor] constraintEqualToConstant:30],
        [[inner leadingAnchor] constraintEqualToAnchor:[detached leadingAnchor]],
        [[inner topAnchor] constraintEqualToAnchor:[detached topAnchor]]]];
    [root layoutSubtreeIfNeeded];
    expect(![root needsLayout], "the root is laid out again");
    [container addSubview:detached];
    expect([root needsLayout], "adding a view that needs layout marks the hierarchy it joins");
    [root layoutSubtreeIfNeeded];
    expect(fabs([inner frame].size.width - 50) < .01 && fabs([inner frame].size.height - 30) < .01, "and its constraints are solved by a pass from the root");
    // A view whose layout override does not call super: its flag must not stop later marks from reaching the root.
    NSView *top = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    NoSuperLayoutView *odd = [[[NoSuperLayoutView alloc] initWithFrame:NSMakeRect(0, 0, 50, 50)] autorelease];
    NSView *deep = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 5, 5)] autorelease];
    [top addSubview:odd];
    [odd addSubview:deep];
    [odd setNeedsLayout:YES];
    expect([top needsLayout] && [odd needsLayout], "marking the view with the override marks the top");
    [top layoutSubtreeIfNeeded];
    expect(![odd needsLayout] && ![top needsLayout], "a pass clears the flag of a view whose -layout does not call super");
    [deep setNeedsLayout:YES];
    expect([top needsLayout] && [odd needsLayout], "and a later mark below it still reaches the top");
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
