#import <AppKit/AppKitExport.h>
#import <Foundation/NSString.h>
#import <AppKit/NSAccessibility.h>
#import <AppKit/NSAccessibilityConstants.h>
#import <AppKit/NSErrors.h>
#import <AppKit/NSView.h>
#import <AppKit/NSWindow.h>
#include <stdio.h>
#include <stdlib.h>

NSString *const NSAccessibilityChildrenAttribute =
        @"NSAccessibilityChildrenAttribute";
NSString *const NSAccessibilityContentsAttribute =
        @"NSAccessibilityContentsAttribute";
NSString *const NSAccessibilityDescriptionAttribute =
        @"NSAccessibilityDescriptionAttribute";
NSString *const NSAccessibilityEnabledAttribute =
        @"NSAccessibilityEnabledAttribute";
NSString *const NSAccessibilityFocusedAttribute =
        @"NSAccessibilityFocusedAttribute";
NSString *const NSAccessibilityHelpAttribute = @"NSAccessibilityHelpAttribute";
NSString *const NSAccessibilityMaxValueAttribute =
        @"NSAccessibilityMaxValueAttribute";
NSString *const NSAccessibilityMinValueAttribute =
        @"NSAccessibilityMinValueAttribute";
NSString *const NSAccessibilityParentAttribute =
        @"NSAccessibilityParentAttribute";
NSString *const NSAccessibilityPositionAttribute =
        @"NSAccessibilityPositionAttribute";
NSString *const NSAccessibilityRoleAttribute = @"NSAccessibilityRoleAttribute";
NSString *const NSAccessibilityRoleDescriptionAttribute =
        @"NSAccessibilityRoleDescriptionAttribute";
NSString *const NSAccessibilitySelectedChildrenAttribute =
        @"NSAccessibilitySelectedChildrenAttribute";
NSString *const NSAccessibilityShownMenuAttribute =
        @"NSAccessibilityShownMenuAttribute";
NSString *const NSAccessibilitySizeAttribute = @"NSAccessibilitySizeAttribute";
NSString *const NSAccessibilitySubroleAttribute =
        @"NSAccessibilitySubroleAttribute";
NSString *const NSAccessibilityTitleAttribute =
        @"NSAccessibilityTitleAttribute";
NSString *const NSAccessibilityTopLevelUIElementAttribute =
        @"NSAccessibilityTopLevelUIElementAttribute";
NSString *const NSAccessibilityValueAttribute =
        @"NSAccessibilityValueAttribute";
NSString *const NSAccessibilityValueDescriptionAttribute =
        @"NSAccessibilityValueDescriptionAttribute";
NSString *const NSAccessibilityVisibleChildrenAttribute =
        @"NSAccessibilityVisibleChildrenAttribute";
NSString *const NSAccessibilityWindowAttribute =
        @"NSAccessibilityWindowAttribute";
NSString *const NSAccessibilityIdentifierAttribute =
        @"NSAccessibilityIdentifierAttribute";

NSString *const NSAccessibilityInsertionPointLineNumberAttribute =
        @"NSAccessibilityInsertionPointLineNumberAttribute";
NSString *const NSAccessibilityNumberOfCharactersAttribute =
        @"NSAccessibilityNumberOfCharactersAttribute";
NSString *const NSAccessibilitySelectedTextAttribute =
        @"NSAccessibilitySelectedTextAttribute";
NSString *const NSAccessibilitySelectedTextRangeAttribute =
        @"NSAccessibilitySelectedTextRangeAttribute";
NSString *const NSAccessibilitySelectedTextRangesAttribute =
        @"NSAccessibilitySelectedTextRangesAttribute";
NSString *const NSAccessibilitySharedCharacterRangeAttribute =
        @"NSAccessibilitySharedCharacterRangeAttribute";
NSString *const NSAccessibilitySharedTextUIElementsAttribute =
        @"NSAccessibilitySharedTextUIElementsAttribute";
NSString *const NSAccessibilityVisibleCharacterRangeAttribute =
        @"NSAccessibilityVisibleCharacterRangeAttribute";

NSString *const NSAccessibilityAttributedStringForRangeParameterizedAttribute =
        @"NSAccessibilityAttributedStringForRangeParameterizedAttribute";
NSString *const NSAccessibilityBoundsForRangeParameterizedAttribute =
        @"NSAccessibilityBoundsForRangeParameterizedAttribute";
NSString *const NSAccessibilityLineForIndexParameterizedAttribute =
        @"NSAccessibilityLineForIndexParameterizedAttribute";
NSString *const NSAccessibilityRTFForRangeParameterizedAttribute =
        @"NSAccessibilityRTFForRangeParameterizedAttribute";
NSString *const NSAccessibilityRangeForIndexParameterizedAttribute =
        @"NSAccessibilityRangeForIndexParameterizedAttribute";
NSString *const NSAccessibilityRangeForLineParameterizedAttribute =
        @"NSAccessibilityRangeForLineParameterizedAttribute";
NSString *const NSAccessibilityRangeForPositionParameterizedAttribute =
        @"NSAccessibilityRangeForPositionParameterizedAttribute";
NSString *const NSAccessibilityStringForRangeParameterizedAttribute =
        @"NSAccessibilityStringForRangeParameterizedAttribute";
NSString *const NSAccessibilityStyleRangeForIndexParameterizedAttribute =
        @"NSAccessibilityStyleRangeForIndexParameterizedAttribute";

NSString *const NSAccessibilityAttachmentTextAttribute =
        @"NSAccessibilityAttachmentTextAttribute";
NSString *const NSAccessibilityBackgroundColorTextAttribute =
        @"NSAccessibilityBackgroundColorTextAttribute";
NSString *const NSAccessibilityFontFamilyKey = @"NSAccessibilityFontFamilyKey";
NSString *const NSAccessibilityFontNameKey = @"NSAccessibilityFontNameKey";
NSString *const NSAccessibilityFontSizeKey = @"NSAccessibilityFontSizeKey";
NSString *const NSAccessibilityFontTextAttribute =
        @"NSAccessibilityFontTextAttribute";
NSString *const NSAccessibilityForegroundColorTextAttribute =
        @"NSAccessibilityForegroundColorTextAttribute";
NSString *const NSAccessibilityLinkTextAttribute =
        @"NSAccessibilityLinkTextAttribute";
NSAttributedStringKey const NSAccessibilityMarkedMisspelledTextAttribute = @"AXMarkedMisspelled";
NSString *const NSAccessibilityMisspelledTextAttribute =
        @"NSAccessibilityMisspelledTextAttribute";
NSString *const NSAccessibilityShadowTextAttribute =
        @"NSAccessibilityShadowTextAttribute";
NSString *const NSAccessibilityStrikethroughColorTextAttribute =
        @"NSAccessibilityStrikethroughColorTextAttribute";
NSString *const NSAccessibilityStrikethroughTextAttribute =
        @"NSAccessibilityStrikethroughTextAttribute";
NSString *const NSAccessibilitySuperscriptTextAttribute =
        @"NSAccessibilitySuperscriptTextAttribute";
NSString *const NSAccessibilityUnderlineColorTextAttribute =
        @"NSAccessibilityUnderlineColorTextAttribute";
NSString *const NSAccessibilityUnderlineTextAttribute =
        @"NSAccessibilityUnderlineTextAttribute";
NSString *const NSAccessibilityVisibleNameKey =
        @"NSAccessibilityVisibleNameKey";

NSString *const NSAccessibilityCancelButtonAttribute =
        @"NSAccessibilityCancelButtonAttribute";
NSString *const NSAccessibilityCloseButtonAttribute =
        @"NSAccessibilityCloseButtonAttribute";
NSString *const NSAccessibilityFullScreenButtonAttribute =
        @"NSAccessibilityFullScreenButtonAttribute";
NSString *const NSAccessibilityDefaultButtonAttribute =
        @"NSAccessibilityDefaultButtonAttribute";
NSString *const NSAccessibilityGrowAreaAttribute =
        @"NSAccessibilityGrowAreaAttribute";
NSString *const NSAccessibilityMainAttribute = @"NSAccessibilityMainAttribute";
NSString *const NSAccessibilityMinimizeButtonAttribute =
        @"NSAccessibilityMinimizeButtonAttribute";
NSString *const NSAccessibilityMinimizedAttribute =
        @"NSAccessibilityMinimizedAttribute";
NSString *const NSAccessibilityModalAttribute =
        @"NSAccessibilityModalAttribute";
NSString *const NSAccessibilityProxyAttribute =
        @"NSAccessibilityProxyAttribute";
NSString *const NSAccessibilityToolbarButtonAttribute =
        @"NSAccessibilityToolbarButtonAttribute";
NSString *const NSAccessibilityZoomButtonAttribute =
        @"NSAccessibilityZoomButtonAttribute";

NSString *const NSAccessibilityHorizontalOrientationValue =
        @"NSAccessibilityHorizontalOrientationValue";
NSString *const NSAccessibilityVerticalOrientationValue =
        @"NSAccessibilityVerticalOrientationValue";
NSString *const NSAccessibilityUnknownOrientationValue =
        @"NSAccessibilityUnknownOrientationValue";

NSString *const NSAccessibilityClearButtonAttribute =
        @"NSAccessibilityClearButtonAttribute";
NSString *const NSAccessibilityColumnTitlesAttribute =
        @"NSAccessibilityColumnTitlesAttribute";
NSString *const NSAccessibilityFocusedUIElementAttribute =
        @"NSAccessibilityFocusedUIElementAttribute";
NSString *const NSAccessibilityFocusedWindowAttribute =
        @"NSAccessibilityFocusedWindowAttribute";
NSString *const NSAccessibilityFrontmostAttribute =
        @"NSAccessibilityFrontmostAttribute";
NSString *const NSAccessibilityHiddenAttribute =
        @"NSAccessibilityHiddenAttribute";
NSString *const NSAccessibilityMainWindowAttribute =
        @"NSAccessibilityMainWindowAttribute";
NSString *const NSAccessibilityMenuBarAttribute =
        @"NSAccessibilityMenuBarAttribute";
NSString *const NSAccessibilityOrientationAttribute =
        @"NSAccessibilityOrientationAttribute";
NSString *const NSAccessibilitySearchButtonAttribute =
        @"NSAccessibilitySearchButtonAttribute";
NSString *const NSAccessibilitySearchMenuAttribute =
        @"NSAccessibilitySearchMenuAttribute";
NSString *const NSAccessibilityWindowsAttribute =
        @"NSAccessibilityWindowsAttribute";

NSString *const NSAccessibilityColumnCountAttribute =
        @"NSAccessibilityColumnCountAttribute";
NSString *const NSAccessibilityOrderedByRowAttribute =
        @"NSAccessibilityOrderedByRowAttribute";
NSString *const NSAccessibilityRowCountAttribute =
        @"NSAccessibilityRowCountAttribute";

NSString *const NSAccessibilityColumnHeaderUIElementsAttribute =
        @"NSAccessibilityColumnHeaderUIElementsAttribute";
NSString *const NSAccessibilityColumnsAttribute =
        @"NSAccessibilityColumnsAttribute";
NSString *const NSAccessibilityRowHeaderUIElementsAttribute =
        @"NSAccessibilityRowHeaderUIElementsAttribute";
NSString *const NSAccessibilityRowsAttribute = @"NSAccessibilityRowsAttribute";
NSString *const NSAccessibilitySelectedColumnsAttribute =
        @"NSAccessibilitySelectedColumnsAttribute";
NSString *const NSAccessibilitySelectedRowsAttribute =
        @"NSAccessibilitySelectedRowsAttribute";
NSString *const NSAccessibilitySortDirectionAttribute =
        @"NSAccessibilitySortDirectionAttribute";
NSString *const NSAccessibilityVisibleColumnsAttribute =
        @"NSAccessibilityVisibleColumnsAttribute";
NSString *const NSAccessibilityVisibleRowsAttribute =
        @"NSAccessibilityVisibleRowsAttribute";

NSString *const NSAccessibilityDisclosedByRowAttribute =
        @"NSAccessibilityDisclosedByRowAttribute";
NSString *const NSAccessibilityDisclosedRowsAttribute =
        @"NSAccessibilityDisclosedRowsAttribute";
NSString *const NSAccessibilityDisclosingAttribute =
        @"NSAccessibilityDisclosingAttribute";
NSString *const NSAccessibilityDisclosureLevelAttribute =
        @"NSAccessibilityDisclosureLevelAttribute";

NSString *const NSAccessibilitySelectedCellsAttribute =
        @"NSAccessibilitySelectedCellsAttribute";
NSString *const NSAccessibilityVisibleCellsAttribute =
        @"NSAccessibilityVisibleCellsAttribute";

NSString *const NSAccessibilityCellForColumnAndRowParameterizedAttribute =
        @"NSAccessibilityCellForColumnAndRowParameterizedAttribute";

NSString *const NSAccessibilityRowIndexRangeAttribute =
        @"NSAccessibilityRowIndexRangeAttribute";
NSString *const NSAccessibilityColumnIndexRangeAttribute =
        @"NSAccessibilityColumnIndexRangeAttribute";

NSString *const NSAccessibilityAscendingSortDirectionValue =
        @"NSAccessibilityAscendingSortDirectionValue";
NSString *const NSAccessibilityDescendingSortDirectionValue =
        @"NSAccessibilityDescendingSortDirectionValue";
NSString *const NSAccessibilityUnknownSortDirectionValue =
        @"NSAccessibilityUnknownSortDirectionValue";

NSString *const NSAccessibilityHorizontalUnitsAttribute =
        @"NSAccessibilityHorizontalUnitsAttribute";
NSString *const NSAccessibilityVerticalUnitsAttribute =
        @"NSAccessibilityVerticalUnitsAttribute";
NSString *const NSAccessibilityHorizontalUnitDescriptionAttribute =
        @"NSAccessibilityHorizontalUnitDescriptionAttribute";
NSString *const NSAccessibilityVerticalUnitDescriptionAttribute =
        @"NSAccessibilityVerticalUnitDescriptionAttribute";

NSString *const NSAccessibilityLayoutPointForScreenPointParameterizedAttribute =
        @"NSAccessibilityLayoutPointForScreenPointParameterizedAttribute";
NSString *const NSAccessibilityLayoutSizeForScreenSizeParameterizedAttribute =
        @"NSAccessibilityLayoutSizeForScreenSizeParameterizedAttribute";
NSString *const NSAccessibilityScreenPointForLayoutPointParameterizedAttribute =
        @"NSAccessibilityScreenPointForLayoutPointParameterizedAttribute";
NSString *const NSAccessibilityScreenSizeForLayoutSizeParameterizedAttribute =
        @"NSAccessibilityScreenSizeForLayoutSizeParameterizedAttribute";

NSString *const NSAccessibilityHandlesAttribute =
        @"NSAccessibilityHandlesAttribute";

NSString *const NSAccessibilityAllowedValuesAttribute =
        @"NSAccessibilityAllowedValuesAttribute";
NSString *const NSAccessibilityLabelUIElementsAttribute =
        @"NSAccessibilityLabelUIElementsAttribute";
NSString *const NSAccessibilityLabelValueAttribute =
        @"NSAccessibilityLabelValueAttribute";

NSString *const NSAccessibilityMatteContentUIElementAttribute =
        @"NSAccessibilityMatteContentUIElementAttribute";
NSString *const NSAccessibilityMatteHoleAttribute =
        @"NSAccessibilityMatteHoleAttribute";

NSString *const NSAccessibilityMarkerGroupUIElementAttribute =
        @"NSAccessibilityMarkerGroupUIElementAttribute";
NSString *const NSAccessibilityMarkerTypeAttribute =
        @"NSAccessibilityMarkerTypeAttribute";
NSString *const NSAccessibilityMarkerTypeDescriptionAttribute =
        @"NSAccessibilityMarkerTypeDescriptionAttribute";
NSString *const NSAccessibilityMarkerUIElementsAttribute =
        @"NSAccessibilityMarkerUIElementsAttribute";
NSString *const NSAccessibilityMarkerValuesAttribute =
        @"NSAccessibilityMarkerValuesAttribute";
NSString *const NSAccessibilityUnitDescriptionAttribute =
        @"NSAccessibilityUnitDescriptionAttribute";
NSString *const NSAccessibilityUnitsAttribute =
        @"NSAccessibilityUnitsAttribute";

NSString *const NSAccessibilityCenterTabStopMarkerTypeValue =
        @"NSAccessibilityCenterTabStopMarkerTypeValue";
NSString *const NSAccessibilityDecimalTabStopMarkerTypeValue =
        @"NSAccessibilityDecimalTabStopMarkerTypeValue";
NSString *const NSAccessibilityFirstLineIndentMarkerTypeValue =
        @"NSAccessibilityFirstLineIndentMarkerTypeValue";
NSString *const NSAccessibilityHeadIndentMarkerTypeValue =
        @"NSAccessibilityHeadIndentMarkerTypeValue";
NSString *const NSAccessibilityLeftTabStopMarkerTypeValue =
        @"NSAccessibilityLeftTabStopMarkerTypeValue";
NSString *const NSAccessibilityRightTabStopMarkerTypeValue =
        @"NSAccessibilityRightTabStopMarkerTypeValue";
NSString *const NSAccessibilityTailIndentMarkerTypeValue =
        @"NSAccessibilityTailIndentMarkerTypeValue";
NSString *const NSAccessibilityUnknownMarkerTypeValue =
        @"NSAccessibilityUnknownMarkerTypeValue";

NSString *const NSAccessibilityCentimetersUnitValue =
        @"NSAccessibilityCentimetersUnitValue";
NSString *const NSAccessibilityInchesUnitValue =
        @"NSAccessibilityInchesUnitValue";
NSString *const NSAccessibilityPicasUnitValue =
        @"NSAccessibilityPicasUnitValue";
NSString *const NSAccessibilityPointsUnitValue =
        @"NSAccessibilityPointsUnitValue";
NSString *const NSAccessibilityUnknownUnitValue =
        @"NSAccessibilityUnknownUnitValue";

NSString *const NSAccessibilityLinkedUIElementsAttribute =
        @"NSAccessibilityLinkedUIElementsAttribute";
NSString *const NSAccessibilityServesAsTitleForUIElementsAttribute =
        @"NSAccessibilityServesAsTitleForUIElementsAttribute";
NSString *const NSAccessibilityTitleUIElementAttribute =
        @"NSAccessibilityTitleUIElementAttribute";

NSString *const NSAccessibilityDecrementButtonAttribute =
        @"NSAccessibilityDecrementButtonAttribute";
NSString *const NSAccessibilityDocumentAttribute =
        @"NSAccessibilityDocumentAttribute";
NSString *const NSAccessibilityEditedAttribute =
        @"NSAccessibilityEditedAttribute";
NSString *const NSAccessibilityExpandedAttribute =
        @"NSAccessibilityExpandedAttribute";
NSString *const NSAccessibilityFilenameAttribute =
        @"NSAccessibilityFilenameAttribute";
NSString *const NSAccessibilityHeaderAttribute =
        @"NSAccessibilityHeaderAttribute";
NSString *const NSAccessibilityHorizontalScrollBarAttribute =
        @"NSAccessibilityHorizontalScrollBarAttribute";
NSString *const NSAccessibilityIncrementButtonAttribute =
        @"NSAccessibilityIncrementButtonAttribute";
NSString *const NSAccessibilityIndexAttribute =
        @"NSAccessibilityIndexAttribute";
NSString *const NSAccessibilityNextContentsAttribute =
        @"NSAccessibilityNextContentsAttribute";
NSString *const NSAccessibilityOverflowButtonAttribute =
        @"NSAccessibilityOverflowButtonAttribute";
NSString *const NSAccessibilityPreviousContentsAttribute =
        @"NSAccessibilityPreviousContentsAttribute";
NSString *const NSAccessibilitySelectedAttribute =
        @"NSAccessibilitySelectedAttribute";
NSString *const NSAccessibilitySplittersAttribute =
        @"NSAccessibilitySplittersAttribute";
NSString *const NSAccessibilityTabsAttribute = @"NSAccessibilityTabsAttribute";
NSString *const NSAccessibilityURLAttribute = @"NSAccessibilityURLAttribute";
NSString *const NSAccessibilityVerticalScrollBarAttribute =
        @"NSAccessibilityVerticalScrollBarAttribute";
NSString *const NSAccessibilityWarningValueAttribute =
        @"NSAccessibilityWarningValueAttribute";
NSString *const NSAccessibilityCriticalValueAttribute =
        @"NSAccessibilityCriticalValueAttribute";
NSString *const NSAccessibilityPlaceholderValueAttribute =
        @"NSAccessibilityPlaceholderValueAttribute";

NSString *const NSAccessibilityApplicationRole =
        @"NSAccessibilityApplicationRole";
NSString *const NSAccessibilityBrowserRole = @"NSAccessibilityBrowserRole";
NSString *const NSAccessibilityBusyIndicatorRole =
        @"NSAccessibilityBusyIndicatorRole";
NSString *const NSAccessibilityButtonRole = @"NSAccessibilityButtonRole";
NSString *const NSAccessibilityCellRole = @"NSAccessibilityCellRole";
NSString *const NSAccessibilityCheckBoxRole = @"NSAccessibilityCheckBoxRole";
NSString *const NSAccessibilityColorWellRole = @"NSAccessibilityColorWellRole";
NSString *const NSAccessibilityColumnRole = @"NSAccessibilityColumnRole";
NSString *const NSAccessibilityComboBoxRole = @"NSAccessibilityComboBoxRole";
NSString *const NSAccessibilityDisclosureTriangleRole =
        @"NSAccessibilityDisclosureTriangleRole";
NSString *const NSAccessibilityDrawerRole = @"NSAccessibilityDrawerRole";
NSString *const NSAccessibilityGridRole = @"NSAccessibilityGridRole";
NSString *const NSAccessibilityGroupRole = @"NSAccessibilityGroupRole";
NSString *const NSAccessibilityGrowAreaRole = @"NSAccessibilityGrowAreaRole";
NSString *const NSAccessibilityHandleRole = @"NSAccessibilityHandleRole";
NSString *const NSAccessibilityHelpTagRole = @"NSAccessibilityHelpTagRole";
NSString *const NSAccessibilityImageRole = @"NSAccessibilityImageRole";
NSString *const NSAccessibilityIncrementorRole =
        @"NSAccessibilityIncrementorRole";
NSString *const NSAccessibilityLayoutAreaRole =
        @"NSAccessibilityLayoutAreaRole";
NSString *const NSAccessibilityLayoutItemRole =
        @"NSAccessibilityLayoutItemRole";
NSAccessibilityRole const NSAccessibilityLevelIndicatorRole = @"AXLevelIndicator";
NSString *const NSAccessibilityLinkRole = @"NSAccessibilityLinkRole";
NSString *const NSAccessibilityListRole = @"NSAccessibilityListRole";
NSString *const NSAccessibilityMatteRole = @"NSAccessibilityMatteRole";
NSAccessibilityRole const NSAccessibilityMenuBarItemRole = @"AXMenuBarItem";
NSString *const NSAccessibilityMenuBarRole = @"NSAccessibilityMenuBarRole";
NSString *const NSAccessibilityMenuButtonRole =
        @"NSAccessibilityMenuButtonRole";
NSString *const NSAccessibilityMenuItemRole = @"NSAccessibilityMenuItemRole";
NSString *const NSAccessibilityMenuRole = @"NSAccessibilityMenuRole";
NSString *const NSAccessibilityOutlineRole = @"NSAccessibilityOutlineRole";
NSString *const NSAccessibilityPopUpButtonRole =
        @"NSAccessibilityPopUpButtonRole";
NSString *const NSAccessibilityProgressIndicatorRole =
        @"NSAccessibilityProgressIndicatorRole";
NSString *const NSAccessibilityRadioButtonRole =
        @"NSAccessibilityRadioButtonRole";
NSString *const NSAccessibilityRadioGroupRole =
        @"NSAccessibilityRadioGroupRole";
NSString *const NSAccessibilityRelevanceIndicatorRole =
        @"NSAccessibilityRelevanceIndicatorRole";
NSString *const NSAccessibilityRowRole = @"NSAccessibilityRowRole";
NSString *const NSAccessibilityRulerMarkerRole =
        @"NSAccessibilityRulerMarkerRole";
NSString *const NSAccessibilityRulerRole = @"NSAccessibilityRulerRole";
NSString *const NSAccessibilityScrollAreaRole =
        @"NSAccessibilityScrollAreaRole";
NSString *const NSAccessibilityScrollBarRole = @"NSAccessibilityScrollBarRole";
NSString *const NSAccessibilitySheetRole = @"NSAccessibilitySheetRole";
NSString *const NSAccessibilitySliderRole = @"NSAccessibilitySliderRole";
NSString *const NSAccessibilitySortButtonRole =
        @"NSAccessibilitySortButtonRole";
NSString *const NSAccessibilitySplitGroupRole =
        @"NSAccessibilitySplitGroupRole";
NSString *const NSAccessibilitySplitterRole = @"NSAccessibilitySplitterRole";
NSString *const NSAccessibilityStaticTextRole =
        @"NSAccessibilityStaticTextRole";
NSString *const NSAccessibilitySystemWideRole =
        @"NSAccessibilitySystemWideRole";
NSString *const NSAccessibilityTabGroupRole = @"NSAccessibilityTabGroupRole";
NSString *const NSAccessibilityTableRole = @"NSAccessibilityTableRole";
NSString *const NSAccessibilityTextAreaRole = @"NSAccessibilityTextAreaRole";
NSString *const NSAccessibilityTextFieldRole = @"NSAccessibilityTextFieldRole";
NSString *const NSAccessibilityToolbarRole = @"NSAccessibilityToolbarRole";
NSString *const NSAccessibilityUnknownRole = @"NSAccessibilityUnknownRole";
NSString *const NSAccessibilityValueIndicatorRole =
        @"NSAccessibilityValueIndicatorRole";
NSString *const NSAccessibilityWindowRole = @"NSAccessibilityWindowRole";

NSString *const NSAccessibilityCloseButtonSubrole =
        @"NSAccessibilityCloseButtonSubrole";
NSString *const NSAccessibilityDecrementArrowSubrole =
        @"NSAccessibilityDecrementArrowSubrole";
NSString *const NSAccessibilityDecrementPageSubrole =
        @"NSAccessibilityDecrementPageSubrole";
NSString *const NSAccessibilityDialogSubrole = @"NSAccessibilityDialogSubrole";
NSString *const NSAccessibilityFloatingWindowSubrole =
        @"NSAccessibilityFloatingWindowSubrole";
NSString *const NSAccessibilityIncrementArrowSubrole =
        @"NSAccessibilityIncrementArrowSubrole";
NSString *const NSAccessibilityIncrementPageSubrole =
        @"NSAccessibilityIncrementPageSubrole";
NSString *const NSAccessibilityMinimizeButtonSubrole =
        @"NSAccessibilityMinimizeButtonSubrole";
NSString *const NSAccessibilityOutlineRowSubrole =
        @"NSAccessibilityOutlineRowSubrole";
NSString *const NSAccessibilitySearchFieldSubrole =
        @"NSAccessibilitySearchFieldSubrole";
NSString *const NSAccessibilitySecureTextFieldSubrole =
        @"NSAccessibilitySecureTextFieldSubrole";
NSString *const NSAccessibilityStandardWindowSubrole =
        @"NSAccessibilityStandardWindowSubrole";
NSString *const NSAccessibilitySystemDialogSubrole =
        @"NSAccessibilitySystemDialogSubrole";
NSString *const NSAccessibilitySystemFloatingWindowSubrole =
        @"NSAccessibilitySystemFloatingWindowSubrole";
NSString *const NSAccessibilityTabButtonSubrole = @"AXTabButton";
NSString *const NSAccessibilityTableRowSubrole =
        @"NSAccessibilityTableRowSubrole";
NSString *const NSAccessibilityTextAttachmentSubrole =
        @"NSAccessibilityTextAttachmentSubrole";
NSString *const NSAccessibilityTextLinkSubrole =
        @"NSAccessibilityTextLinkSubrole";
NSString *const NSAccessibilityTimelineSubrole =
        @"NSAccessibilityTimelineSubrole";
NSString *const NSAccessibilityToolbarButtonSubrole =
        @"NSAccessibilityToolbarButtonSubrole";
NSString *const NSAccessibilityUnknownSubrole =
        @"NSAccessibilityUnknownSubrole";
NSString *const NSAccessibilityZoomButtonSubrole =
        @"NSAccessibilityZoomButtonSubrole";
NSString *const NSAccessibilitySortButtonSubrole =
        @"NSAccessibilitySortButtonSubrole";
NSString *const NSAccessibilityRatingIndicatorSubrole =
        @"NSAccessibilityRatingIndicatorSubrole";
NSString *const NSAccessibilityContentListSubrole =
        @"NSAccessibilityContentListSubrole";
NSString *const NSAccessibilityDefinitionListSubrole =
        @"NSAccessibilityDefinitionListSubrole";

NSString *const NSAccessibilityCancelAction = @"NSAccessibilityCancelAction";
NSString *const NSAccessibilityConfirmAction = @"NSAccessibilityConfirmAction";
NSString *const NSAccessibilityDecrementAction =
        @"NSAccessibilityDecrementAction";
NSString *const NSAccessibilityDeleteAction = @"NSAccessibilityDeleteAction";
NSString *const NSAccessibilityIncrementAction =
        @"NSAccessibilityIncrementAction";
NSString *const NSAccessibilityPickAction = @"NSAccessibilityPickAction";
NSString *const NSAccessibilityPressAction = @"NSAccessibilityPressAction";
NSString *const NSAccessibilityRaiseAction = @"NSAccessibilityRaiseAction";
NSAccessibilityActionName const NSAccessibilityShowAlternateUIAction = @"AXShowAlternateUI";
NSAccessibilityActionName const NSAccessibilityShowDefaultUIAction = @"AXShowDefaultUI";
NSString *const NSAccessibilityShowMenuAction =
        @"NSAccessibilityShowMenuAction";
// Values observed on a real Mac (macOS 26.1, mac-probe/darling_probe_a1.txt lines 31 and 32), rung 4. The neighbouring
// constants here carry their own names, which is not what the Mac holds for these two.
NSString *const NSAccessibilityOpenAction = @"AXOpen";
NSString *const NSAccessibilityDateTimeComponentsAttribute = @"AXDateTimeComponents";

NSString *const NSAccessibilityMainWindowChangedNotification =
        @"NSAccessibilityMainWindowChangedNotification";
NSString *const NSAccessibilityFocusedWindowChangedNotification =
        @"NSAccessibilityFocusedWindowChangedNotification";
NSString *const NSAccessibilityFocusedUIElementChangedNotification =
        @"NSAccessibilityFocusedUIElementChangedNotification";

NSString *const NSAccessibilityWindowCreatedNotification =
        @"NSAccessibilityWindowCreatedNotification";
NSString *const NSAccessibilityWindowDeminiaturizedNotification =
        @"NSAccessibilityWindowDeminiaturizedNotification";
NSString *const NSAccessibilityWindowMiniaturizedNotification =
        @"NSAccessibilityWindowMiniaturizedNotification";
NSString *const NSAccessibilityWindowMovedNotification =
        @"NSAccessibilityWindowMovedNotification";
NSString *const NSAccessibilityWindowResizedNotification =
        @"NSAccessibilityWindowResizedNotification";

NSString *const NSAccessibilityApplicationActivatedNotification =
        @"NSAccessibilityApplicationActivatedNotification";
NSString *const NSAccessibilityApplicationDeactivatedNotification =
        @"NSAccessibilityApplicationDeactivatedNotification";
NSString *const NSAccessibilityApplicationHiddenNotification =
        @"NSAccessibilityApplicationHiddenNotification";
NSString *const NSAccessibilityApplicationShownNotification =
        @"NSAccessibilityApplicationShownNotification";

NSString *const NSAccessibilityDrawerCreatedNotification =
        @"NSAccessibilityDrawerCreatedNotification";
NSString *const NSAccessibilitySheetCreatedNotification =
        @"NSAccessibilitySheetCreatedNotification";

NSString *const NSAccessibilityCreatedNotification =
        @"NSAccessibilityCreatedNotification";
NSString *const NSAccessibilityMovedNotification =
        @"NSAccessibilityMovedNotification";
NSString *const NSAccessibilityResizedNotification =
        @"NSAccessibilityResizedNotification";
NSString *const NSAccessibilityTitleChangedNotification =
        @"NSAccessibilityTitleChangedNotification";
NSString *const NSAccessibilityUIElementDestroyedNotification =
        @"NSAccessibilityUIElementDestroyedNotification";
NSString *const NSAccessibilityValueChangedNotification =
        @"NSAccessibilityValueChangedNotification";

NSString *const NSAccessibilityHelpTagCreatedNotification =
        @"NSAccessibilityHelpTagCreatedNotification";
NSString *const NSAccessibilityRowCountChangedNotification =
        @"NSAccessibilityRowCountChangedNotification";
NSString *const NSAccessibilitySelectedChildrenChangedNotification =
        @"NSAccessibilitySelectedChildrenChangedNotification";
NSString *const NSAccessibilitySelectedColumnsChangedNotification =
        @"NSAccessibilitySelectedColumnsChangedNotification";
NSString *const NSAccessibilitySelectedRowsChangedNotification =
        @"NSAccessibilitySelectedRowsChangedNotification";
NSString *const NSAccessibilitySelectedTextChangedNotification =
        @"NSAccessibilitySelectedTextChangedNotification";
NSString *const NSAccessibilityRowExpandedNotification =
        @"NSAccessibilityRowExpandedNotification";
NSString *const NSAccessibilityRowCollapsedNotification =
        @"NSAccessibilityRowCollapsedNotification";
NSString *const NSAccessibilitySelectedCellsChangedNotification =
        @"NSAccessibilitySelectedCellsChangedNotification";
NSString *const NSAccessibilityUnitsChangedNotification =
        @"NSAccessibilityUnitsChangedNotification";
NSString *const NSAccessibilitySelectedChildrenMovedNotification =
        @"NSAccessibilitySelectedChildrenMovedNotification";

NSString *const NSAccessibilityErrorCodeExceptionInfo =
        @"NSAccessibilityErrorCodeExceptionInfo";

/* The above constants are probably all wrong */
/* The one below is right */
NSString *const NSAccessibilityActivationPointAttribute = @"AXActivationPoint";

/* Undocumented */
NSString *const NSAccessibilityEventProcessedNotification = @"AXEventProcessed";
NSString *const NSAccessibilityEventSourceProcessIDKey =
        @"AXEventSourceProcessIDKey";
NSString *const NSAccessibilityEventSourceStateIDKey = @"AXEventSourceStateID";
NSString *const NSAccessibilityEventSourceUserDataKey =
        @"AXEventSourceUserDataKey";
NSString *const NSAccessibilityEventTimestampKey = @"AXEventTimestampKey";
NSString *const NSAccessibilityMainThreadIdleNotification = @"AXMainThreadIdle";
NSString *const NSAccessibilitySupportsMainThreadIdleNotificationAttribute =
        @"AXSupportsMainThreadIdleNotification";
/* End undocumented */

NSString *const NSAccessibilityLayoutChangedNotification = @"AXLayoutChanged";
NSString *const NSAccessibilityUIElementsKey = @"AXUIElementsKey";
NSString *const NSAccessibilityToggleSubrole = @"NSAccessibilityToggleSubrole";

NSString *const NSAccessibilityFullScreenButtonSubrole = @"AXFullScreenButton";

NSString *const NSAccessibilityAnnouncementKey = @"AXAnnouncementKey";
NSString *const NSAccessibilityAnnouncementRequestedNotification = @"AXAnnouncementRequested";
NSString *const NSAccessibilityPriorityKey = @"AXPriorityKey";

NSRect NSAccessibilityFrameInView(NSView *parentView, NSRect frame) {
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return frame;
}

// The SDK header documents only "a point in the view's coordinates, returned in screen coordinates". It says nothing
// about a nil view or a view that is in no window. GUESS: a nil view returns the point unchanged; a view in no window
// is not on a screen, so the point is converted into the coordinates of the topmost view of its superview chain (a
// conversion that needs no window) and no screen offset is added.
NSPoint NSAccessibilityPointInView(NSView *parentView, NSPoint point) {
    if (parentView == nil) {
        return point;
    }

    NSWindow *window = [parentView window];

    if (window == nil) {
        NSView *root = parentView;

        while ([root superview] != nil) {
            root = [root superview];
        }
        return [parentView convertPoint: point toView: root];
    }
    return [window convertPointToScreen: [parentView convertPoint: point toView: nil]];
}

// Private: no public source says what unregistering an element's unique id does or when a caller needs it, so
// a call fails loudly instead of pretending the id was handled.
void NSAccessibilityUnregisterUniqueIdForUIElement(id element) {
    fprintf(stderr, "AppKit: NSAccessibilityUnregisterUniqueIdForUIElement is not implemented\n");
    abort();
}

void NSAccessibilityPostNotification(id element, NSString *notification) {
}

NSString *NSAccessibilityRoleDescription(NSString *role, NSString *subrole) {
    return nil;
}

NSString *NSAccessibilityRoleDescriptionForUIElement(id element) {
    return nil;
}

NSString *NSAccessibilityActionDescription(NSAccessibilityActionName action) {
    return nil;
}

void NSAccessibilityRaiseBadArgumentException(id element, NSString *attribute,
                                              id value)
{
    [NSException raise: NSAccessibilityException
                format: @"Bad argument %@ for attribute %@ of %@", value,
                        attribute, element];
}

// The pre-10.10 accessibility informal protocol: the action half of it, which this tree does not declare for
// NSObject. An element may implement any of it.
@protocol _NSAccessibilityEntryPointElement <NSObject>
@optional
- (NSArray *) accessibilityActionNames;
- (NSString *) accessibilityActionDescription: (NSString *) action;
- (void) accessibilityPerformAction: (NSString *) action;
@end

// The private NSAccessibilityEntryPoint* functions. The names come from the apps' imports. GUESS (not in the public
// documentation, not observed) for all seven SIGNATURES: the open-source OpenSwiftUI project's hand-written shim for
// AppKit's private API (AppKit_Private.h:34-43) declares ValueForAttribute, ActionNames, ActionDescription and
// PerformAction, and its caller (AppKitAccessibility.swift:576, 661-671) treats a nil result as "nothing to report";
// that is a third party's own declaration of a private function, so its provenance is unconfirmed here. No source at
// all declares AttributeNames, IsAccessibilityElement and IsAttributeSupported.
//
// GUESS (not in the public documentation, not observed): each function is the in-process entry point that asks an
// element the question an accessibility client would ask it, so each forwards to the element's own public
// accessibility method and adds nothing: AttributeNames to -accessibilityAttributeNames, ValueForAttribute to
// -accessibilityAttributeValue:, IsAccessibilityElement to -isAccessibilityElement, ActionNames to
// -accessibilityActionNames, ActionDescription to -accessibilityActionDescription:, PerformAction to
// -accessibilityPerformAction:, and IsAttributeSupported is membership in the attribute names. An element that does
// not implement the action methods answers the same as one with no actions: nil, nil, NO. Because this tree has no
// accessibility server (see NSObject (NSAccessibility) below), a plain object answers "no attributes, no actions".
// GUESS (same): PerformAction answers YES when the element lists the action and was asked to perform it, NO when it
// does not list it (nothing is performed then); the legacy method itself returns void.
// If the guess is wrong an app sees SwiftUI-hosted AppKit views reporting too few or too many accessibility
// attributes or actions; no call here can crash it.
NSArray *NSAccessibilityEntryPointAttributeNames(id element) {
    return [element accessibilityAttributeNames];
}

id NSAccessibilityEntryPointValueForAttribute(id element, NSString *attribute) {
    return [element accessibilityAttributeValue: attribute];
}

BOOL NSAccessibilityEntryPointIsAccessibilityElement(id element) {
    return [element isAccessibilityElement];
}

BOOL NSAccessibilityEntryPointIsAttributeSupported(id element, NSString *attribute) {
    return [[element accessibilityAttributeNames] containsObject: attribute];
}

NSArray *NSAccessibilityEntryPointActionNames(id element) {
    id<_NSAccessibilityEntryPointElement> actions = element;
    if (![actions respondsToSelector: @selector(accessibilityActionNames)])
        return nil;
    return [actions accessibilityActionNames];
}

NSString *NSAccessibilityEntryPointActionDescription(id element, NSString *action) {
    id<_NSAccessibilityEntryPointElement> actions = element;
    if (![actions respondsToSelector: @selector(accessibilityActionDescription:)])
        return nil;
    return [actions accessibilityActionDescription: action];
}

BOOL NSAccessibilityEntryPointPerformAction(id element, NSString *action) {
    id<_NSAccessibilityEntryPointElement> actions = element;
    if (![actions respondsToSelector: @selector(accessibilityPerformAction:)] ||
        ![NSAccessibilityEntryPointActionNames(element) containsObject: action])
        return NO;
    [actions accessibilityPerformAction: action];
    return YES;
}

// Cocotron never treats an element as ignored, so each of these returns what it was given.
id NSAccessibilityUnignoredAncestor(id element) {
    return element;
}

id NSAccessibilityUnignoredDescendant(id element) {
    return element;
}

NSArray *NSAccessibilityUnignoredChildren(NSArray *originalChildren) {
    return originalChildren;
}

NSArray *NSAccessibilityUnignoredChildrenForOnlyChild(id originalChild) {
    return originalChild ? [NSArray arrayWithObject: originalChild] : [NSArray array];
}

@implementation NSObject (NSAccessibility)

- (NSArray *) accessibilityAttributeNames {
    return [NSArray array];
}

- accessibilityAttributeValue: (NSString *) attribute {
    return nil;
}

- (BOOL) accessibilitySetOverrideValue: (id) value forAttribute: (NSString *) attribute {
    return NO;
}

- (BOOL) isAccessibilityElement {
    return NO;
}

- (void) setAccessibilityElement: (BOOL) flag {
}

- (NSString *) accessibilityLabel {
    return nil;
}

- (void) setAccessibilityLabel: (NSString *) label {
}

- (NSString *) accessibilityHelp {
    return nil;
}

- (void) setAccessibilityHelp: (NSString *) help {
}

- (id) accessibilityValue {
    return nil;
}

- (void) setAccessibilityValue: (id) value {
}

- (NSString *) accessibilityTitle {
    return nil;
}

- (void) setAccessibilityTitle: (NSString *) title {
}

- (NSString *) accessibilityIdentifier {
    return nil;
}

- (void) setAccessibilityIdentifier: (NSString *) identifier {
}

- (NSArray *) accessibilitySharedFocusElements {
    return nil;
}

- (void) setAccessibilitySharedFocusElements: (NSArray *) elements {
}

@end

void NSAccessibilityPostNotificationWithUserInfo(id element,
                                                 NSAccessibilityNotificationName notification,
                                                 NSDictionary<NSAccessibilityNotificationUserInfoKey, id> *userInfo)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
}
