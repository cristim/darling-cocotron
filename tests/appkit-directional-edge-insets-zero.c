#include <dlfcn.h>
#include <stdio.h>

// NSDirectionalEdgeInsetsZero is a public AppKit constant (macOS 10.15): "a directional edge insets structure whose
// top, leading, bottom, and trailing fields all have a value of 0"
// (https://developer.apple.com/documentation/appkit/nsdirectionaledgeinsetszero). FindMy, Freeform, Journal, Maps
// and Podcasts bind it at launch. The test finds it through dlsym and reads the four fields in the declared
// order (top, leading, bottom, trailing: AppKit/NSLayoutConstraint.h), so one binary runs against a library without
// and with the symbol. Exit 1 on the first mismatch, with a FAIL line naming it.
struct Insets { double top, leading, bottom, trailing; };

int main(void) {
    const struct Insets *zero = (const struct Insets *) dlsym(RTLD_DEFAULT, "NSDirectionalEdgeInsetsZero");
    if (zero == NULL) { printf("FAIL: NSDirectionalEdgeInsetsZero is exported\n"); return 1; }
    if (zero->top != 0) { printf("FAIL: NSDirectionalEdgeInsetsZero.top is %g\n", zero->top); return 1; }
    if (zero->leading != 0) { printf("FAIL: NSDirectionalEdgeInsetsZero.leading is %g\n", zero->leading); return 1; }
    if (zero->bottom != 0) { printf("FAIL: NSDirectionalEdgeInsetsZero.bottom is %g\n", zero->bottom); return 1; }
    if (zero->trailing != 0) { printf("FAIL: NSDirectionalEdgeInsetsZero.trailing is %g\n", zero->trailing); return 1; }
    printf("PASS: NSDirectionalEdgeInsetsZero\n");
    return 0;
}
