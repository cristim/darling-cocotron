/* Copyright (c) 2026 Darling Developers

 Permission is hereby granted, free of charge, to any person obtaining a copy of
 this software and associated documentation files (the "Software"), to deal in
 the Software without restriction, including without limitation the rights to
 use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
 the Software, and to permit persons to whom the Software is furnished to do so,
 subject to the following conditions:

 The above copyright notice and this permission notice shall be included in all
 copies or substantial portions of the Software.

 THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
 FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
 COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
 IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
 CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Frame layout of a 2x2 grid of fixed-size views (rowSpacing 10, columnSpacing 20, header placement defaults
// leading/bottom): column widths and row heights come from the largest content, the gaps are spacing plus padding,
// and a column's fixed width and the placement override apply. Rows run from the top of the bounds.
// Header: .../AppKit.framework/Headers/NSGridView.h; docs: https://developer.apple.com/documentation/appkit/nsgridview
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)
#define CHECK_FRAME(v, ex, ey, ew, eh) do { NSRect f = [v frame]; \
    if (!NSEqualRects(f, NSMakeRect(ex, ey, ew, eh))) { fprintf(stderr, "FAIL line %d: %s is %g,%g %gx%g\n", __LINE__, #v, \
        f.origin.x, f.origin.y, f.size.width, f.size.height); failures++; } } while (0)

static NSView *makeView(CGFloat w, CGFloat h) {
    return [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, w, h)] autorelease];
}

int main(void) {
    @autoreleasepool {
        NSView *a = makeView(30, 10), *b = makeView(50, 20), *c = makeView(40, 40), *d = makeView(20, 30);
        NSGridView *grid = [NSGridView gridViewWithViews: @[@[a, b], @[c, d]]];
        [grid setRowSpacing: 10];
        [grid setColumnSpacing: 20];
        // Columns: max(30, 40) = 40 and max(50, 20) = 50, so the width is 40 + 20 + 50 = 110.
        // Rows: max(10, 20) = 20 and max(40, 30) = 40, so the height is 20 + 10 + 40 = 70.
        [grid setFrame: NSMakeRect(0, 0, 110, 70)];
        [grid layout];
        // Not flipped: row 0 is at the top, so row 0 spans y 50..70 and row 1 spans y 0..40.
        // Leading puts a view at its column's left, bottom at its row's bottom.
        CHECK_FRAME(a, 0, 50, 30, 10);
        CHECK_FRAME(b, 60, 50, 50, 20);
        CHECK_FRAME(c, 0, 0, 40, 40);
        CHECK_FRAME(d, 60, 0, 20, 30);

        [[grid columnAtIndex: 0] setTrailingPadding: 5];
        [[grid rowAtIndex: 0] setBottomPadding: 3];
        [[grid columnAtIndex: 1] setXPlacement: NSGridCellPlacementTrailing];
        [[grid cellAtColumnIndex: 0 rowIndex: 0] setXPlacement: NSGridCellPlacementCenter];
        [[grid cellAtColumnIndex: 1 rowIndex: 0] setYPlacement: NSGridCellPlacementFill];
        [[grid rowAtIndex: 1] setHeight: 50];
        [[grid columnAtIndex: 1] setWidth: 70];
        [grid setFrame: NSMakeRect(0, 0, 135, 83)];
        [grid layout];
        // Widths 40, 70; x of column 1 is 40 + 5 + 20 = 65. Heights 20, 50; row 1 top is 20 + 3 + 10 = 33.
        // Row 0 spans y 63..83, row 1 spans y 0..50; bottom placement is the default, fill gives b the row's height.
        CHECK_FRAME(a, 5, 63, 30, 10);
        CHECK_FRAME(b, 85, 63, 50, 20);
        CHECK_FRAME(c, 0, 0, 40, 40);
        CHECK_FRAME(d, 115, 0, 20, 30);

        // A hidden row collapses to 0 and hides its views.
        [[grid rowAtIndex: 1] setHidden: YES];
        [grid layout];
        CHECK([c isHidden] && [d isHidden] && ![a isHidden]);
        [[grid rowAtIndex: 1] setHidden: NO];
        [grid layout];
        CHECK(![c isHidden] && ![d isHidden]);
    }
    if (failures == 0)
        printf("PASS: appkit-grid-view-layout\n");
    return failures ? 1 : 0;
}
