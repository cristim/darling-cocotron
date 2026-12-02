/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
                 2009 Markus Hitter <mah@jump-ing.de>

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

#import "NSKeyValueBinding/NSKVOBinder.h"
#import "NSKeyValueBinding/NSMultipleValueBinder.h"
#import <AppKit/AppKit.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSTableCornerView.h>
#import <AppKit/NSTableCellView.h>
#import <AppKit/NSImageView.h>
#import <Foundation/NSKeyedArchiver.h>
#import <objc/runtime.h>

NSString *const NSTableViewSelectionIsChangingNotification =
        @"NSTableViewSelectionIsChangingNotification";
NSString *const NSTableViewSelectionDidChangeNotification =
        @"NSTableViewSelectionDidChangeNotification";
NSString *const NSTableViewColumnDidMoveNotification =
        @"NSTableViewColumnDidMoveNotification";
NSString *const NSTableViewColumnDidResizeNotification =
        @"NSTableViewColumnDidResizeNotification";

NSString *const NSTableViewRowViewKey = @"NSTableViewRowViewKey";

// Private: AppKit exports this name but no public header declares it. GUESS: a notification name, with the
// value following the public notifications above (the name itself).
extern NSString *const NSTableViewCurrentRowSizeStyleDidChange;
NSString *const NSTableViewCurrentRowSizeStyleDidChange = @"NSTableViewCurrentRowSizeStyleDidChange";

const CGFloat NSTableViewDefaultRowHeight = 16.0f;

@interface NSTableView (NSTableView_notifications)

- (BOOL) delegateShouldSelectTableColumn: (NSTableColumn *) tableColumn;
- (BOOL) delegateShouldSelectRow: (NSInteger) row;
- (BOOL) delegateShouldEditTableColumn: (NSTableColumn *) tableColumn
                                   row: (NSInteger) row;
- (BOOL) delegateSelectionShouldChange;
- (void) noteSelectionIsChanging;
- (void) noteSelectionDidChange;
- (void) noteColumnDidResizeWithOldWidth: (CGFloat) oldWidth;
- (BOOL) dataSourceCanSetObjectValue;
- (void) dataSourceSetObjectValue: object
                   forTableColumn: (NSTableColumn *) tableColumn
                              row: (NSInteger) row;

@end

@implementation NSTableView

- (id) _replacementKeyPathForBinding: (id) binding {
    if ([binding isEqual: @"selectionIndexes"])
        return @"selectedRowIndexes";
    return [super _replacementKeyPathForBinding: binding];
}

+ (Class) _binderClassForBinding: (id) binding {
    if ([binding isEqual: @"content"])
        return [_NSTableViewContentBinder class];
    return [_NSKVOBinder class];
}

- (void) _boundValuesChanged {
    [_tableColumns makeObjectsPerformSelector: @selector(_boundValuesChanged)];
    [self reloadData];
}

- (void) _establishBindingsWithDestinationIfUnbound: (id) destination {
    // this method is called after table column bindings have been established.
    // if the table view doesn't have any bindings at this point, it needs to
    // have its content, sortDescriptors and selectedIndexes bindings
    // established
    if ([[self _allUsedBinders] count] == 0) {
        [self bind: @"content"
                   toObject: destination
                withKeyPath: @"arrangedObjects"
                    options: nil];
        [self bind: @"sortDescriptors"
                   toObject: destination
                withKeyPath: @"sortDescriptors"
                    options: nil];
        [self bind: @"selectionIndexes"
                   toObject: destination
                withKeyPath: @"selectionIndexes"
                    options: nil];
    }
}

- (void) encodeWithCoder: (NSCoder *) coder {
    NSUnimplementedMethod();
}

- initWithCoder: (NSCoder *) coder {
    [super initWithCoder: coder];

    if ([coder allowsKeyedCoding]) {
        NSKeyedUnarchiver *keyed = (NSKeyedUnarchiver *) coder;
        unsigned flags = [keyed decodeIntForKey: @"NSTvFlags"];

        _headerView = [[keyed decodeObjectForKey: @"NSHeaderView"] retain];
        [_headerView setTableView: self];
        _cornerView = [[keyed decodeObjectForKey: @"NSCornerView"] retain];
        _tableColumns = [[NSMutableArray alloc]
                initWithArray: [keyed decodeObjectForKey: @"NSTableColumns"]];
        [_tableColumns makeObjectsPerformSelector: @selector(setTableView:)
                                       withObject: self];
        _backgroundColor =
                [[keyed decodeObjectForKey: @"NSBackgroundColor"] retain];
        _gridColor = [[keyed decodeObjectForKey: @"NSGridColor"] retain];
        _rowHeightsCount = 0;
        _rowHeights = NULL;
        _standardRowHeight = [keyed decodeFloatForKey: @"NSRowHeight"];
        _allowsColumnReordering = (flags & 0x80000000) ? YES : NO;
        _allowsColumnResizing = (flags & 0x40000000) ? YES : NO;
        _autoresizesAllColumnsToFit = (flags & 0x00008000) ? YES : NO;
        _allowsMultipleSelection = (flags & 0x08000000) ? YES : NO;
        _allowsEmptySelection = (flags & 0x10000000) ? YES : NO;
        _allowsColumnSelection = (flags & 0x04000000) ? YES : NO;
        _intercellSpacing = NSMakeSize(3.0, 2.0);
        _selectedRowIndexes = [[NSIndexSet alloc] init];
        _selectedColumns = [[NSMutableArray alloc] init];
        _prototypeViews = [[NSMutableDictionary alloc] init];
        _reusableViews = [[NSMutableDictionary alloc] init];
        _activeRowViews = [[NSMutableArray alloc] init];
        _editedColumn = -1;
        _editedRow = -1;
        _numberOfRows = -1;
        _draggingRow = -1;
        _draggingSourceMaskLocal = NSDragOperationEvery;
        _draggingSourceMaskNonLocal = NSDragOperationNone;
        // Nibs archive "every operation" as -1; NSDragOperationEvery is 32 bits wide here.
        if ([keyed containsValueForKey: @"NSDraggingSourceMaskForLocal"])
            _draggingSourceMaskLocal = (NSDragOperation) [keyed
                    decodeIntegerForKey: @"NSDraggingSourceMaskForLocal"] &
                    NSDragOperationEvery;
        if ([keyed containsValueForKey: @"NSDraggingSourceMaskForNonLocal"])
            _draggingSourceMaskNonLocal = (NSDragOperation) [keyed
                    decodeIntegerForKey: @"NSDraggingSourceMaskForNonLocal"] &
                    NSDragOperationEvery;

        // row background and grid attributes for OS X >= 10.3
        _alternatingRowBackground = (flags & 0x00800000) ? YES : NO;
        _floatsGroupRows = YES;
        if ([keyed containsValueForKey: @"NSGridStyleMask"])
            _gridStyleMask = [keyed decodeIntForKey: @"NSGridStyleMask"];
        else
            _gridStyleMask = NSTableViewGridNone;
    } else {
        _selectedRowIndexes = [[NSIndexSet alloc] init];
        _selectedColumns = [[NSMutableArray alloc] init];
        _prototypeViews = [[NSMutableDictionary alloc] init];
        _reusableViews = [[NSMutableDictionary alloc] init];
        _activeRowViews = [[NSMutableArray alloc] init];
        _editedColumn = -1;
        _editedRow = -1;
        _numberOfRows = -1;
        _draggingRow = -1;
        _intercellSpacing = NSMakeSize(3.0, 2.0);
        _standardRowHeight = 16.0;
        _allowsColumnReordering = YES;
        _allowsColumnResizing = YES;
        _autoresizesAllColumnsToFit = YES;

        id headerView = nil, cornerView = nil, cols = nil;
        id bgColor = nil, gridColor = nil;
        float spacingW = 3.0, spacingH = 2.0, rowH = 16.0;
        SEL action = NULL, doubleAction = NULL;
        int flags = 0;

        // GUESS (rung 6): NeXT/OpenStep typedstream layout and flag bitmasks for NSTableView
        @try {
            [coder decodeValuesOfObjCTypes: "@@@ff@@f::i",
                                            &headerView, &cornerView, &cols,
                                            &spacingW, &spacingH,
                                            &bgColor, &gridColor,
                                            &rowH,
                                            &action, &doubleAction,
                                            &flags];
            _dataSource = [coder decodeObject];
            id aDelegate = [coder decodeObject];
            _target = [coder decodeObject];
            [self setDelegate: aDelegate];
        } @catch (id ex) {
            // Ignore decoding mismatch
        }

        _headerView = headerView;
        [_headerView setTableView: self];
        _cornerView = cornerView;
        if ([cols isKindOfClass: [NSArray class]]) {
            _tableColumns = [cols mutableCopy];
        } else {
            _tableColumns = [[NSMutableArray alloc] init];
        }
        [cols release];
        [_tableColumns makeObjectsPerformSelector: @selector(setTableView:) withObject: self];

        _intercellSpacing = NSMakeSize(spacingW, spacingH);
        _backgroundColor = bgColor;
        _gridColor = gridColor;
        _standardRowHeight = rowH > 0 ? rowH : 16.0;
        _action = action;
        _doubleAction = doubleAction;

        _allowsColumnReordering = (flags & 0x80000000) ? YES : NO;
        _allowsColumnResizing = (flags & 0x40000000) ? YES : NO;
        _autoresizesAllColumnsToFit = (flags & 0x00008000) ? YES : NO;
        _allowsMultipleSelection = (flags & 0x08000000) ? YES : NO;
        _allowsEmptySelection = (flags & 0x10000000) ? YES : NO;
        _allowsColumnSelection = (flags & 0x04000000) ? YES : NO;
    }
    return self;
}

- initWithFrame: (NSRect) frame {
    [super initWithFrame: frame];
    _rowHeightsCount = 0;
    _rowHeights = NULL;
    _standardRowHeight = NSTableViewDefaultRowHeight;
    _intercellSpacing = NSMakeSize(3.0, 2.0);
    _selectedRowIndexes = [[NSIndexSet alloc] init];
    _selectedColumns = [[NSMutableArray alloc] init];
    _prototypeViews = [[NSMutableDictionary alloc] init];
    _reusableViews = [[NSMutableDictionary alloc] init];
    _activeRowViews = [[NSMutableArray alloc] init];
    _editedColumn = -1;
    _editedRow = -1;
    _numberOfRows = -1;
    _draggingRow = -1;
    _draggingSourceMaskLocal = NSDragOperationEvery;
    _draggingSourceMaskNonLocal = NSDragOperationNone;

    _allowsColumnReordering = YES;
    _allowsColumnResizing = YES;
    _autoresizesAllColumnsToFit =
            NO; // the default isn't actually given in the spec, but this seems
                // more like default behavior
    _allowsMultipleSelection = NO;
    _allowsEmptySelection = YES;
    _allowsColumnSelection = YES;

    _headerView = [[NSTableHeaderView alloc]
            initWithFrame: NSMakeRect(0, 0, [self bounds].size.width,
                                      _standardRowHeight +
                                              _intercellSpacing.height)];
    [_headerView setTableView: self];

    _cornerView = [[NSTableCornerView alloc]
            initWithFrame: NSMakeRect(0, 0, _standardRowHeight,
                                      _standardRowHeight)];

    _tableColumns = [[NSMutableArray alloc] init];
    _backgroundColor = [[NSColor controlBackgroundColor] retain];
    _gridColor = [[NSColor gridColor] retain];

    // row background and grid attributes for OS X >= 10.3
    _alternatingRowBackground = NO;
    _gridStyleMask = NSTableViewGridNone;
    _floatsGroupRows = YES;

    return self;
}

- (void) dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    NSZoneFree(NULL, _rowHeights);
    [_headerView release];
    [_cornerView release];
    [_tableColumns release];
    [_backgroundColor release];
    [_gridColor release];
    [_selectedRowIndexes release];
    [_selectedColumns release];
    [_sortDescriptors release];
    [_prototypeViews release];
    [_reusableViews release];
    [_activeRowViews release];
    [super dealloc];
}

- target {
    return _target;
}

- (SEL) action {
    return _action;
}

- (SEL) doubleAction {
    return _doubleAction;
}

- (id) doubleClickTarget {
    return [self target];
}

- (void) setDoubleClickTarget: (id) target {
    [self setTarget: target];
}

- (SEL) doubleClickAction {
    return [self doubleAction];
}

- (void) setDoubleClickAction: (SEL) action {
    [self setDoubleAction: action];
}

- dataSource {
    return _dataSource;
}

- delegate {
    return _delegate;
}

- (NSView *) headerView {
    return _headerView;
}

- (NSView *) cornerView {
    return [[_cornerView retain] autorelease];
}

- (CGFloat) rowHeight {
    return _standardRowHeight;
}

- (NSSize) intercellSpacing {
    return _intercellSpacing;
}

- (NSColor *) backgroundColor {
    return _backgroundColor;
}

- (NSColor *) gridColor {
    return _gridColor;
}

- (NSString *) autosaveName {
    NSUnimplementedMethod();
    return nil;
}

// deprecated in OS X >= 10.3
// use gridStyleMask instead
- (BOOL) drawsGrid {
    return _gridStyleMask != NSTableViewGridNone;
}

- (NSTableViewSelectionHighlightStyle) selectionHighlightStyle {
    return _selectionHighlightStyle;
}

- (BOOL) floatsGroupRows {
    return _floatsGroupRows;
}

- (BOOL) usesAutomaticRowHeights {
    return _usesAutomaticRowHeights;
}

- (void) setUsesAutomaticRowHeights: (BOOL) value {
    _usesAutomaticRowHeights = value;
}

- (NSTableViewRowSizeStyle) rowSizeStyle {
    return _rowSizeStyle;
}

// Darling has no sidebar size setting; Medium is macOS's out-of-the-box choice.
- (NSTableViewRowSizeStyle) effectiveRowSizeStyle {
    if (_rowSizeStyle == NSTableViewRowSizeStyleDefault)
        return NSTableViewRowSizeStyleMedium;
    return _rowSizeStyle;
}

- (BOOL) allowsColumnReordering {
    return _allowsColumnReordering;
}

- (BOOL) allowsColumnResizing {
    return _allowsColumnResizing;
}

- (BOOL) autoresizesAllColumnsToFit {
    return _autoresizesAllColumnsToFit;
}

- (BOOL) allowsMultipleSelection {
    return _allowsMultipleSelection;
}

- (BOOL) allowsEmptySelection {
    return _allowsEmptySelection;
}

- (BOOL) allowsColumnSelection {
    return _allowsColumnSelection;
}

- (BOOL) allowsTypeSelect {
    return _allowsTypeSelect;
}

- (BOOL) autosaveTableColumns {
    NSUnimplementedMethod();
    return NO;
}

// row background and grid attributes for OS X >= 10.3
- (BOOL) usesAlternatingRowBackgroundColors {
    return _alternatingRowBackground;
}

- (unsigned int) gridStyleMask {
    return _gridStyleMask;
}

- (NSInteger) numberOfRows {

    if (_numberOfRows < 0) {
        id binding = [self _binderForBinding: @"content"];

        if (binding)
            _numberOfRows = [binding numberOfRows];

        if (_numberOfRows < 0) {
            if (_dataSource == nil)
                _numberOfRows = 0;
            else {
                if ([_dataSource respondsToSelector: @selector
                                 (numberOfRowsInTableView:)] == YES)
                    _numberOfRows = [_dataSource numberOfRowsInTableView: self];
                else {
                    // Apple AppKit only logs here, so we do the same.
                    NSLog(@"data source %@ does not respond to "
                          @"numberOfRowsInTableView:",
                          _dataSource);
                    _numberOfRows = 0;
                }
            }
        }
    }

    return _numberOfRows;
}

- (NSUInteger) numberOfColumns {
    return [_tableColumns count];
}

- (NSArray *) tableColumns {
    return _tableColumns;
}

- (NSInteger) columnWithIdentifier: (id) identifier {
    NSEnumerator *tableColumnEnumerator = [_tableColumns objectEnumerator];
    NSTableColumn *column;

    NSInteger idx = 0;
    while ((column = [tableColumnEnumerator nextObject]) != nil) {
        if ([[column identifier] isEqual: identifier])
            return idx;

        idx++;
    }

    return -1;
}

- (NSTableColumn *) tableColumnWithIdentifier: identifier {
    NSEnumerator *tableColumnEnumerator = [_tableColumns objectEnumerator];
    NSTableColumn *column;

    while ((column = [tableColumnEnumerator nextObject]) != nil)
        if ([[column identifier] isEqual: identifier])
            return column;

    return nil;
}

// Apple gives no heights for the small, medium and large styles; use the line
// height of the system font for the matching control size.
static CGFloat styledRowHeight(NSTableViewRowSizeStyle style) {
    NSControlSize size = NSControlSizeRegular;

    if (style == NSTableViewRowSizeStyleSmall)
        size = NSControlSizeSmall;
    else if (style == NSTableViewRowSizeStyleLarge)
        size = NSControlSizeLarge;
    return [[NSFont systemFontOfSize: [NSFont systemFontSizeForControlSize: size]]
            defaultLineHeightForFont];
}

- (CGFloat) _effectiveRowHeight {
    return _rowSizeStyle == NSTableViewRowSizeStyleCustom ? _standardRowHeight
                                                          : _styledRowHeight;
}

static CGFloat rowHeightAtIndex(NSTableView *self, NSInteger index) {
    if (index < self->_rowHeightsCount)
        return self->_rowHeights[index];

    return [self _effectiveRowHeight];
}

- (NSSize) intrinsicContentSize {
    // A scroll view's document view is sized by the scroll view; reporting its full content size would let layout grow the window to fit every row.
    if ([self enclosingScrollView] != nil)
        return NSMakeSize(NSViewNoIntrinsicMetric, NSViewNoIntrinsicMetric);
    NSInteger numberOfRows = [self numberOfRows];
    if (numberOfRows == 0)
        return NSMakeSize(NSViewNoIntrinsicMetric, NSViewNoIntrinsicMetric);
    CGFloat width = 0.;
    NSInteger i, count = [_tableColumns count];
    for (i = 0; i < count; i++)
        width += [[_tableColumns objectAtIndex: i] width] + _intercellSpacing.width;
    CGFloat height = 0.;
    for (i = 0; i < numberOfRows; i++)
        height += rowHeightAtIndex(self, i) + _intercellSpacing.height;
    return NSMakeSize(width, height);
}

- (NSRect) rectOfRow: (NSInteger) row {
    NSRect rect = _bounds;
    NSInteger i, count;

    if (row < 0 || row >= [self numberOfRows]) {
        return NSZeroRect;
    }

    rect.origin.x = 0.;
    rect.origin.y = 0.;
    for (i = 0; i < row; i++)
        rect.origin.y += rowHeightAtIndex(self, i) + _intercellSpacing.height;

    rect.size.width = 0.;
    count = [_tableColumns count];
    for (i = 0; i < count; i++)
        rect.size.width += [[_tableColumns objectAtIndex: i] width] +
                           _intercellSpacing.width;
    rect.size.height = rowHeightAtIndex(self, row) + _intercellSpacing.height;

    return rect;
}

- (NSRect) rectOfColumn: (NSInteger) column {
    NSInteger numberOfRows = [self numberOfRows];
    NSRect rect = _bounds;
    NSInteger i;

    if (column < 0 || column >= [_tableColumns count]) {
        [NSException raise: NSInternalInconsistencyException
                    format: @"rectOfColumn: invalid index %ld (valid {%d, %lu})",
                            (long) column, 0, (unsigned long) [_tableColumns count]];
    }

    rect.origin.x = 0.;
    for (i = 0; i < column; i++)
        rect.origin.x += [[_tableColumns objectAtIndex: i] width] +
                         _intercellSpacing.width;
    rect.origin.y = 0.;

    rect.size.width = [[_tableColumns objectAtIndex: column] width] +
                      _intercellSpacing.width;
    rect.size.height = 0.;
    for (i = 0; i < numberOfRows; i++)
        rect.size.height +=
                rowHeightAtIndex(self, i) + _intercellSpacing.height;
    rect.size.height =
            MAX(rect.size.height, [[self superview] bounds].size.height);

    return rect;
}

- (NSRange) rowsInRect: (NSRect) rect {
    NSRange range = NSMakeRange(0, 0);
    NSInteger numberOfRows = [self numberOfRows];
    NSInteger i;
    CGFloat height = 0.;

    for (i = 0; i < numberOfRows; i++) {
        if (height + rowHeightAtIndex(self, i) + _intercellSpacing.height >
            rect.origin.y)
            break;
        else
            height += rowHeightAtIndex(self, i) + _intercellSpacing.height;
    }
    if (i < numberOfRows) {
        range.location = i;

        for (; i < numberOfRows; i++) {
            if (height > rect.origin.y + rect.size.height)
                break;
            else
                height += rowHeightAtIndex(self, i) + _intercellSpacing.height;
        }
        if (i < numberOfRows)
            range.length = i - range.location + 1;
        else
            range.length = numberOfRows - range.location;
    }

    return range; // returns 0,0 if not found, not NSNotFound
}

- (NSRange) columnsInRect: (NSRect) rect {
    NSRange range = NSMakeRange(0, 0);
    NSInteger numberOfColumns = [self numberOfColumns];
    NSInteger i;
    CGFloat width = 0.;

    for (i = 0; i < numberOfColumns; i++) {
        width += [[_tableColumns objectAtIndex: i] width] +
                 _intercellSpacing.width;

        if (width > rect.origin.x)
            break;
    }
    if (i < numberOfColumns) {
        range.location = i;

        for (; i < numberOfColumns; i++) {
            if (width > rect.origin.x + rect.size.width)
                break;

            width += [[_tableColumns objectAtIndex: i] width] +
                     _intercellSpacing.width;
        }
        if (i < numberOfColumns)
            range.length = i - range.location + 1;
        else
            range.length = numberOfColumns - range.location;
    }

    return range; // returns 0,0 if not found, not NSNotFound
}

- (NSInteger) rowAtPoint: (NSPoint) point {
    NSInteger row = -1;
    NSRange range;

    range = [self rowsInRect: NSMakeRect(point.x, point.y, 0., 0.)];
    if (range.length != 0)
        row = range.location;

    return row;
}

- (NSInteger) columnAtPoint: (NSPoint) point {
    NSInteger column = -1;
    NSRange range;

    range = [self columnsInRect: NSMakeRect(point.x, point.y, 0., 0.)];
    if (range.length != 0)
        column = range.location;

    return column;
}

- (NSRect) frameOfCellAtColumn: (NSInteger) column row: (NSInteger) row {
    NSRect frame;
    NSInteger i;

    if (column < 0 || column > [self numberOfColumns] || row < 0 ||
        row > [self numberOfRows])
        return NSZeroRect;

    frame.origin.x = 0.;
    for (i = 0; i < column; i++)
        frame.origin.x += [[_tableColumns objectAtIndex: i] width] +
                          _intercellSpacing.width;

    frame.origin.y = 0.;
    for (i = 0; i < row; i++)
        frame.origin.y += rowHeightAtIndex(self, i) + _intercellSpacing.height;

    frame.size.width = [[_tableColumns objectAtIndex: column] width] +
                       _intercellSpacing.width;
    frame.size.height = rowHeightAtIndex(self, row) + _intercellSpacing.height;

    return frame;
}

- (void) setTarget: target {
    _target = target;
}

- (void) setAction: (SEL) action {
    _action = action;
}

- (void) setDoubleAction: (SEL) action {
    _doubleAction = action;
}

- (void) setDataSource: dataSource {
    [self _discardCellViews];
    _dataSource = dataSource;
    [self tile]; // documented
}

- (void) setDelegate: delegate {
    [self _discardCellViews];
    struct {
        NSString *name;
        SEL selector;
    } notes[] = {{NSTableViewSelectionDidChangeNotification,
                  @selector(tableViewSelectionDidChange:)},
                 {NSTableViewColumnDidMoveNotification,
                  @selector(tableViewColumnDidMove:)},
                 {NSTableViewColumnDidResizeNotification,
                  @selector(tableViewColumnDidResize:)},
                 {NSTableViewSelectionIsChangingNotification,
                  @selector(tableViewSelectionIsChanging:)},
                 {nil, NULL}};
    NSInteger i;

    if (_delegate != nil)
        for (i = 0; notes[i].name != nil; ++i)
            [[NSNotificationCenter defaultCenter] removeObserver: _delegate
                                                            name: notes[i].name
                                                          object: self];

    _delegate = delegate;

    for (i = 0; notes[i].name != nil; ++i)
        if ([_delegate respondsToSelector: notes[i].selector])
            [[NSNotificationCenter defaultCenter] addObserver: _delegate
                                                     selector: notes[i].selector
                                                         name: notes[i].name
                                                       object: self];
}

- (void) setHeaderView: (NSTableHeaderView *) headerView {
    [headerView retain];
    [_headerView release];
    _headerView = headerView;
    [_headerView setTableView: self];
    [[self enclosingScrollView] tile];
}

- (void) setCornerView: (NSView *) view {
    [view retain];
    [_cornerView release];
    _cornerView = view;
    [[self enclosingScrollView] tile];
}

- (void) setRowHeight: (CGFloat) height {
    if (height > 0.)
        _standardRowHeight = height;
    else
        // Cocoa doesn't even NSLog() here, instead the table isn't drawn.
        _standardRowHeight = 0.;

    // -tile refreshes every row's height, asking the delegate again.
    [self tile];
}

- (void) setIntercellSpacing: (NSSize) size {
    _intercellSpacing = size;
    [self setNeedsDisplay: YES];
}

- (void) setBackgroundColor: (NSColor *) color {
    color = [color retain];
    [_backgroundColor release];
    _backgroundColor = color;
}

- (void) setGridColor: (NSColor *) color {
    color = [color retain];
    [_gridColor release];
    _gridColor = color;
}

- (void) setAutosaveName: (NSString *) name {
    NSUnimplementedMethod();
}

// deprecated in OS X >= 10.3
// use setGridStyleMask instead
- (void) setDrawsGrid: (BOOL) flag {
    if (flag)
        _gridStyleMask = NSTableViewSolidVerticalGridLineMask |
                         NSTableViewSolidHorizontalGridLineMask;
    else
        _gridStyleMask = NSTableViewGridNone;
}

- (void) setAllowsColumnReordering: (BOOL) flag {
    _allowsColumnReordering = flag;
}

- (void) setAllowsColumnResizing: (BOOL) flag {
    _allowsColumnResizing = flag;
}

- (void) setAutoresizesAllColumnsToFit: (BOOL) flag {
    _autoresizesAllColumnsToFit = flag;
}

- (void) setAllowsMultipleSelection: (BOOL) flag {
    _allowsMultipleSelection = flag;
}

- (void) setAllowsEmptySelection: (BOOL) flag {
    _allowsEmptySelection = flag;
}

- (void) setAllowsColumnSelection: (BOOL) flag {
    _allowsColumnSelection = flag;
}

- (void) setAllowsTypeSelect: (BOOL) flag {
    _allowsTypeSelect = flag;
}

- (void) setAutosaveTableColumns: (BOOL) flag {
    NSUnimplementedMethod();
}

// row background and grid attributes for OS X >= 10.3
- (void) setUsesAlternatingRowBackgroundColors: (BOOL) flag {
    _alternatingRowBackground = flag;
}

- (void) setGridStyleMask: (unsigned int) gridStyle {
    _gridStyleMask = gridStyle;
    [self setNeedsDisplay: YES];
}

- (void) setSelectionHighlightStyle: (NSTableViewSelectionHighlightStyle) value
{
    _selectionHighlightStyle = value;
    [self setNeedsDisplay: YES];
}

- (void) setFloatsGroupRows: (BOOL) flag {
    _floatsGroupRows = flag;
}

- (void) setRowSizeStyle: (NSTableViewRowSizeStyle) style {
    _rowSizeStyle = style;
    if (style != NSTableViewRowSizeStyleCustom)
        _styledRowHeight = styledRowHeight([self effectiveRowSizeStyle]);
    [self tile];
}

// the appkit dox are pretty vague on these two. should they trigger a redraw or
// reloadData? also.. i wonder if remove should use an isEqual method in
// NSTableColumn, or removeObjectIdenticalTo...
- (void) addTableColumn: (NSTableColumn *) column {
    [_tableColumns addObject: column];
    [column setTableView: self];
    [self reloadData];
    [_headerView setNeedsDisplay: YES];
}

- (void) removeTableColumn: (NSTableColumn *) column {
    [column setTableView: nil];
    [_tableColumns removeObject: column];
    [self reloadData];
    [_headerView setNeedsDisplay: YES];
}

- (void) moveColumn: (NSInteger) columnIndex toColumn: (NSInteger) newIndex {
    NSUnimplementedMethod();
}

- (NSInteger) editedRow {
    return _editedRow;
}

- (NSInteger) editedColumn {
    return _editedColumn;
}

- (id) dataSourceObjectValueForTableColumn: (NSTableColumn *) tableColumn
                                       row: (NSInteger) row
{
    if ([self _delegateProvidesCellViews])
        return nil;

    if (_dataSource != nil &&
        [_dataSource respondsToSelector: @selector
                     (tableView:objectValueForTableColumn:row:)] == YES)
        return [_dataSource tableView: self
                objectValueForTableColumn: tableColumn
                                      row: row];

    id binder = [tableColumn _binderForBinding: @"value"];
    id vals = [[binder destination]
            valueForKeyPath: [binder valueForKey: @"keyPath"]];
    if (vals != nil) {
        return [vals objectAtIndex: row];
    }
    // Apple AppKit only logs here, so we do the same.
    NSLog(@"data source %@ does not respond to "
          @"tableView:objectValueForTableColumn:row:",
          _dataSource);
    return nil;
}

- (NSRect) _adjustedFrame: (NSRect) frame forCell: (NSCell *) dataCell {
    frame.origin.x += _intercellSpacing.width - 1.;
    frame.origin.y += _intercellSpacing.height;
    frame.size.width -= _intercellSpacing.width;
    frame.size.height -= _intercellSpacing.height;
    if ([dataCell isKindOfClass: [NSTextFieldCell class]])
        frame.size.height--;
    else {
        frame.origin.x--;
        frame.origin.y--;
    }
    if (frame.origin.x < 0.)
        frame.origin.x = 0.;
    if (frame.origin.y < 0.)
        frame.origin.y = 0.;
    if (frame.size.width < 0.)
        frame.size.width = 0.;
    if (frame.size.height < 0.)
        frame.size.height = 0.;

    return frame;
}

- (void) editColumn: (NSInteger) column
                row: (NSInteger) row
          withEvent: (NSEvent *) event
             select: (BOOL) select
{
    if (_editingCell)
        [self textDidEndEditing: nil];

    NSCell *editingCell;
    NSTableColumn *editingColumn = [_tableColumns objectAtIndex: column];
    NSInteger numberOfRows = [self numberOfRows];

    // light sanity check; invalid columns caught above in objectAtIndex:
    if (row < 0 || row >= numberOfRows)
        [NSException raise: NSInvalidArgumentException
                    format: @"invalid row in %@", NSStringFromSelector(_cmd)];

    if (![editingColumn isEditable])
        return;

    if ([self delegateShouldEditTableColumn: editingColumn row: row] == NO)
        return;

    if ([self _delegateProvidesCellViews]) {
        NSView *cellView = [self viewAtColumn: column row: row makeIfNecessary: YES];
        if (cellView != nil && [cellView superview] != self)
            [self _drawCellViewAtColumn: column row: row];
        if ([cellView isKindOfClass: [NSTableCellView class]]) {
            NSTextField *tf = [(NSTableCellView *) cellView textField];
            if (tf != nil && [tf isEditable]) {
                [[self window] makeFirstResponder: tf];
                if (select)
                    [tf selectText: nil];
            }
        }
        return;
    }

    if ([self dataSourceCanSetObjectValue] == NO &&
        [[editingColumn _binderForBinding: @"value"
                                   create: NO] allowsEditingForRow: row] == NO)
        [NSException raise: NSInternalInconsistencyException
                    format: @"data source does not respond to "
                            @"tableView:setObjectValue:forTableColumn:row: and "
                            @"binding is read-only"];

    editingCell = [[self preparedCellAtColumn: column row: row] copy];

    [_editingCell release];
    _editingCell = nil;
    _editedColumn = column;
    _editedRow = row;
    _editingFrame = _editingBorder = [self frameOfCellAtColumn: column
                                                           row: row];
    _editingFrame = [self _adjustedFrame: _editingFrame forCell: editingCell];
    _editingBorder.origin.x--;
    _editingBorder.origin.y--;
    _editingBorder.size.width++;
    _editingBorder.size.height++;
    if ([editingCell isKindOfClass: [NSTextFieldCell class]]) {
        _editingCell = editingCell;

        [_editingCell setDrawsBackground: YES];
        [_editingCell setBackgroundColor: _backgroundColor];

        NSText *oldEditor = _currentEditor;
        [_currentEditor setDelegate: nil];
        NSText *editor = [[self window] fieldEditor: YES forObject: self];
        _currentEditor =
                [[_editingCell setUpFieldEditorAttributes: editor] retain];
        [_currentEditor setDelegate: self];
        [oldEditor release];

        if (select == YES)
            [_editingCell selectWithFrame: _editingFrame
                                   inView: self
                                   editor: _currentEditor
                                 delegate: self
                                    start: 0
                                   length: [[_editingCell stringValue] length]];
        else
            [_editingCell editWithFrame: _editingFrame
                                 inView: self
                                 editor: _currentEditor
                               delegate: self
                                  event: event];

        [self setNeedsDisplay: YES];
    } else
        [editingCell release];
}

- (NSInteger) clickedRow {
    return _clickedRow;
}

- (NSInteger) clickedColumn {
    return _clickedColumn;
}

- (NSArray *) sortDescriptors {
    if (!_sortDescriptors)
        _sortDescriptors = [NSArray new];
    return [[_sortDescriptors retain] autorelease];
}

- (void) setSortDescriptors: (NSArray *) value {
    if (_sortDescriptors != value) {
        [_sortDescriptors release];
        _sortDescriptors = [value copy];
    }
}

- (NSIndexSet *) selectedRowIndexes {
    return _selectedRowIndexes;
}

// Use this so that KVO/Bindings notifications work automatically
- (void) _setSelectedRowIndexes: (NSIndexSet *) value {
    if (value == nil || ![value isKindOfClass: [NSIndexSet class]])
        value = [NSIndexSet indexSet];

    NSIndexSet *finalValue = value;
    if ([finalValue count] == 0 && !_allowsEmptySelection && [self numberOfRows] > 0) {
        finalValue = [NSIndexSet indexSetWithIndex: 0];
    }

    BOOL changed = NO;
    if (![_selectedRowIndexes isEqualToIndexSet: finalValue]) {
        [self willChangeValueForKey: @"selectedRowIndexes"];
        [_selectedRowIndexes release];
        _selectedRowIndexes = [finalValue copy];
        [self didChangeValueForKey: @"selectedRowIndexes"];
        [self setNeedsDisplay: YES];
        changed = YES;
    }

    if ([_selectedRowIndexes count] > 0 && [_selectedColumns count] > 0) {
        // selecting a row deselects the previously selected column
        [_selectedColumns removeAllObjects];
        [self setNeedsDisplay: YES];
        [_headerView setNeedsDisplay: YES];
        changed = YES;
    }

    if (changed) {
        [self _updateCellViewBackgroundStyles];
        [self noteSelectionDidChange];
    }
}

- (void) setSelectedRowIndexes: (NSIndexSet *) value {
    [self _setSelectedRowIndexes: value];
}

// That's the setter for _selectedRowIndexes.
- (void) selectRowIndexes: (NSIndexSet *) indexes
        byExtendingSelection: (BOOL) extend
{
    unsigned index;
    NSIndexSet *newIndexes;
    NSInteger i, last,
    try
        ;
    BOOL changed = NO;

    // Mac OS X doesn't raise an exception if one of the indices
    // is out of range. Instead, the selection is left untouched.
    if ([indexes firstIndex] != NSNotFound &&
        ([indexes firstIndex] < 0 ||
         [indexes lastIndex] >= [self numberOfRows]))
        return;

    // Selecting a row deselects all columns.
    if ([_selectedColumns count]) {
        [_selectedColumns removeAllObjects];
        [self setNeedsDisplay: YES];
        [_headerView setNeedsDisplay: YES];
        changed = YES;
    }

    if (extend) {
        NSMutableIndexSet *mutableIndexes = [[NSMutableIndexSet alloc]
                initWithIndexSet: _selectedRowIndexes];
        [mutableIndexes addIndexes: indexes];
        newIndexes = [[[NSIndexSet alloc] initWithIndexSet: mutableIndexes]
                autorelease];
        [mutableIndexes release];
    } else
        newIndexes = indexes;

    // Find the changed rows and mark them for redraw.
    i = [_selectedRowIndexes firstIndex];
    if (i == NSNotFound)
        i = [newIndexes firstIndex];
    else {
        try
            = [newIndexes firstIndex];
        if (try != NSNotFound && try < i)
            i =
            try
                ;
    }
    last = [_selectedRowIndexes lastIndex];
    if (last == NSNotFound)
        last = [newIndexes lastIndex];
    else {
        try
            = [newIndexes lastIndex];
        if (try != NSNotFound && try > last)
            last =
            try
                ;
    }
    if (i != NSNotFound) // If i is valid, last is valid as well.
        for (; i <= last; i++)
            if ([_selectedRowIndexes containsIndex: i] !=
                [newIndexes containsIndex: i]) {
                if (_editedRow == i && _editingCell != nil)
                    [self textDidEndEditing: nil];

                [self setNeedsDisplay: YES];
                changed = YES;
                // NSLog(@"NSTableView row %d for redraw.", i);
            }

    if (changed)
        [self _setSelectedRowIndexes: newIndexes];
}

- (NSInteger) selectedRow {
    NSInteger row = [_selectedRowIndexes firstIndex];

    if (row == NSNotFound)
        return -1;

    return row;
}

- (NSInteger) selectedColumn {
    if ([_selectedColumns count] == 0)
        return -1;

    return [_tableColumns indexOfObject: [_selectedColumns objectAtIndex: 0]];
}

- (NSInteger) numberOfSelectedRows {
    return [_selectedRowIndexes count];
}

- (NSInteger) numberOfSelectedColumns {
    return [_selectedColumns count];
}

- (BOOL) isRowSelected: (NSInteger) row {
    return [_selectedRowIndexes containsIndex: row];
}

- (BOOL) isColumnSelected: (NSInteger) col {
    return [_selectedColumns
            containsObject: [_tableColumns objectAtIndex: col]];
}

- (NSEnumerator *) selectedColumnEnumerator {
    return [_selectedColumns objectEnumerator];
}

- (NSIndexSet *) selectedColumnIndexes {
    NSMutableIndexSet *result = [NSMutableIndexSet indexSet];
    NSInteger i, count = [_selectedColumns count];

    for (i = 0; i < count; i++) {
        NSInteger index = [_tableColumns
                indexOfObjectIdenticalTo: [_selectedColumns objectAtIndex: i]];
        [result addIndex: index];
    }

    return result;
}

// Deprecated in Mac OS X 10.3.
- (NSEnumerator *) selectedRowEnumerator {
    NSMutableArray *rows = [NSMutableArray array];
    NSUInteger i, count = [_selectedRowIndexes count];
    NSUInteger buffer[count];

    [_selectedRowIndexes getIndexes: buffer maxCount: count inIndexRange: NULL];
    for (i = 0; i < count; i++)
        [rows addObject: [NSNumber numberWithInteger: buffer[i]]];

    return [rows objectEnumerator];
}

// Deprecated in Mac OS X 10.3.
- (void) selectRow: (NSInteger) row byExtendingSelection: (BOOL) extend {

    if (extend) {
        NSUInteger startRow = [self selectedRow], endRow = row;
        if (startRow > endRow) {
            endRow = startRow;
            startRow = row;
        }
        [self selectRowIndexes: [NSIndexSet
                                        indexSetWithIndexesInRange:
                                                NSMakeRange(startRow,
                                                            endRow - startRow +
                                                                    1)]
                byExtendingSelection: NO];
    } else
        [self selectRowIndexes: [NSIndexSet indexSetWithIndex: row]
                byExtendingSelection: NO];
}

- (void) selectColumn: (NSInteger) column byExtendingSelection: (BOOL) extend {
    [self selectColumnIndexes: [NSIndexSet indexSetWithIndex: column]
         byExtendingSelection: extend];
}

- (void) selectColumnIndexes: (NSIndexSet *) indexes
        byExtendingSelection: (BOOL) extend
{
    // Like selectRowIndexes:, out-of-range indexes leave the selection untouched.
    if ([indexes count] > 0 && [indexes lastIndex] >= [_tableColumns count])
        return;

    // Selecting a column deselects all rows. Not through selectRowIndexes:, which
    // also clears the columns and, without allowsEmptySelection, re-selects row 0.
    if ([_selectedRowIndexes count] > 0) {
        [self willChangeValueForKey: @"selectedRowIndexes"];
        [_selectedRowIndexes release];
        _selectedRowIndexes = [[NSIndexSet alloc] init];
        [self didChangeValueForKey: @"selectedRowIndexes"];
    }

    if (extend == NO)
        [_selectedColumns removeAllObjects];

    for (NSUInteger i = [indexes firstIndex]; i != NSNotFound;
         i = [indexes indexGreaterThanIndex: i]) {
        NSTableColumn *tableColumn = [_tableColumns objectAtIndex: i];

        if (![_selectedColumns containsObject: tableColumn] &&
            [self delegateShouldSelectTableColumn: tableColumn])
            [_selectedColumns addObject: tableColumn];
    }

    [self _updateCellViewBackgroundStyles];
    [self noteSelectionDidChange];
    [self setNeedsDisplay: YES];
    [_headerView setNeedsDisplay: YES];
}

- (NSIndexSet *) columnIndexesInRect: (NSRect) rect {
    return [NSIndexSet indexSetWithIndexesInRange: [self columnsInRect: rect]];
}

- (void) deselectRow: (NSInteger) row {
    NSIndexSet *selectedRowIndexes = [self selectedRowIndexes];

    if ([selectedRowIndexes containsIndex: row]) {
        NSMutableIndexSet *newSelection =
                [[selectedRowIndexes mutableCopy] autorelease];

        [newSelection removeIndex: row];
        [self selectRowIndexes: newSelection byExtendingSelection: NO];
    }
}

- (void) deselectColumn: (NSInteger) column {
    if ([_selectedColumns
                containsObject: [_tableColumns objectAtIndex: column]]) {
        [_selectedColumns removeObject: [_tableColumns objectAtIndex: column]];
        [self setNeedsDisplayInRect: [self rectOfColumn: column]];
        [_headerView setNeedsDisplay: YES];
    }
}

- (void) selectAll: sender {
    [self selectRowIndexes: [NSIndexSet
                                    indexSetWithIndexesInRange:
                                            NSMakeRange(0, [self numberOfRows])]
            byExtendingSelection: NO];
}

- (void) deselectAll: sender {
    [self selectRowIndexes: [NSIndexSet indexSet] byExtendingSelection: NO];
    [_selectedColumns removeAllObjects];
}

- (void) scrollRowToVisible: (NSInteger) index {
    [self scrollRectToVisible: [self rectOfRow: index]];
}

- (void) scrollColumnToVisible: (NSInteger) index {
    [self scrollRectToVisible: [self rectOfColumn: index]];
}

// This also resizes the row heights cache size as appropriate.
- (void) noteHeightOfRowsWithIndexesChanged: (NSIndexSet *) indexSet {
    NSInteger numberOfRows = [self numberOfRows];
    NSInteger row;

    if ([indexSet firstIndex] != NSNotFound &&
        ([indexSet firstIndex] < 0 || [indexSet lastIndex] >= numberOfRows))
        [NSException raise: NSInternalInconsistencyException
                    format: @"Index set %@ out of range (valid are 0 to %ld).",
                            indexSet, (long) numberOfRows];

    NSInteger oldCount = _rowHeightsCount;
    _rowHeights = realloc(_rowHeights, sizeof(CGFloat) * numberOfRows);
    _rowHeightsCount = numberOfRows;
    for (row = oldCount; row < numberOfRows; row++)
        _rowHeights[row] = [self _effectiveRowHeight];

    for (row = [indexSet firstIndex]; row != NSNotFound;
         row = [indexSet indexGreaterThanIndex: row]) {
        CGFloat height = [self _delegateHeightOfRow: row];
        _rowHeights[row] = height >= 0 ? height : [self _effectiveRowHeight];
    }
}

// The delegate's answers for a view-based table. A negative height means the delegate has no opinion. NSOutlineView answers from its own delegate
// methods (they take an item instead of a row).
- (CGFloat) _delegateHeightOfRow: (NSInteger) row {
    if ([_delegate respondsToSelector: @selector(tableView:heightOfRow:)])
        return [_delegate tableView: self heightOfRow: row];
    return -1;
}

- (BOOL) _delegateProvidesCellViews {
    return [_delegate respondsToSelector: @selector(tableView:viewForTableColumn:row:)];
}

// The object a cell view for the row shows. The documentation says the table view sets the object value of the cell views the
// delegate makes, from the data source; that it is nil when the data source has none is GUESS (rung 6).
- (id) _objectValueForCellViewAtColumn: (NSTableColumn *) column row: (NSInteger) row {
    if ([_dataSource respondsToSelector: @selector(tableView:objectValueForTableColumn:row:)])
        return [_dataSource tableView: self objectValueForTableColumn: column row: row];
    return nil;
}

// Gives a cell view the delegate returned the object of its row, at every request (the delegate may hand back a view it reused).
- (NSView *) _cellViewFromDelegate: (NSView *) view column: (NSTableColumn *) column row: (NSInteger) row {
    if ([view isKindOfClass: [NSTableCellView class]]) {
        // The style comes first: a cell view sizes its parts by it before it is given the object it shows.
        [(NSTableCellView *) view setRowSizeStyle: [self effectiveRowSizeStyle]];
        id object = [self _objectValueForCellViewAtColumn: column row: row];
        if (object != nil)
            [(NSTableCellView *) view setObjectValue: object];
    }
    [self _applyBackgroundStyleToCellView: view row: row];
    return view;
}

- (NSView *) _delegateViewForTableColumn: (NSTableColumn *) column row: (NSInteger) row {
    return [self _cellViewFromDelegate: [_delegate tableView: self viewForTableColumn: column row: row] column: column row: row];
}

// The cell views the delegate made, by "column,row". State is associated, not an ivar: subclasses from the system's image keep
// the instance layout they were built against.
static char cellViewCacheKey;
static char cellViewCacheRowCountKey;

static NSMutableDictionary *cellViewCache(NSTableView *table) {
    NSMutableDictionary *cache = objc_getAssociatedObject(table, &cellViewCacheKey);
    if (cache == nil) {
        cache = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(table, &cellViewCacheKey, cache, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return cache;
}

// Selected rows of a view-based table follow the public NSBackgroundStyle and selection colour documentation: while the table, or a
// view inside it, is the first responder of the key window the selection is emphasized (accent colour background, cell views get
// NSBackgroundStyleEmphasized); in any other state it is shown in the unemphasized selection colour with the normal style. The
// style a cell view was last given is associated with it, so an application's -setBackgroundStyle: (it retints its labels there) is
// called once per change, also the first time, and not at every draw.
static char cellViewStyleKey;
static char resigningFocusKey;

- (BOOL) _selectionIsEmphasized {
    if (objc_getAssociatedObject(self, &resigningFocusKey) != nil)
        return NO;
    NSWindow *window = [self window];
    if (window == nil || ![window isKeyWindow])
        return NO;
    id responder = [window firstResponder];
    return responder == self || ([responder isKindOfClass: [NSView class]] && [(NSView *) responder isDescendantOf: self]);
}

// The cell-based table draws white text on its selection, so it is always given the emphasized colour.
- (NSColor *) _selectionHighlightColor {
    if ([self _delegateProvidesCellViews] && ![self _selectionIsEmphasized])
        return [NSColor unemphasizedSelectedContentBackgroundColor];
    return [NSColor selectedContentBackgroundColor];
}

- (NSBackgroundStyle) _backgroundStyleForRow: (NSInteger) row {
    if ([self isRowSelected: row] && [self _selectionIsEmphasized])
        return NSBackgroundStyleEmphasized;
    return NSBackgroundStyleNormal;
}

// The cell views are the application's, and their classes retint what they know of; the controls inside them (an NSTableCellView's
// labels and image, as on macOS, and those of a view an application built itself) follow the style as well, so text in a system
// colour turns white on an emphasized row. GUESS (rung 6): the pass goes through every control below the cell view.
static void passBackgroundStyle(NSBackgroundStyle style, NSView *view) {
    for (NSView *subview in [view subviews]) {
        if ([subview isKindOfClass: [NSControl class]])
            [[(NSControl *) subview cell] setBackgroundStyle: style];
        [subview setNeedsDisplay: YES];
        passBackgroundStyle(style, subview);
    }
}

- (void) _applyBackgroundStyleToCellView: (NSView *) view row: (NSInteger) row {
    if (![view respondsToSelector: @selector(setBackgroundStyle:)])
        return;
    NSBackgroundStyle style = [self _backgroundStyleForRow: row];
    NSNumber *sent = objc_getAssociatedObject(view, &cellViewStyleKey);
    if (sent != nil && [sent integerValue] == style)
        return;
    objc_setAssociatedObject(view, &cellViewStyleKey, [NSNumber numberWithInteger: style], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [(id) view setBackgroundStyle: style];
    passBackgroundStyle(style, view);
}

// The selection or the focus changed: the cell views already made get their row's style now and the table redraws.
- (void) _updateCellViewBackgroundStyles {
    NSMutableDictionary *cache = objc_getAssociatedObject(self, &cellViewCacheKey);
    for (NSString *key in [cache allKeys]) {
        long column, row;
        if (sscanf([key UTF8String], "%ld,%ld", &column, &row) == 2)
            [self _applyBackgroundStyleToCellView: [cache objectForKey: key] row: row];
    }
    [self setNeedsDisplay: YES];
}

- (void) _windowKeyStateChanged: (NSNotification *) note {
    [self _updateCellViewBackgroundStyles];
}

- (void) viewWillMoveToWindow: (NSWindow *) window {
    [[NSNotificationCenter defaultCenter] removeObserver: self name: NSWindowDidBecomeKeyNotification object: nil];
    [[NSNotificationCenter defaultCenter] removeObserver: self name: NSWindowDidResignKeyNotification object: nil];
    [super viewWillMoveToWindow: window];
}

- (void) viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    NSWindow *window = [self window];
    if (window != nil) {
        [[NSNotificationCenter defaultCenter] addObserver: self selector: @selector(_windowKeyStateChanged:) name: NSWindowDidBecomeKeyNotification object: window];
        [[NSNotificationCenter defaultCenter] addObserver: self selector: @selector(_windowKeyStateChanged:) name: NSWindowDidResignKeyNotification object: window];
    }
}

- (BOOL) becomeFirstResponder {
    BOOL result = [super becomeFirstResponder];
    if (result)
        [self _updateCellViewBackgroundStyles];
    return result;
}

// The window still lists the table as its first responder while it resigns, and the next one is not known yet: the styles go to
// normal now and are worked out again once the window has settled, since the focus may only have moved to a view inside the table
// (a field being edited in a cell), which keeps the selection emphasized.
- (BOOL) resignFirstResponder {
    BOOL result = [super resignFirstResponder];
    if (result) {
        objc_setAssociatedObject(self, &resigningFocusKey, [NSNumber numberWithBool: YES], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self _updateCellViewBackgroundStyles];
        objc_setAssociatedObject(self, &resigningFocusKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self performSelector: @selector(_updateCellViewBackgroundStyles) withObject: nil afterDelay: 0];
    }
    return result;
}

// More than this many waiting views per identifier are let go.
#define NSTableViewReuseQueueLimit 64

// Takes a cell view out of the table. A view with an identifier waits in the reuse pool for -makeViewWithIdentifier:owner: to hand
// it out again: building a cell view from its nib costs about as much as drawing several frames, so a table that rebuilt one for
// every row it scrolled to could not keep up with a scroll.
- (void) _recycleCellView: (NSView *) view {
    NSString *identifier = [view identifier];

    [[view retain] autorelease];
    [view removeFromSuperview];
    if (identifier == nil)
        return;

    NSMutableArray *queue = [_reusableViews objectForKey: identifier];
    if (queue == nil) {
        queue = [NSMutableArray array];
        [_reusableViews setObject: queue forKey: identifier];
    }
    if ([queue count] < NSTableViewReuseQueueLimit && ![queue containsObject: view])
        [queue addObject: view];
}

// The views of rows well away from what is shown go back to the pool before a new view is made.
- (void) _recycleCellViewsFarFromVisibleRows {
    NSRect visible = [self visibleRect];
    if (NSIsEmptyRect(visible))
        return;

    NSRange shown = [self rowsInRect: visible];
    NSInteger first = MAX((NSInteger) 0, (NSInteger) shown.location - 4);
    NSInteger end = (NSInteger) NSMaxRange(shown) + 4;
    NSMutableDictionary *cache = objc_getAssociatedObject(self, &cellViewCacheKey);

    for (NSString *key in [cache allKeys]) {
        NSInteger row = [[[key componentsSeparatedByString: @","] lastObject] integerValue];
        if (row < first || row >= end) {
            [self _recycleCellView: [cache objectForKey: key]];
            [cache removeObjectForKey: key];
        }
    }
}

// The cell views of the rows next to the visible ones are made while the run loop has nothing else to do, so a scroll that reaches them
// finds them made and laid out: the delegate's view, its data and its constraints cost 6 to 8 ms a row, and a frame has 16. One view per
// run-loop turn, so that an event that arrives is not kept waiting for more than one. The rows kept are those that -_recycleCellViews-
// FarFromVisibleRows keeps (four on each side), the ones ahead of the scroll first.
static NSString *cellViewKey(NSInteger column, NSInteger row);
static char prefetchDirectionKey;
static char prefetchLastFirstRowKey;

- (void) _prefetchNextCellView {
    if (![self _delegateProvidesCellViews] || [self window] == nil)
        return;
    NSRect visible = [self visibleRect];
    if (NSIsEmptyRect(visible))
        return;

    NSRange shown = [self rowsInRect: visible];
    NSRange columns = [self columnsInRect: visible];
    NSInteger rowCount = [self numberOfRows];
    NSInteger direction = [objc_getAssociatedObject(self, &prefetchDirectionKey) integerValue];
    if (direction == 0)
        direction = 1;
    NSMutableDictionary *cache = cellViewCache(self);

    for (NSInteger distance = 0; distance < 4; distance++) {
        for (int pass = 0; pass < 2; pass++) {
            BOOL ahead = (pass == 0) == (direction > 0);
            NSInteger row = ahead ? (NSInteger) NSMaxRange(shown) + distance : (NSInteger) shown.location - 1 - distance;
            if (row < 0 || row >= rowCount)
                continue;
            for (NSInteger column = (NSInteger) columns.location; column < (NSInteger) NSMaxRange(columns); column++) {
                if ([cache objectForKey: cellViewKey(column, row)] != nil)
                    continue;
                NSView *cellView = [self _cellViewAtColumn: column row: row];
                if (cellView != nil) {
                    [cellView setFrame: [self frameOfCellAtColumn: column row: row]];
                    [cellView layoutSubtreeIfNeeded];
                }
                [self _schedulePrefetchOfCellViews];
                return;
            }
        }
    }
}

- (void) _schedulePrefetchOfCellViews {
    static int diagOff = -1;
    if (diagOff < 0)
        diagOff = access("/Volumes/SystemRoot/home/cristi/tmp-opencode/notes-v6/no-prefetch", F_OK) == 0 ? 1 : 0;
    if (diagOff)
        return;
    [NSObject cancelPreviousPerformRequestsWithTarget: self selector: @selector(_prefetchNextCellView) object: nil];
    [self performSelector: @selector(_prefetchNextCellView)
               withObject: nil
               afterDelay: 0
                  inModes: @[ NSDefaultRunLoopMode, NSEventTrackingRunLoopMode ]];
}

- (void) _discardCellViews {
    NSMutableDictionary *cache = objc_getAssociatedObject(self, &cellViewCacheKey);
    for (NSView *view in [cache allValues])
        [self _recycleCellView: view];
    [cache removeAllObjects];
}

// The delegate is asked once per cell until the table reloads or its row count changes: asking at every draw would leave a new
// cell view in the table each time.
static NSString *cellViewKey(NSInteger column, NSInteger row) {
    return [NSString stringWithFormat: @"%ld,%ld", (long) column, (long) row];
}

- (NSView *) _cellViewAtColumn: (NSInteger) column row: (NSInteger) row {
    NSMutableDictionary *cache = cellViewCache(self);
    NSString *key = cellViewKey(column, row);
    NSView *view = [cache objectForKey: key];
    if (view == nil) {
        [self _recycleCellViewsFarFromVisibleRows];
        view = [self _delegateViewForTableColumn: [_tableColumns objectAtIndex: column] row: row];
        if (view != nil)
            [cache setObject: view forKey: key];
    }
    return view;
}

// Puts the delegate's cell view of a row into the table at the cell's frame. The table does not draw it here: the cell view is a
// subview, drawn by the pass that draws the table's subviews, inside the rect being redrawn. Drawing it here as well drew it twice
// and in full, even when only a small rect of the table was dirty: the cell's fields were painted over the old text, which the
// background fill had not cleared, and their own dirty state was used up. Cell views now draw after -drawRect:, so the grid and
// the drag indicator lie under them.
double DiagCellMakeMs, DiagCellPrepMs, DiagCellLayoutMs, DiagCellAddMs; int DiagCellCount;
- (void) _drawCellViewAtColumn: (NSInteger) column row: (NSInteger) row {
    CFAbsoluteTime c0 = CFAbsoluteTimeGetCurrent();
    NSView *cellView = [self _cellViewAtColumn: column row: row];
    CFAbsoluteTime c1 = CFAbsoluteTimeGetCurrent();
    DiagCellMakeMs += (c1 - c0) * 1000.0;
    if (cellView != nil) {
        [self _applyBackgroundStyleToCellView: cellView row: row];
        [cellView setFrame: [self frameOfCellAtColumn: column row: row]];
        [cellView setHidden: NO];
        CFAbsoluteTime c2 = CFAbsoluteTimeGetCurrent();
        DiagCellPrepMs += (c2 - c1) * 1000.0;
        // The window's layout pass is over by the time the table draws, so the cell view's constraints are solved here, before the
        // view joins the table: a view that still needs layout would mark the table and the window above it for a full pass.
        [cellView layoutSubtreeIfNeeded];
        CFAbsoluteTime c3 = CFAbsoluteTimeGetCurrent();
        DiagCellLayoutMs += (c3 - c2) * 1000.0;
        if ([cellView superview] != self) {
            [self addSubview: cellView];
            DiagCellCount++;
        }
        DiagCellAddMs += (CFAbsoluteTimeGetCurrent() - c3) * 1000.0;
    }
}

// The cell views of the rows being shown are put into the table before the window starts drawing, as -viewWillDraw is for. A view
// added while the table is already drawing misses the pass that is under way, so the frame was committed without the rows and a
// second pass had to follow: scrolling flashed an empty list at every step.
- (void) viewWillDraw {
    if ([self _delegateProvidesCellViews]) {
        NSRect visible = [self visibleRect];
        if (!NSIsEmptyRect(visible)) {
            NSRange rows = [self rowsInRect: visible];
            NSRange columns = [self columnsInRect: visible];
            for (NSInteger row = (NSInteger) rows.location; row < (NSInteger) NSMaxRange(rows); row++) {
                for (NSInteger column = (NSInteger) columns.location; column < (NSInteger) NSMaxRange(columns); column++)
                    [self _drawCellViewAtColumn: column row: row];
            }
            // Which way the list is going decides which side is made first.
            NSNumber *last = objc_getAssociatedObject(self, &prefetchLastFirstRowKey);
            if (last != nil && [last integerValue] != (NSInteger) rows.location)
                objc_setAssociatedObject(self, &prefetchDirectionKey,
                                         @((NSInteger) rows.location > [last integerValue] ? 1 : -1), OBJC_ASSOCIATION_RETAIN);
            objc_setAssociatedObject(self, &prefetchLastFirstRowKey, @((NSInteger) rows.location), OBJC_ASSOCIATION_RETAIN);
            [self _schedulePrefetchOfCellViews];
        }
    }
    [super viewWillDraw];
}

- (void) beginUpdates {
    _updatesNestingCount++;
}

- (void) endUpdates {
    if (_updatesNestingCount > 0) {
        _updatesNestingCount--;
        if (_updatesNestingCount == 0) {
            [self _discardCellViews];
            [self noteNumberOfRowsChanged];
            [self setNeedsDisplay: YES];
        }
    }
}

- (void) insertRowsAtIndexes: (NSIndexSet *) indexes withAnimation: (NSTableViewAnimationOptions) animationOptions {
    [self _discardCellViews];
    [self noteNumberOfRowsChanged];
    [self setNeedsDisplay: YES];
}

- (void) removeRowsAtIndexes: (NSIndexSet *) indexes withAnimation: (NSTableViewAnimationOptions) animationOptions {
    [self _discardCellViews];
    [self noteNumberOfRowsChanged];
    [self setNeedsDisplay: YES];
}

- (void) moveRowAtIndex: (NSInteger) oldIndex toIndex: (NSInteger) newIndex {
    [self _discardCellViews];
    [self noteNumberOfRowsChanged];
    [self setNeedsDisplay: YES];
}

- (void) noteNumberOfRowsChanged {
    NSSize size = [self frame].size;
    NSSize headerSize = [_headerView frame].size;

    _numberOfRows = -1;
    NSInteger numberOfRows = [self numberOfRows];
    NSNumber *cachedRows = objc_getAssociatedObject(self, &cellViewCacheRowCountKey);
    if (cachedRows != nil && [cachedRows integerValue] != numberOfRows)
        [self _discardCellViews];
    objc_setAssociatedObject(self, &cellViewCacheRowCountKey, [NSNumber numberWithInteger: numberOfRows], OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // There isn't much point in trying to validate the heights of
    // visible rows only, as the often used -rectOfColumn: needs them all.
    [self noteHeightOfRowsWithIndexesChanged:
                    [NSIndexSet
                            indexSetWithIndexesInRange: NSMakeRange(
                                                                0,
                                                                numberOfRows)]];

    // if there's any editing going on, we'd better stop it.
    if (_editingCell != nil)
        [self textDidEndEditing: nil];

    if (numberOfRows > 0) {
        size.width = [self rectOfRow: 0].size.width;
    }
    if ([_tableColumns count] > 0)
        size.height = [self rectOfColumn: 0].size.height;

    headerSize.width = size.width;

    [self setFrameSize: size];
    [_headerView setFrameSize: headerSize];

    NSMutableIndexSet *selection =
            [[_selectedRowIndexes mutableCopy] autorelease];
    NSInteger count = [selection count];
    NSUInteger indexes[count];
    [selection getIndexes: indexes maxCount: count inIndexRange: NULL];

    while (--count >= 0) {
        if (indexes[count] >= numberOfRows)
            [selection removeIndex: indexes[count]];
    }

    /* Do not change the selection if it didnt change. _setSelectedRowIndexes
       posts a notification and doing it unnecessarily can cause performance and
       behavior problems. For example, if there is no selection in a newly
       created tableview and you post the notification indirectly with
       setDataSource:, an application which expects a non-empty selection will
       have problems.

       FIXME: investigate whether _setSelectedRowIndexes: should do this check
       or not.
      */
    if (![selection isEqualToIndexSet: _selectedRowIndexes])
        [self _setSelectedRowIndexes: selection];
}

- (void) reloadData {
    [self _discardCellViews];
    for (NSView *view in _activeRowViews) {
        [view removeFromSuperview];
    }
    [_activeRowViews removeAllObjects];
    [self noteNumberOfRowsChanged];
    [self setNeedsDisplay: YES];
    [_headerView setNeedsDisplay: YES];
}

- (void) reloadDataForRowIndexes: (NSIndexSet *) rowIndexes
                   columnIndexes: (NSIndexSet *) columnIndexes
{
    [self _discardCellViews];
    [self setNeedsDisplay: YES];
}

- (void) tile {
    NSRect rect;

    [self sizeLastColumnToFit];
    [self noteNumberOfRowsChanged];
    rect = [_headerView frame];
    rect.size.width = [self frame].size.width;
    [_headerView setFrameSize: rect.size];

    [[self enclosingScrollView]
            setVerticalLineScroll: [self _effectiveRowHeight] +
                                   _intercellSpacing.height];

    [self setNeedsDisplay: YES];
    [_headerView setNeedsDisplay: YES];
}

- (void) sizeLastColumnToFit {
    NSClipView *clipView = (NSClipView *) [self superview];

    if ([clipView isKindOfClass: [NSClipView class]]) {
        NSSize size = [clipView bounds].size;
        NSInteger i, count = [_tableColumns count];
        CGFloat lastWidth = size.width - (count * _intercellSpacing.width);
        NSTableColumn *lastColumn = [_tableColumns lastObject];

        for (i = 0; i < count - 1; ++i)
            lastWidth -= [[_tableColumns objectAtIndex: i] width];

        if (lastWidth > 0)
            [lastColumn setWidth: lastWidth];
        else if (lastWidth < 0)
            [lastColumn setWidth: [lastColumn width] + lastWidth];

        [self setNeedsDisplay: YES];
    }
}

- (void) drawHighlightedSelectionForColumn: (NSInteger) column
                                       row: (NSInteger) row
                                    inRect: (NSRect) rect
{
    [[self _selectionHighlightColor] setFill];
    NSRectFill(rect);
}

- (void) highlightSelectionInClipRect: (NSRect) rect {
    NSInteger row, column;
    NSInteger numberOfRows = [self numberOfRows];

    for (column = 0; column < [_tableColumns count]; ++column)
        for (row = 0; row < numberOfRows; ++row)
            if ([self isColumnSelected: column] || [self isRowSelected: row])
                if (!(row == _editedRow && column == _editedColumn))
                    [self drawHighlightedSelectionForColumn: column
                                                        row: row
                                                     inRect: [self frameOfCellAtColumn:
                                                                             column
                                                                                   row: row]];
}

- (NSCell *) preparedCellAtColumn: (NSInteger) columnNumber
                              row: (NSInteger) row
{
    NSTableColumn *column = [_tableColumns objectAtIndex: columnNumber];
    NSCell *dataCell = [column dataCellForRow: row];

    [dataCell setControlView: self];
    id value = [self dataSourceObjectValueForTableColumn: column row: row];
    if ([dataCell isKindOfClass: [NSPopUpButtonCell class]]) {
        [(NSPopUpButtonCell *) dataCell selectItemAtIndex: [value intValue]];
    } else {
        [dataCell setObjectValue: value];
    }

    if ([dataCell respondsToSelector: @selector(setTextColor:)]) {
        if ([self isRowSelected: row] ||
            [self isColumnSelected: columnNumber]) {
            [(NSTextFieldCell *) dataCell
                    setDrawsBackground: NO]; // so the selection shows properly,
                                             // dont just set the color so
                                             // custom background works
            [(NSTextFieldCell *) dataCell
                    setTextColor: [NSColor selectedTextColor]];
        } else
            [(NSTextFieldCell *) dataCell setTextColor: [NSColor textColor]];
    }

    [column prepareCell: dataCell inRow: row];

    if ([_delegate respondsToSelector: @selector
                   (tableView:willDisplayCell:forTableColumn:row:)])
        [_delegate tableView: self
                willDisplayCell: dataCell
                 forTableColumn: column
                            row: row];

    return dataCell;
}

- (void) drawRow: (NSInteger) row clipRect: (NSRect) clipRect {
    if ([self _delegateProvidesCellViews]) {
        NSRange visibleColumns = [self columnsInRect: clipRect];
        NSInteger drawThisColumn = visibleColumns.location;

        if ([self isRowSelected: row]) {
            [[self _selectionHighlightColor] setFill];
            NSRectFill([self rectOfRow: row]);
        }

        for (; drawThisColumn < NSMaxRange(visibleColumns); drawThisColumn++)
            [self _drawCellViewAtColumn: drawThisColumn row: row];
        return;
    }

    // draw only visible columns.
    NSRange visibleColumns = [self columnsInRect: clipRect];
    NSInteger drawThisColumn = visibleColumns.location;
    NSInteger numberOfRows = [self numberOfRows];

    if (row < 0 || row >= numberOfRows)
        [NSException raise: NSInvalidArgumentException
                    format: @"invalid row in drawRow:clipRect:"];

    for (; drawThisColumn < NSMaxRange(visibleColumns); drawThisColumn++) {

        if (row == _editedRow && drawThisColumn == _editedColumn &&
            _editingCell != nil) {
            [_backgroundColor setFill];
            NSRectFill(_editingBorder);
            [_editingCell setControlView: self];
            [_editingCell drawWithFrame: _editingFrame inView: self];
            if ([_editingCell focusRingType] != NSFocusRingTypeNone) {
                [[NSColor keyboardFocusIndicatorColor] setStroke];
                NSFrameRectWithWidth(_editingBorder, 2.0);
            }
        } else {
            NSCell *dataCell = [self preparedCellAtColumn: drawThisColumn
                                                      row: row];
            NSRect cellRect = [self
                    _adjustedFrame: [self frameOfCellAtColumn: drawThisColumn
                                                          row: row]
                           forCell: dataCell];

            [dataCell drawWithFrame: cellRect inView: self];
        }
    }
}

- (void) drawBackgroundInClipRect: (NSRect) clipRect {
    NSArray *rowColors = [NSColor controlAlternatingRowBackgroundColors];
    NSInteger colorCount = [rowColors count];

    if (colorCount == 0 || !_alternatingRowBackground) {
        [_backgroundColor setFill];
        NSRectFill(clipRect);
    } else if (colorCount == 1) {
        [(NSColor *) [rowColors objectAtIndex: 0] setFill];
        NSRectFill(clipRect);
    } else {
        NSRange rangeOfRows = [self rowsInRect: clipRect];
        NSInteger i;
        NSRect rectToFill = clipRect;
        CGFloat heightFilled = 0.;

        for (i = rangeOfRows.location;
             i < rangeOfRows.location + rangeOfRows.length; i++) {
            rectToFill = [self rectOfRow: i];

            [(NSColor *) [rowColors objectAtIndex: i % colorCount] setFill];
            NSRectFill(rectToFill);
            rectToFill.origin.y +=
                    rectToFill.size.height; // This is for beyond the loop.
            heightFilled = rectToFill.origin.y;
        }
        if ([self _effectiveRowHeight] > 0.) {
            rectToFill.size.height =
                    [self _effectiveRowHeight] + _intercellSpacing.height;
            while (heightFilled < clipRect.size.height) {
                [(NSColor *) [rowColors objectAtIndex: i % colorCount] setFill];
                NSRectFill(rectToFill);
                heightFilled += rectToFill.size.height;
                rectToFill.origin.y += rectToFill.size.height;
                i++;
            }
        }
    }
}

// That is, draw a line one pixel wide in color gridColor at the
// bottom/right of each row/column, including the last row/column.
// Verified by comparing screen shots on Mac OS X 10.4.10.
- (void) drawGridInClipRect: (NSRect) clipRect {
    NSBezierPath *line = [NSBezierPath bezierPath];
    NSInteger i, n;
    CGFloat x, y;

    [_gridColor setStroke];

    if ((_gridStyleMask & NSTableViewSolidVerticalGridLineMask) ==
        NSTableViewSolidVerticalGridLineMask) {
        NSRange rangeOfColumns = [self columnsInRect: clipRect];
        n = rangeOfColumns.location + rangeOfColumns.length;
        for (i = rangeOfColumns.location; i < n; i++) {
            NSRect columnRect = [self rectOfColumn: i];
            x = columnRect.origin.x + columnRect.size.width +
                ((i < n - 1) ? -0.5 : 0.5);
            y = clipRect.origin.y;
            [line moveToPoint: NSMakePoint(x, y)];
            [line lineToPoint: NSMakePoint(x, y + clipRect.size.height)];
        }
    }

    if ((_gridStyleMask & NSTableViewSolidHorizontalGridLineMask) ==
        NSTableViewSolidHorizontalGridLineMask) {
        NSRange rangeOfRows = [self rowsInRect: clipRect];
        n = rangeOfRows.location + rangeOfRows.length;
        y = -0.5;
        for (i = rangeOfRows.location; i < n; i++) {
            NSRect rowRect = [self rectOfRow: i];
            x = clipRect.origin.x;
            y = rowRect.origin.y + rowRect.size.height - 0.5;
            [line moveToPoint: NSMakePoint(x, y)];
            [line lineToPoint: NSMakePoint(x + clipRect.size.width, y)];
        }

        if ([self _effectiveRowHeight] > 0.0) {
            while (y < clipRect.size.height) {
                y += [self _effectiveRowHeight] + _intercellSpacing.height;
                [line moveToPoint: NSMakePoint(clipRect.origin.x, y)];
                [line lineToPoint: NSMakePoint(clipRect.origin.x +
                                                       clipRect.size.width,
                                               y)];
            }
        }
    }

    [line stroke];
}

// can't use rectOfRow because empty tableviews will explode!
- (CGFloat) _displayWidthOfColumns {
    NSInteger i, count = [_tableColumns count];
    CGFloat result = 0;

    for (i = 0; i < count; ++i)
        result += [[_tableColumns objectAtIndex: i] width] +
                  _intercellSpacing.width;

    return result;
}

- (void) resizeWithOldSuperviewSize: (NSSize) oldSize {
    NSSize size = [self frame].size;

    if (size.width < [[self superview] bounds].size.width) {
        size.width = [[self superview] bounds].size.width;
        [self setFrameSize: size];
    }

    if (_autoresizesAllColumnsToFit) {
        CGFloat delta = [[self enclosingScrollView] contentSize].width -
                        [self _displayWidthOfColumns];
        NSInteger i, count = [_tableColumns count];

        for (i = 0; i < count; ++i) {
            NSTableColumn *column = [_tableColumns objectAtIndex: i];
            [column setWidth: [column width] + floor((delta / count))];
        }

    } else
        [self sizeLastColumnToFit];

    [self tile];
}

- (BOOL) isFlipped {
    return YES;
}

- (BOOL) delegateShouldSelectTableColumn: (NSTableColumn *) tableColumn {
    if ([_delegate respondsToSelector: @selector(tableView:
                                               shouldSelectTableColumn:)])
        return [_delegate tableView: self shouldSelectTableColumn: tableColumn];

    return YES;
}

- (BOOL) delegateShouldSelectRow: (NSInteger) row {
    if ([_delegate respondsToSelector: @selector(tableView:shouldSelectRow:)])
        return [_delegate tableView: self shouldSelectRow: row];

    return YES;
}

- (void) dataSourceSetObjectValue: object
                   forTableColumn: (NSTableColumn *) tableColumn
                              row: (NSInteger) row
{
    if ([_dataSource respondsToSelector: @selector
                     (tableView:setObjectValue:forTableColumn:row:)])
        [_dataSource tableView: self
                setObjectValue: object
                forTableColumn: tableColumn
                           row: row];
}

- (BOOL) abortEditing {
    [super abortEditing];
    [_editingCell release];
    _editingCell = nil;
    [self setNeedsDisplayInRect: NSInsetRect(_editingBorder, -1, -1)];
    _editingFrame = NSMakeRect(-1, -1, -1, -1);
    _editedRow = -1;
    _editedColumn = -1;
    return NO;
}

- (void) textDidEndEditing: (NSNotification *) note {
    NSTableColumn *editedColumn = [_tableColumns objectAtIndex: _editedColumn];
    NSInteger textMovement =
            [[[note userInfo] objectForKey: @"NSTextMovement"] intValue];
    NSInteger numberOfRows = [self numberOfRows];

    [_editingCell endEditing: _currentEditor];

    if (_editedRow >= 0 && _editedRow < numberOfRows) {
        if ([self dataSourceCanSetObjectValue]) {
            [self dataSourceSetObjectValue: [_editingCell objectValue]
                            forTableColumn: editedColumn
                                       row: _editedRow];
        } else {
            [[editedColumn _binderForBinding: @"value"
                                      create: NO] applyFromCell: _editingCell
                                                          inRow: _editedRow];
        }
    }

    [self abortEditing];
    [_window makeFirstResponder: nil];

    // NSReturnTextMovement has lousy behaviour , fix.
    // don't really need any of the text movement stuff, so we ignore it for now
    textMovement = NSIllegalTextMovement;

    if (textMovement == NSReturnTextMovement) {
        NSInteger nextRow = _editedRow + 1;

        if (nextRow >= numberOfRows)
            nextRow = 0;

        [self selectRow: nextRow byExtendingSelection: NO];
        [self editColumn: _editedColumn
                      row: nextRow
                withEvent: [[self window] currentEvent]
                   select: YES];
    } else if (textMovement == NSTabTextMovement) {
        NSInteger nextColumn = _editedColumn;
        NSInteger nextRow = _editedRow;

        do {
            nextColumn++;
            if (nextColumn >= [_tableColumns count]) {
                nextColumn = 0;
                nextRow++;
                if (nextRow >= numberOfRows)
                    nextRow = 0;
            }

            if ([[_tableColumns objectAtIndex: nextColumn] isEditable])
                break;
        } while (YES);

        [self selectRow: nextRow byExtendingSelection: NO];
        [self editColumn: nextColumn
                      row: nextRow
                withEvent: [[self window] currentEvent]
                   select: YES];
    } else if (textMovement == NSBacktabTextMovement) {
        NSInteger prevColumn = _editedColumn - 1;
        NSInteger prevRow = _editedRow;

        if (prevColumn < 0) {
            prevColumn = [_tableColumns count] - 1;
            prevRow -= 1;
            if (prevRow < 0)
                prevRow = numberOfRows - 1;
        }

        [self selectRow: prevRow byExtendingSelection: NO];
        [self editColumn: prevColumn
                      row: prevRow
                withEvent: [[self window] currentEvent]
                   select: YES];
    } else {
        _editedColumn = -1;
        _editedRow = -1;
    }
}

- (BOOL) delegateShouldEditTableColumn: (NSTableColumn *) tableColumn
                                   row: (NSInteger) row
{
    if ([_delegate respondsToSelector: @selector(tableView:
                                               shouldEditTableColumn:row:)])
        return [_delegate tableView: self
                shouldEditTableColumn: tableColumn
                                  row: row];

    return YES;
}

- (void) updateCell: (NSCell *) sender {
    // blank
}

- (void) updateCellInside: (NSCell *) cell {
    // blank
}

- (void) drawRect: (NSRect) clipRect {
    NSRange visibleRows;
    NSInteger drawThisRow, numberOfRows = [self numberOfRows];

    [self drawBackgroundInClipRect: clipRect];

    if (numberOfRows > 0) {
        [self highlightSelectionInClipRect: clipRect];

        visibleRows = [self rowsInRect: clipRect];
        if (visibleRows.length > 0) {
            drawThisRow = visibleRows.location;

            // FIX: Always drawing entire rows is inefficient.
            //      Should draw visible cells, only.
            while (drawThisRow < NSMaxRange(visibleRows) &&
                   drawThisRow < numberOfRows)
                [self drawRow: drawThisRow++ clipRect: clipRect];
        }
    }

    if ([self drawsGrid])
        [self drawGridInClipRect: clipRect];

    if (_draggingRow >= 0) {
        NSRect rowRect;
        [[NSColor blackColor] setStroke];
        if ([self numberOfRows] == 0)
            [NSBezierPath
                    strokeLineFromPoint: NSMakePoint(0, 0)
                                toPoint: NSMakePoint([self bounds].size.width,
                                                     0)];
        else {
            if (_draggingRow == [self numberOfRows]) {
                rowRect = NSIntersectionRect([self rectOfRow: _draggingRow - 1],
                                             [self visibleRect]);
                [NSBezierPath
                        strokeLineFromPoint: NSMakePoint(
                                                     0, rowRect.origin.y +
                                                                rowRect.size
                                                                        .height)
                                    toPoint: NSMakePoint(
                                                     rowRect.size.width,
                                                     rowRect.origin.y +
                                                             rowRect.size
                                                                     .height)];
            } else {
                rowRect = NSIntersectionRect([self rectOfRow: _draggingRow],
                                             [self visibleRect]);
                [NSBezierPath
                        strokeLineFromPoint: NSMakePoint(0, rowRect.origin.y)
                                    toPoint: NSMakePoint(rowRect.size.width,
                                                         rowRect.origin.y)];
            }
        }
    }
}

- (BOOL) delegateSelectionShouldChange {
    if ([_delegate respondsToSelector: @selector
                   (selectionShouldChangeInTableView:)])
        return [_delegate selectionShouldChangeInTableView: self];

    return YES;
}

- (void) noteSelectionIsChanging {
    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSTableViewSelectionIsChangingNotification
                          object: self];
}

- (void) noteSelectionDidChange {
    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSTableViewSelectionDidChangeNotification
                          object: self];
}

- (void) noteColumnDidResizeWithOldWidth: (CGFloat) oldWidth {
    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSTableViewColumnDidResizeNotification
                          object: self
                        userInfo: [NSDictionary
                                          dictionaryWithObjectsAndKeys:
                                                  [NSNumber numberWithFloat:
                                                                    oldWidth],
                                                  @"NSOldWidth", nil]];
}

- (BOOL) dataSourceCanSetObjectValue {
    return [_dataSource respondsToSelector: @selector
                        (tableView:setObjectValue:forTableColumn:row:)];
}

- (void) mouseDown: (NSEvent *) event {
    NSPoint location = [self convertPoint: [event locationInWindow]
                                 fromView: nil];
    NSInteger numberOfRows = [self numberOfRows];

    _clickedColumn = [self columnAtPoint: location];
    _clickedRow = [self rowAtPoint: location];

    if (_clickedRow < 0) { // click beyond the end of the table
        if (_editingCell != nil)
            [self textDidEndEditing: nil];
        [self selectRowIndexes: [NSIndexSet indexSet] byExtendingSelection: NO];
        [_selectedColumns removeAllObjects];
        return;
    }

    NSTableColumn *clickedColumnObject =
            [_tableColumns objectAtIndex: _clickedColumn];

    if (![self delegateShouldSelectTableColumn: clickedColumnObject])
        return;
    if (![self delegateShouldSelectRow: _clickedRow])
        return;

    NSCell *clickedCell = [clickedColumnObject dataCellForRow: _clickedRow];

    [clickedCell setControlView: self];
    if ([clickedCell isKindOfClass: [NSButtonCell class]]) {
        [clickedCell
                setObjectValue:
                        [self dataSourceObjectValueForTableColumn:
                                        clickedColumnObject
                                                              row: _clickedRow]];

        if ([clickedCell trackMouse: event
                             inRect: [self frameOfCellAtColumn: _clickedColumn
                                                           row: _clickedRow]
                             ofView: self
                       untilMouseUp: YES]) {
            [clickedCell setNextState];
            NSNumber *value = nil;
            if ([clickedCell isKindOfClass: [NSPopUpButtonCell class]]) {
                value = [NSNumber
                        numberWithInt: [(NSPopUpButtonCell *) clickedCell
                                               indexOfSelectedItem]];
            } else {
                value = [NSNumber numberWithInt: [clickedCell state]];
            }
            [self dataSourceSetObjectValue: value
                            forTableColumn: clickedColumnObject
                                       row: _clickedRow];
            [self sendAction: [clickedCell action] to: [clickedCell target]];
        }

        [self setNeedsDisplay: YES];

        return;
    }

    // NSLog(@"click in col %d row %d", _clickedColumn, _clickedRow);
    // single click behavior
    if ([event clickCount] < 2) {
        if ([self delegateSelectionShouldChange] ==
            NO) // provide delegate opportunity
            return;

        if ([event modifierFlags] &
            NSAlternateKeyMask) {                    // extend/change selection
            if ([self isRowSelected: _clickedRow]) { // deselect previously
                                                     // selected?
                if ([self allowsEmptySelection] ||
                    [self numberOfSelectedColumns] > 1)
                    [self deselectRow: _clickedRow];
            } else if ([self allowsMultipleSelection]) {
                [self selectRowIndexes: [NSIndexSet
                                                indexSetWithIndex: _clickedRow]
                        byExtendingSelection: YES]; // add to selection
            }
        } else if ([event modifierFlags] & NSShiftKeyMask) {
            if ([self allowsMultipleSelection] && [self selectedRow] != -1) {
                NSInteger startRow = [self selectedRow];
                NSInteger endRow = _clickedRow;

                if (_clickedRow < startRow) {
                    endRow = startRow;
                    startRow = _clickedRow;
                }

                [self selectRowIndexes:
                                [NSIndexSet
                                        indexSetWithIndexesInRange:
                                                NSMakeRange(startRow,
                                                            endRow - startRow +
                                                                    1)]
                        byExtendingSelection: NO];
            } else
                [self selectRowIndexes: [NSIndexSet
                                                indexSetWithIndex: _clickedRow]
                        byExtendingSelection: NO];
        } else { // normal selection, allow for dragging
            BOOL dragging = NO;
            if ([_dataSource respondsToSelector: @selector
                             (tableView:writeRowsWithIndexes:toPasteboard:)]) {
                NSPoint currentPoint;
                do {
                    event = [_window
                            nextEventMatchingMask: NSLeftMouseUpMask |
                                                   NSLeftMouseDraggedMask
                                        untilDate: [NSDate distantFuture]
                                           inMode: NSEventTrackingRunLoopMode
                                          dequeue: NO];
                    if ([event type] == NSLeftMouseDragged)
                        event = [_window
                                nextEventMatchingMask: NSLeftMouseUpMask |
                                                       NSLeftMouseDraggedMask];
                    else
                        break;
                    currentPoint = [self convertPoint: [event locationInWindow]
                                             fromView: nil];
                    if (fabs(location.x - currentPoint.x) > 5 ||
                        fabs(location.y - currentPoint.y) > 5) {
                        dragging = YES;
                        break;
                    }
                } while ([event type] != NSLeftMouseUp);
            }
            if (dragging) {
                NSIndexSet *rowIndexes = [self selectedRowIndexes];
                if ([rowIndexes containsIndex: _clickedRow] == NO)
                    rowIndexes = [NSIndexSet indexSetWithIndex: _clickedRow];

                NSPasteboard *pasteboard =
                        [NSPasteboard pasteboardWithName: NSDragPboard];
                if ([_dataSource tableView: self
                            writeRowsWithIndexes: rowIndexes
                                    toPasteboard: pasteboard] == NO)
                    dragging = NO;
                else {
                    NSImage *image = [[[NSImage alloc]
                            initWithSize: NSMakeSize(0, 0)] autorelease];
                    [self dragImage: image
                                    at: NSMakePoint(0, 0)
                                offset: NSMakeSize(0, 0)
                                 event: event
                            pasteboard: pasteboard
                                source: self
                             slideBack: YES];
                }
            }

            if (dragging == NO) {
                // normal selection, allow for dragging
                NSInteger firstClickedRow = _clickedRow;

                [self selectRowIndexes: [NSIndexSet
                                                indexSetWithIndex: _clickedRow]
                        byExtendingSelection: NO];
                if ([self allowsMultipleSelection] == YES) {
                    do {
                        NSPoint point;
                        NSInteger row;

                        event = [_window
                                nextEventMatchingMask: NSLeftMouseUpMask |
                                                       NSLeftMouseDraggedMask];
                        point = [self convertPoint: [event locationInWindow]
                                          fromView: nil];

                        row = [self rowAtPoint: point];
                        if (row != -1) {
                            // we need to smooth out the selection granularity.
                            // on my slow system, the mouse moves too quickly
                            // for the NSEvents to show up for each row..
                            NSInteger startRow, endRow, i;

                            if (firstClickedRow > row) {
                                endRow = firstClickedRow;
                                startRow = row;
                            } else {
                                startRow = firstClickedRow;
                                endRow = row;
                            }

                            for (i = 0; i < numberOfRows; i++) {
                                if (i >= startRow && i <= endRow)
                                    [self selectRowIndexes:
                                                    [NSIndexSet
                                                            indexSetWithIndex:
                                                                    i]
                                            byExtendingSelection: YES];
                                else
                                    [self deselectRow: i];
                            }
                        }

                        [self noteSelectionIsChanging];
                    } while ([event type] != NSLeftMouseUp);
                }
            }
        }

        [self sendAction: [self action] to: [self target]];
    } else if ([event clickCount] == 2) {
        // nb this logic was backwards previously

        id binder = [[_tableColumns objectAtIndex: _clickedColumn]
                _binderForBinding: @"value"
                           create: NO];
        BOOL interpretedAsEdit = NO;
        if ([[_tableColumns objectAtIndex: _clickedColumn] isEditable]) {
            if ([self dataSourceCanSetObjectValue] ||
                [binder allowsEditingForRow: _clickedRow]) {
                if (_clickedColumn != -1 && _clickedRow != -1) {
                    if ([self delegateShouldEditTableColumn:
                                        [_tableColumns
                                                objectAtIndex: _clickedColumn]
                                                        row: _clickedRow]) {
                        interpretedAsEdit = YES;
                        [self editColumn: [self clickedColumn]
                                      row: _clickedRow
                                withEvent: event
                                   select: YES];
                    }
                }
            }
        }
        if (!interpretedAsEdit)
            [self sendAction: [self doubleAction] to: [self target]];
    }
}

- (void) _tightenUpColumn: (NSTableColumn *) column {
    NSInteger i, numberOfRows = [self numberOfRows];
    CGFloat minWidth = 0.0, width;

    for (i = 0; i < numberOfRows; ++i) {
        NSCell *dataCell = [column dataCellForRow: i];

        [dataCell setControlView: self];
        [dataCell setObjectValue:
                          [self dataSourceObjectValueForTableColumn: column
                                                                row: i]];

        width = [[dataCell attributedStringValue] size].width;
        if (width > minWidth)
            minWidth = width;
    }
    width = [[[column headerCell] attributedStringValue] size].width;
    if (width > minWidth)
        minWidth = width;

    [column setMinWidth: minWidth];
}

- (void) sizeToFit {
    NSInteger i, count = [_tableColumns count];

    for (i = 0; i < count; ++i) {
        NSTableColumn *column = [_tableColumns objectAtIndex: i];

        [self _tightenUpColumn: column];
        [column setWidth: [column minWidth]];
    }

    [self tile];
}

- (void) setDraggingSourceOperationMask: (NSDragOperation) mask
                               forLocal: (BOOL) isLocal
{
    if (isLocal)
        _draggingSourceMaskLocal = mask;
    else
        _draggingSourceMaskNonLocal = mask;
}

- (NSDragOperation) draggingSourceOperationMaskForLocal: (BOOL) isLocal {
    return isLocal ? _draggingSourceMaskLocal : _draggingSourceMaskNonLocal;
}

- (BOOL) verticalMotionCanBeginDrag {
    return _verticalMotionCanBeginDrag;
}

- (void) setVerticalMotionCanBeginDrag: (BOOL) flag {
    _verticalMotionCanBeginDrag = flag;
}

- (NSInteger) _getDraggedRow: (id<NSDraggingInfo>) info {
    NSPoint dragPoint = [self convertPoint: [info draggingLocation]
                                  fromView: nil];
    NSInteger draggedRow = [self rowAtPoint: dragPoint];
    if (-1 == draggedRow) {
        if (dragPoint.y >= [self rectOfRow: [self numberOfRows] - 1].origin.y) {
            draggedRow = [self numberOfRows];
        }
    }
    return draggedRow;
}

- (unsigned) _validateDraggedRow: (id<NSDraggingInfo>) info {
    BOOL result;
    NSInteger proposedRow = [self _getDraggedRow: info];

    if ([_dataSource
                respondsToSelector: @selector
                (tableView:validateDrop:proposedRow:proposedDropOperation:)]) {
        if ((result = [_dataSource tableView: self
                                validateDrop: info
                                 proposedRow: proposedRow
                       proposedDropOperation: NSTableViewDropAbove]))
            _draggingRow = proposedRow;
        else
            _draggingRow = -1;
    }

    [self display];

    return result;
}

- (NSDragOperation) draggingEntered: (id<NSDraggingInfo>) sender {
    for (NSInteger i = 0; i < [[self _draggedTypes] count]; i++) {
        if ([[[sender draggingPasteboard] types]
                    containsObject: [[self _draggedTypes] objectAtIndex: i]])
            return [self _validateDraggedRow: sender];
    }
    return NSDragOperationNone;
}

- (NSDragOperation) draggingUpdated: (id<NSDraggingInfo>) sender {
    for (NSInteger i = 0; i < [[self _draggedTypes] count]; i++) {
        if ([[[sender draggingPasteboard] types]
                    containsObject: [[self _draggedTypes] objectAtIndex: i]])
            return [self _validateDraggedRow: sender];
    }
    return NSDragOperationNone;
}

- (void) draggingExited: (id<NSDraggingInfo>) sender {
    _draggingRow = -1;
    [self display];
}

- (BOOL) prepareForDragOperation: (id<NSDraggingInfo>) sender {
    _draggingRow = -1;
    [self display];
    return YES;
}

- (BOOL) performDragOperation: (id<NSDraggingInfo>) sender {
    return [_dataSource tableView: self
                       acceptDrop: sender
                              row: [self _getDraggedRow: sender]
                    dropOperation: NSTableViewDropAbove];
}

- (NSString *) description {
    return [NSString stringWithFormat: @"<%@ %0x08lx tableColumns: %@>",
                                       [self class], self, _tableColumns];
}

- (void) _moveUp: (BOOL) up extend: (BOOL) extend {

    NSInteger rowToSelect = -1;

    if ([_selectedRowIndexes count] == 0)
        rowToSelect = 0;
    else if (up) {
        NSInteger first = [_selectedRowIndexes firstIndex];
        if (first > 0)
            rowToSelect = first - 1;
        else if (!extend)
            rowToSelect = first;
    } else {
        NSInteger last = [_selectedRowIndexes lastIndex];
        if (last < [self numberOfRows] - 1)
            rowToSelect = last + 1;
        else if (!extend)
            rowToSelect = last;
    }

    if (rowToSelect != -1) {
        [self selectRow: rowToSelect byExtendingSelection: extend];
        [self scrollRowToVisible: rowToSelect];
    }
}

- (void) moveUp: sender {
    [self _moveUp: YES extend: NO];
}

- (void) moveUpAndModifySelection: sender {
    [self _moveUp: YES extend: YES];
}

- (void) moveDown: sender {
    [self _moveUp: NO extend: NO];
}

- (void) moveDownAndModifySelection: sender {
    [self _moveUp: NO extend: YES];
}

- (void)_writePersistentTableColumns {
    NSUnimplementedMethod();
}

// GUESS: private, sent by an application (Notes' note list, inside an animation group) when the bound array of the table
// changes, with the array before and after and the animation for the rows inserted and removed. There are no row
// animations here, so the table reloads.
- (void) applyPermutationsFromArray: (NSArray *) fromArray
                            toArray: (NSArray *) toArray
                  insertionAnimation: (NSTableViewAnimationOptions) insertionAnimation
                   removalAnimation: (NSTableViewAnimationOptions) removalAnimation
{
    [self reloadData];
}

- (void) registerNib: (NSNib *) nib forIdentifier: (NSString *) identifier {
    if (nib && identifier) {
        if (_prototypeViews == nil)
            _prototypeViews = [[NSMutableDictionary alloc] init];
        [_prototypeViews setObject: nib forKey: identifier];
    }
}

- (NSView *) viewAtColumn: (NSInteger) column row: (NSInteger) row makeIfNecessary: (BOOL) makeIfNecessary {
    if (column >= 0 && column < [_tableColumns count] && [self _delegateProvidesCellViews]) {
        if (!makeIfNecessary)
            return [cellViewCache(self) objectForKey: cellViewKey(column, row)];
        return [self _cellViewAtColumn: column row: row];
    }
    return nil;
}

- (NSView *) makeViewWithIdentifier: (NSString *) identifier owner: (id) owner {
    if (identifier == nil)
        return nil;

    // 1. Check reusable views pool
    NSMutableArray *reusable = [_reusableViews objectForKey: identifier];
    if ([reusable count] > 0) {
        NSView *view = [[[reusable lastObject] retain] autorelease];
        [reusable removeLastObject];
        return view;
    }

    // A nib registered for the identifier is instantiated for each new cell view, as on macOS.
    id registered = [_prototypeViews objectForKey: identifier];
    if ([registered isKindOfClass: [NSNib class]]) {
        NSArray *topLevelObjects = nil;
        if ([(NSNib *) registered instantiateWithOwner: owner topLevelObjects: &topLevelObjects]) {
            for (id object in topLevelObjects) {
                if ([object isKindOfClass: [NSView class]]) {
                    // The view carries the identifier it was asked for, so that it can wait in the reuse pool later.
                    if ([object identifier] == nil)
                        [object setIdentifier: identifier];
                    return object;
                }
            }
        }
        return nil;
    }

    // 2. Look for existing prototype decoded from nib
    NSView *prototype = [_prototypeViews objectForKey: identifier];
    if (prototype == nil) {
        for (NSView *subview in [self subviews]) {
            if ([[subview identifier] isEqualToString: identifier]) {
                prototype = subview;
                if (_prototypeViews == nil)
                    _prototypeViews = [[NSMutableDictionary alloc] init];
                [_prototypeViews setObject: prototype forKey: identifier];
                break;
            }
        }
    }

    if (prototype != nil) {
        if (_activeRowViews == nil)
            _activeRowViews = [[NSMutableArray alloc] init];

        if (![_activeRowViews containsObject: prototype]) {
            [_activeRowViews addObject: prototype];
            return prototype;
        }
    }

    // 3. Fallback: instantiate programmatic cell view
    Class viewClass = NSClassFromString(identifier);
    if (viewClass == nil) {
        viewClass = [NSTableCellView class];
    }

    CGFloat rowH = [self rowHeight];
    if (rowH < 36.0) rowH = 40.0;

    NSTableCellView *cellView = [[[viewClass alloc] initWithFrame: NSMakeRect(0, 0, [self bounds].size.width, rowH)] autorelease];
    [cellView setIdentifier: identifier];

    NSImageView *iv = [[[NSImageView alloc] initWithFrame: NSMakeRect(6, (rowH - 32) / 2.0, 32, 32)] autorelease];
    [iv setImage: [NSImage imageNamed: @"NSFolder"]];
    [cellView addSubview: iv];
    [cellView setImageView: iv];

    NSTextField *tf = [[[NSTextField alloc] initWithFrame: NSMakeRect(46, 3, [self bounds].size.width - 54, 18)] autorelease];
    [tf setBordered: NO];
    [tf setDrawsBackground: NO];
    [tf setEditable: NO];
    [tf setSelectable: NO];
    [tf setFont: [NSFont systemFontOfSize: 13.0]];
    [tf setTextColor: [NSColor controlTextColor]];
    [cellView addSubview: tf];
    [cellView setTextField: tf];

    NSTextField *secondTf = [[[NSTextField alloc] initWithFrame: NSMakeRect(46, 21, [self bounds].size.width - 54, 15)] autorelease];
    [secondTf setBordered: NO];
    [secondTf setDrawsBackground: NO];
    [secondTf setEditable: NO];
    [secondTf setSelectable: NO];
    [secondTf setFont: [NSFont systemFontOfSize: 11.0]];
    [secondTf setTextColor: [NSColor darkGrayColor]];
    [cellView addSubview: secondTf];
    [cellView setSecondTextField: secondTf];

    if (_activeRowViews == nil)
        _activeRowViews = [[NSMutableArray alloc] init];
    [_activeRowViews addObject: cellView];

    return cellView;
}

- (void)_readPersistentTableColumns {
    NSUnimplementedMethod();
}

- (NSTableViewDraggingDestinationFeedbackStyle) draggingDestinationFeedbackStyle {
    return _draggingDestinationFeedbackStyle;
}

- (void) setDraggingDestinationFeedbackStyle: (NSTableViewDraggingDestinationFeedbackStyle) style {
    _draggingDestinationFeedbackStyle = style;
}

@end

@implementation NSTableView (Bindings)

@end

@implementation NSTableView (NSTableViewStyle)

- (NSTableViewStyle) style {
    return _style == NSTableViewStyleAutomatic ? NSTableViewStylePlain : _style;
}

- (void) setStyle: (NSTableViewStyle) style {
    _style = style;
}

// Private AppKit: the insets a table view style adds around its rows. Cocotron
// has only the plain style.
- (NSEdgeInsets) _styleContentInsets {
    return NSEdgeInsetsMake(0, 0, 0, 0);
}

@end
