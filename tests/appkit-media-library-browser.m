#import <AppKit/AppKit.h>
#include <stdio.h>

#define EXPECT(cond, msg) do { if (!(cond)) { printf("FAIL: %s\n", msg); return 1; } } while (0)

// The members are the ones Apple's documentation lists. What is not in the public documentation is marked GUESS:
// the defaults, the NSMediaLibrary raw values, and that showing the panel raises (there is none on Darling). Classes are resolved by name so that a build without them prints a FAIL
// line instead of failing to link.
static NSString *raisedName(void (^block)(void)) {
    @try {
        block();
    } @catch (NSException *exception) {
        return [exception name];
    }
    return nil;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    Class browser = NSClassFromString(@"NSMediaLibraryBrowserController");
    EXPECT(browser != Nil, "NSMediaLibraryBrowserController exists");

    NSMediaLibraryBrowserController *shared = [browser sharedMediaLibraryBrowserController];
    EXPECT(shared != nil && shared == [browser sharedMediaLibraryBrowserController], "the controller is a singleton");
    EXPECT(!shared.visible && NSEqualRects(shared.frame, NSZeroRect) &&
           shared.mediaLibraries == NSMediaLibraryAudio,
           "GUESS: defaults are not visible, a zero frame, the audio library (a single library: the documentation allows one at a time)");
    EXPECT(NSMediaLibraryAudio == 1 && NSMediaLibraryImage == 2 && NSMediaLibraryMovie == 4, "GUESS: library raw values 1, 2, 4");
    shared.frame = NSMakeRect(1, 2, 3, 4);
    shared.mediaLibraries = NSMediaLibraryImage;
    EXPECT(NSEqualRects(shared.frame, NSMakeRect(1, 2, 3, 4)) && shared.mediaLibraries == NSMediaLibraryImage,
           "frame and mediaLibraries are stored");
    shared.mediaLibraries = NSMediaLibraryImage | NSMediaLibraryMovie;
    EXPECT(shared.mediaLibraries == NSMediaLibraryImage, "combined library values use the lowest (documented)");
    shared.mediaLibraries = 0;
    EXPECT(shared.mediaLibraries == 0, "an empty library mask stays empty");
    shared.visible = NO;
    EXPECT(!shared.visible, "hiding the panel is accepted");
    EXPECT([raisedName(^{ shared.visible = YES; }) isEqual: NSInternalInconsistencyException] && !shared.visible,
           "GUESS: showing the panel raises NSInternalInconsistencyException and the controller stays hidden");
    EXPECT([raisedName(^{ [shared togglePanel: nil]; }) isEqual: NSInternalInconsistencyException] && !shared.visible,
           "GUESS: togglePanel: raises NSInternalInconsistencyException");

    [pool drain];
    printf("PASS: NSMediaLibraryBrowserController\n");
    return 0;
}
