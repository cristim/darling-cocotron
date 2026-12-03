/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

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

#import <AppKit/NSAccessibilityCustomRotor.h>

// Public API (macOS 10.13): the objects hold what they are given. The header does not say what the target range of
// a new item result is; QUIRK, inference tier: {NSNotFound, 0}, the "no range of interest" its documentation names.
// A rotor made from a label has type Custom, one made from a type has an empty label. Test:
// tests/appkit-accessibility-custom-rotor.m
@implementation NSAccessibilityCustomRotor

@synthesize type = _type;
@synthesize itemSearchDelegate = _itemSearchDelegate;
@synthesize itemLoadingDelegate = _itemLoadingDelegate;

- (instancetype) initWithLabel: (NSString *) label
            itemSearchDelegate: (id<NSAccessibilityCustomRotorItemSearchDelegate>) itemSearchDelegate
{
    if ((self = [super init]) != nil) {
        _type = NSAccessibilityCustomRotorTypeCustom;
        _label = [label copy];
        _itemSearchDelegate = itemSearchDelegate;
    }
    return self;
}

- (instancetype) initWithRotorType: (NSAccessibilityCustomRotorType) rotorType
                itemSearchDelegate: (id<NSAccessibilityCustomRotorItemSearchDelegate>) itemSearchDelegate
{
    if ((self = [super init]) != nil) {
        _type = rotorType;
        _label = [@"" copy];
        _itemSearchDelegate = itemSearchDelegate;
    }
    return self;
}

- (NSString *) label {
    return _label;
}

- (void) setLabel: (NSString *) label {
    if (label == _label)
        return;
    [_label release];
    _label = [label copy];
}

- (void) dealloc {
    [_label release];
    [super dealloc];
}

@end

@implementation NSAccessibilityCustomRotorSearchParameters

@synthesize currentItem = _currentItem;
@synthesize searchDirection = _searchDirection;
@synthesize filterString = _filterString;

- (instancetype) init {
    if ((self = [super init]) != nil)
        _filterString = [@"" copy];
    return self;
}

- (void) dealloc {
    [_currentItem release];
    [_filterString release];
    [super dealloc];
}

@end

@implementation NSAccessibilityCustomRotorItemResult

@synthesize targetElement = _targetElement;
@synthesize itemLoadingToken = _itemLoadingToken;
@synthesize targetRange = _targetRange;
@synthesize customLabel = _customLabel;

- (instancetype) initWithTargetElement: (id<NSAccessibilityElement>) targetElement {
    if ((self = [super init]) != nil) {
        _targetElement = targetElement;
        _targetRange = NSMakeRange(NSNotFound, 0);
    }
    return self;
}

- (instancetype) initWithItemLoadingToken: (NSAccessibilityLoadingToken) itemLoadingToken
                              customLabel: (NSString *) customLabel
{
    if ((self = [super init]) != nil) {
        _itemLoadingToken = [itemLoadingToken retain];
        _customLabel = [customLabel copy];
        _targetRange = NSMakeRange(NSNotFound, 0);
    }
    return self;
}

- (void) dealloc {
    [(id) _itemLoadingToken release];
    [_customLabel release];
    [super dealloc];
}

@end
