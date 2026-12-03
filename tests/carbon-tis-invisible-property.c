#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <stdio.h>

// QUIRK test (inference tier): the private kTISPropertyInputSourceIsInvisible is exported as a CFString that differs
// from the public TIS properties, following their naming.
int main(void) {
    dlopen("/System/Library/Frameworks/Carbon.framework/Carbon", RTLD_NOW);
    CFStringRef *invisible = dlsym(RTLD_DEFAULT, "kTISPropertyInputSourceIsInvisible");
    CFStringRef *selected = dlsym(RTLD_DEFAULT, "kTISPropertyInputSourceIsSelected");
    if (!invisible || !*invisible || !selected) { printf("FAIL: exported\n"); return 1; }
    if (CFGetTypeID(*invisible) != CFStringGetTypeID() || CFEqual(*invisible, *selected)) { printf("FAIL: a distinct CFString\n"); return 1; }
    printf("PASS: kTISPropertyInputSourceIsInvisible\n");
    return 0;
}
