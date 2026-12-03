#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <stdio.h>

// The constants that Xcode imports from AppKit and that were missing. The public ones (the binding name, the
// slider accessory widths and the text content types) are declared in the SDK headers without values; the private
// ones are not declared at all. Every value is a QUIRK of the inference tier (see the comment at each definition):
// the test pins that each name is exported, non-empty and distinct, and the few values that can be derived from
// the naming conventions of their neighbours.
extern NSString *const NSAccessibilityContentIdentifier, *const NSAccessibilitySectionObjectKey, *const NSAccessibilitySectionUniqueIDKey;
extern NSString *const NSImageNameAudioOutputVolumeHighTemplate, *const NSTouchBarItemIdentifierSystemCloseButton;
extern NSString *const NSWorkspaceMenuBarAppearanceDidChangeNotification, *const _NSTextInputContextKeyboardTypeDidChangeNotification;

#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSString *all[] = {
            NSContentArrayForMultipleSelectionBinding, NSContentArrayBinding,
            NSAccessibilityContentIdentifier, NSAccessibilitySectionObjectKey, NSAccessibilitySectionUniqueIDKey,
            NSImageNameAudioOutputVolumeHighTemplate, NSImageNameTouchBarAudioOutputVolumeHighTemplate,
            NSTouchBarItemIdentifierSystemCloseButton, NSTouchBarItemIdentifierFlexibleSpace,
            NSWorkspaceMenuBarAppearanceDidChangeNotification, _NSTextInputContextKeyboardTypeDidChangeNotification,
            NSTextContentTypeUsername, NSTextContentTypePassword,
        };
        size_t count = sizeof all / sizeof all[0];
        for (size_t i = 0; i < count; i++) {
            CHECK([all[i] isKindOfClass:[NSString class]] && [all[i] length] > 0);
            for (size_t j = i + 1; j < count; j++) CHECK(![all[i] isEqualToString:all[j]]);
        }
        CHECK([NSContentArrayForMultipleSelectionBinding isEqualToString:@"contentArrayForMultipleSelection"]);
        CHECK([NSImageNameAudioOutputVolumeHighTemplate isEqualToString:@"NSAudioOutputVolumeHighTemplate"]);
        CHECK([NSWorkspaceMenuBarAppearanceDidChangeNotification isEqualToString:@"NSWorkspaceMenuBarAppearanceDidChangeNotification"]);

        // The accessory widths: typed constants, the wide one wider than the default one.
        NSSliderAccessoryWidth normal = NSSliderAccessoryWidthDefault, wide = NSSliderAccessoryWidthWide;
        CHECK(normal >= 0 && wide > normal);
    }
    if (failures == 0) printf("PASS: AppKit Xcode constants\n");
    return failures ? 1 : 0;
}
