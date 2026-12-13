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

// NSGridView's rows, columns and cells as Apple's NSGridView.h describes them: counts after creation, add, insert,
// move and remove, cell identity, the documented defaults and merged cells. With the generated stubs every
// value-returning call returned garbage.
// Header: .../AppKit.framework/Headers/NSGridView.h; docs: https://developer.apple.com/documentation/appkit/nsgridview
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

static NSView *makeView(void) {
    return [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 10, 10)] autorelease];
}

int main(void) {
    @autoreleasepool {
        NSGridView *grid = [NSGridView gridViewWithNumberOfColumns: 3 rows: 2];
        CHECK([grid numberOfColumns] == 3);
        CHECK([grid numberOfRows] == 2);

        // Header defaults: bottom-leading placement, no alignment, 6pt spacing; rows and columns default to
        // inherited placement, content-sized, no padding, visible.
        CHECK([grid xPlacement] == NSGridCellPlacementLeading);
        CHECK([grid yPlacement] == NSGridCellPlacementBottom);
        CHECK([grid rowAlignment] == NSGridRowAlignmentNone);
        CHECK([grid rowSpacing] == 6);
        CHECK([grid columnSpacing] == 6);
        NSGridRow *row0 = [grid rowAtIndex: 0];
        NSGridColumn *col0 = [grid columnAtIndex: 0];
        CHECK([row0 yPlacement] == NSGridCellPlacementInherited);
        CHECK([row0 rowAlignment] == NSGridRowAlignmentInherited);
        CHECK([row0 height] == NSGridViewSizeForContent);
        CHECK([row0 topPadding] == 0 && [row0 bottomPadding] == 0 && ![row0 isHidden]);
        CHECK([col0 xPlacement] == NSGridCellPlacementInherited);
        CHECK([col0 width] == NSGridViewSizeForContent);
        CHECK([col0 leadingPadding] == 0 && [col0 trailingPadding] == 0 && ![col0 isHidden]);
        NSGridCell *cell = [grid cellAtColumnIndex: 1 rowIndex: 1];
        CHECK([cell contentView] == nil);
        CHECK([cell xPlacement] == NSGridCellPlacementInherited);
        CHECK([cell yPlacement] == NSGridCellPlacementInherited);
        CHECK([cell rowAlignment] == NSGridRowAlignmentInherited);

        // Identity and back references.
        CHECK([grid cellAtColumnIndex: 1 rowIndex: 1] == cell);
        CHECK([cell row] == [grid rowAtIndex: 1]);
        CHECK([cell column] == [grid columnAtIndex: 1]);
        CHECK([row0 gridView] == grid && [col0 gridView] == grid);
        CHECK([row0 numberOfCells] == 3 && [col0 numberOfCells] == 2);
        CHECK([row0 cellAtIndex: 2] == [grid cellAtColumnIndex: 2 rowIndex: 0]);
        CHECK([col0 cellAtIndex: 1] == [grid cellAtColumnIndex: 0 rowIndex: 1]);
        CHECK([grid indexOfRow: [grid rowAtIndex: 1]] == 1);
        CHECK([grid indexOfColumn: [grid columnAtIndex: 2]] == 2);

        // Add, insert and move.
        NSView *a = makeView(), *b = makeView(), *c = makeView(), *d = makeView(), *e = makeView();
        NSGridRow *added = [grid addRowWithViews: @[a, b, c]];
        CHECK([grid numberOfRows] == 3 && [grid rowAtIndex: 2] == added);
        CHECK([[grid cellAtColumnIndex: 1 rowIndex: 2] contentView] == b);
        CHECK([b superview] == grid);
        CHECK([grid cellForView: c] == [grid cellAtColumnIndex: 2 rowIndex: 2]);
        NSGridRow *inserted = [grid insertRowAtIndex: 0 withViews: @[d, [NSGridCell emptyContentView]]];
        CHECK([grid numberOfRows] == 4 && [grid rowAtIndex: 0] == inserted);
        CHECK([[grid cellAtColumnIndex: 0 rowIndex: 0] contentView] == d);
        CHECK([[grid cellAtColumnIndex: 1 rowIndex: 0] contentView] == nil);
        CHECK([grid indexOfRow: added] == 3);
        [grid moveRowAtIndex: 0 toIndex: 3];
        CHECK([grid rowAtIndex: 3] == inserted && [grid rowAtIndex: 2] == added);

        // The grid is enlarged for views that do not fit.
        NSGridRow *wide = [grid addRowWithViews: @[a, b, c, e]];
        (void) wide;
        CHECK([grid numberOfColumns] == 4 && [grid numberOfRows] == 5);
        NSGridColumn *newColumn = [grid insertColumnAtIndex: 0 withViews: @[]];
        CHECK([grid numberOfColumns] == 5 && [grid columnAtIndex: 0] == newColumn);
        CHECK([[grid cellAtColumnIndex: 4 rowIndex: 4] contentView] == e);
        [grid moveColumnAtIndex: 0 toIndex: 4];
        CHECK([[grid cellAtColumnIndex: 3 rowIndex: 4] contentView] == e);
        CHECK([grid columnAtIndex: 4] == newColumn);

        // Removal takes the content views out of the grid.
        [grid removeColumnAtIndex: 3];
        CHECK([grid numberOfColumns] == 4 && [e superview] == nil);
        [grid removeRowAtIndex: 4];
        CHECK([grid numberOfRows] == 4);
        CHECK([added gridView] != nil);
        [grid removeRowAtIndex: [grid indexOfRow: added]];
        CHECK([grid numberOfRows] == 3 && [added gridView] == nil && [grid indexOfRow: added] == NSNotFound);

        // Merging: every position refers to the top-leading cell, whose content view is kept.
        NSGridView *merged = [NSGridView gridViewWithViews: @[@[makeView(), makeView()], @[makeView(), makeView()]]];
        NSGridCell *topLeading = [merged cellAtColumnIndex: 0 rowIndex: 0];
        NSView *kept = [topLeading contentView];
        NSView *dropped = [[merged cellAtColumnIndex: 1 rowIndex: 1] contentView];
        [merged mergeCellsInHorizontalRange: NSMakeRange(0, 2) verticalRange: NSMakeRange(0, 2)];
        CHECK([merged numberOfRows] == 2 && [merged numberOfColumns] == 2);
        CHECK([merged cellAtColumnIndex: 1 rowIndex: 1] == topLeading);
        CHECK([merged cellAtColumnIndex: 1 rowIndex: 0] == topLeading);
        CHECK([topLeading contentView] == kept && [kept superview] == merged && [dropped superview] == nil);
        CHECK([topLeading row] == [merged rowAtIndex: 0] && [topLeading column] == [merged columnAtIndex: 0]);

        // Out-of-range indexes raise.
        BOOL raised = NO;
        @try { [grid rowAtIndex: 99]; } @catch (NSException *ex) { raised = [[ex name] isEqual: NSRangeException]; }
        CHECK(raised);
    }
    if (failures == 0)
        printf("PASS: appkit-grid-view-model\n");
    return failures ? 1 : 0;
}
