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

// macOS 14 menu item badge, declared as Apple's documentation spells it (initWithCount:type: is the documented
// Objective-C initializer; the Swift initializers and factories import as the first three methods).
// The raw values of NSMenuItemBadgeType are not in the public documentation (GUESS, see the .m).

#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, NSMenuItemBadgeType) {
    NSMenuItemBadgeTypeNone = 0,
    NSMenuItemBadgeTypeAlerts = 1,
    NSMenuItemBadgeTypeNewItems = 2,
    NSMenuItemBadgeTypeUpdates = 3,
} NS_SWIFT_NAME(NSMenuItemBadge.BadgeType);

@interface NSMenuItemBadge : NSObject <NSCopying, NSSecureCoding>

- (instancetype) initWithCount: (NSInteger) itemCount;
- (instancetype) initWithString: (NSString *) string;
- (instancetype) initWithCount: (NSInteger) itemCount type: (NSMenuItemBadgeType) type;

+ (NSMenuItemBadge *) alertsWithCount: (NSInteger) itemCount;
+ (NSMenuItemBadge *) newItemsWithCount: (NSInteger) itemCount;
+ (NSMenuItemBadge *) updatesWithCount: (NSInteger) itemCount;

@property(readonly) NSInteger itemCount;
@property(readonly, copy, nullable) NSString *stringValue;
@property(readonly) NSMenuItemBadgeType type;

@end
