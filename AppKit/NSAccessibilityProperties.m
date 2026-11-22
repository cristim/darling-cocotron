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
static char axObjChildrenKey;
static char axObjSubroleKey;
static char axObjParentKey;
static char axObjContentsKey;
static char axObjRowsKey;
static char axObjColumnsKey;
static char axObjSelectedChildrenKey;
static char axObjVisibleChildrenKey;
static char axObjPlaceholderValueKey;
static char axObjTitleUIElementKey;
static char axObjLinkedUIElementsKey;
static char axObjValueDescriptionKey;
static char axBoolSelectedKey;
static char axBoolEnabledKey;
static char axBoolFocusedKey;
static char axBoolHiddenKey;
static char axOrientationKey;

@interface NSCell (NSAccessibilityProperties)
- (NSString *) accessibilityRole;
- (void) setAccessibilityRole: (NSString *) role;
- (NSString *) accessibilityRoleDescription;
- (void) setAccessibilityRoleDescription: (NSString *) description;
- (id) accessibilityChildren;
- (void) setAccessibilityChildren: (id) value;
- (id) accessibilitySubrole;
- (void) setAccessibilitySubrole: (id) value;
- (id) accessibilityParent;
- (void) setAccessibilityParent: (id) value;
- (id) accessibilityContents;
- (void) setAccessibilityContents: (id) value;
- (id) accessibilityRows;
- (void) setAccessibilityRows: (id) value;
- (id) accessibilityColumns;
- (void) setAccessibilityColumns: (id) value;
- (id) accessibilitySelectedChildren;
- (void) setAccessibilitySelectedChildren: (id) value;
- (id) accessibilityVisibleChildren;
- (void) setAccessibilityVisibleChildren: (id) value;
- (id) accessibilityPlaceholderValue;
- (void) setAccessibilityPlaceholderValue: (id) value;
- (id) accessibilityTitleUIElement;
- (void) setAccessibilityTitleUIElement: (id) value;
- (id) accessibilityLinkedUIElements;
- (void) setAccessibilityLinkedUIElements: (id) value;
- (id) accessibilityValueDescription;
- (void) setAccessibilityValueDescription: (id) value;
- (BOOL) isAccessibilitySelected;
- (void) setAccessibilitySelected: (BOOL) value;
- (BOOL) isAccessibilityEnabled;
- (void) setAccessibilityEnabled: (BOOL) value;
- (BOOL) isAccessibilityFocused;
- (void) setAccessibilityFocused: (BOOL) value;
- (BOOL) isAccessibilityHidden;
- (void) setAccessibilityHidden: (BOOL) value;
- (NSInteger) accessibilityOrientation;
- (void) setAccessibilityOrientation: (NSInteger) value;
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

- (id) accessibilityChildren {
    return objc_getAssociatedObject(self, &axObjChildrenKey);
}

- (void) setAccessibilityChildren: (id) value {
    objc_setAssociatedObject(self, &axObjChildrenKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilitySubrole {
    return objc_getAssociatedObject(self, &axObjSubroleKey);
}

- (void) setAccessibilitySubrole: (id) value {
    objc_setAssociatedObject(self, &axObjSubroleKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityParent {
    return objc_getAssociatedObject(self, &axObjParentKey);
}

- (void) setAccessibilityParent: (id) value {
    objc_setAssociatedObject(self, &axObjParentKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityContents {
    return objc_getAssociatedObject(self, &axObjContentsKey);
}

- (void) setAccessibilityContents: (id) value {
    objc_setAssociatedObject(self, &axObjContentsKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityRows {
    return objc_getAssociatedObject(self, &axObjRowsKey);
}

- (void) setAccessibilityRows: (id) value {
    objc_setAssociatedObject(self, &axObjRowsKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityColumns {
    return objc_getAssociatedObject(self, &axObjColumnsKey);
}

- (void) setAccessibilityColumns: (id) value {
    objc_setAssociatedObject(self, &axObjColumnsKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilitySelectedChildren {
    return objc_getAssociatedObject(self, &axObjSelectedChildrenKey);
}

- (void) setAccessibilitySelectedChildren: (id) value {
    objc_setAssociatedObject(self, &axObjSelectedChildrenKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityVisibleChildren {
    return objc_getAssociatedObject(self, &axObjVisibleChildrenKey);
}

- (void) setAccessibilityVisibleChildren: (id) value {
    objc_setAssociatedObject(self, &axObjVisibleChildrenKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityPlaceholderValue {
    return objc_getAssociatedObject(self, &axObjPlaceholderValueKey);
}

- (void) setAccessibilityPlaceholderValue: (id) value {
    objc_setAssociatedObject(self, &axObjPlaceholderValueKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityTitleUIElement {
    return objc_getAssociatedObject(self, &axObjTitleUIElementKey);
}

- (void) setAccessibilityTitleUIElement: (id) value {
    objc_setAssociatedObject(self, &axObjTitleUIElementKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityLinkedUIElements {
    return objc_getAssociatedObject(self, &axObjLinkedUIElementsKey);
}

- (void) setAccessibilityLinkedUIElements: (id) value {
    objc_setAssociatedObject(self, &axObjLinkedUIElementsKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityValueDescription {
    return objc_getAssociatedObject(self, &axObjValueDescriptionKey);
}

- (void) setAccessibilityValueDescription: (id) value {
    objc_setAssociatedObject(self, &axObjValueDescriptionKey, value, OBJC_ASSOCIATION_COPY);
}

- (BOOL) isAccessibilitySelected {
    return [objc_getAssociatedObject(self, &axBoolSelectedKey) boolValue];
}

- (void) setAccessibilitySelected: (BOOL) value {
    objc_setAssociatedObject(self, &axBoolSelectedKey, [NSNumber numberWithBool: value], OBJC_ASSOCIATION_RETAIN);
}

- (BOOL) isAccessibilityEnabled {
    return [objc_getAssociatedObject(self, &axBoolEnabledKey) boolValue];
}

- (void) setAccessibilityEnabled: (BOOL) value {
    objc_setAssociatedObject(self, &axBoolEnabledKey, [NSNumber numberWithBool: value], OBJC_ASSOCIATION_RETAIN);
}

- (BOOL) isAccessibilityFocused {
    return [objc_getAssociatedObject(self, &axBoolFocusedKey) boolValue];
}

- (void) setAccessibilityFocused: (BOOL) value {
    objc_setAssociatedObject(self, &axBoolFocusedKey, [NSNumber numberWithBool: value], OBJC_ASSOCIATION_RETAIN);
}

- (BOOL) isAccessibilityHidden {
    return [objc_getAssociatedObject(self, &axBoolHiddenKey) boolValue];
}

- (void) setAccessibilityHidden: (BOOL) value {
    objc_setAssociatedObject(self, &axBoolHiddenKey, [NSNumber numberWithBool: value], OBJC_ASSOCIATION_RETAIN);
}

- (NSInteger) accessibilityOrientation {
    return [objc_getAssociatedObject(self, &axOrientationKey) integerValue];
}

- (void) setAccessibilityOrientation: (NSInteger) value {
    objc_setAssociatedObject(self, &axOrientationKey, [NSNumber numberWithInteger: value], OBJC_ASSOCIATION_RETAIN);
}

@end

@interface NSView (NSAccessibilityProperties)
- (NSString *) accessibilityRole;
- (void) setAccessibilityRole: (NSString *) role;
- (NSString *) accessibilityRoleDescription;
- (void) setAccessibilityRoleDescription: (NSString *) description;
- (id) accessibilityChildren;
- (void) setAccessibilityChildren: (id) value;
- (id) accessibilitySubrole;
- (void) setAccessibilitySubrole: (id) value;
- (id) accessibilityParent;
- (void) setAccessibilityParent: (id) value;
- (id) accessibilityContents;
- (void) setAccessibilityContents: (id) value;
- (id) accessibilityRows;
- (void) setAccessibilityRows: (id) value;
- (id) accessibilityColumns;
- (void) setAccessibilityColumns: (id) value;
- (id) accessibilitySelectedChildren;
- (void) setAccessibilitySelectedChildren: (id) value;
- (id) accessibilityVisibleChildren;
- (void) setAccessibilityVisibleChildren: (id) value;
- (id) accessibilityPlaceholderValue;
- (void) setAccessibilityPlaceholderValue: (id) value;
- (id) accessibilityTitleUIElement;
- (void) setAccessibilityTitleUIElement: (id) value;
- (id) accessibilityLinkedUIElements;
- (void) setAccessibilityLinkedUIElements: (id) value;
- (id) accessibilityValueDescription;
- (void) setAccessibilityValueDescription: (id) value;
- (BOOL) isAccessibilitySelected;
- (void) setAccessibilitySelected: (BOOL) value;
- (BOOL) isAccessibilityEnabled;
- (void) setAccessibilityEnabled: (BOOL) value;
- (BOOL) isAccessibilityFocused;
- (void) setAccessibilityFocused: (BOOL) value;
- (BOOL) isAccessibilityHidden;
- (void) setAccessibilityHidden: (BOOL) value;
- (NSInteger) accessibilityOrientation;
- (void) setAccessibilityOrientation: (NSInteger) value;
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

- (id) accessibilityChildren {
    return objc_getAssociatedObject(self, &axObjChildrenKey);
}

- (void) setAccessibilityChildren: (id) value {
    objc_setAssociatedObject(self, &axObjChildrenKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilitySubrole {
    return objc_getAssociatedObject(self, &axObjSubroleKey);
}

- (void) setAccessibilitySubrole: (id) value {
    objc_setAssociatedObject(self, &axObjSubroleKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityParent {
    return objc_getAssociatedObject(self, &axObjParentKey);
}

- (void) setAccessibilityParent: (id) value {
    objc_setAssociatedObject(self, &axObjParentKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityContents {
    return objc_getAssociatedObject(self, &axObjContentsKey);
}

- (void) setAccessibilityContents: (id) value {
    objc_setAssociatedObject(self, &axObjContentsKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityRows {
    return objc_getAssociatedObject(self, &axObjRowsKey);
}

- (void) setAccessibilityRows: (id) value {
    objc_setAssociatedObject(self, &axObjRowsKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityColumns {
    return objc_getAssociatedObject(self, &axObjColumnsKey);
}

- (void) setAccessibilityColumns: (id) value {
    objc_setAssociatedObject(self, &axObjColumnsKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilitySelectedChildren {
    return objc_getAssociatedObject(self, &axObjSelectedChildrenKey);
}

- (void) setAccessibilitySelectedChildren: (id) value {
    objc_setAssociatedObject(self, &axObjSelectedChildrenKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityVisibleChildren {
    return objc_getAssociatedObject(self, &axObjVisibleChildrenKey);
}

- (void) setAccessibilityVisibleChildren: (id) value {
    objc_setAssociatedObject(self, &axObjVisibleChildrenKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityPlaceholderValue {
    return objc_getAssociatedObject(self, &axObjPlaceholderValueKey);
}

- (void) setAccessibilityPlaceholderValue: (id) value {
    objc_setAssociatedObject(self, &axObjPlaceholderValueKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityTitleUIElement {
    return objc_getAssociatedObject(self, &axObjTitleUIElementKey);
}

- (void) setAccessibilityTitleUIElement: (id) value {
    objc_setAssociatedObject(self, &axObjTitleUIElementKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityLinkedUIElements {
    return objc_getAssociatedObject(self, &axObjLinkedUIElementsKey);
}

- (void) setAccessibilityLinkedUIElements: (id) value {
    objc_setAssociatedObject(self, &axObjLinkedUIElementsKey, value, OBJC_ASSOCIATION_COPY);
}

- (id) accessibilityValueDescription {
    return objc_getAssociatedObject(self, &axObjValueDescriptionKey);
}

- (void) setAccessibilityValueDescription: (id) value {
    objc_setAssociatedObject(self, &axObjValueDescriptionKey, value, OBJC_ASSOCIATION_COPY);
}

- (BOOL) isAccessibilitySelected {
    return [objc_getAssociatedObject(self, &axBoolSelectedKey) boolValue];
}

- (void) setAccessibilitySelected: (BOOL) value {
    objc_setAssociatedObject(self, &axBoolSelectedKey, [NSNumber numberWithBool: value], OBJC_ASSOCIATION_RETAIN);
}

- (BOOL) isAccessibilityEnabled {
    return [objc_getAssociatedObject(self, &axBoolEnabledKey) boolValue];
}

- (void) setAccessibilityEnabled: (BOOL) value {
    objc_setAssociatedObject(self, &axBoolEnabledKey, [NSNumber numberWithBool: value], OBJC_ASSOCIATION_RETAIN);
}

- (BOOL) isAccessibilityFocused {
    return [objc_getAssociatedObject(self, &axBoolFocusedKey) boolValue];
}

- (void) setAccessibilityFocused: (BOOL) value {
    objc_setAssociatedObject(self, &axBoolFocusedKey, [NSNumber numberWithBool: value], OBJC_ASSOCIATION_RETAIN);
}

- (BOOL) isAccessibilityHidden {
    return [objc_getAssociatedObject(self, &axBoolHiddenKey) boolValue];
}

- (void) setAccessibilityHidden: (BOOL) value {
    objc_setAssociatedObject(self, &axBoolHiddenKey, [NSNumber numberWithBool: value], OBJC_ASSOCIATION_RETAIN);
}

- (NSInteger) accessibilityOrientation {
    return [objc_getAssociatedObject(self, &axOrientationKey) integerValue];
}

- (void) setAccessibilityOrientation: (NSInteger) value {
    objc_setAssociatedObject(self, &axOrientationKey, [NSNumber numberWithInteger: value], OBJC_ASSOCIATION_RETAIN);
}

@end
