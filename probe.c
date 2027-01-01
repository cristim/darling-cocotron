// Our own probe of CGColorSpaceCreateWithColorSyncProfile through exported public API only.
// No SDK header is included: every function is declared here from the public web documentation.
// It prints names of our own cases, numbers and equal / not equal.
typedef const void *Ref;
typedef long Index;
int printf(const char *, ...);
int fflush(void *);
int fork(void);
int waitpid(int, int *, int);
void _exit(int);
void *memcpy(void *, const void *, unsigned long);
void *malloc(unsigned long);

Ref CFRetain(Ref);
void CFRelease(Ref);
Index CFGetRetainCount(Ref);
unsigned char CFEqual(Ref, Ref);
Ref CFStringCreateWithCString(Ref, const char *, unsigned int);
Ref CFDataCreate(Ref, const unsigned char *, Index);
const unsigned char *CFDataGetBytePtr(Ref);
Index CFDataGetLength(Ref);
Ref CFDictionaryCreate(Ref, const void **, const void **, Index, const void *, const void *);
extern const char kCFTypeDictionaryKeyCallBacks[], kCFTypeDictionaryValueCallBacks[];
extern const Ref kCFBooleanTrue, kCFBooleanFalse;

Ref ColorSyncProfileCreateWithName(Ref);
Ref ColorSyncProfileCreate(Ref, Ref *);
Ref ColorSyncProfileCopyData(Ref, Ref *);
extern const Ref kColorSyncSRGBProfile, kColorSyncAdobeRGB1998Profile, kColorSyncGenericRGBProfile,
    kColorSyncGenericGrayProfile, kColorSyncGenericGrayGamma22Profile, kColorSyncGenericCMYKProfile,
    kColorSyncGenericLabProfile, kColorSyncGenericXYZProfile, kColorSyncDisplayP3Profile,
    kColorSyncITUR2020Profile;

Ref CGColorSpaceCreateWithColorSyncProfile(Ref, Ref);
Ref CGColorSpaceCreateWithPlatformColorSpace(const void *);
Ref CGColorSpaceCreateWithICCData(Ref);
Ref CGColorSpaceCreateWithName(Ref);
Ref CGColorSpaceCopyName(Ref);
Ref CGColorSpaceCopyICCData(Ref);
int CGColorSpaceGetModel(Ref);
unsigned long CGColorSpaceGetNumberOfComponents(Ref);
extern const Ref kCGColorSpaceExtendedRange, kCGColorSpaceSRGB, kCGColorSpaceExtendedSRGB, kCGColorSpaceGenericRGB,
    kCGColorSpaceGenericGray, kCGColorSpaceGenericGrayGamma2_2, kCGColorSpaceExtendedGray, kCGColorSpaceGenericCMYK,
    kCGColorSpaceGenericLab, kCGColorSpaceGenericXYZ, kCGColorSpaceAdobeRGB1998, kCGColorSpaceDisplayP3,
    kCGColorSpaceExtendedDisplayP3, kCGColorSpaceITUR_2020, kCGColorSpaceExtendedITUR_2020;

#define N(x) {#x, &x}
static const struct { const char *text; const Ref *name; } spaces[] = {
    N(kCGColorSpaceSRGB), N(kCGColorSpaceExtendedSRGB), N(kCGColorSpaceGenericRGB), N(kCGColorSpaceGenericGray),
    N(kCGColorSpaceGenericGrayGamma2_2), N(kCGColorSpaceExtendedGray), N(kCGColorSpaceGenericCMYK),
    N(kCGColorSpaceGenericLab), N(kCGColorSpaceGenericXYZ), N(kCGColorSpaceAdobeRGB1998),
    N(kCGColorSpaceDisplayP3), N(kCGColorSpaceExtendedDisplayP3), N(kCGColorSpaceITUR_2020),
    N(kCGColorSpaceExtendedITUR_2020),
};
#define COUNT (sizeof spaces / sizeof spaces[0])

static const char *nameOf(Ref space) {
    Ref name = CGColorSpaceCopyName(space);
    if (!name) return "NULL";
    for (unsigned i = 0; i < COUNT; i++)
        if (CFEqual(name, *spaces[i].name)) return spaces[i].text;
    return "other";
}

static void describe(const char *label, Ref profile, Ref options) {
    Ref space = CGColorSpaceCreateWithColorSyncProfile(profile, options);
    if (!space) { printf("%s: NULL\n", label); return; }
    printf("%s: space model=%d components=%lu name=%s", label, CGColorSpaceGetModel(space),
           CGColorSpaceGetNumberOfComponents(space), nameOf(space));
    Ref icc = CGColorSpaceCopyICCData(space);
    Ref data = ColorSyncProfileCopyData(profile, 0);
    printf(" icc=%ld profile=%ld %s", icc ? CFDataGetLength(icc) : -1, data ? CFDataGetLength(data) : -1,
           icc && data ? (CFEqual(icc, data) ? "equal" : "not-equal") : "-");
    printf(" equalTo=");
    for (unsigned i = 0; i < COUNT; i++) {
        Ref named = CGColorSpaceCreateWithName(*spaces[i].name);
        if (named && CFEqual(space, named)) printf("%s,", spaces[i].text);
    }
    Ref again = CGColorSpaceCreateWithColorSyncProfile(profile, options);
    printf(" twice=%s/%s", again == space ? "same-object" : "other-object", again && CFEqual(space, again) ? "equal" : "not-equal");
    Ref viaData = data ? CGColorSpaceCreateWithICCData(data) : 0;
    printf(" iccData=%s", !viaData ? "NULL" : CFEqual(space, viaData) ? "equal" : "not-equal");
    Ref platform = CGColorSpaceCreateWithPlatformColorSpace(profile);
    printf(" platform=%s\n", !platform ? "NULL" : CFEqual(space, platform) ? "equal" : "not-equal");
}

static void child(const char *label, Ref profile, Ref options) {
    fflush(0);
    int pid = fork(), status = 0;
    if (pid == 0) { describe(label, profile, options); fflush(0); _exit(0); }
    waitpid(pid, &status, 0);
    if (status) printf("%s: ended with signal %d exit %d\n", label, status & 0x7f, status >> 8);
}

static Ref options(Ref key, Ref value) {
    const void *k[1] = {key}, *v[1] = {value};
    return CFDictionaryCreate(0, k, v, key ? 1 : 0, kCFTypeDictionaryKeyCallBacks, kCFTypeDictionaryValueCallBacks);
}

int main(void) {
    struct { const char *label; Ref profile; } p[] = {
        {"sRGB", ColorSyncProfileCreateWithName(kColorSyncSRGBProfile)},
        {"AdobeRGB", ColorSyncProfileCreateWithName(kColorSyncAdobeRGB1998Profile)},
        {"DisplayP3", ColorSyncProfileCreateWithName(kColorSyncDisplayP3Profile)},
        {"ITUR2020", ColorSyncProfileCreateWithName(kColorSyncITUR2020Profile)},
        {"GenericRGB", ColorSyncProfileCreateWithName(kColorSyncGenericRGBProfile)},
        {"GenericGray", ColorSyncProfileCreateWithName(kColorSyncGenericGrayProfile)},
        {"GrayGamma22", ColorSyncProfileCreateWithName(kColorSyncGenericGrayGamma22Profile)},
        {"CMYK", ColorSyncProfileCreateWithName(kColorSyncGenericCMYKProfile)},
        {"Lab", ColorSyncProfileCreateWithName(kColorSyncGenericLabProfile)},
        {"XYZ", ColorSyncProfileCreateWithName(kColorSyncGenericXYZProfile)},
    };
    unsigned n = sizeof p / sizeof p[0];
    for (unsigned i = 0; i < n; i++) {
        if (!p[i].profile) { printf("%s: no profile\n", p[i].label); continue; }
        Index before = CFGetRetainCount(p[i].profile);
        Ref space = CGColorSpaceCreateWithColorSyncProfile(p[i].profile, 0);
        Index during = CFGetRetainCount(p[i].profile);
        printf("%s retain: profile %ld -> %ld, space %ld\n", p[i].label, before, during, space ? CFGetRetainCount(space) : -1);
        child(p[i].label, p[i].profile, 0);
    }

    // sRGB data with one byte of the header date changed: the same colours, other bytes.
    Ref data = ColorSyncProfileCopyData(p[0].profile, 0);
    Index length = CFDataGetLength(data);
    unsigned char *bytes = malloc(length);
    memcpy(bytes, CFDataGetBytePtr(data), length);
    bytes[35] ^= 1;
    Ref changed = ColorSyncProfileCreate(CFDataCreate(0, bytes, length), 0);
    if (changed) child("sRGB-changed-date", changed, 0); else printf("sRGB-changed-date: no profile\n");

    Ref yes = options(kCGColorSpaceExtendedRange, kCFBooleanTrue);
    Ref no = options(kCGColorSpaceExtendedRange, kCFBooleanFalse);
    Ref empty = options(0, 0);
    Ref unknown = options(CFStringCreateWithCString(0, "ourUnknownKey", 0x600), kCFBooleanTrue);
    Ref number = options(kCGColorSpaceExtendedRange, CFStringCreateWithCString(0, "text", 0x600));
    static const unsigned pick[] = {0, 2, 4, 5, 6, 7};
    for (unsigned j = 0; j < sizeof pick / sizeof pick[0]; j++) {
        unsigned i = pick[j];
        if (!p[i].profile) continue;
        printf("-- options for %s\n", p[i].label);
        child("  extended=true", p[i].profile, yes);
        child("  extended=false", p[i].profile, no);
        child("  empty", p[i].profile, empty);
        child("  unknown-key", p[i].profile, unknown);
        child("  extended=string", p[i].profile, number);
    }

    printf("-- bad arguments\n");
    child("NULL", 0, 0);
    child("NULL-with-options", 0, yes);
    child("string", CFStringCreateWithCString(0, "text", 0x600), 0);
    child("data-of-a-profile", data, 0);
    child("dictionary", empty, 0);
    child("boolean", kCFBooleanTrue, 0);
    child("options-is-a-string", p[0].profile, CFStringCreateWithCString(0, "text", 0x600));
    printf("done\n");
    return 0;
}
