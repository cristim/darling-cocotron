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

// The layout attributes of one scrubber item, with the members Apple's documentation lists (the documentation shows
// the Swift initializer init(forItemAt:); its Objective-C factory spelling is a GUESS, not in the public
// documentation). No scrubber layout in this tree produces them yet.

#import <Foundation/Foundation.h>

@interface NSScrubberLayoutAttributes : NSObject <NSCopying>

+ (instancetype) layoutAttributesForItemAtIndex: (NSInteger) index;

@property NSInteger itemIndex;
@property NSRect frame;
@property CGFloat alpha;

@end
