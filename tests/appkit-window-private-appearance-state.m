#import <AppKit/AppKit.h>
#include <stdio.h>

// QUIRK test (inference tier): the private window methods SwiftUI sends. The appearance answers are derived from the
// public key and main window state (a window that is neither answers NO); the two flags read back as set, NO until then.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

@interface NSWindow (Private)
- (BOOL)hasKeyAppearance; - (BOOL)hasMainAppearance; - (BOOL)_hasActiveAppearanceIgnoringKeyFocus;
- (BOOL)_allowsAnyValidResponder; - (void)_setAllowsAnyValidResponder:(BOOL)v;
- (BOOL)showsWindowSharingTitlebarButton; - (void)setShowsWindowSharingTitlebarButton:(BOOL)v;
@end

int main(void) {
    int failures = 0;
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES] autorelease];
        CHECK(window.hasKeyAppearance == window.isKeyWindow);
        CHECK(window.hasMainAppearance == window.isMainWindow);
        CHECK(window._hasActiveAppearanceIgnoringKeyFocus == (window.isMainWindow || window.isKeyWindow));
        CHECK(!window._allowsAnyValidResponder && !window.showsWindowSharingTitlebarButton);
        [window _setAllowsAnyValidResponder:YES]; [window setShowsWindowSharingTitlebarButton:YES];
        CHECK(window._allowsAnyValidResponder && window.showsWindowSharingTitlebarButton);
        [window _setAllowsAnyValidResponder:NO];
        CHECK(!window._allowsAnyValidResponder && window.showsWindowSharingTitlebarButton);
    }
    if (failures == 0) printf("PASS: NSWindow private appearance state\n");
    return failures ? 1 : 0;
}
