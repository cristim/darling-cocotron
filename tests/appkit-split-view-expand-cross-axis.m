/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * Licensed under the MIT license, the same as the rest of this project.
 */
/*
 * A subview that comes back with -[NSSplitView setPosition:ofDividerAtIndex:]
 * spans the split view across the split axis, as adjustSubviews lays it out:
 * the full height in a vertical split view, the full width in a horizontal one.
 * A split view subclass that does its own layout in -adjustSubviews (as Xcode's
 * DVTSplitView does) leaves the frame setPosition: gave the subview, so that
 * frame must already be right; the subclass here makes -adjustSubviews do
 * nothing once the layout is set up, and the plain class is checked too. The frame also passes through
 * -setFrame: before any layout, and a zero cross-axis length there would autoresize the children of the subview
 * from nothing: a child with fixed margins is checked as well.
 *
 * Only public API is used. No display needed. No ARC. Prints PASS/FAIL lines.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;

static void expect(BOOL ok, NSString *what)
{
	printf("%s %s\n", ok ? "PASS" : "FAIL", [what UTF8String]);
	if (!ok)
		failures++;
}

@interface Delegate : NSObject <NSSplitViewDelegate>
@end
@implementation Delegate
- (BOOL)splitView:(NSSplitView *)sv canCollapseSubview:(NSView *)subview
{
	return subview == [[sv subviews] objectAtIndex:0];
}
- (CGFloat)splitView:(NSSplitView *)sv constrainMinCoordinate:(CGFloat)proposed ofSubviewAt:(NSInteger)i
{
	return proposed + 100;
}
@end

// Instance variables are declared: the i386 (fragile) runtime cannot synthesize them.
@interface SelfLayoutSplitView : NSSplitView {
	BOOL layoutDone;
}
- (void)setLayoutDone:(BOOL)done;
@end
@implementation SelfLayoutSplitView
- (void)setLayoutDone:(BOOL)done { layoutDone = done; }
- (void)adjustSubviews
{
	if (!layoutDone)
		[super adjustSubviews];
}
@end

static void test(Class cls, BOOL selfLayout, BOOL vertical)
{
	NSString *tag = [NSString stringWithFormat:@"%@%@", vertical ? @"vertical" : @"horizontal", selfLayout ? @", own adjustSubviews" : @""];
	Delegate *d = [[[Delegate alloc] init] autorelease];
	NSSplitView *sv = [[[cls alloc] initWithFrame:vertical ? NSMakeRect(0, 0, 601, 100) : NSMakeRect(0, 0, 100, 601)] autorelease];
	[sv setVertical:vertical];
	[sv setDelegate:d];
	for (int i = 0; i < 2; i++)
		[sv addSubview:[[[NSView alloc] initWithFrame:vertical ? NSMakeRect(0, 0, 300, 100) : NSMakeRect(0, 0, 100, 300)] autorelease]];
	[sv adjustSubviews];
	NSView *a = [[sv subviews] objectAtIndex:0];
	if (selfLayout)
		[(SelfLayoutSplitView *)sv setLayoutDone:YES];

	[sv setPosition:20 ofDividerAtIndex:0];
	expect([sv isSubviewCollapsed:a], [NSString stringWithFormat:@"%@: the first subview collapses", tag]);

	[sv setPosition:310 ofDividerAtIndex:0];
	NSRect f = [a frame];
	CGFloat cross = vertical ? NSHeight(f) : NSWidth(f), crossStart = vertical ? NSMinY(f) : NSMinX(f);
	expect(![sv isSubviewCollapsed:a] && cross == 100 && crossStart == 0,
	       [NSString stringWithFormat:@"%@: the subview that comes back spans the split view across the axis (%@)", tag, NSStringFromRect(f)]);
}

// The frame setPosition: gives a subview that comes back must not pass through a zero cross-axis length: the subview
// autoresizes its children as its frame changes, and a child with fixed margins that was shrunk from the full cross-axis
// length to nothing and grown back ends up distorted even when -adjustSubviews then lays the subview out again.
static void testChildMargins(BOOL vertical)
{
	NSString *tag = vertical ? @"vertical" : @"horizontal";
	Delegate *d = [[[Delegate alloc] init] autorelease];
	NSSplitView *sv = [[[NSSplitView alloc] initWithFrame:vertical ? NSMakeRect(0, 0, 601, 300) : NSMakeRect(0, 0, 300, 601)] autorelease];
	[sv setVertical:vertical];
	[sv setDelegate:d];
	for (int i = 0; i < 2; i++)
		[sv addSubview:[[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 300)] autorelease]];
	[sv adjustSubviews];
	NSView *a = [[sv subviews] objectAtIndex:0];
	[a setAutoresizesSubviews:YES];
	NSView *child = [[[NSView alloc] initWithFrame:NSInsetRect([a bounds], 10, 10)] autorelease];
	[child setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
	[a addSubview:child];

	[sv setPosition:20 ofDividerAtIndex:0];
	expect([sv isSubviewCollapsed:a], [NSString stringWithFormat:@"%@, child margins: the first subview collapses", tag]);
	[sv setPosition:310 ofDividerAtIndex:0];
	NSRect want = NSInsetRect([a bounds], 10, 10), got = [child frame];
	expect(![sv isSubviewCollapsed:a] && NSEqualRects(got, want),
	       [NSString stringWithFormat:@"%@, child margins: the child keeps its 10 point margins (%@, expected %@)", tag, NSStringFromRect(got), NSStringFromRect(want)]);
}

int main(void)
{
	@autoreleasepool {
		[NSApplication sharedApplication];
		for (int v = 1; v >= 0; v--) {
			test([NSSplitView class], NO, v);
			test([SelfLayoutSplitView class], YES, v);
			testChildMargins(v);
		}
	}
	printf("%s\n", failures ? "FAIL" : "PASS");
	return failures ? 1 : 0;
}
