/* This file is part of Darling.

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>. */

#import <AppKit/NSKeyValueBinding.h>
#import <AppKit/NSController.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSString.h>

// NSKeyValueBinding.h (public, 10.14) declares NSBindingSelectionMarker and says it is not instantiated or subclassed by
// clients. The three class properties return the objects the NSController.h globals hold, so a marker compares equal
// by identity whichever way it was obtained. (They are _NSControllerMarker strings, not instances of this class: the
// binders and cells treat markers as strings.)
@implementation NSBindingSelectionMarker

static NSMutableDictionary *placeholders;

+ (void) initialize {
    if (self == [NSBindingSelectionMarker class])
        placeholders = [[NSMutableDictionary alloc] init];
}

+ (id) _markerForGlobal: (id *) global {
    // the globals are set up by NSController's +initialize
    [NSController class];
    return *global;
}

+ (NSBindingSelectionMarker *) multipleValuesSelectionMarker {
    return [self _markerForGlobal: &NSMultipleValuesMarker];
}

+ (NSBindingSelectionMarker *) noSelectionMarker {
    return [self _markerForGlobal: &NSNoSelectionMarker];
}

+ (NSBindingSelectionMarker *) notApplicableSelectionMarker {
    return [self _markerForGlobal: &NSNotApplicableMarker];
}

static NSString *placeholderKey(id marker, Class objectClass, NSString *binding) {
    return [NSString stringWithFormat: @"%@|%@|%@", marker == nil ? @"" : (NSString *) marker,
            objectClass == Nil ? @"" : NSStringFromClass(objectClass), binding == nil ? @"" : binding];
}

+ (void) setDefaultPlaceholder: (id) placeholder forMarker: (NSBindingSelectionMarker *) marker
                       onClass: (Class) objectClass withBinding: (NSBindingName) binding {
    NSString *key = placeholderKey(marker, objectClass, binding);
    @synchronized(placeholders) {
        if (placeholder == nil)
            [placeholders removeObjectForKey: key];
        else
            [placeholders setObject: placeholder forKey: key];
    }
}

+ (id) defaultPlaceholderForMarker: (NSBindingSelectionMarker *) marker
                           onClass: (Class) objectClass withBinding: (NSBindingName) binding {
    NSString *key = placeholderKey(marker, objectClass, binding);
    @synchronized(placeholders) {
        return [[[placeholders objectForKey: key] retain] autorelease];
    }
}

- (id) copyWithZone: (NSZone *) zone {
    return [self retain];
}

@end
