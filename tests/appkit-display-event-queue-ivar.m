#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <stdio.h>

// QUIRK test (inference tier): NSDisplay has an instance variable _eventQueue and exports its ivar offset symbol
// (a client reads the variable through it); it is nil until something stores an object there.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void) {
    int failures = 0;
    @autoreleasepool {
        Class display = NSClassFromString(@"NSDisplay");
        CHECK(display != Nil);
        Ivar ivar = class_getInstanceVariable(display, "_eventQueue");
        CHECK(ivar != NULL);
        CHECK(dlsym(RTLD_DEFAULT, "OBJC_IVAR_$_NSDisplay._eventQueue") != NULL);
        id current = [display performSelector:@selector(currentDisplay)];
        CHECK(current != nil);
        CHECK(object_getIvar(current, ivar) == nil);
        id marker = [NSObject new];
        object_setIvar(current, ivar, marker);
        CHECK(object_getIvar(current, ivar) == marker);
        object_setIvar(current, ivar, nil);
        [marker release];
    }
    if (failures == 0) printf("PASS: NSDisplay _eventQueue\n");
    return failures ? 1 : 0;
}
