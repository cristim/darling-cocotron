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

#import <AppKit/NSKeyValueBinding.h>
#import <AppKit/NSController.h>

NSBindingInfoKey NSObservedObjectKey = @"NSObservedObject";
NSBindingInfoKey NSObservedKeyPathKey = @"NSObservedKeyPath";
NSBindingInfoKey NSOptionsKey = @"NSOptions";

NSBindingName NSAnimateBinding = @"animate";
NSBindingName NSArgumentBinding = @"argument";
NSBindingName NSContentArrayBinding = @"contentArray";
// QUIRK: the value follows the naming of the sibling binding names (the name without NS and Binding, first letter
// lowercase); the header does not give it. Evidence: black-box observation on macOS 26.7.3 and 10.14.4 (tier 2).
// Test: tests/appkit-text-content-type-constants.m
NSBindingName NSContentArrayForMultipleSelectionBinding = @"contentArrayForMultipleSelection";
NSBindingName NSContentBinding = @"content";
NSBindingName NSContentObjectBinding = @"contentObject";
NSBindingName NSContentObjectsBinding = @"contentObjects";
NSBindingName NSContentSetBinding = @"contentSet";
NSBindingName NSContentValuesBinding = @"contentValues";
NSBindingName NSDoubleClickTargetBinding = @"doubleClickTarget";
NSBindingName NSEnabledBinding = @"enabled";
NSBindingName NSEditableBinding = @"editable";
NSBindingName NSFontBoldBinding = @"fontBold";
NSBindingName NSFontItalicBinding = @"fontItalic";
NSBindingName NSHiddenBinding = @"hidden";
NSBindingName NSImageBinding = @"image";
NSBindingName NSSelectedIndexBinding = @"selectedIndex";
NSBindingName NSSelectedObjectBinding = @"selectedObject";
NSBindingName NSSelectedObjectsBinding = @"selectedObjects";
NSBindingName NSSelectedTagBinding = @"selectedTag";
NSBindingName NSSelectedValueBinding = @"selectedValue";
NSBindingName NSSelectionIndexesBinding = @"selectionIndexes";
NSBindingName NSTargetBinding = @"target";
NSBindingName NSTextColorBinding = @"textColor";
NSBindingName NSTitleBinding = @"title";
NSBindingName NSToolTipBinding = @"toolTip";
NSBindingName NSValueBinding = @"value";
NSBindingName NSVisibleBinding = @"visible";

NSBindingOption NSAllowsEditingMultipleValuesSelectionBindingOption = @"NSAllowsEditingMultipleValuesSelection";
NSBindingOption NSAllowsNullArgumentBindingOption = @"NSAllowsNullArgument";
NSBindingOption NSConditionallySetsEnabledBindingOption = @"NSConditionallySetsEnabled";
NSBindingOption NSConditionallySetsEditableBindingOption = @"NSConditionallySetsEditable";
NSBindingOption NSContinuouslyUpdatesValueBindingOption = @"NSContinuouslyUpdatesValue";
NSBindingOption NSCreatesSortDescriptorBindingOption = @"NSCreatesSortDescriptor";
NSBindingOption NSDisplayPatternBindingOption = @"NSDisplayPattern";
NSBindingOption NSInsertsNullPlaceholderBindingOption = @"NSInsertsNullPlaceholder";
NSBindingOption NSInvokesSeparatelyWithArrayObjectsBindingOption = @"NSInvokesSeparatelyWithArrayObjects";
NSBindingOption NSMultipleValuesPlaceholderBindingOption = @"NSMultipleValuesPlaceholder";
NSBindingOption NSNoSelectionPlaceholderBindingOption = @"NSNoSelectionPlaceholder";
NSBindingOption NSNotApplicablePlaceholderBindingOption = @"NSNotApplicablePlaceholder";
NSBindingOption NSNullPlaceholderBindingOption = @"NSNullPlaceholder";
NSBindingOption NSPredicateFormatBindingOption = @"NSPredicateFormat";
NSBindingOption NSRaisesForNotApplicableKeysBindingOption = @"NSRaisesForNotApplicableKeys";
NSBindingOption NSSelectorNameBindingOption = @"NSSelectorName";
NSBindingOption NSValidatesImmediatelyBindingOption = @"NSValidatesImmediately";
NSBindingOption NSValueTransformerBindingOption = @"NSValueTransformer";
NSBindingOption NSValueTransformerNameBindingOption = @"NSValueTransformerName";

// TODO: actually implement this stuff
@implementation NSObject (NSKeyValueBindingCreation)

- (NSArray<NSString *> *) exposedBindings
{
        return @[];
}

@end

// QUIRK: NSBindingSelectionMarker answers with the three marker objects of NSController (NSNoSelectionMarker and
// its siblings, which are _NSControllerMarker strings) instead of instances of itself, so that a marker handed out
// through the class properties is the same object the controllers and bindings compare against. Evidence tier:
// inference (the class properties are documented as the replacement of the three global markers, which they must
// therefore equal). The default placeholders are kept per marker, class and binding for the life of the process.
// Test: tests/appkit-binding-selection-marker.m
static id markerNamed(id *marker) {
    [NSController class];   // +initialize creates the markers
    return *marker;
}

static NSMutableDictionary *defaultPlaceholders(void) {
    static NSMutableDictionary *placeholders;
    static dispatch_once_t once;

    dispatch_once(&once, ^{
        placeholders = [[NSMutableDictionary alloc] init];
    });
    return placeholders;
}

static NSString *placeholderKey(id marker, Class objectClass, NSBindingName binding) {
    return [NSString stringWithFormat: @"%@/%@/%@", marker ? [NSString stringWithString: marker] : @"",
                                       NSStringFromClass(objectClass), binding];
}

@implementation NSBindingSelectionMarker

+ (NSBindingSelectionMarker *) multipleValuesSelectionMarker {
    return markerNamed(&NSMultipleValuesMarker);
}

+ (NSBindingSelectionMarker *) noSelectionMarker {
    return markerNamed(&NSNoSelectionMarker);
}

+ (NSBindingSelectionMarker *) notApplicableSelectionMarker {
    return markerNamed(&NSNotApplicableMarker);
}

+ (void) setDefaultPlaceholder: (id) placeholder
                     forMarker: (NSBindingSelectionMarker *) marker
                       onClass: (Class) objectClass
                   withBinding: (NSBindingName) binding
{
    NSMutableDictionary *placeholders = defaultPlaceholders();

    @synchronized(placeholders) {
        NSString *key = placeholderKey(marker, objectClass, binding);

        if (placeholder == nil)
            [placeholders removeObjectForKey: key];
        else
            [placeholders setObject: placeholder forKey: key];
    }
}

+ (id) defaultPlaceholderForMarker: (NSBindingSelectionMarker *) marker
                           onClass: (Class) objectClass
                       withBinding: (NSBindingName) binding
{
    NSMutableDictionary *placeholders = defaultPlaceholders();

    @synchronized(placeholders) {
        id found = [placeholders objectForKey: placeholderKey(marker, objectClass, binding)];

        if (found == nil && marker != nil)
            found = [placeholders objectForKey: placeholderKey(nil, objectClass, binding)];
        return [[found retain] autorelease];
    }
}

- (id) copyWithZone: (NSZone *) zone {
    return [self retain];
}

@end
