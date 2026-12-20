// GUESS, not in the public documentation: the six UIFontDescriptor attribute names the UIKit documentation lists
// without values (face, visibleName, matrix, characterSet, cascadeList, fixedAdvance) hold the string of their
// NSFont... counterpart, which is what every attribute name a real Mac was probed for does (probe a1: traits and
// featureSettings; the rest of the probed set is family, name, size) except textStyle. The expected literals are the
// AppKit counterparts' values as pinned here, not read back from the code under test. Found through dlsym so the
// same binary runs before and after.
#import <Foundation/Foundation.h>
#include <dlfcn.h>

static int failed;

static void checkAttr(const char *name, NSString *want) {
    NSString *const *p = (NSString *const *) dlsym(RTLD_DEFAULT, name);
    if (p == NULL) { printf("FAIL: GUESS: %s is exported\n", name); failed = 1; return; }
    if (![*p isKindOfClass: [NSString class]] || ![*p isEqualToString: want]) {
        printf("FAIL: GUESS: %s holds \"%s\", expected \"%s\"\n", name, [[*p description] UTF8String], [want UTF8String]);
        failed = 1;
    }
}

int main(void) {
    @autoreleasepool {
        checkAttr("UIFontDescriptorFaceAttribute", @"NSFontFaceAttribute");
        checkAttr("UIFontDescriptorVisibleNameAttribute", @"NSFontVisibleNameAttribute");
        checkAttr("UIFontDescriptorMatrixAttribute", @"NSFontMatrixAttribute");
        checkAttr("UIFontDescriptorCharacterSetAttribute", @"NSCTFontCharacterSetAttribute");
        checkAttr("UIFontDescriptorCascadeListAttribute", @"NSCTFontCascadeListAttribute");
        checkAttr("UIFontDescriptorFixedAdvanceAttribute", @"NSCTFontFixedAdvanceAttribute");
    }
    if (failed) return 1;
    printf("PASS: UIFont attribute name guesses\n");
    return 0;
}
