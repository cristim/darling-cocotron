#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

// The nine NSFontWeight constants hold the doubles a real Mac holds: single-precision values widened to double
// (probe a1, macOS 26.1, our own client reading the exported symbols). The expected bit patterns below are copied from
// that probe's output (UltraLight -0.80000001192092896 = 0xbfe99999a0000000, ...), not computed here, so a literal
// written as a double (-0.8) or as an integer bit pattern (the value 1.38e19) differs. The scale is -1.0 to 1.0
// with 0.0 regular (https://developer.apple.com/documentation/appkit/nsfontdescriptor/traitkey/weight). The symbols are
// found through dlsym so the same binary runs against a library built before and after the change.
static const struct { const char *name; uint64_t bits; } want[] = {
    {"NSFontWeightUltraLight", 0xbfe99999a0000000ull}, {"NSFontWeightThin", 0xbfe3333340000000ull},
    {"NSFontWeightLight", 0xbfd99999a0000000ull},      {"NSFontWeightRegular", 0x0000000000000000ull},
    {"NSFontWeightMedium", 0x3fcd70a3e0000000ull},     {"NSFontWeightSemibold", 0x3fd3333340000000ull},
    {"NSFontWeightBold", 0x3fd99999a0000000ull},       {"NSFontWeightHeavy", 0x3fe1eb8520000000ull},
    {"NSFontWeightBlack", 0x3fe3d70a40000000ull},      {NULL, 0},
};

int main(void) {
    int failed = 0;
    for (int i = 0; want[i].name != NULL; i++) {
        const double *p = (const double *) dlsym(RTLD_DEFAULT, want[i].name);
        if (p == NULL) { printf("FAIL: %s is exported\n", want[i].name); failed = 1; continue; }
        uint64_t bits;
        memcpy(&bits, p, sizeof bits);
        if (bits != want[i].bits) {
            printf("FAIL: %s holds %.17g (0x%016llx), a real Mac holds 0x%016llx\n", want[i].name, *p,
                   (unsigned long long) bits, (unsigned long long) want[i].bits);
            failed = 1;
        }
    }
    if (failed) return 1;
    printf("PASS: NSFontWeight constants\n");
    return 0;
}
