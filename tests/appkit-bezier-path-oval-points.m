// CFLAGS: -framework AppKit -framework Foundation
// The elements of an oval in an NSBezierPath, as macOS 26.7.3 has them: from 45 degrees before the right end towards
// increasing y, four curves and no close; mirrored for a negative size, nothing for the null rectangle.
// Usage: appkit-bezier-path-oval-points
#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>

static int failures;

static void expect(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    failures += !ok;
}

static BOOL near(NSPoint p, double x, double y) { return fabs(p.x - x) < 1e-4 && fabs(p.y - y) < 1e-4; }

// want: the end points of the four curves, the last one is the start as well, and the first curve's control points
static void oval(const char *name, NSRect rect, const double want[12]) {
    NSBezierPath *path = [NSBezierPath bezierPathWithOvalInRect:rect];
    NSPoint p[3] = { { 0 } };
    BOOL ok = path.elementCount == 5;
    ok = ok && [path elementAtIndex:0 associatedPoints:p] == NSBezierPathElementMoveTo && near(p[0], want[6], want[7]);
    for (int i = 0; ok && i < 4; i++) {
        ok = [path elementAtIndex:i + 1 associatedPoints:p] == NSBezierPathElementCurveTo && near(p[2], want[2 * i], want[2 * i + 1]);
        if (ok && i == 0)
            ok = near(p[0], want[8], want[9]) && near(p[1], want[10], want[11]);
    }
    expect(ok, name);
}

int main(void) {
    @autoreleasepool {
        const double l = 12.9289321881, r = 27.0710678119, b = 9.7573593129, t = 18.2426406871;
        const double left = 9.0236892706, right = 30.9763107294, low = 12.1005050634, high = 15.8994949366;
        oval("plain", NSMakeRect(10, 8, 20, 12), (double[]) { r, t, l, t, l, b, r, b, right, low, right, high });
        oval("negative width", NSMakeRect(30, 8, -20, 12), (double[]) { l, t, r, t, r, b, l, b, left, low, left, high });
        oval("negative height", NSMakeRect(10, 20, 20, -12), (double[]) { r, b, l, b, l, t, r, t, right, high, right, low });
        oval("both negative", NSMakeRect(30, 20, -20, -12), (double[]) { l, b, r, b, r, t, l, t, left, high, left, low });
        expect([NSBezierPath bezierPathWithOvalInRect:CGRectNull].elementCount == 0, "null rectangle");

        NSBezierPath *path = [NSBezierPath bezierPath];
        [path moveToPoint:NSMakePoint(1, 2)];
        [path lineToPoint:NSMakePoint(3, 4)];
        [path appendBezierPathWithOvalInRect:NSMakeRect(10, 8, 20, 12)];
        expect(path.elementCount == 7 && [path elementAtIndex:2] == NSBezierPathElementMoveTo, "after a line: a part of its own");
        expect(near(path.currentPoint, r, b), "current point");
        expect([path containsPoint:NSMakePoint(20, 14)] && ![path containsPoint:NSMakePoint(11, 9)], "point test");
    }
    printf("%s, %d failures\n", failures ? "FAIL" : "PASS", failures);
    return failures != 0;
}
