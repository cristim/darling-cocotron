/*
 This file is part of Darling.

 Copyright (C) 2026 Darling developers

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

// From Apple's documentation: initWithCount: makes a badge with a count and an empty string; the predefined types display
// localizable, pluralized strings; the documentation lists NSCopying only.
// GUESS (not in the public documentation, not observed on a Mac), all of it:
//  - the raw values of NSMenuItemBadgeType (the documentation lists the cases alphabetically and gives no values);
//  - the predefined strings are not known, so a typed badge's stringValue is empty too (a bare count would be wrong);
//  - a string badge has type none and an item count of 0, and a count badge made without a type has type none;
//  - a negative count is kept as given.
// Nothing here draws a badge or attaches it to an NSMenuItem.

#import <AppKit/NSMenuItemBadge.h>

@implementation NSMenuItemBadge {
    NSInteger _itemCount;
    NSString *_stringValue;
    NSMenuItemBadgeType _type;
}

- (instancetype) initWithCount: (NSInteger) itemCount type: (NSMenuItemBadgeType) type {
    if ((self = [super init])) {
        _itemCount = itemCount;
        _type = type;
        _stringValue = @"";
    }
    return self;
}

- (instancetype) initWithCount: (NSInteger) itemCount {
    return [self initWithCount: itemCount type: NSMenuItemBadgeTypeNone];
}

- (instancetype) initWithString: (NSString *) string {
    if ((self = [super init])) {
        _stringValue = [string copy];
        _type = NSMenuItemBadgeTypeNone;
    }
    return self;
}

+ (NSMenuItemBadge *) alertsWithCount: (NSInteger) itemCount {
    return [[[self alloc] initWithCount: itemCount type: NSMenuItemBadgeTypeAlerts] autorelease];
}

+ (NSMenuItemBadge *) newItemsWithCount: (NSInteger) itemCount {
    return [[[self alloc] initWithCount: itemCount type: NSMenuItemBadgeTypeNewItems] autorelease];
}

+ (NSMenuItemBadge *) updatesWithCount: (NSInteger) itemCount {
    return [[[self alloc] initWithCount: itemCount type: NSMenuItemBadgeTypeUpdates] autorelease];
}

- (void) dealloc {
    [_stringValue release];
    [super dealloc];
}

- (NSInteger) itemCount {
    return _itemCount;
}

- (NSString *) stringValue {
    return _stringValue;
}

- (NSMenuItemBadgeType) type {
    return _type;
}

- (id) copyWithZone: (NSZone *) zone {
    return [self retain];
}

@end
