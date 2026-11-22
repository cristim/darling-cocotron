/*
Guest test for the Cocotron AppKit and UIFoundation selectors Notes' main-window
launch needs. Each missing one raised "unrecognized selector" and ended the launch.
It uses only the Objective-C runtime, so it builds without Foundation headers.

Deletion probe: remove any one method and its line reports FAIL.

Build (host, against the v6 stage; needs only the runtime headers):
  clang -target aarch64-apple-darwin20 -nostdinc -isystem <clang-resource>/include \
	-I<sdk>/usr/include -I<tree>/src/external/objc4/runtime -I<tree>/basic-headers \
	-fuse-ld=<ld64> -arch arm64 -Wl,-syslibroot,<stage> -lobjc -framework AppKit -framework Foundation
*/
#include <objc/runtime.h>
#include <objc/message.h>
#include <stdio.h>

static int failures;

static void present(const char *cls, int isClassMethod, const char *sel)
{
	Class c = objc_getClass(cls);
	int ok = c != NULL && (isClassMethod ? class_getClassMethod(c, sel_registerName(sel)) != NULL
					      : class_getInstanceMethod(c, sel_registerName(sel)) != NULL);
	printf("%s %c[%s %s]\n", ok ? "PASS" : "FAIL", isClassMethod ? '+' : '-', cls, sel);
	if (!ok)
		failures++;
}

int main(void)
{
	present("NSToolbarItem", 0, "setBordered:");
	present("NSToolbarItem", 0, "isBordered");
	present("NSToolbarItem", 0, "setHidden:");
	present("NSToolbarItem", 0, "_view");
	present("NSToolbarItemGroup", 0, "setSelectionMode:");
	present("NSToolbarItemGroup", 0, "setControlRepresentation:");
	present("NSToolbarItemGroup", 0, "setSelectedIndex:");
	present("NSSearchToolbarItem", 0, "setSearchField:");
	present("NSSeparatorToolbarItem", 1, "separatorToolbarItemWithIdentifier:trackingSplitView:dividerIndex:");
	present("NSMenu", 1, "standardImportFromDeviceMenuWithOptions:");
	present("NSApplication", 0, "registerForRemoteNotificationTypes:");
	present("NSApplication", 0, "isRegisteredForRemoteNotifications");
	present("NSOutlineView", 0, "numberOfChildrenOfItem:");
	present("NSOutlineView", 0, "child:ofItem:");
	present("NSWindow", 0, "contentLayoutRect");
	present("NSImage", 0, "lockFocusFlipped:");
	present("NSTextContainer", 0, "initWithSize:");
	present("NSFont", 1, "preferredFontForTextStyle:options:");
	present("NSFont", 1, "preferredFontForTextStyle:addingSymbolicTraits:");
	present("NSView", 0, "setBackgroundColor:");
	present("NSView", 0, "setAccessibilityRole:");
	present("NSCell", 0, "setAccessibilityRole:");
	present("NSToolbarItem", 0, "isHidden");
	present("NSToolbarItemGroup", 0, "selectionMode");
	present("NSToolbarItemGroup", 0, "controlRepresentation");
	present("NSToolbarItemGroup", 0, "selectedIndex");
	present("NSApplication", 0, "registerForRemoteNotifications");
	present("NSApplication", 0, "unregisterForRemoteNotifications");
	present("NSApplication", 0, "enabledRemoteNotificationTypes");
	present("NSView", 0, "accessibilityRole");
	present("NSArrayController", 0, "_addKeyPathsFromPredicate:toSet:");
	present("NSView", 0, "setAccessibilityRoleDescription:");
	present("NSCell", 0, "setAccessibilityRoleDescription:");
	present("NSView", 0, "setAccessibilityChildren:");
	present("NSView", 0, "setAccessibilitySubrole:");
	present("NSView", 0, "setAccessibilityParent:");
	present("NSView", 0, "setAccessibilityContents:");
	present("NSView", 0, "setAccessibilityRows:");
	present("NSView", 0, "setAccessibilityColumns:");
	present("NSView", 0, "setAccessibilitySelectedChildren:");
	present("NSView", 0, "setAccessibilityVisibleChildren:");
	present("NSView", 0, "setAccessibilityPlaceholderValue:");
	present("NSView", 0, "setAccessibilityTitleUIElement:");
	present("NSView", 0, "setAccessibilityLinkedUIElements:");
	present("NSView", 0, "setAccessibilityValueDescription:");
	present("NSView", 0, "setAccessibilitySelected:");
	present("NSView", 0, "setAccessibilityEnabled:");
	present("NSView", 0, "setAccessibilityFocused:");
	present("NSView", 0, "setAccessibilityHidden:");
	present("NSView", 0, "setAccessibilityOrientation:");
	present("NSImageView", 0, "setContentTintColor:");
	present("NSImageView", 0, "contentTintColor");
	present("NSImageView", 0, "setSymbolConfiguration:");
	present("NSImageView", 0, "setSymbolScale:");
	present("NSImageView", 0, "setSymbolFont:");
	present("NSSplitViewItem", 0, "setMinimumThickness:");
	present("NSSplitViewItem", 0, "setMaximumThickness:");
	present("NSSplitViewItem", 0, "setAutomaticallyAdjustsSafeAreaInsets:");
	present("NSCollectionViewFlowLayout", 0, "setScrollDirection:");
	present("NSTableView", 0, "applyPermutationsFromArray:toArray:insertionAnimation:removalAnimation:");
	present("NSWindow", 0, "enableSnapshotRestoration");
	present("NSWindow", 0, "disableSnapshotRestoration");
	present("NSView", 0, "safeAreaLayoutGuide");
	present("NSLayoutGuide", 0, "nsli_layoutEngine");
	present("NSLayoutGuide", 0, "nsli_isLegalConstraintItem");
	present("NSView", 0, "firstBaselineOffsetFromTop");
	present("NSView", 0, "lastBaselineOffsetFromBottom");
	present("NSTextAttachment", 1, "registerTextAttachmentClass:forFileType:");
	present("NSTextAttachment", 1, "textAttachmentClassForFileType:");
	present("NSTextInputContext", 1, "localeForInputSource:");
	present("NSClickGestureRecognizer", 0, "setNumberOfClicksRequired:");
	present("NSPressGestureRecognizer", 0, "setMinimumPressDuration:");
	present("NSView", 0, "lastBaselineAnchor");
	present("NSTextView", 0, "setWritingToolsAllowedInputOptions:");
	present("NSTextView", 0, "setMathExpressionCompletionType:");
	present("NSTextView", 0, "setUsesRolloverButtonForSelection:");
	present("NSTextFinder", 0, "setFindBarContainer:");
	present("NSTextFinder", 0, "setIncrementalSearchingEnabled:");
	present("NSScrollView", 0, "isFindBarVisible");
	present("NSImage", 1, "imageWithPrivateSystemSymbolName:accessibilityDescription:");
	present("NSCell", 0, "accessibilityRole");
	present("NSView", 0, "backgroundColor");
	printf("RESULT failures=%d\n", failures);
	return failures ? 1 : 0;
}
