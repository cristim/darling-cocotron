/*
 * Guest test: NSView proportional autoresizing in resizeWithOldSuperviewSize:.
 * Covers 0x0 -> WxH superview growth when NSViewWidthSizable | NSViewMaxXMargin
 * (or HeightSizable | MaxYMargin) is used on table grid dividers, plus proportional
 * scaling when margins and size are non-zero.
 */
#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

static BOOL nearRect(NSRect a, NSRect b) {
    return fabs(a.origin.x - b.origin.x) < 0.01 &&
           fabs(a.origin.y - b.origin.y) < 0.01 &&
           fabs(a.size.width - b.size.width) < 0.01 &&
           fabs(a.size.height - b.size.height) < 0.01;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];

    // 1. 0x0 superview growing to 360x48: horizontal and vertical dividers with WidthSizable|MaxXMargin / HeightSizable|MaxYMargin
    NSView *container = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 0, 0)] autorelease];
    NSView *hDivider = [[[NSView alloc] initWithFrame:NSMakeRect(0, 24, 0, 1)] autorelease];
    [hDivider setAutoresizingMask:NSViewWidthSizable | NSViewMaxXMargin];
    NSView *vDivider = [[[NSView alloc] initWithFrame:NSMakeRect(180, 0, 1, 0)] autorelease];
    [vDivider setAutoresizingMask:NSViewHeightSizable | NSViewMaxYMargin];
    [container addSubview:hDivider];
    [container addSubview:vDivider];

    [container setFrameSize:NSMakeSize(360, 48)];
    expect(nearRect([hDivider frame], NSMakeRect(0, 24, 360, 1)),
           "WidthSizable|MaxXMargin from 0x0 superview expands width to full 360");
    expect(nearRect([vDivider frame], NSMakeRect(180, 0, 1, 48)),
           "HeightSizable|MaxYMargin from 0x0 superview expands height to full 48");

    // 2. Non-zero superview 100x100 with full-width child (right margin 0) growing to 300x100
    NSView *p2 = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    NSView *c2 = [[[NSView alloc] initWithFrame:NSMakeRect(0, 10, 100, 1)] autorelease];
    [c2 setAutoresizingMask:NSViewWidthSizable | NSViewMaxXMargin];
    [p2 addSubview:c2];
    [p2 setFrameSize:NSMakeSize(300, 100)];
    expect(nearRect([c2 frame], NSMakeRect(0, 10, 300, 1)),
           "WidthSizable|MaxXMargin with 0 right margin gives 100% growth to width");

    // 3. Centered child (MinXMargin | MaxXMargin) stays centered proportionally
    NSView *p3 = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    NSView *c3 = [[[NSView alloc] initWithFrame:NSMakeRect(20, 0, 60, 20)] autorelease];
    [c3 setAutoresizingMask:NSViewMinXMargin | NSViewMaxXMargin];
    [p3 addSubview:c3];
    [p3 setFrameSize:NSMakeSize(200, 100)];
    expect(nearRect([c3 frame], NSMakeRect(70, 0, 60, 20)),
           "MinXMargin|MaxXMargin keeps subview centered proportionally");

    // 4. Shrinking clamps size to >= 0 across flex > 0 and flex == 0 paths
    NSView *p4 = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    NSView *c4a = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 50, 20)] autorelease];
    [c4a setAutoresizingMask:NSViewWidthSizable];
    NSView *c4b = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 0, 20)] autorelease];
    [c4b setAutoresizingMask:NSViewWidthSizable];
    NSView *c4c = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 0, 20)] autorelease];
    [c4c setAutoresizingMask:NSViewMinXMargin | NSViewWidthSizable];
    [p4 addSubview:c4a];
    [p4 addSubview:c4b];
    [p4 addSubview:c4c];
    [p4 setFrameSize:NSMakeSize(20, 100)];
    expect(nearRect([c4a frame], NSMakeRect(0, 0, 0, 20)),
           "shrinking flex > 0 clamps width to 0 instead of negative");
    expect(nearRect([c4b frame], NSMakeRect(0, 0, 0, 20)),
           "shrinking flex == 0 (WidthSizable) clamps width to 0");
    expect(nearRect([c4c frame], NSMakeRect(-40, 0, 0, 20)),
           "shrinking flex == 0 (MinXMargin|WidthSizable) shifts origin and clamps width to 0");

    // 5. MinXMargin | WidthSizable (flex > 0 and flex == 0)
    NSView *p5 = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    NSView *c5a = [[[NSView alloc] initWithFrame:NSMakeRect(20, 0, 60, 20)] autorelease];
    [c5a setAutoresizingMask:NSViewMinXMargin | NSViewWidthSizable];
    NSView *c5b = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 0, 20)] autorelease];
    [c5b setAutoresizingMask:NSViewMinXMargin | NSViewWidthSizable];
    [p5 addSubview:c5a];
    [p5 addSubview:c5b];
    [p5 setFrameSize:NSMakeSize(180, 100)]; // delta +80 -> 20/80=20, 60/80=60; 0/0 -> 40/40
    expect(nearRect([c5a frame], NSMakeRect(40, 0, 120, 20)),
           "MinXMargin|WidthSizable flex > 0 scales proportionally");
    expect(nearRect([c5b frame], NSMakeRect(40, 0, 40, 20)),
           "MinXMargin|WidthSizable flex == 0 splits equally");

    // 6. MinXMargin | WidthSizable | MaxXMargin (flex > 0 and flex == 0)
    NSView *p6 = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    NSView *c6a = [[[NSView alloc] initWithFrame:NSMakeRect(20, 0, 60, 20)] autorelease];
    [c6a setAutoresizingMask:NSViewMinXMargin | NSViewWidthSizable | NSViewMaxXMargin];
    [p6 addSubview:c6a];
    [p6 setFrameSize:NSMakeSize(190, 100)]; // delta +90 -> 18, 54
    expect(nearRect([c6a frame], NSMakeRect(38, 0, 114, 20)),
           "MinXMargin|WidthSizable|MaxXMargin flex > 0 scales proportionally");

    NSView *p6z = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 0, 100)] autorelease];
    NSView *c6b = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 0, 20)] autorelease];
    [c6b setAutoresizingMask:NSViewMinXMargin | NSViewWidthSizable | NSViewMaxXMargin];
    [p6z addSubview:c6b];
    [p6z setFrameSize:NSMakeSize(90, 100)]; // 0x0 superview -> flex == 0 -> splits into thirds (30, 30)
    expect(nearRect([c6b frame], NSMakeRect(30, 0, 30, 20)),
           "MinXMargin|WidthSizable|MaxXMargin flex == 0 splits into thirds");

    // 7. Negative initial margin / overflowing child and delta == 0 no-op
    NSView *p7 = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    NSView *c7 = [[[NSView alloc] initWithFrame:NSMakeRect(-10, 0, 120, 20)] autorelease];
    [c7 setAutoresizingMask:NSViewMinXMargin | NSViewWidthSizable | NSViewMaxXMargin];
    [p7 addSubview:c7];
    [p7 setFrameSize:NSMakeSize(100, 100)]; // delta == 0
    expect(nearRect([c7 frame], NSMakeRect(-10, 0, 120, 20)),
           "delta == 0 leaves negative-margin child untouched");
    [p7 setFrameSize:NSMakeSize(220, 100)]; // delta +120, clamped min=0, extent=120, max=0 -> all to width
    expect(nearRect([c7 frame], NSMakeRect(-10, 0, 240, 20)),
           "negative margins clamp to 0 so scaling does not invert");

    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
