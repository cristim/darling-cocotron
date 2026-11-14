#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

// CGColorSpaceCreateWithICCData, CGColorSpaceCreateICCBased, CGColorSpaceCopyICCData, CGColorSpaceCreateIndexed,
// CGColorSpaceCopyPropertyList and CGColorSpaceCreateWithPropertyList. The call contracts the documentation states
// are EXPECT_DOC (NULL alternate or a component count other than 1, 3, 4 gives NULL, an indexed table of
// m * (lastIndex + 1) bytes, lastIndex at most 255, CopyICCData is NULL for a space without ICC data). The rest is a
// GUESS (EXPECT_GUESS, "not in the public documentation"): what a profile must look like to be accepted, the
// fallback to the alternate space, the property list shapes. The profiles are synthetic: only the ICC header fields the
// code reads are set (public ICC specification: data color space at offset 16, 'acsp' at offset 36). Names are looked up
// with dlsym: the stock link line of the harness does not export them.
typedef CGColorSpaceRef (*WithDataFn)(CFTypeRef);
typedef CGColorSpaceRef (*ICCBasedFn)(size_t, const CGFloat *, CGDataProviderRef, CGColorSpaceRef);
typedef CFDataRef (*CopyDataFn)(CGColorSpaceRef);
typedef CGColorSpaceRef (*IndexedFn)(CGColorSpaceRef, size_t, const unsigned char *);
typedef CFTypeRef (*CopyPlistFn)(CGColorSpaceRef);
typedef CGColorSpaceRef (*WithPlistFn)(CFTypeRef);

static int failures;
#define EXPECT_DOC(condition, message) \
    do { if (!(condition)) { printf("FAIL (documented contract): %s\n", message); failures++; } } while (0)
#define EXPECT_GUESS(condition, message) \
    do { if (!(condition)) { printf("FAIL (GUESS, not in the public documentation): %s\n", message); failures++; } } while (0)

static CFDataRef profile(const char *colorSpace, const char *signature, size_t length) {
    UInt8 *bytes = calloc(1, length);
    if (length >= 40) {
        memcpy(bytes + 16, colorSpace, 4);
        memcpy(bytes + 36, signature, 4);
        bytes[3] = (UInt8) length;
    }
    CFDataRef data = CFDataCreate(NULL, bytes, (CFIndex) length);
    free(bytes);
    return data;
}

static const unsigned char *table_bytes(void) { static const unsigned char t[3] = { 1, 2, 3 }; return t; }

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    WithDataFn withData = (WithDataFn) dlsym(RTLD_DEFAULT, "CGColorSpaceCreateWithICCData");
    ICCBasedFn iccBased = (ICCBasedFn) dlsym(RTLD_DEFAULT, "CGColorSpaceCreateICCBased");
    CopyDataFn copyData = (CopyDataFn) dlsym(RTLD_DEFAULT, "CGColorSpaceCopyICCData");
    IndexedFn indexed = (IndexedFn) dlsym(RTLD_DEFAULT, "CGColorSpaceCreateIndexed");
    CopyPlistFn copyPlist = (CopyPlistFn) dlsym(RTLD_DEFAULT, "CGColorSpaceCopyPropertyList");
    WithPlistFn withPlist = (WithPlistFn) dlsym(RTLD_DEFAULT, "CGColorSpaceCreateWithPropertyList");
    if (!withData || !iccBased || !copyData || !indexed || !copyPlist || !withPlist) { printf("FAIL: the six color space functions are exported\n"); return 1; }
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    CFDataRef rgbICC = profile("RGB ", "acsp", 300), grayICC = profile("GRAY", "acsp", 200), cmykICC = profile("CMYK", "acsp", 400);
    CFDataRef labICC = profile("Lab ", "acsp", 200), badSignature = profile("RGB ", "xxxx", 300), tooShort = profile("RGB ", "acsp", 100);
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB), rgb = CGColorSpaceCreateDeviceRGB(), gray = CGColorSpaceCreateDeviceGray();

    // CreateWithICCData
    CGColorSpaceRef s = withData(rgbICC);
    EXPECT_GUESS(s != NULL && CGColorSpaceGetModel(s) == kCGColorSpaceModelRGB && CGColorSpaceGetNumberOfComponents(s) == 3, "an RGB profile gives an RGB space with 3 components");
    CFDataRef back = s ? copyData(s) : NULL;
    EXPECT_DOC(back != NULL && CFEqual(back, rgbICC), "CopyICCData returns the profile data");
    if (back) CFRelease(back);
    if (s) CGColorSpaceRelease(s);
    s = withData(grayICC);
    EXPECT_GUESS(s != NULL && CGColorSpaceGetModel(s) == kCGColorSpaceModelMonochrome && CGColorSpaceGetNumberOfComponents(s) == 1, "a GRAY profile gives a monochrome space");
    if (s) CGColorSpaceRelease(s);
    s = withData(cmykICC);
    EXPECT_GUESS(s != NULL && CGColorSpaceGetModel(s) == kCGColorSpaceModelCMYK && CGColorSpaceGetNumberOfComponents(s) == 4, "a CMYK profile gives a CMYK space with 4 components");
    if (s) CGColorSpaceRelease(s);
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(rgbICC);
    s = withData(provider);
    EXPECT_GUESS(s != NULL && CGColorSpaceGetModel(s) == kCGColorSpaceModelRGB, "the argument may be a data provider as well as data");
    if (s) CGColorSpaceRelease(s);
    EXPECT_DOC(withData(NULL) == NULL, "NULL data gives NULL");
    EXPECT_GUESS(withData(CFSTR("not a profile")) == NULL, "an object that is neither data nor a provider gives NULL");
    EXPECT_GUESS(withData(badSignature) == NULL, "data without the acsp signature gives NULL");
    EXPECT_GUESS(withData(tooShort) == NULL, "data shorter than an ICC header gives NULL");
    EXPECT_GUESS(withData(labICC) == NULL, "a Lab profile gives NULL (no Lab space can be described)");

    // CreateICCBased
    CGFloat range[6] = { 0, 1, 0, 1, 0, 1 };
    CGDataProviderRef rgbProvider = CGDataProviderCreateWithCFData(rgbICC);
    s = iccBased(3, range, rgbProvider, rgb);
    CFDataRef iccBack = s ? copyData(s) : NULL;
    EXPECT_GUESS(s != NULL && s != rgb && iccBack != NULL, "a valid profile with matching component count gives an ICC space, not the alternate");
    if (iccBack) CFRelease(iccBack);
    if (s) CGColorSpaceRelease(s);
    CGDataProviderRef grayProvider = CGDataProviderCreateWithCFData(grayICC);
    s = iccBased(3, range, grayProvider, rgb);
    EXPECT_GUESS(s == rgb, "a profile whose component count differs from nComponents falls back to the alternate");
    if (s) CGColorSpaceRelease(s);
    CGDataProviderRef shortProvider = CGDataProviderCreateWithCFData(tooShort);
    s = iccBased(3, range, shortProvider, rgb);
    EXPECT_GUESS(s == rgb, "a truncated profile falls back to the alternate");
    if (s) CGColorSpaceRelease(s);
    EXPECT_DOC(iccBased(3, range, rgbProvider, NULL) == NULL, "a NULL alternate gives NULL");
    EXPECT_DOC(iccBased(2, range, rgbProvider, rgb) == NULL, "a component count other than 1, 3 or 4 gives NULL");
    EXPECT_GUESS(iccBased(3, range, shortProvider, gray) == NULL, "an alternate with the wrong component count gives NULL when the profile is unusable");
    EXPECT_GUESS(iccBased(3, range, rgbProvider, gray) != NULL, "a usable profile is accepted whatever the alternate's component count");
    EXPECT_GUESS(iccBased(3, range, NULL, rgb) == rgb, "a NULL profile falls back to the alternate");
    EXPECT_DOC(srgb != NULL && copyData(srgb) == NULL, "a space without ICC data answers NULL for CopyICCData");
    EXPECT_DOC(copyData(NULL) == NULL, "(guard) NULL space answers NULL for CopyICCData");

    // Indexed
    const unsigned char table[9] = { 255,0,0, 0,255,0, 0,0,255 };
    s = indexed(srgb, 2, table);
    EXPECT_DOC(s != NULL && CGColorSpaceGetModel(s) == kCGColorSpaceModelIndexed && CGColorSpaceGetNumberOfComponents(s) == 1, "an indexed space has the indexed model and one component");
    CFTypeRef plist = s ? copyPlist(s) : NULL;
    EXPECT_GUESS(plist != NULL && CFGetTypeID(plist) == CFDictionaryGetTypeID(), "an indexed space's property list is a dictionary");
    if (plist && CFGetTypeID(plist) == CFDictionaryGetTypeID()) {
        CFDataRef t = CFDictionaryGetValue(plist, CFSTR("kCGIndexedColorTableKey"));
        CFNumberRef n = CFDictionaryGetValue(plist, CFSTR("kCGLastIndexKey"));
        SInt32 last = -1;
        EXPECT_GUESS(t != NULL && CFDataGetLength(t) == 9 && memcmp(CFDataGetBytePtr(t), table, 9) == 0, "the dictionary holds the color table under kCGIndexedColorTableKey");
        EXPECT_GUESS(n != NULL && CFNumberGetValue(n, kCFNumberSInt32Type, &last) && last == 2, "the dictionary holds the last index under kCGLastIndexKey");
        EXPECT_GUESS(CFDictionaryGetValue(plist, CFSTR("kCGIndexedBaseColorSpaceKey")) == NULL ? 0 : 1, "the dictionary holds the base color space under kCGIndexedBaseColorSpaceKey");
        CGColorSpaceRef again = withPlist(plist);
        EXPECT_GUESS(again != NULL && CGColorSpaceGetModel(again) == kCGColorSpaceModelIndexed, "the indexed property list rebuilds an indexed space");
        if (again) CGColorSpaceRelease(again);
    }
    if (plist) CFRelease(plist);
    if (s) CGColorSpaceRelease(s);
    s = indexed(rgb, 2, table);
    EXPECT_GUESS(s != NULL && copyPlist(s) == NULL, "an indexed space over an unnamed device space has no property list");
    if (s) CGColorSpaceRelease(s);
    EXPECT_DOC(indexed(NULL, 2, table) == NULL, "indexed with a NULL base gives NULL");
    EXPECT_DOC(indexed(rgb, 2, NULL) == NULL, "indexed with a NULL table gives NULL");
    EXPECT_DOC(indexed(rgb, 256, table) == NULL, "indexed with lastIndex 256 gives NULL");
    CGColorSpaceRef pattern = CGColorSpaceCreatePattern(NULL);
    EXPECT_GUESS(pattern != NULL && indexed(pattern, 0, table) == NULL, "indexed over a pattern space gives NULL");
    CGColorSpaceRef inner = indexed(rgb, 2, table);
    EXPECT_GUESS(inner != NULL && indexed(inner, 0, table) == NULL, "indexed over an indexed space gives NULL");
    s = indexed(gray, 1, table);
    EXPECT_GUESS(s != NULL && CGColorSpaceGetModel(s) == kCGColorSpaceModelIndexed, "an indexed space over a gray base is made");

    // Property lists
    CFTypeRef namePlist = copyPlist(srgb);
    EXPECT_GUESS(namePlist != NULL && CFGetTypeID(namePlist) == CFStringGetTypeID() && CFEqual(namePlist, kCGColorSpaceSRGB), "a named space's property list is its name");
    if (namePlist) CFRelease(namePlist);
    CGColorSpaceRef fromName = withPlist(kCGColorSpaceSRGB);
    CFStringRef fromNameName = fromName ? CGColorSpaceCopyName(fromName) : NULL;
    EXPECT_GUESS(fromNameName != NULL && CFEqual(fromNameName, kCGColorSpaceSRGB), "a CFString property list rebuilds the named space");
    if (fromNameName) CFRelease(fromNameName);
    if (fromName) CGColorSpaceRelease(fromName);
    CGColorSpaceRef icc = withData(cmykICC);
    CFTypeRef iccPlist = icc ? copyPlist(icc) : NULL;
    EXPECT_GUESS(iccPlist != NULL && CFGetTypeID(iccPlist) == CFDataGetTypeID() && CFEqual(iccPlist, cmykICC), "an ICC space's property list is its profile data");
    CGColorSpaceRef iccAgain = iccPlist ? withPlist(iccPlist) : NULL;
    EXPECT_GUESS(iccAgain != NULL && CGColorSpaceGetModel(iccAgain) == kCGColorSpaceModelCMYK, "a CFData property list rebuilds the ICC space");
    if (iccAgain) CGColorSpaceRelease(iccAgain);
    if (iccPlist) CFRelease(iccPlist);
    if (icc) CGColorSpaceRelease(icc);
    EXPECT_GUESS(copyPlist(rgb) == NULL, "a device RGB space has no property list");
    EXPECT_GUESS(withPlist(@42) == NULL, "a number property list gives NULL");
    EXPECT_GUESS(withPlist(NULL) == NULL, "a NULL property list gives NULL");
    NSDictionary *wrongKeys = @{ @"x": @1 };
    EXPECT_GUESS(withPlist(wrongKeys) == NULL, "a dictionary without the indexed keys gives NULL");
    NSDictionary *shortTable = @{ @"kCGIndexedBaseColorSpaceKey": (id) kCGColorSpaceSRGB, @"kCGLastIndexKey": @2,
                                  @"kCGIndexedColorTableKey": [NSData dataWithBytes:table length:8] };
    EXPECT_GUESS(withPlist(shortTable) == NULL, "an indexed dictionary whose table is too short gives NULL");

    // lastIndex 255: the last index must survive the property list (it does not fit a signed byte).
    {
        unsigned char big[256 * 3];
        for (int k = 0; k < 256 * 3; k++) big[k] = (unsigned char) (k * 5);
        CGColorSpaceRef full = indexed(srgb, 255, big);
        CFTypeRef bigPlist = full ? copyPlist(full) : NULL;
        CGColorSpaceRef again = bigPlist ? withPlist(bigPlist) : NULL;
        EXPECT_GUESS(again != NULL && CGColorSpaceGetModel(again) == kCGColorSpaceModelIndexed, "an indexed space with lastIndex 255 survives a property list round trip");
        CFTypeRef plist2 = again ? copyPlist(again) : NULL;
        CFNumberRef n = plist2 && CFGetTypeID(plist2) == CFDictionaryGetTypeID() ? CFDictionaryGetValue(plist2, CFSTR("kCGLastIndexKey")) : NULL;
        SInt32 last = -1;
        EXPECT_GUESS(n != NULL && CFNumberGetValue(n, kCFNumberSInt32Type, &last) && last == 255, "the property list of the rebuilt space still holds last index 255");
        CFDataRef t = plist2 && CFGetTypeID(plist2) == CFDictionaryGetTypeID() ? CFDictionaryGetValue(plist2, CFSTR("kCGIndexedColorTableKey")) : NULL;
        EXPECT_GUESS(t != NULL && CFDataGetLength(t) == 256 * 3 && memcmp(CFDataGetBytePtr(t), big, 256 * 3) == 0, "the rebuilt space keeps all 256 entries");
    }

    // A deeply nested dictionary (it may come from another process) must give NULL, not overflow the stack. Built and
    // read in a child; the nest is not released (releasing it would recurse as deep).
    {
        fflush(stdout);
        pid_t child = fork();
        if (child == 0) {
            setrlimit(RLIMIT_CORE, &(struct rlimit){ 0, 0 });
            alarm(60);
            CFDataRef table = CFDataCreate(NULL, table_bytes(), 3);
            CFNumberRef zero = CFNumberCreate(NULL, kCFNumberSInt32Type, &(SInt32){ 0 });
            CFTypeRef nested = CFRetain(kCGColorSpaceSRGB);
            const void *keys[] = { CFSTR("kCGIndexedBaseColorSpaceKey"), CFSTR("kCGLastIndexKey"), CFSTR("kCGIndexedColorTableKey") };
            for (int level = 0; level < 200000; level++) {
                const void *values[] = { nested, zero, table };
                nested = CFDictionaryCreate(NULL, keys, values, 3, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
            }
            _exit(withPlist(nested) == NULL ? 0 : 1);
        }
        int status = 0;
        waitpid(child, &status, 0);
        EXPECT_GUESS(WIFEXITED(status) && WEXITSTATUS(status) == 0, "a property list nested 200000 levels deep gives NULL without overflowing the stack");
    }

    [pool release];
    if (failures) { printf("%d failure(s)\n", failures); return 1; }
    printf("PASS\n");
    return 0;
}
