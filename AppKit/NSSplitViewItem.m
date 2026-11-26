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

#import <AppKit/NSSplitViewItem.h>
#import <AppKit/NSViewController.h>
#import <AppKit/NSSplitViewController.h>

@interface NSSplitViewController (NSSplitViewItemLayout)
- (void) _layoutSplitViewItems;
@end

@implementation NSSplitViewItem

- (void) _didChangeLayoutProperty {
    NSViewController *parent = [_viewController parentViewController];
    if ([parent isKindOfClass: [NSSplitViewController class]])
        [(NSSplitViewController *) parent _layoutSplitViewItems];
}

- (void) setCollapsed: (BOOL) collapsed {
    _collapsed = collapsed;
    [self _didChangeLayoutProperty];
}

- (void) setMinimumThickness: (CGFloat) thickness {
    _minimumThickness = thickness;
    [self _didChangeLayoutProperty];
}

- (void) setMaximumThickness: (CGFloat) thickness {
    _maximumThickness = thickness;
    [self _didChangeLayoutProperty];
}

@synthesize collapsed = _collapsed;
@synthesize canCollapse = _canCollapse;
@synthesize holdingPriority = _holdingPriority;
@synthesize behavior = _behavior;
@synthesize minimumThickness = _minimumThickness;
@synthesize maximumThickness = _maximumThickness;
@synthesize preferredThicknessFraction = _preferredThicknessFraction;
@synthesize automaticallyAdjustsSafeAreaInsets = _automaticallyAdjustsSafeAreaInsets;

+ (instancetype) splitViewItemWithViewController: (NSViewController *) viewController {
    NSSplitViewItem *item = [[[self alloc] init] autorelease];
    [item setViewController: viewController];
    return item;
}

+ (instancetype) sidebarWithViewController: (NSViewController *) viewController {
    NSSplitViewItem *item = [self splitViewItemWithViewController: viewController];
    item->_behavior = NSSplitViewItemBehaviorSidebar;
    item->_canCollapse = YES;
    item->_holdingPriority = NSLayoutPriorityDefaultLow + 10;
    return item;
}

+ (instancetype) contentListWithViewController: (NSViewController *) viewController {
    NSSplitViewItem *item = [self splitViewItemWithViewController: viewController];
    item->_behavior = NSSplitViewItemBehaviorContentList;
    return item;
}

- (instancetype) init {
    if ((self = [super init])) {
        _holdingPriority = NSLayoutPriorityDefaultLow;
        _minimumThickness = -1;
        _maximumThickness = -1;
        _preferredThicknessFraction = -1;
    }
    return self;
}

// Key names follow GNUstep's NSSplitViewItem (libs-gui, LGPL-2.1+).
- (instancetype) initWithCoder: (NSCoder *) coder {
    if (![coder allowsKeyedCoding])
        [NSException raise: NSInvalidArgumentException
                    format: @"-[%@ %@] requires a keyed coder", [self class],
                            NSStringFromSelector(_cmd)];
    if ((self = [self init]) == nil)
        return nil;

    [self setViewController: [coder decodeObjectForKey: @"NSSplitViewItemViewController"]];
    if ([coder containsValueForKey: @"NSHoldingPriority"])
        _holdingPriority = [coder decodeFloatForKey: @"NSHoldingPriority"];
    _collapsed = [coder decodeBoolForKey: @"NSCollapsed"];
    _behavior = [coder decodeIntegerForKey: @"NSBehavior"];
    // GUESS (rung 6): nib archive key @"NSCanCollapse" and sidebar default.
    if ([coder containsValueForKey: @"NSCanCollapse"])
        _canCollapse = [coder decodeBoolForKey: @"NSCanCollapse"];
    else
        _canCollapse = (_behavior == NSSplitViewItemBehaviorSidebar);
    return self;
}

- (void) dealloc {
    [_viewController release];
    [super dealloc];
}

- (NSViewController *) viewController {
    return _viewController;
}

- (void) setViewController: (NSViewController *) viewController {
    viewController = [viewController retain];
    [_viewController release];
    _viewController = viewController;
}

- (instancetype) animator {
    return self;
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
