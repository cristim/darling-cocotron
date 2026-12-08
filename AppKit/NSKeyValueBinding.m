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

// QUIRK: the values of these constants are not in the public header. Evidence: black-box observation, a program that
// reads each exported constant with the public dlsym, on macOS 26.1 arm64 (tier 2); NSContentArrayForMultipleSelectionBinding
// was also observed on macOS 26.7.3 and 10.14.4. Tests: tests/appkit-binding-names-public.m,
// tests/appkit-text-content-type-constants.m (NSContentArrayForMultipleSelectionBinding)
NSBindingName NSAlignmentBinding = @"alignment";
NSBindingName NSAlternateImageBinding = @"alternateImage";
NSBindingName NSAlternateTitleBinding = @"alternateTitle";
NSBindingName NSAnimateBinding = @"animate";
NSBindingName NSAnimationDelayBinding = @"animationDelay";
NSBindingName NSArgumentBinding = @"argument";
NSBindingName NSAttributedStringBinding = @"attributedString";
NSBindingName NSContentArrayBinding = @"contentArray";
NSBindingName NSContentArrayForMultipleSelectionBinding = @"contentArrayForMultipleSelection";
NSBindingName NSContentBinding = @"content";
NSBindingName NSContentDictionaryBinding = @"contentDictionary";
NSBindingName NSContentHeightBinding = @"contentHeight";
NSBindingName NSContentObjectBinding = @"contentObject";
NSBindingName NSContentObjectsBinding = @"contentObjects";
NSBindingName NSContentSetBinding = @"contentSet";
NSBindingName NSContentValuesBinding = @"contentValues";
NSBindingName NSContentWidthBinding = @"contentWidth";
NSBindingName NSCriticalValueBinding = @"criticalValue";
NSBindingName NSDataBinding = @"data";
NSBindingName NSDisplayPatternTitleBinding = @"displayPatternTitle";
NSBindingName NSDisplayPatternValueBinding = @"displayPatternValue";
NSBindingName NSDocumentEditedBinding = @"documentEdited";
NSBindingName NSDoubleClickArgumentBinding = @"doubleClickArgument";
NSBindingName NSDoubleClickTargetBinding = @"doubleClickTarget";
NSBindingName NSEditableBinding = @"editable";
NSBindingName NSEnabledBinding = @"enabled";
NSBindingName NSExcludedKeysBinding = @"excludedKeys";
NSBindingName NSFilterPredicateBinding = @"filterPredicate";
NSBindingName NSFontBinding = @"font";
NSBindingName NSFontBoldBinding = @"fontBold";
NSBindingName NSFontFamilyNameBinding = @"fontFamilyName";
NSBindingName NSFontItalicBinding = @"fontItalic";
NSBindingName NSFontNameBinding = @"fontName";
NSBindingName NSFontSizeBinding = @"fontSize";
NSBindingName NSHeaderTitleBinding = @"headerTitle";
NSBindingName NSHiddenBinding = @"hidden";
NSBindingName NSImageBinding = @"image";
NSBindingName NSIncludedKeysBinding = @"includedKeys";
NSBindingName NSInitialKeyBinding = @"initialKey";
NSBindingName NSInitialValueBinding = @"initialValue";
NSBindingName NSIsIndeterminateBinding = @"isIndeterminate";
NSBindingName NSLabelBinding = @"label";
NSBindingName NSLocalizedKeyDictionaryBinding = @"localizedKeyDictionary";
NSBindingName NSManagedObjectContextBinding = @"managedObjectContext";
NSBindingName NSMaximumRecentsBinding = @"maximumRecents";
NSBindingName NSMaxValueBinding = @"maxValue";
NSBindingName NSMaxWidthBinding = @"maxWidth";
NSBindingName NSMinValueBinding = @"minValue";
NSBindingName NSMinWidthBinding = @"minWidth";
NSBindingName NSMixedStateImageBinding = @"mixedStateImage";
NSBindingName NSOffStateImageBinding = @"offStateImage";
NSBindingName NSOnStateImageBinding = @"onStateImage";
NSBindingName NSPositioningRectBinding = @"positioningRect";
NSBindingName NSPredicateBinding = @"predicate";
NSBindingName NSRecentSearchesBinding = @"recentSearches";
NSBindingName NSRepresentedFilenameBinding = @"representedFilename";
NSBindingName NSRowHeightBinding = @"rowHeight";
NSBindingName NSSelectedIdentifierBinding = @"selectedIdentifier";
NSBindingName NSSelectedIndexBinding = @"selectedIndex";
NSBindingName NSSelectedLabelBinding = @"selectedLabel";
NSBindingName NSSelectedObjectBinding = @"selectedObject";
NSBindingName NSSelectedObjectsBinding = @"selectedObjects";
NSBindingName NSSelectedTagBinding = @"selectedTag";
NSBindingName NSSelectedValueBinding = @"selectedValue";
NSBindingName NSSelectedValuesBinding = @"selectedValues";
NSBindingName NSSelectionIndexesBinding = @"selectionIndexes";
NSBindingName NSSelectionIndexPathsBinding = @"selectionIndexPaths";
NSBindingName NSSortDescriptorsBinding = @"sortDescriptors";
NSBindingName NSTargetBinding = @"target";
NSBindingName NSTextColorBinding = @"textColor";
NSBindingName NSTitleBinding = @"title";
NSBindingName NSToolTipBinding = @"toolTip";
NSBindingName NSTransparentBinding = @"transparent";
NSBindingName NSValueBinding = @"value";
NSBindingName NSValuePathBinding = @"valuePath";
NSBindingName NSValueURLBinding = @"valueURL";
NSBindingName NSVisibleBinding = @"visible";
NSBindingName NSWarningValueBinding = @"warningValue";
NSBindingName NSWidthBinding = @"width";

NSBindingOption NSAllowsEditingMultipleValuesSelectionBindingOption = @"NSAllowsEditingMultipleValuesSelection";
NSBindingOption NSAllowsNullArgumentBindingOption = @"NSAllowsNullArgument";
NSBindingOption NSAlwaysPresentsApplicationModalAlertsBindingOption = @"NSAlwaysPresentsApplicationModalAlerts";
NSBindingOption NSConditionallySetsEditableBindingOption = @"NSConditionallySetsEditable";
NSBindingOption NSConditionallySetsEnabledBindingOption = @"NSConditionallySetsEnabled";
NSBindingOption NSConditionallySetsHiddenBindingOption = @"NSConditionallySetsHidden";
NSBindingOption NSContentPlacementTagBindingOption = @"NSContentPlacementTag";
NSBindingOption NSContinuouslyUpdatesValueBindingOption = @"NSContinuouslyUpdatesValue";
NSBindingOption NSCreatesSortDescriptorBindingOption = @"NSCreatesSortDescriptor";
NSBindingOption NSDeletesObjectsOnRemoveBindingsOption = @"NSDeletesObjectsOnRemove";
NSBindingOption NSDisplayNameBindingOption = @"NSDisplayName";
NSBindingOption NSDisplayPatternBindingOption = @"NSDisplayPattern";
NSBindingOption NSHandlesContentAsCompoundValueBindingOption = @"NSHandlesContentAsCompoundValue";
NSBindingOption NSInsertsNullPlaceholderBindingOption = @"NSInsertsNullPlaceholder";
NSBindingOption NSInvokesSeparatelyWithArrayObjectsBindingOption = @"NSInvokesSeparatelyWithArrayObjects";
NSBindingOption NSMultipleValuesPlaceholderBindingOption = @"NSMultipleValuesPlaceholder";
NSBindingOption NSNoSelectionPlaceholderBindingOption = @"NSNoSelectionPlaceholder";
NSBindingOption NSNotApplicablePlaceholderBindingOption = @"NSNotApplicablePlaceholder";
NSBindingOption NSNullPlaceholderBindingOption = @"NSNullPlaceholder";
NSBindingOption NSPredicateFormatBindingOption = @"NSPredicateFormat";
NSBindingOption NSRaisesForNotApplicableKeysBindingOption = @"NSRaisesForNotApplicableKeys";
NSBindingOption NSSelectorNameBindingOption = @"NSSelectorName";
NSBindingOption NSSelectsAllWhenSettingContentBindingOption = @"NSSelectsAllWhenSettingContent";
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
