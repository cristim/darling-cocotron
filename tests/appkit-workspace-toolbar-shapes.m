// NSWorkspace.accessibilityDisplayShouldShowToolbarButtonShapes: NO unless the showToolbarButtonShapes preference of
// com.apple.universalaccess is set. Built without ARC.
#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <stdio.h>

static int g_failures;
#define CHECK(cond) do { \
        if (!(cond)) { printf("FAIL %d: %s\n", __LINE__, #cond); g_failures++; } \
    } while (0)

int main(void) {
    @autoreleasepool {
        Dl_info info;
        printf("image=%s\n", dladdr((const void *) [NSWorkspace class], &info) ? info.dli_fname : "none");
        NSWorkspace *workspace = [NSWorkspace sharedWorkspace];
        CHECK([workspace respondsToSelector: @selector(accessibilityDisplayShouldShowToolbarButtonShapes)]);
        if (g_failures) { printf("FAIL\n"); return 1; }

        CFStringRef app = CFSTR("com.apple.universalaccess"), key = CFSTR("showToolbarButtonShapes");
        CFPreferencesSetAppValue(key, NULL, app);
        CHECK(![workspace accessibilityDisplayShouldShowToolbarButtonShapes]);
        CFPreferencesSetAppValue(key, kCFBooleanTrue, app);
        CHECK([workspace accessibilityDisplayShouldShowToolbarButtonShapes]);
        CFPreferencesSetAppValue(key, kCFBooleanFalse, app);
        CHECK(![workspace accessibilityDisplayShouldShowToolbarButtonShapes]);
        CFPreferencesSetAppValue(key, NULL, app);
    }
    printf(g_failures ? "FAIL\n" : "PASS\n");
    return g_failures ? 1 : 0;
}
