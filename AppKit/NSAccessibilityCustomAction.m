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

// From Apple's documentation: the initialisers and properties of the header; the handler is "the closure that handles the
// execution of the action", the target "the object that performs the action through a selector".
//
// The ObjC declarations document name and handler as copy, and the target as weak: a zeroing reference, so the target reads nil
// once it is gone (kept with the runtime's weak references, which this non-ARC file calls directly).
//
// GUESS (not in the public documentation, not observed on a Mac):
//  - after -initWithName:handler: the target is nil and the selector NULL, and after -initWithName:target:selector: the
//    handler is nil (the other form's members are unset);
//  - nothing is validated (a nil name or a nil target is stored as given).
// Nothing performs the action: the accessibility clients that would ask for it do not exist on this backend, so the
// object is a record of what the app registered, which is all an app can observe of it here.

#import <AppKit/NSAccessibilityCustomAction.h>
#import <objc/runtime.h>

// objc_storeWeak and objc_loadWeak are exported by the objc runtime; declared here in case its public header does not.
OBJC_EXPORT id objc_storeWeak(id *location, id obj);
OBJC_EXPORT id objc_loadWeak(id *location);

@implementation NSAccessibilityCustomAction
@synthesize name = _name;
@synthesize handler = _handler;
@synthesize selector = _selector;

- (instancetype) initWithName: (NSString *) name handler: (BOOL (^)(void)) handler {
    if ((self = [super init])) {
        _name = [name copy];
        _handler = [handler copy];
    }
    return self;
}

- (instancetype) initWithName: (NSString *) name target: (id<NSObject>) target selector: (SEL) selector {
    if ((self = [super init])) {
        _name = [name copy];
        objc_storeWeak(&_target, target);
        _selector = selector;
    }
    return self;
}

- (id<NSObject>) target {
    return objc_loadWeak(&_target);
}

- (void) setTarget: (id<NSObject>) target {
    objc_storeWeak(&_target, target);
}

- (void) dealloc {
    objc_storeWeak(&_target, nil);
    [_name release];
    [_handler release];
    [super dealloc];
}

@end
