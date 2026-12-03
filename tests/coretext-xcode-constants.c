#include <CoreText/CoreText.h>
#include <stdio.h>

// QUIRK test (inference tier): kCTBackgroundColorAttributeName and kCTUnderlineColorAttributeName are public
// (CTStringAttributes.h) and kCTFontDescriptorTextStyleRegular is private; all three must be exported non-NULL
// CFStrings that differ from each other and from the neighbouring attribute names, so they work as dictionary keys.
extern const CFStringRef kCTFontDescriptorTextStyleRegular;

#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void) {
    int failures = 0;
    CFStringRef all[] = { kCTBackgroundColorAttributeName, kCTUnderlineColorAttributeName, kCTFontDescriptorTextStyleRegular,
                          kCTForegroundColorAttributeName, kCTStrokeColorAttributeName, kCTUnderlineStyleAttributeName };
    size_t count = sizeof all / sizeof all[0];
    for (size_t i = 0; i < count; i++) {
        CHECK(all[i] != NULL && CFGetTypeID(all[i]) == CFStringGetTypeID());
        for (size_t j = i + 1; j < count; j++) CHECK(!CFEqual(all[i], all[j]));
    }

    CGColorRef red = CGColorCreateGenericRGB(1, 0, 0, 1);
    CFMutableDictionaryRef attributes = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(attributes, kCTBackgroundColorAttributeName, red);
    CFDictionarySetValue(attributes, kCTUnderlineColorAttributeName, red);
    CHECK(CFDictionaryGetCount(attributes) == 2);
    CHECK(CFDictionaryGetValue(attributes, kCTBackgroundColorAttributeName) == red);
    CFRelease(attributes);
    CGColorRelease(red);
    if (failures == 0) printf("PASS: CoreText Xcode constants\n");
    return failures ? 1 : 0;
}
