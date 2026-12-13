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

#import <AppKit/AppKitExport.h>
#import <AppKit/AppKitIvarLayout.h>
#import <AppKit/NSView.h>

@class NSLayoutConstraint, NSGridCell, NSGridColumn, NSGridRow;

// Public API as in Apple's NSGridView.h (macOS 10.12).
typedef NS_ENUM(NSInteger, NSGridCellPlacement) {
    NSGridCellPlacementInherited = 0,
    NSGridCellPlacementNone,
    NSGridCellPlacementLeading,
    NSGridCellPlacementTop = NSGridCellPlacementLeading,
    NSGridCellPlacementTrailing,
    NSGridCellPlacementBottom = NSGridCellPlacementTrailing,
    NSGridCellPlacementCenter,
    NSGridCellPlacementFill
};

typedef NS_ENUM(NSInteger, NSGridRowAlignment) {
    NSGridRowAlignmentInherited = 0,
    NSGridRowAlignmentNone,
    NSGridRowAlignmentFirstBaseline,
    NSGridRowAlignmentLastBaseline
};

APPKIT_EXPORT const CGFloat NSGridViewSizeForContent;

// Instance state lives in the extras struct of each class, so that on the legacy ABI every class keeps Apple's size
// (see AppKitIvarLayout.h): the pads are Apple's footprint minus the extras pointer.
@interface NSGridView : NSView <NSCoding> {
    NS_LEGACY_IVAR_PAD(_NSGridViewReserved, 44)
    @public
    NS_EXTRA_IVARS_BEGIN(NSGridView)
    NSMutableArray *_rows;
    NSMutableArray *_columns;
    NSGridCellPlacement _xPlacement;
    NSGridCellPlacement _yPlacement;
    NSGridRowAlignment _rowAlignment;
    CGFloat _rowSpacing;
    CGFloat _columnSpacing;
    NS_EXTRA_IVARS_END(NSGridView)
}
- (instancetype) initWithFrame: (NSRect) frameRect;
- (instancetype) initWithCoder: (NSCoder *) coder;
- (void) encodeWithCoder: (NSCoder *) coder;

+ (instancetype) gridViewWithNumberOfColumns: (NSInteger) columnCount rows: (NSInteger) rowCount;
+ (instancetype) gridViewWithViews: (NSArray *) rows;

@property (readonly) NSInteger numberOfRows;
@property (readonly) NSInteger numberOfColumns;

- (NSGridRow *) rowAtIndex: (NSInteger) index;
- (NSInteger) indexOfRow: (NSGridRow *) row;
- (NSGridColumn *) columnAtIndex: (NSInteger) index;
- (NSInteger) indexOfColumn: (NSGridColumn *) column;
- (NSGridCell *) cellAtColumnIndex: (NSInteger) columnIndex rowIndex: (NSInteger) rowIndex;
- (NSGridCell *) cellForView: (NSView *) view;

- (NSGridRow *) addRowWithViews: (NSArray *) views;
- (NSGridRow *) insertRowAtIndex: (NSInteger) index withViews: (NSArray *) views;
- (void) moveRowAtIndex: (NSInteger) fromIndex toIndex: (NSInteger) toIndex;
- (void) removeRowAtIndex: (NSInteger) index;

- (NSGridColumn *) addColumnWithViews: (NSArray *) views;
- (NSGridColumn *) insertColumnAtIndex: (NSInteger) index withViews: (NSArray *) views;
- (void) moveColumnAtIndex: (NSInteger) fromIndex toIndex: (NSInteger) toIndex;
- (void) removeColumnAtIndex: (NSInteger) index;

@property NSGridCellPlacement xPlacement;
@property NSGridCellPlacement yPlacement;
@property NSGridRowAlignment rowAlignment;
@property CGFloat rowSpacing;
@property CGFloat columnSpacing;

- (void) mergeCellsInHorizontalRange: (NSRange) hRange verticalRange: (NSRange) vRange;
@end

@interface NSGridRow : NSObject <NSCoding> {
    NS_LEGACY_IVAR_PAD(_NSGridRowReserved, 48)
    @public
    NS_EXTRA_IVARS_BEGIN(NSGridRow)
    NSGridView *_gridView;
    NSMutableArray *_cells;
    NSGridCellPlacement _yPlacement;
    NSGridRowAlignment _rowAlignment;
    CGFloat _height;
    CGFloat _topPadding;
    CGFloat _bottomPadding;
    BOOL _hidden;
    NS_EXTRA_IVARS_END(NSGridRow)
}
- (instancetype) initWithCoder: (NSCoder *) coder;
- (void) encodeWithCoder: (NSCoder *) coder;
@property (readonly, assign) NSGridView *gridView;
@property (readonly) NSInteger numberOfCells;
- (NSGridCell *) cellAtIndex: (NSInteger) index;
@property NSGridCellPlacement yPlacement;
@property NSGridRowAlignment rowAlignment;
@property CGFloat height;
@property CGFloat topPadding;
@property CGFloat bottomPadding;
@property (getter=isHidden) BOOL hidden;
- (void) mergeCellsInRange: (NSRange) range;
@end

@interface NSGridColumn : NSObject <NSCoding> {
    NS_LEGACY_IVAR_PAD(_NSGridColumnReserved, 40)
    @public
    NS_EXTRA_IVARS_BEGIN(NSGridColumn)
    NSGridView *_gridView;
    NSGridCellPlacement _xPlacement;
    CGFloat _width;
    CGFloat _leadingPadding;
    CGFloat _trailingPadding;
    BOOL _hidden;
    NS_EXTRA_IVARS_END(NSGridColumn)
}
- (instancetype) initWithCoder: (NSCoder *) coder;
- (void) encodeWithCoder: (NSCoder *) coder;
@property (readonly, assign) NSGridView *gridView;
@property (readonly) NSInteger numberOfCells;
- (NSGridCell *) cellAtIndex: (NSInteger) index;
@property NSGridCellPlacement xPlacement;
@property CGFloat width;
@property CGFloat leadingPadding;
@property CGFloat trailingPadding;
@property (getter=isHidden) BOOL hidden;
- (void) mergeCellsInRange: (NSRange) range;
@end

@interface NSGridCell : NSObject <NSCoding> {
    NS_LEGACY_IVAR_PAD(_NSGridCellReserved, 40)
    @public
    NS_EXTRA_IVARS_BEGIN(NSGridCell)
    NSGridView *_gridView;
    NSView *_contentView;
    NSGridCellPlacement _xPlacement;
    NSGridCellPlacement _yPlacement;
    NSGridRowAlignment _rowAlignment;
    NSArray *_customPlacementConstraints;
    BOOL _hiddenByGrid;
    NS_EXTRA_IVARS_END(NSGridCell)
}
- (instancetype) initWithCoder: (NSCoder *) coder;
- (void) encodeWithCoder: (NSCoder *) coder;
@property (strong) NSView *contentView;
@property (class, readonly, strong) NSView *emptyContentView;
@property (readonly, assign) NSGridRow *row;
@property (readonly, assign) NSGridColumn *column;
@property NSGridCellPlacement xPlacement;
@property NSGridCellPlacement yPlacement;
@property NSGridRowAlignment rowAlignment;
@property (copy) NSArray *customPlacementConstraints;
@end
