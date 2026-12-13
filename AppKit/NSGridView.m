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
@end

@interface NSGridCell (Model)
- (void) _detach;
@end

@implementation NSGridView

- (instancetype) initWithCoder: (NSCoder *) coder {
    return [super initWithCoder: coder];
}

- (void) encodeWithCoder: (NSCoder *) coder {
    [super encodeWithCoder: coder];
}

- (NSMethodSignature *) methodSignatureForSelector: (SEL) aSelector {
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void) forwardInvocation: (NSInvocation *) anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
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
