#include <CoreText/CoreText.h>
#include <stdio.h>

// kCTBackgroundColorAttributeName and kCTUnderlineColorAttributeName (CTStringAttributes.h) are exported CFStrings, distinct from
// the neighbouring attribute names, and work as keys of an attributes dictionary that CoreText accepts for an attributed
// string and a line. QUIRK (inference): their values equal the AppKit attribute names.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void) {
    int failures = 0;
    CFStringRef all[] = { kCTBackgroundColorAttributeName, kCTUnderlineColorAttributeName, kCTForegroundColorAttributeName,
                          kCTStrokeColorAttributeName, kCTUnderlineStyleAttributeName };
    size_t count = sizeof all / sizeof all[0];
    for (size_t i = 0; i < count; i++) {
        CHECK(all[i] != NULL && CFGetTypeID(all[i]) == CFStringGetTypeID());
        for (size_t j = i + 1; j < count; j++) CHECK(!CFEqual(all[i], all[j]));
    }
    CHECK(CFEqual(kCTBackgroundColorAttributeName, CFSTR("NSBackgroundColor")) && CFEqual(kCTUnderlineColorAttributeName, CFSTR("NSUnderlineColor")));

    CGColorRef red = CGColorCreateGenericRGB(1, 0, 0, 1);
    CFMutableDictionaryRef attributes = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(attributes, kCTBackgroundColorAttributeName, red);
    CFDictionarySetValue(attributes, kCTUnderlineColorAttributeName, red);
    CFAttributedStringRef string = CFAttributedStringCreate(NULL, CFSTR("text"), attributes);
    CTLineRef line = CTLineCreateWithAttributedString(string);
    CHECK(line != NULL && CTLineGetGlyphCount(line) == 4);
    CFRange range;
    CFDictionaryRef back = CFAttributedStringGetAttributes(string, 0, &range);
    CHECK(CFDictionaryGetValue(back, kCTBackgroundColorAttributeName) == red && CFDictionaryGetValue(back, kCTUnderlineColorAttributeName) == red);
    CFRelease(line); CFRelease(string); CFRelease(attributes); CGColorRelease(red);
    if (failures == 0) printf("PASS: CoreText string attribute colors\n");
    return failures ? 1 : 0;
}
