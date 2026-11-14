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

// A Touch Bar button item, with the members Apple's documentation lists (the documentation shows only the Swift
// initializers; their Objective-C factory spellings below are a GUESS, not in the public documentation). The Touch
// Bar never renders on Darling, so the item only stores what it is given.

#import <AppKit/NSTouchBarItem.h>

@class NSColor, NSImage;

@interface NSButtonTouchBarItem : NSTouchBarItem

+ (instancetype) buttonTouchBarItemWithIdentifier: (NSTouchBarItemIdentifier) identifier
                                            title: (NSString *) title
                                           target: (id) target
                                           action: (SEL) action;
+ (instancetype) buttonTouchBarItemWithIdentifier: (NSTouchBarItemIdentifier) identifier
                                            image: (NSImage *) image
                                           target: (id) target
                                           action: (SEL) action;
+ (instancetype) buttonTouchBarItemWithIdentifier: (NSTouchBarItemIdentifier) identifier
                                            title: (NSString *) title
                                            image: (NSImage *) image
                                           target: (id) target
                                           action: (SEL) action;

@property(copy) NSString *title;
@property(strong, nullable) NSImage *image;
@property(weak, nullable) id target;
@property(nullable) SEL action;
@property(getter=isEnabled) BOOL enabled;
@property(copy, nullable) NSColor *bezelColor;
@property(copy, null_resettable) NSString *customizationLabel;

@end
