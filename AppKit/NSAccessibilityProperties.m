/*
 This file is part of Darling.

 Darling is free software; you can redistribute it and/or modify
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

// NSAccessibility properties of the public protocol that applications set on
// cells and views. They are kept and returned; nothing exposes them to an
// assistive technology. Only the ones an application has been seen to set are
// here: add the next one next to these.
#import <AppKit/NSCell.h>
#import <AppKit/NSView.h>
#import <objc/runtime.h>

static char roleKey;
static char roleDescriptionKey;

@interface NSCell (NSAccessibilityProperties)
- (NSString *) accessibilityRole;
- (void) setAccessibilityRole: (NSString *) role;
- (NSString *) accessibilityRoleDescription;
- (void) setAccessibilityRoleDescription: (NSString *) description;
@end

@implementation NSCell (NSAccessibilityProperties)

- (NSString *) accessibilityRole {
    return objc_getAssociatedObject(self, &roleKey);
}

- (void) setAccessibilityRole: (NSString *) role {
    objc_setAssociatedObject(self, &roleKey, role, OBJC_ASSOCIATION_COPY);
}

- (NSString *) accessibilityRoleDescription {
    return objc_getAssociatedObject(self, &roleDescriptionKey);
}

- (void) setAccessibilityRoleDescription: (NSString *) description {
    objc_setAssociatedObject(self, &roleDescriptionKey, description, OBJC_ASSOCIATION_COPY);
}

@end

@interface NSView (NSAccessibilityProperties)
- (NSString *) accessibilityRole;
- (void) setAccessibilityRole: (NSString *) role;
- (NSString *) accessibilityRoleDescription;
- (void) setAccessibilityRoleDescription: (NSString *) description;
@end

@implementation NSView (NSAccessibilityProperties)

- (NSString *) accessibilityRole {
    return objc_getAssociatedObject(self, &roleKey);
}

- (void) setAccessibilityRole: (NSString *) role {
    objc_setAssociatedObject(self, &roleKey, role, OBJC_ASSOCIATION_COPY);
}

- (NSString *) accessibilityRoleDescription {
    return objc_getAssociatedObject(self, &roleDescriptionKey);
}

- (void) setAccessibilityRoleDescription: (NSString *) description {
    objc_setAssociatedObject(self, &roleDescriptionKey, description, OBJC_ASSOCIATION_COPY);
}

@end
