// Implemented from Apple's public NSGridView.h and
// https://developer.apple.com/documentation/appkit/nsgridview (the documentation page states no defaults beyond
// the header's comments, which are the only source for the values below).
#import <AppKit/NSGridView.h>
#import <AppKit/NSLayoutConstraint.h>
#import <Foundation/NSRaise.h>

// Not stated by the header or the documentation: the numeric value. 0 is what Darling already exported.
const CGFloat NSGridViewSizeForContent = 0;

#define GRID(o) NS_EXTRA(NSGridView, o)
#define ROW(o) NS_EXTRA(NSGridRow, o)
#define COL(o) NS_EXTRA(NSGridColumn, o)
#define CELL(o) NS_EXTRA(NSGridCell, o)

static void checkIndex(NSInteger index, NSInteger limit, const char *what) {
    if (index < 0 || index >= limit)
        [NSException raise: NSRangeException format: @"%s index %ld is out of range 0..<%ld", what, (long) index,
                                                      (long) limit];
}

@interface NSGridView (Model)
- (void) _setUpModel;
- (NSGridCell *) _newCell;
- (BOOL) _containsCell: (NSGridCell *) cell;
- (void) _locateCell: (NSGridCell *) cell column: (NSInteger *) column row: (NSInteger *) row;
- (void) _applyViews: (NSArray *) views toCells: (NSArray *) cells;
- (NSSize) _spanOfCell: (NSGridCell *) cell atColumn: (NSUInteger) c row: (NSUInteger) r;
@end

@interface NSGridCell (Model)
- (void) _detach;
@end

@implementation NSGridView

- (void) _setUpModel {
    GRID(self)->_rows = [[NSMutableArray alloc] init];
    GRID(self)->_columns = [[NSMutableArray alloc] init];
    // Header: grid-level properties "default to bottom-leading placement, with no alignment"; spacing "Defaults to 6pt".
    GRID(self)->_xPlacement = NSGridCellPlacementLeading;
    GRID(self)->_yPlacement = NSGridCellPlacementBottom;
    GRID(self)->_rowAlignment = NSGridRowAlignmentNone;
    GRID(self)->_rowSpacing = 6;
    GRID(self)->_columnSpacing = 6;
}

- (instancetype) initWithFrame: (NSRect) frameRect {
    if ((self = [super initWithFrame: frameRect]) != nil)
        [self _setUpModel];
    return self;
}

// A nib's grid view carries its subviews only; rows and columns were never decoded.
- (instancetype) initWithCoder: (NSCoder *) coder {
    if ((self = [super initWithCoder: coder]) != nil)
        [self _setUpModel];
    return self;
}

- (void) encodeWithCoder: (NSCoder *) coder {
    [super encodeWithCoder: coder];
}

- (void) dealloc {
    for (NSGridRow *row in GRID(self)->_rows) {
        for (NSGridCell *cell in ROW(row)->_cells)
            CELL(cell)->_gridView = nil;
        ROW(row)->_gridView = nil;
    }
    for (NSGridColumn *column in GRID(self)->_columns)
        COL(column)->_gridView = nil;
    [GRID(self)->_rows release];
    [GRID(self)->_columns release];
    NS_EXTRA_FREE(NSGridView, self);
    [super dealloc];
}

+ (instancetype) gridViewWithNumberOfColumns: (NSInteger) columnCount rows: (NSInteger) rowCount {
    NSGridView *grid = [[[self alloc] initWithFrame: NSZeroRect] autorelease];
    for (NSInteger i = 0; i < columnCount; i++)
        [grid addColumnWithViews: nil];
    for (NSInteger i = 0; i < rowCount; i++)
        [grid addRowWithViews: nil];
    return grid;
}

+ (instancetype) gridViewWithViews: (NSArray *) rows {
    NSGridView *grid = [[[self alloc] initWithFrame: NSZeroRect] autorelease];
    for (NSArray *views in rows)
        [grid addRowWithViews: views];
    return grid;
}

- (NSInteger) numberOfRows {
    return [GRID(self)->_rows count];
}

- (NSInteger) numberOfColumns {
    return [GRID(self)->_columns count];
}

- (NSGridRow *) rowAtIndex: (NSInteger) index {
    checkIndex(index, [self numberOfRows], "row");
    return [GRID(self)->_rows objectAtIndex: index];
}

- (NSInteger) indexOfRow: (NSGridRow *) row {
    NSUInteger i = [GRID(self)->_rows indexOfObjectIdenticalTo: row];
    return i == NSNotFound ? NSNotFound : (NSInteger) i;
}

- (NSGridColumn *) columnAtIndex: (NSInteger) index {
    checkIndex(index, [self numberOfColumns], "column");
    return [GRID(self)->_columns objectAtIndex: index];
}

- (NSInteger) indexOfColumn: (NSGridColumn *) column {
    NSUInteger i = [GRID(self)->_columns indexOfObjectIdenticalTo: column];
    return i == NSNotFound ? NSNotFound : (NSInteger) i;
}

- (NSGridCell *) cellAtColumnIndex: (NSInteger) columnIndex rowIndex: (NSInteger) rowIndex {
    checkIndex(columnIndex, [self numberOfColumns], "column");
    return [ROW([self rowAtIndex: rowIndex])->_cells objectAtIndex: columnIndex];
}

- (NSGridCell *) cellForView: (NSView *) view {
    for (NSGridRow *row in GRID(self)->_rows) {
        for (NSGridCell *cell in ROW(row)->_cells) {
            NSView *content = CELL(cell)->_contentView;
            if (content != nil && [view isDescendantOf: content])
                return cell;
        }
    }
    return nil;
}

- (NSGridCell *) _newCell {
    NSGridCell *cell = [[[NSGridCell alloc] init] autorelease];
    CELL(cell)->_gridView = self;
    return cell;
}

- (BOOL) _containsCell: (NSGridCell *) cell {
    for (NSGridRow *row in GRID(self)->_rows)
        if ([ROW(row)->_cells indexOfObjectIdenticalTo: cell] != NSNotFound)
            return YES;
    return NO;
}

// The top-leading position of a cell, which a merged cell occupies several of.
- (void) _locateCell: (NSGridCell *) cell column: (NSInteger *) column row: (NSInteger *) row {
    NSInteger r = 0;
    for (NSGridRow *candidate in GRID(self)->_rows) {
        NSUInteger c = [ROW(candidate)->_cells indexOfObjectIdenticalTo: cell];
        if (c != NSNotFound) {
            *column = c;
            *row = r;
            return;
        }
        r++;
    }
    *column = *row = NSNotFound;
}

// An element that is NSGridCell.emptyContentView leaves the cell without a content view.
- (void) _applyViews: (NSArray *) views toCells: (NSArray *) cells {
    NSUInteger i = 0;
    for (NSView *view in views) {
        [[cells objectAtIndex: i++] setContentView: view == [NSGridCell emptyContentView] ? nil : view];
    }
}

- (NSGridRow *) addRowWithViews: (NSArray *) views {
    return [self insertRowAtIndex: [self numberOfRows] withViews: views];
}

- (NSGridRow *) insertRowAtIndex: (NSInteger) index withViews: (NSArray *) views {
    if (index < 0 || index > [self numberOfRows])
        [NSException raise: NSRangeException format: @"row insertion index %ld is out of range", (long) index];
    while ((NSInteger) [views count] > [self numberOfColumns])
        [self addColumnWithViews: nil];
    NSGridRow *row = [[[NSGridRow alloc] init] autorelease];
    ROW(row)->_gridView = self;
    for (NSInteger c = 0; c < [self numberOfColumns]; c++)
        [ROW(row)->_cells addObject: [self _newCell]];
    [GRID(self)->_rows insertObject: row atIndex: index];
    [self _applyViews: views toCells: ROW(row)->_cells];
    [self setNeedsLayout: YES];
    return row;
}

- (void) moveRowAtIndex: (NSInteger) fromIndex toIndex: (NSInteger) toIndex {
    checkIndex(fromIndex, [self numberOfRows], "row");
    checkIndex(toIndex, [self numberOfRows], "row");
    NSGridRow *row = [[GRID(self)->_rows objectAtIndex: fromIndex] retain];
    [GRID(self)->_rows removeObjectAtIndex: fromIndex];
    [GRID(self)->_rows insertObject: row atIndex: toIndex];
    [row release];
    [self setNeedsLayout: YES];
}

- (void) removeRowAtIndex: (NSInteger) index {
    checkIndex(index, [self numberOfRows], "row");
    NSGridRow *row = [[GRID(self)->_rows objectAtIndex: index] retain];
    [GRID(self)->_rows removeObjectAtIndex: index];
    ROW(row)->_gridView = nil;
    for (NSGridCell *cell in ROW(row)->_cells)
        if (![self _containsCell: cell])
            [cell _detach];
    [row release];
    [self setNeedsLayout: YES];
}

- (NSGridColumn *) addColumnWithViews: (NSArray *) views {
    return [self insertColumnAtIndex: [self numberOfColumns] withViews: views];
}

- (NSGridColumn *) insertColumnAtIndex: (NSInteger) index withViews: (NSArray *) views {
    if (index < 0 || index > [self numberOfColumns])
        [NSException raise: NSRangeException format: @"column insertion index %ld is out of range", (long) index];
    while ((NSInteger) [views count] > [self numberOfRows])
        [self addRowWithViews: nil];
    NSGridColumn *column = [[[NSGridColumn alloc] init] autorelease];
    COL(column)->_gridView = self;
    [GRID(self)->_columns insertObject: column atIndex: index];
    NSMutableArray *added = [NSMutableArray array];
    for (NSGridRow *row in GRID(self)->_rows) {
        NSGridCell *cell = [self _newCell];
        [ROW(row)->_cells insertObject: cell atIndex: index];
        [added addObject: cell];
    }
    [self _applyViews: views toCells: added];
    [self setNeedsLayout: YES];
    return column;
}

- (void) moveColumnAtIndex: (NSInteger) fromIndex toIndex: (NSInteger) toIndex {
    checkIndex(fromIndex, [self numberOfColumns], "column");
    checkIndex(toIndex, [self numberOfColumns], "column");
    NSGridColumn *column = [[GRID(self)->_columns objectAtIndex: fromIndex] retain];
    [GRID(self)->_columns removeObjectAtIndex: fromIndex];
    [GRID(self)->_columns insertObject: column atIndex: toIndex];
    [column release];
    for (NSGridRow *row in GRID(self)->_rows) {
        NSGridCell *cell = [[ROW(row)->_cells objectAtIndex: fromIndex] retain];
        [ROW(row)->_cells removeObjectAtIndex: fromIndex];
        [ROW(row)->_cells insertObject: cell atIndex: toIndex];
        [cell release];
    }
    [self setNeedsLayout: YES];
}

- (void) removeColumnAtIndex: (NSInteger) index {
    checkIndex(index, [self numberOfColumns], "column");
    NSGridColumn *column = [[GRID(self)->_columns objectAtIndex: index] retain];
    [GRID(self)->_columns removeObjectAtIndex: index];
    COL(column)->_gridView = nil;
    NSMutableArray *removed = [NSMutableArray array];
    for (NSGridRow *row in GRID(self)->_rows) {
        [removed addObject: [ROW(row)->_cells objectAtIndex: index]];
        [ROW(row)->_cells removeObjectAtIndex: index];
    }
    for (NSGridCell *cell in removed)
        if (![self _containsCell: cell])
            [cell _detach];
    [column release];
    [self setNeedsLayout: YES];
}

- (NSGridCellPlacement) xPlacement {
    return GRID(self)->_xPlacement;
}

- (void) setXPlacement: (NSGridCellPlacement) value {
    GRID(self)->_xPlacement = value;
    [self setNeedsLayout: YES];
}

- (NSGridCellPlacement) yPlacement {
    return GRID(self)->_yPlacement;
}

- (void) setYPlacement: (NSGridCellPlacement) value {
    GRID(self)->_yPlacement = value;
    [self setNeedsLayout: YES];
}

- (NSGridRowAlignment) rowAlignment {
    return GRID(self)->_rowAlignment;
}

- (void) setRowAlignment: (NSGridRowAlignment) value {
    GRID(self)->_rowAlignment = value;
    [self setNeedsLayout: YES];
}

- (CGFloat) rowSpacing {
    return GRID(self)->_rowSpacing;
}

- (void) setRowSpacing: (CGFloat) value {
    GRID(self)->_rowSpacing = value;
    [self setNeedsLayout: YES];
}

- (CGFloat) columnSpacing {
    return GRID(self)->_columnSpacing;
}

- (void) setColumnSpacing: (CGFloat) value {
    GRID(self)->_columnSpacing = value;
    [self setNeedsLayout: YES];
}

// Header: the top-leading cell of the range covers it; the other cells become invalid, and only the top-leading
// content view is kept. A merged region is one cell object that every position in it refers to.
- (void) mergeCellsInHorizontalRange: (NSRange) hRange verticalRange: (NSRange) vRange {
    if (hRange.location + hRange.length > (NSUInteger) [self numberOfColumns] ||
        vRange.location + vRange.length > (NSUInteger) [self numberOfRows])
        [NSException raise: NSRangeException format: @"merge range is outside the grid"];
    if (hRange.length == 0 || vRange.length == 0)
        return;
    NSGridCell *keep = [[self cellAtColumnIndex: hRange.location rowIndex: vRange.location] retain];
    NSMutableArray *replaced = [NSMutableArray array];
    for (NSUInteger r = vRange.location; r < NSMaxRange(vRange); r++) {
        NSMutableArray *cells = ROW([self rowAtIndex: r])->_cells;
        for (NSUInteger c = hRange.location; c < NSMaxRange(hRange); c++) {
            NSGridCell *old = [cells objectAtIndex: c];
            if (old != keep) {
                [replaced addObject: old];
                [cells replaceObjectAtIndex: c withObject: keep];
            }
        }
    }
    for (NSGridCell *old in replaced)
        if (![self _containsCell: old])
            [old _detach];
    [keep release];
    [self setNeedsLayout: YES];
}

@end

// The size a content view asks for: its intrinsic size per axis, else its current frame size.
static NSSize contentSize(NSView *view) {
    NSSize size = [view intrinsicContentSize];
    NSSize frame = [view frame].size;
    return NSMakeSize(size.width == NSViewNoIntrinsicMetric ? frame.width : size.width,
                      size.height == NSViewNoIntrinsicMetric ? frame.height : size.height);
}

// Placement of a content extent of `size` in the cell extent [start, start + length) along one axis, laid out
// top-down or left-to-right (leading = low end). `placement` is already resolved; returns NO when unmanaged.
static BOOL place(NSGridCellPlacement placement, CGFloat start, CGFloat length, CGFloat size, CGFloat *originOut,
                  CGFloat *sizeOut) {
    switch (placement) {
    case NSGridCellPlacementNone:
        return NO;
    case NSGridCellPlacementTrailing:
        *originOut = start + length - size;
        *sizeOut = size;
        return YES;
    case NSGridCellPlacementCenter:
        *originOut = start + (length - size) / 2;
        *sizeOut = size;
        return YES;
    case NSGridCellPlacementFill:
        *originOut = start;
        *sizeOut = length;
        return YES;
    default:
        *originOut = start;
        *sizeOut = size;
        return YES;
    }
}

// A cell's placement falls back from the cell to its row/column to the grid. Inherited at the grid level is not
// something the header defines, so it gets the grid's documented default.
static NSGridCellPlacement resolve(NSGridCellPlacement cell, NSGridCellPlacement line, NSGridCellPlacement grid,
                                   NSGridCellPlacement fallback) {
    NSGridCellPlacement p = cell != NSGridCellPlacementInherited ? cell : line;
    if (p == NSGridCellPlacementInherited)
        p = grid;
    return p == NSGridCellPlacementInherited ? fallback : p;
}

@implementation NSGridView (Layout)

// Frame-based layout. Rows run from the top of the bounds, columns from the leading (left) edge. A row's height is
// its fixed height, or the tallest content in it; a column's width likewise. Merged cells span their rows and
// columns but do not take part in sizing. Between adjacent rows the gap is the first row's bottomPadding, the grid's
// rowSpacing and the second row's topPadding, and the same for columns (header comments). A hidden row or column
// has size 0 ("collapse to 0 size") and hides its content views.
- (void) layout {
    [super layout];
    NSArray *rows = GRID(self)->_rows, *columns = GRID(self)->_columns;
    NSUInteger nRows = [rows count], nColumns = [columns count];
    if (nRows == 0 || nColumns == 0)
        return;
    CGFloat *rowHeight = calloc(nRows, sizeof(CGFloat)), *rowTop = calloc(nRows, sizeof(CGFloat));
    CGFloat *colWidth = calloc(nColumns, sizeof(CGFloat)), *colLeft = calloc(nColumns, sizeof(CGFloat));
    @try {
        for (NSUInteger r = 0; r < nRows; r++) {
            NSGridRow *row = [rows objectAtIndex: r];
            for (NSUInteger c = 0; c < nColumns; c++) {
                NSGridCell *cell = [ROW(row)->_cells objectAtIndex: c];
                NSSize span = [self _spanOfCell: cell atColumn: c row: r];
                if (CELL(cell)->_contentView == nil || span.width != 1 || span.height != 1)
                    continue;
                NSSize size = contentSize(CELL(cell)->_contentView);
                if (size.height > rowHeight[r])
                    rowHeight[r] = size.height;
                if (size.width > colWidth[c])
                    colWidth[c] = size.width;
            }
        }
        CGFloat y = 0, x = 0;
        for (NSUInteger r = 0; r < nRows; r++) {
            NSGridRow *row = [rows objectAtIndex: r];
            if (ROW(row)->_hidden)
                rowHeight[r] = 0;
            else if (ROW(row)->_height != NSGridViewSizeForContent)
                rowHeight[r] = ROW(row)->_height;
            if (r > 0)
                y += ROW([rows objectAtIndex: r - 1])->_bottomPadding + GRID(self)->_rowSpacing + ROW(row)->_topPadding;
            rowTop[r] = y;
            y += rowHeight[r];
        }
        for (NSUInteger c = 0; c < nColumns; c++) {
            NSGridColumn *column = [columns objectAtIndex: c];
            if (COL(column)->_hidden)
                colWidth[c] = 0;
            else if (COL(column)->_width != NSGridViewSizeForContent)
                colWidth[c] = COL(column)->_width;
            if (c > 0)
                x += COL([columns objectAtIndex: c - 1])->_trailingPadding + GRID(self)->_columnSpacing +
                     COL(column)->_leadingPadding;
            colLeft[c] = x;
            x += colWidth[c];
        }
        CGFloat boundsHeight = [self bounds].size.height;
        for (NSUInteger r = 0; r < nRows; r++) {
            NSGridRow *row = [rows objectAtIndex: r];
            for (NSUInteger c = 0; c < nColumns; c++) {
                NSGridCell *cell = [ROW(row)->_cells objectAtIndex: c];
                NSView *content = CELL(cell)->_contentView;
                NSSize span = [self _spanOfCell: cell atColumn: c row: r];
                if (content == nil || span.width == 0)
                    continue;
                NSUInteger lastC = c + (NSUInteger) span.width - 1, lastR = r + (NSUInteger) span.height - 1;
                NSGridColumn *column = [columns objectAtIndex: c];
                BOOL hidden = ROW(row)->_hidden || COL(column)->_hidden;
                if (hidden != [content isHidden] && (hidden || CELL(cell)->_hiddenByGrid)) {
                    [content setHidden: hidden];
                    CELL(cell)->_hiddenByGrid = hidden;
                }
                if (hidden)
                    continue;
                NSSize size = contentSize(content);
                NSRect frame = [content frame];
                CGFloat ox, ow, oy, oh;
                NSGridCellPlacement xp = resolve(CELL(cell)->_xPlacement, COL(column)->_xPlacement,
                                                 GRID(self)->_xPlacement, NSGridCellPlacementLeading);
                NSGridCellPlacement yp = resolve(CELL(cell)->_yPlacement, ROW(row)->_yPlacement,
                                                 GRID(self)->_yPlacement, NSGridCellPlacementBottom);
                if (place(xp, colLeft[c], colLeft[lastC] + colWidth[lastC] - colLeft[c], size.width, &ox, &ow)) {
                    frame.origin.x = ox;
                    frame.size.width = ow;
                }
                if (place(yp, rowTop[r], rowTop[lastR] + rowHeight[lastR] - rowTop[r], size.height, &oy, &oh)) {
                    frame.size.height = oh;
                    frame.origin.y = [self isFlipped] ? oy : boundsHeight - oy - oh;
                }
                if (!NSEqualRects(frame, [content frame]))
                    [content setFrame: frame];
            }
        }
    } @finally {
        free(rowHeight);
        free(rowTop);
        free(colWidth);
        free(colLeft);
    }
}

// Columns and rows a merged cell covers, counted from its top-leading position (merged regions are rectangles);
// zero for the other positions of a merged cell.
- (NSSize) _spanOfCell: (NSGridCell *) cell atColumn: (NSUInteger) c row: (NSUInteger) r {
    NSArray *rows = GRID(self)->_rows;
    if ((c > 0 && [ROW([rows objectAtIndex: r])->_cells objectAtIndex: c - 1] == cell) ||
        (r > 0 && [ROW([rows objectAtIndex: r - 1])->_cells objectAtIndex: c] == cell))
        return NSZeroSize;
    NSUInteger w = 1, h = 1, nColumns = [GRID(self)->_columns count];
    while (c + w < nColumns && [ROW([rows objectAtIndex: r])->_cells objectAtIndex: c + w] == cell)
        w++;
    while (r + h < [rows count] && [ROW([rows objectAtIndex: r + h])->_cells objectAtIndex: c] == cell)
        h++;
    return NSMakeSize(w, h);
}

@end

@implementation NSGridRow

- (instancetype) init {
    if ((self = [super init]) != nil)
        ROW(self)->_cells = [[NSMutableArray alloc] init];
    return self;
}

- (instancetype) initWithCoder: (NSCoder *) coder {
    (void) coder;
    return [self init];
}

- (void) encodeWithCoder: (NSCoder *) coder {
    (void) coder;
}

- (void) dealloc {
    [ROW(self)->_cells release];
    NS_EXTRA_FREE(NSGridRow, self);
    [super dealloc];
}

- (NSGridView *) gridView {
    return ROW(self)->_gridView;
}

- (NSInteger) numberOfCells {
    return [ROW(self)->_cells count];
}

- (NSGridCell *) cellAtIndex: (NSInteger) index {
    checkIndex(index, [ROW(self)->_cells count], "cell");
    return [ROW(self)->_cells objectAtIndex: index];
}

- (void) mergeCellsInRange: (NSRange) range {
    NSGridView *grid = ROW(self)->_gridView;
    if (grid != nil)
        [grid mergeCellsInHorizontalRange: range verticalRange: NSMakeRange([grid indexOfRow: self], 1)];
}

#define ROW_PROPERTY(type, getter, setter, ivar) \
    - (type) getter { return ROW(self)->ivar; } \
    - (void) setter: (type) value { ROW(self)->ivar = value; [ROW(self)->_gridView setNeedsLayout: YES]; }

ROW_PROPERTY(NSGridCellPlacement, yPlacement, setYPlacement, _yPlacement)
ROW_PROPERTY(NSGridRowAlignment, rowAlignment, setRowAlignment, _rowAlignment)
ROW_PROPERTY(CGFloat, height, setHeight, _height)
ROW_PROPERTY(CGFloat, topPadding, setTopPadding, _topPadding)
ROW_PROPERTY(CGFloat, bottomPadding, setBottomPadding, _bottomPadding)

- (BOOL) isHidden {
    return ROW(self)->_hidden;
}

- (void) setHidden: (BOOL) hidden {
    ROW(self)->_hidden = hidden;
    [ROW(self)->_gridView setNeedsLayout: YES];
}

@end

@implementation NSGridColumn

- (instancetype) initWithCoder: (NSCoder *) coder {
    (void) coder;
    return [self init];
}

- (void) encodeWithCoder: (NSCoder *) coder {
    (void) coder;
}

- (void) dealloc {
    NS_EXTRA_FREE(NSGridColumn, self);
    [super dealloc];
}

- (NSGridView *) gridView {
    return COL(self)->_gridView;
}

- (NSInteger) numberOfCells {
    return [COL(self)->_gridView numberOfRows];
}

- (NSGridCell *) cellAtIndex: (NSInteger) index {
    NSGridView *grid = COL(self)->_gridView;
    checkIndex(index, [grid numberOfRows], "cell");
    return [grid cellAtColumnIndex: [grid indexOfColumn: self] rowIndex: index];
}

- (void) mergeCellsInRange: (NSRange) range {
    NSGridView *grid = COL(self)->_gridView;
    if (grid != nil)
        [grid mergeCellsInHorizontalRange: NSMakeRange([grid indexOfColumn: self], 1) verticalRange: range];
}

#define COL_PROPERTY(type, getter, setter, ivar) \
    - (type) getter { return COL(self)->ivar; } \
    - (void) setter: (type) value { COL(self)->ivar = value; [COL(self)->_gridView setNeedsLayout: YES]; }

COL_PROPERTY(NSGridCellPlacement, xPlacement, setXPlacement, _xPlacement)
COL_PROPERTY(CGFloat, width, setWidth, _width)
COL_PROPERTY(CGFloat, leadingPadding, setLeadingPadding, _leadingPadding)
COL_PROPERTY(CGFloat, trailingPadding, setTrailingPadding, _trailingPadding)

- (BOOL) isHidden {
    return COL(self)->_hidden;
}

- (void) setHidden: (BOOL) hidden {
    COL(self)->_hidden = hidden;
    [COL(self)->_gridView setNeedsLayout: YES];
}

@end

@implementation NSGridCell

- (instancetype) initWithCoder: (NSCoder *) coder {
    (void) coder;
    return [self init];
}

- (void) encodeWithCoder: (NSCoder *) coder {
    (void) coder;
}

- (void) dealloc {
    [CELL(self)->_contentView release];
    [CELL(self)->_customPlacementConstraints release];
    NS_EXTRA_FREE(NSGridCell, self);
    [super dealloc];
}

// A cell that left its grid keeps its content view but no longer shows it there.
- (void) _detach {
    NSView *content = CELL(self)->_contentView;
    NSGridView *grid = CELL(self)->_gridView;
    if (content != nil && grid != nil && [content superview] == grid)
        [content removeFromSuperview];
    CELL(self)->_gridView = nil;
}

+ (NSView *) emptyContentView {
    static NSView *marker;
    @synchronized(self) {
        if (marker == nil)
            marker = [[NSView alloc] initWithFrame: NSZeroRect];
    }
    return marker;
}

- (NSView *) contentView {
    return CELL(self)->_contentView;
}

- (void) setContentView: (NSView *) view {
    NSView *old = CELL(self)->_contentView;
    NSGridView *grid = CELL(self)->_gridView;
    if (view == old)
        return;
    if (old != nil && grid != nil && [old superview] == grid)
        [old removeFromSuperview];
    CELL(self)->_contentView = [view retain];
    [old release];
    CELL(self)->_hiddenByGrid = NO;
    if (view != nil && grid != nil)
        [grid addSubview: view];
    [grid setNeedsLayout: YES];
}

- (NSGridRow *) row {
    NSGridView *grid = CELL(self)->_gridView;
    NSInteger c, r;
    [grid _locateCell: self column: &c row: &r];
    return grid != nil && r != NSNotFound ? [grid rowAtIndex: r] : nil;
}

- (NSGridColumn *) column {
    NSGridView *grid = CELL(self)->_gridView;
    NSInteger c, r;
    [grid _locateCell: self column: &c row: &r];
    return grid != nil && c != NSNotFound ? [grid columnAtIndex: c] : nil;
}

#define CELL_PROPERTY(type, getter, setter, ivar) \
    - (type) getter { return CELL(self)->ivar; } \
    - (void) setter: (type) value { CELL(self)->ivar = value; [CELL(self)->_gridView setNeedsLayout: YES]; }

CELL_PROPERTY(NSGridCellPlacement, xPlacement, setXPlacement, _xPlacement)
CELL_PROPERTY(NSGridCellPlacement, yPlacement, setYPlacement, _yPlacement)
CELL_PROPERTY(NSGridRowAlignment, rowAlignment, setRowAlignment, _rowAlignment)

// Stored only: there is no constraint-based layout here, so nothing activates them.
- (NSArray *) customPlacementConstraints {
    return CELL(self)->_customPlacementConstraints;
}

- (void) setCustomPlacementConstraints: (NSArray *) constraints {
    NSArray *copy = [constraints copy];
    [CELL(self)->_customPlacementConstraints release];
    CELL(self)->_customPlacementConstraints = copy;
}

@end
