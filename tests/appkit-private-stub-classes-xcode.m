#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdio.h>

// The private classes that Xcode imports by name exist with the superclasses their names suggest (GUESSes), can be
// created, and are found by their runtime names. Nothing is implemented in them.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void) {
    int failures = 0;
    @autoreleasepool {
        struct { const char *name; Class superclass; } classes[] = {
            { "NSBannerView", [NSView class] },
            { "NSTabBar", [NSView class] },
            { "NSTableViewStyleData", [NSObject class] },
            { "NSUserInterfaceTheme", [NSObject class] },
            { "NSViewTextAttachmentCell", [NSTextAttachmentCell class] },
        };
        for (size_t i = 0; i < sizeof classes / sizeof classes[0]; i++) {
            Class cls = objc_getClass(classes[i].name);
            CHECK(cls != Nil);
            if (cls == Nil) continue;
            CHECK(class_getSuperclass(cls) == classes[i].superclass);
            id instance = [[cls alloc] init];
            CHECK(instance != nil);
            [instance release];
        }
    }
    if (failures == 0) printf("PASS: private AppKit classes Xcode imports\n");
    return failures ? 1 : 0;
}
