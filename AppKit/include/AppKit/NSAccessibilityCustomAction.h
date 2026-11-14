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

// The members are the ones Apple's documentation lists for NSAccessibilityCustomAction (macOS 10.13): the two
// initialisers and the four properties name, handler, target, selector.

#import <Foundation/Foundation.h>

@interface NSAccessibilityCustomAction : NSObject {
    NSString *_name;
    BOOL (^_handler)(void);
    id<NSObject> _target;
    SEL _selector;
}

// The handler returns whether the action was handled; it may be nil.
- (instancetype) initWithName: (NSString *) name handler: (BOOL (^)(void)) handler;
- (instancetype) initWithName: (NSString *) name target: (id<NSObject>) target selector: (SEL) selector;

@property(copy) NSString *name;
@property(copy) BOOL (^handler)(void);
// Not retained: the documentation calls the target weak (the Swift type is an optional NSObjectProtocol).
@property(assign) id<NSObject> target;
@property SEL selector;

@end
