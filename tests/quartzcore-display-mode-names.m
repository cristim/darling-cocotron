#import <Foundation/Foundation.h>
#include <dlfcn.h>
#import <objc/runtime.h>
#include <stdio.h>

// QUIRK test (inference tier): the private CADisplayMode class that Xcode imports exists as an NSObject subclass that
// answers no selector of its own, and the kCADisplayMode* properties are exported, distinct NSStrings.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void) {
    int failures = 0;
    @autoreleasepool {
        dlopen("/System/Library/Frameworks/QuartzCore.framework/QuartzCore", RTLD_NOW);
        Class mode = NSClassFromString(@"CADisplayMode");
        CHECK(mode != Nil);
        CHECK(class_getSuperclass(mode) == [NSObject class]);
        id instance = [[mode alloc] init];
        CHECK(instance != nil);
        CHECK(![instance respondsToSelector:@selector(width)]);

        const char *names[] = { "kCADisplayModeHDR10", "kCADisplayModeHLG", "kCADisplayModeDolby", "kCADisplayModeGamutP3", "kCADisplayModeGamutBT2020" };
        NSMutableSet *values = [NSMutableSet set];
        for (int i = 0; i < 5; i++) {
            NSString **symbol = dlsym(RTLD_DEFAULT, names[i]);
            CHECK(symbol != NULL && [*symbol isKindOfClass:[NSString class]] && [*symbol length] > 0);
            if (symbol != NULL) [values addObject:*symbol];
        }
        CHECK([values count] == 5);
        [instance release];
    }
    if (failures == 0) printf("PASS: CADisplayMode and its names\n");
    return failures ? 1 : 0;
}
