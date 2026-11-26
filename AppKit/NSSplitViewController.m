/*
 This file is part of Darling.

 Copyright (C) 2021 Lubos Dolezel

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#import <AppKit/NSSplitView.h>
#import <AppKit/NSSplitViewController.h>
#import <AppKit/NSSplitViewItem.h>
#import <objc/runtime.h>

// The size an item's view had when it joined the split view, kept until the item is laid out as a non-flexible item. Associated, not
// an ivar: an app subclasses this controller from the system's image, which fixes the instance layout (which is also why the
// ivar _itemsLaidOut stays in the header, now unused).
static char joinSizeKey;

@implementation NSSplitViewController

// Key names follow GNUstep's NSSplitViewController (libs-gui, LGPL-2.1+).
- (instancetype) initWithCoder: (NSCoder *) coder {
    if ((self = [super initWithCoder: coder]) == nil)
        return nil;

    if ([coder allowsKeyedCoding]) {
        [self setSplitView: [coder decodeObjectForKey: @"NSSplitView"]];
        [self setSplitViewItems: [coder decodeObjectForKey: @"NSSplitViewItems"]];
    }
    return self;
}

- (void) dealloc {
    [_splitView release];
    [_splitViewItems release];
    [super dealloc];
}

- (NSSplitView *) splitView {
    if (_splitView == nil) {
        _splitView = [[NSSplitView alloc] initWithFrame: NSZeroRect];
        // As on macOS: a split view controller lays its items out side by side unless told otherwise.
        [_splitView setVertical: YES];
    }
    return _splitView;
}

- (void) setSplitView: (NSSplitView *) splitView {
    splitView = [splitView retain];
    [_splitView release];
    _splitView = splitView;
}

- (NSArray *) splitViewItems {
    return _splitViewItems ? [[_splitViewItems copy] autorelease]
                           : [NSArray array];
}

- (void) setSplitViewItems: (NSArray *) items {
    items = [items copy];
    while ([_splitViewItems count] > 0)
        [self removeSplitViewItem: [_splitViewItems lastObject]];
    for (NSSplitViewItem *item in items)
        [self addSplitViewItem: item];
    [items release];
}

- (void) addSplitViewItem: (NSSplitViewItem *) item {
    [self insertSplitViewItem: item atIndex: [_splitViewItems count]];
}

// Lays the items out along the split axis as macOS does: collapsed items are hidden and take no space, each other
// item keeps its thickness within its minimum and maximum, and the item with the lowest holding priority, the last of
// equals, takes the rest. An item's first thickness is its preferred fraction of the split view if it has one, else the
// thickness its view had when it joined (a nib sizes it), else its minimum; it applies when the item is first laid out as
// a non-flexible item, so an item that was the flexible one while the others were still joining keeps it for later. The
// documentation names the preferred fraction and the minimum, not the view's own size; that the view's size counts is
// GUESS (rung 6).
- (void) _layoutSplitViewItems {
    NSSplitView *splitView = _splitView;
    if (splitView == nil || _layingOutItems || [_splitViewItems count] == 0)
        return;

    NSMutableArray *visible = [NSMutableArray array];
    for (NSSplitViewItem *item in _splitViewItems) {
        NSView *view = [[item viewController] view];
        if (view == nil || [view superview] != splitView)
            continue;
        [view setHidden: [item isCollapsed]];
        if (![item isCollapsed])
            [visible addObject: item];
    }
    NSUInteger count = [visible count];
    if (count == 0)
        return;

    BOOL vertical = [splitView isVertical];
    NSSize size = [splitView bounds].size;
    CGFloat length = vertical ? size.width : size.height;
    CGFloat cross = vertical ? size.height : size.width;
    CGFloat divider = [splitView dividerThickness];
    CGFloat space = length - divider * (count - 1);
    if (space < 1)
        return;

    NSSplitViewItem *flexible = nil;
    for (NSSplitViewItem *item in visible)
        if (flexible == nil || [item holdingPriority] <= [flexible holdingPriority])
            flexible = item;

    CGFloat thickness[count];
    CGFloat taken = 0;
    for (NSUInteger i = 0; i < count; i++) {
        NSSplitViewItem *item = [visible objectAtIndex: i];
        NSRect frame = [[[item viewController] view] frame];
        CGFloat lo = [item minimumThickness] >= 0 ? [item minimumThickness] : 0;
        CGFloat hi = [item maximumThickness] >= 0 ? [item maximumThickness] : CGFLOAT_MAX;
        CGFloat current = vertical ? NSWidth(frame) : NSHeight(frame);
        CGFloat wanted = current > 0 ? current : lo;
        NSValue *joinSize = objc_getAssociatedObject(item, &joinSizeKey);
        if (item == flexible) {
            thickness[i] = 0;
            continue;
        }
        if (joinSize != nil) {
            NSSize joined = [joinSize sizeValue];
            CGFloat joinThickness = vertical ? joined.width : joined.height;
            wanted = [item preferredThicknessFraction] >= 0 ? [item preferredThicknessFraction] * space
                   : (joinThickness > 0 ? joinThickness : lo);
            objc_setAssociatedObject(item, &joinSizeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        thickness[i] = MIN(MAX(wanted, lo), hi);
        taken += thickness[i];
    }
    for (NSUInteger i = 0; i < count; i++) {
        NSSplitViewItem *item = [visible objectAtIndex: i];
        if (item != flexible)
            continue;
        CGFloat lo = [item minimumThickness] >= 0 ? [item minimumThickness] : 0;
        CGFloat hi = [item maximumThickness] >= 0 ? [item maximumThickness] : CGFLOAT_MAX;
        thickness[i] = MIN(MAX(space - taken, lo), hi);
    }

    _layingOutItems = YES;
    CGFloat position = 0;
    for (NSUInteger i = 0; i < count; i++) {
        NSView *view = [[[visible objectAtIndex: i] viewController] view];
        [view setFrame: vertical ? NSMakeRect(position, 0, thickness[i], cross)
                                 : NSMakeRect(0, position, cross, thickness[i])];
        position += thickness[i] + divider;
    }
    _layingOutItems = NO;
    [splitView setNeedsDisplay: YES];
}

// The widths the items' views had when they joined only matter until every item has joined; after that the current frames rule, so a
// flexible item that later stops being flexible keeps the width it has instead of jumping back to its nib width.
- (void) _dropJoinSizes {
    for (NSSplitViewItem *item in _splitViewItems)
        objc_setAssociatedObject(item, &joinSizeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void) splitView: (NSSplitView *) splitView resizeSubviewsWithOldSize: (NSSize) oldSize {
    [self _layoutSplitViewItems];
    [self _dropJoinSizes];
}

// NSSplitView's -adjustSubviews, which a view joining or leaving needs for the resize notifications it posts,
// rescales every subview in proportion. That would change the thickness an item already has, so the items' frames are put back
// and -_layoutSplitViewItems decides the thickness.
- (void) _adjustSubviewsKeepingItemFrames {
    NSSplitView *splitView = [self splitView];
    NSMutableArray *views = [NSMutableArray array];
    NSMutableArray *frames = [NSMutableArray array];

    for (NSSplitViewItem *item in _splitViewItems) {
        NSView *view = [[item viewController] view];
        if (view != nil && [view superview] == splitView) {
            [views addObject: view];
            [frames addObject: [NSValue valueWithRect: [view frame]]];
        }
    }
    [splitView adjustSubviews];
    for (NSUInteger i = 0; i < [views count]; i++)
        [[views objectAtIndex: i] setFrame: [[frames objectAtIndex: i] rectValue]];
}

- (void) _addViewOfItemAtIndex: (NSUInteger) index {
    NSSplitView *splitView = [self splitView];
    NSView *view = [[[_splitViewItems objectAtIndex: index] viewController] view];
    NSView *previous = index == 0 ? nil
            : [[[_splitViewItems objectAtIndex: index - 1] viewController] view];

    if (view == nil)
        return;
    objc_setAssociatedObject([_splitViewItems objectAtIndex: index], &joinSizeKey, [NSValue valueWithSize: [view frame].size],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [view removeFromSuperview];
    [splitView addSubview: view
               positioned: previous ? NSWindowAbove : NSWindowBelow
               relativeTo: previous];
    [self _adjustSubviewsKeepingItemFrames];
    [self _layoutSplitViewItems];
}

- (void) insertSplitViewItem: (NSSplitViewItem *) item
                     atIndex: (NSInteger) index
{
    NSViewController *viewController = [item viewController];

    if (viewController == nil || index < 0 ||
        index > (NSInteger) [_splitViewItems count])
        [NSException raise: NSInvalidArgumentException
                    format: @"-[%@ %@] invalid item %@ or index %ld",
                            [self class], NSStringFromSelector(_cmd), item,
                            (long) index];

    [item retain];
    // Detach from a previous parent first, which may shift our own indices.
    if ([viewController parentViewController] != nil)
        [viewController removeFromParentViewController];
    if (index > (NSInteger) [_splitViewItems count])
        index = [_splitViewItems count];

    if (_splitViewItems == nil)
        _splitViewItems = [[NSMutableArray alloc] init];
    [_splitViewItems insertObject: item atIndex: index];
    [super insertChildViewController: viewController atIndex: index];
    if (_view != nil)
        [self _addViewOfItemAtIndex: index];
    [item release];
}

- (void) removeSplitViewItem: (NSSplitViewItem *) item {
    NSUInteger index = [_splitViewItems indexOfObjectIdenticalTo: item];

    if (index == NSNotFound)
        [NSException raise: NSInvalidArgumentException
                    format: @"-[%@ %@] %@ is not an item of this controller",
                            [self class], NSStringFromSelector(_cmd), item];

    [item retain];
    if (_view != nil) {
        [[[item viewController] view] removeFromSuperview];
        [self _adjustSubviewsKeepingItemFrames];
        [self _layoutSplitViewItems];
    }
    [_splitViewItems removeObjectAtIndex: index];
    [super removeChildViewControllerAtIndex: index];
    [item release];
}

- (void) insertChildViewController: (NSViewController *) child
                           atIndex: (NSInteger) index
{
    [self insertSplitViewItem:
                  [NSSplitViewItem splitViewItemWithViewController: child]
                      atIndex: index];
}

- (void) removeChildViewControllerAtIndex: (NSInteger) index {
    [self removeSplitViewItem: [_splitViewItems objectAtIndex: index]];
}

- (NSSplitViewItem *) splitViewItemForViewController: (NSViewController *) viewController {
    for (NSSplitViewItem *item in _splitViewItems)
        if ([item viewController] == viewController)
            return item;
    return nil;
}

- (IBAction) toggleSidebar: (id) sender {
    for (NSSplitViewItem *item in _splitViewItems) {
        if ([item behavior] == NSSplitViewItemBehaviorSidebar && [item canCollapse]) {
            [item setCollapsed: ![item isCollapsed]];
            return;
        }
    }
}

- (void) loadView {
    [self setView: [self splitView]];
    // As on macOS the controller is its split view's delegate unless the application chose another.
    if ([[self splitView] delegate] == nil)
        [[self splitView] setDelegate: (id) self];
    for (NSUInteger i = 0; i < [_splitViewItems count]; i++)
        [self _addViewOfItemAtIndex: i];
    // A split view that has no size yet has not laid anything out; the first real layout (a resize) uses the join sizes, then drops them.
    NSSize size = [[self splitView] frame].size;
    if (size.width > 0 && size.height > 0)
        [self _dropJoinSizes];
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
