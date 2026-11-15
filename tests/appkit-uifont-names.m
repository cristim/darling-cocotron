// The UIFont names applications built against UIKit for Mac bind to AppKit (Books, Clock, FindMy, Journal, Maps,
// News, Podcasts, VoiceMemos, Weather, FaceTime). Every expected value is copied from probe a1 (a real Mac, macOS
// 26.1, our own client reading the exported symbols), not computed from the code under test: the nine weights as
// 64-bit patterns (single-precision values widened to double), the strings as literals. The UIKit documentation
// names the constants but gives no value (https://developer.apple.com/documentation/uikit/uifont/weight). The
// symbols are found through dlsym so the same binary runs against a library built before and after the change.
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdint.h>
#include <string.h>

static int failed;

static void checkWeight(const char *name, uint64_t bits) {
    const double *p = (const double *) dlsym(RTLD_DEFAULT, name);
    if (p == NULL) { printf("FAIL: %s is exported\n", name); failed = 1; return; }
    uint64_t got;
    memcpy(&got, p, sizeof got);
    if (got != bits) {
        printf("FAIL: %s holds %.17g (0x%016llx), a real Mac holds 0x%016llx\n", name, *p, (unsigned long long) got,
               (unsigned long long) bits);
        failed = 1;
    }
}

static void checkString(const char *name, NSString *want) {
    NSString *const *p = (NSString *const *) dlsym(RTLD_DEFAULT, name);
    if (p == NULL) { printf("FAIL: %s is exported\n", name); failed = 1; return; }
    NSString *got = *p;
    if (![got isKindOfClass: [NSString class]]) { printf("FAIL: %s is an NSString\n", name); failed = 1; return; }
    if (![got isEqualToString: want]) {
        printf("FAIL: %s holds \"%s\", a real Mac holds \"%s\"\n", name, [got UTF8String], [want UTF8String]);
        failed = 1;
    }
}

int main(void) {
    @autoreleasepool {
        checkWeight("UIFontWeightUltraLight", 0xbfe99999a0000000ull);
        checkWeight("UIFontWeightThin", 0xbfe3333340000000ull);
        checkWeight("UIFontWeightLight", 0xbfd99999a0000000ull);
        checkWeight("UIFontWeightRegular", 0x0000000000000000ull);
        checkWeight("UIFontWeightMedium", 0x3fcd70a3e0000000ull);
        checkWeight("UIFontWeightSemibold", 0x3fd3333340000000ull);
        checkWeight("UIFontWeightBold", 0x3fd99999a0000000ull);
        checkWeight("UIFontWeightHeavy", 0x3fe1eb8520000000ull);
        checkWeight("UIFontWeightBlack", 0x3fe3d70a40000000ull);

        checkString("UIFontDescriptorTraitsAttribute", @"NSCTFontTraitsAttribute");
        checkString("UIFontDescriptorFeatureSettingsAttribute", @"NSCTFontFeatureSettingsAttribute");
        checkString("UIFontDescriptorTextStyleAttribute", @"NSCTFontUIUsageAttribute");
        checkString("UIFontFeatureTypeIdentifierKey", @"CTFeatureTypeIdentifier");
        checkString("UIFontFeatureSelectorIdentifierKey", @"CTFeatureSelectorIdentifier");
        checkString("UIFontWeightTrait", @"NSCTFontWeightTrait");
        checkString("UIFontDescriptorSystemDesignSerif", @"NSCTFontUIFontDesignSerif");
        checkString("UIFontDescriptorSystemDesignRounded", @"NSCTFontUIFontDesignRounded");
    }
    if (failed) return 1;
    printf("PASS: UIFont names\n");
    return 0;
}
