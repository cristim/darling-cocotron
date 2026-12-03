#import <CoreText/CTFontManager.h>
#import <CoreText/CTFontDescriptor.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSURL.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <limits.h>
#include <sys/stat.h>

const CFStringRef kCTFontManagerRegisteredFontsChangedNotification = CFSTR("CTFontManagerFontChangedNotification");

// GUESS: the error domain and the user-info key values are not public; the names are.
const CFStringRef kCTFontManagerErrorDomain = CFSTR("com.apple.CoreText.CTFontManagerErrorDomain");
const CFStringRef kCTFontManagerErrorFontURLsKey = CFSTR("CTFontManagerErrorFontURLsKey");

bool CTFontManagerRegisterGraphicsFont(CGFontRef font, CFErrorRef* error)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return nil;
}

bool CTFontManagerUnregisterGraphicsFont(CGFontRef font, CFErrorRef *error)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return nil;
}

CFArrayRef CTFontManagerCopyAvailableFontFamilyNames(void)
{
    NSArray *families = [NSArray arrayWithObjects:
        @"Helvetica",
        @"Times",
        @"Courier",
        @"Arial",
        @"Menlo",
        @"Monaco",
        @"Geneva",
        @"Symbol",
        @"Apple Color Emoji",
        nil];
    return (CFArrayRef)[families copy];
}

CFArrayRef CTFontManagerCreateFontDescriptorsFromData(CFDataRef data)
{
    if (!data) return (CFArrayRef)[[NSArray array] retain];
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
    if (!provider) return (CFArrayRef)[[NSArray array] retain];
    CGFontRef cgFont = CGFontCreateWithDataProvider(provider);
    CGDataProviderRelease(provider);
    if (!cgFont) {
        // Font data format could not be parsed by FreeType/Onyx2D
        return (CFArrayRef)[[NSArray array] retain];
    }
    CFStringRef name = CGFontCopyPostScriptName(cgFont);
    CTFontDescriptorRef desc = CTFontDescriptorCreateWithNameAndSize(name, 0);
    if (name) CFRelease(name);
    CGFontRelease(cgFont);
    if (!desc) return (CFArrayRef)[[NSArray array] retain];
    NSArray *result = [NSArray arrayWithObject:(id)desc];
    CFRelease(desc);
    return (CFArrayRef)[result retain];
}

// Synchronously loads font data from fontURL (local file or network URL).
// Network URLs may block if invoked from the main thread.
CFArrayRef CTFontManagerCreateFontDescriptorsFromURL(CFURLRef fontURL)
{
    if (!fontURL) return (CFArrayRef)[[NSArray array] retain];
    NSData *data = [NSData dataWithContentsOfURL:(NSURL *)fontURL];
    if (!data) return (CFArrayRef)[[NSArray array] retain];
    return CTFontManagerCreateFontDescriptorsFromData((CFDataRef)data);
}

bool CTFontManagerIsSupportedFont(CFURLRef fontURL);

// QUIRK: a supported font file (CTFontManagerIsSupportedFont) answers true although nothing is registered (no font of
// it becomes available by name); any other URL answers false with *error set to a FileNotFound error carrying the URL,
// as a failed registration must set it. Not documented beyond the public header; the earlier stub answered false and
// left *error untouched. Evidence: inference (weakest tier), an application launched under Darling called this with
// process scope and a non-NULL error pointer, then released the untouched *error and trapped (the call was seen by a
// log line in this function; the release is inferred from the trap site CFRelease called by the application). That
// macOS answers true for such a file is not observed here. Test: tests/coretext-font-manager-register-url.m
bool CTFontManagerRegisterFontsForURL(CFURLRef fontURL, CTFontManagerScope scope, CFErrorRef * error)
{
    if (CTFontManagerIsSupportedFont(fontURL)) return true;
    if (error != NULL) {
        const void *urlValues[] = {fontURL};
        CFArrayRef urls = CFArrayCreate(NULL, urlValues, fontURL != NULL ? 1 : 0, &kCFTypeArrayCallBacks);
        const void *keys[] = {kCTFontManagerErrorFontURLsKey};
        const void *values[] = {urls};
        CFDictionaryRef info = CFDictionaryCreate(NULL, keys, values, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        *error = CFErrorCreate(NULL, kCTFontManagerErrorDomain, kCTFontManagerErrorFileNotFound, info);
        CFRelease(info);
        CFRelease(urls);
    }
    return false;
}

// CTFontManagerRegisterFontsForURL registers nothing here, so no font URL is ever registered and
// unregistering one fails with the documented "not registered" error carrying the URL.
bool CTFontManagerUnregisterFontsForURL(CFURLRef fontURL, CTFontManagerScope scope, CFErrorRef * error)
{
    if (error != NULL) {
        const void *urlValues[] = {fontURL};
        CFArrayRef urls = CFArrayCreate(NULL, urlValues, fontURL != NULL ? 1 : 0, &kCFTypeArrayCallBacks);
        const void *keys[] = {kCTFontManagerErrorFontURLsKey};
        const void *values[] = {urls};
        CFDictionaryRef info = CFDictionaryCreate(NULL, keys, values, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        *error = CFErrorCreate(NULL, kCTFontManagerErrorDomain, kCTFontManagerErrorNotRegistered, info);
        CFRelease(info);
        CFRelease(urls);
    }
    return false;
}

// GUESS (rung 6): no public header or documentation gives the signature of CTFontManagerEnableSystemVisibleFonts, and the name
// is all that is known (Notes imports it and calls it while launching). Cocotron CoreText has no set of installed fonts that
// are hidden from a process, so every font is already visible and the request has nothing to do. It returns 0 (false, or NULL
// if the real result is a pointer or error object): a caller that releases or dereferences a result stops at NULL, not at 1,
// and Notes launches past this call with either value (tried both), so nothing needs "true".
bool CTFontManagerEnableSystemVisibleFonts(void)
{
    return false;
}

// Four documented functions (Apple's CoreText documentation gives the prototypes and the meaning: macOS 10.6, and
// 10.15 for CTFontManagerUnregisterFontURLs) that Font Book imports. Observed on a real Mac (rung 4, macOS 26.1, our
// own probe symbols_d_probe1; the line of its output is quoted below) where noted.

// Observed (probe1:73-87): a font file extension decides, not the content (a text file named .ttf is supported at line 79,
// the same bytes named .txt are not at line 77); an empty .ttf (line 81, size 0 or unreadable, the data does not separate
// the two), a missing file (83), a directory without a font extension (85) and a non-file URL whose path does not exist (87)
// are not supported. The extension observed is ttf.
// GUESS (NEEDS-REAL-MAC), each unobserved: that a directory or other non-regular file named x.ttf is unsupported (the
// observed directory has no extension, so the extension alone explains line 85); that the extension is compared case
// insensitively; that a non-file URL is unsupported even when its path exists (the observed one does not); that ttf, otf,
// ttc, otc and dfont are the supported extensions; symlinks (followed), unreadable files and a dotfile named ".ttf" (its
// extension is "ttf" here).
bool CTFontManagerIsSupportedFont(CFURLRef fontURL)
{
    if (fontURL == NULL) return false;
    CFStringRef scheme = CFURLCopyScheme(fontURL);
    bool isFile = scheme != NULL && CFStringCompare(scheme, CFSTR("file"), kCFCompareCaseInsensitive) == kCFCompareEqualTo;
    if (scheme != NULL) CFRelease(scheme);
    char path[PATH_MAX];
    if (!isFile || !CFURLGetFileSystemRepresentation(fontURL, true, (UInt8 *)path, sizeof path)) return false;
    struct stat info;
    if (stat(path, &info) != 0 || !S_ISREG(info.st_mode) || info.st_size == 0) return false;
    const char *dot = strrchr(path, '.');
    if (dot == NULL || strchr(dot, '/') != NULL) return false;
    static const char *const extensions[] = {"ttf", "otf", "ttc", "otc", "dfont"};
    for (size_t i = 0; i < sizeof extensions / sizeof extensions[0]; i++) {
        if (strcasecmp(dot + 1, extensions[i]) == 0) return true;
    }
    return false;
}

// Observed (probe1:88-90): unregistering a URL that is not registered calls the handler once, before the function
// returns, with one error and done true. The error has the domain below, code 201 and the three user-info keys below
// with the strings below; the value under CTFontManagerErrorFontURLs is an array of count 1 (its element was not printed:
// that it is the URL given is inferred). Nothing is ever registered in Cocotron (CTFontManagerRegisterFontsForURL is a
// stub here), so this is the only answer there is; darling-cocotron #517 registers fonts per process and has to make this
// function aware of them when it lands, and #557's kCTFontManagerErrorDomain and kCTFontManagerErrorNotRegistered replace
// the literals below once it has landed. GUESS (NEEDS-REAL-MAC, the probe passed one URL, existing file, process scope):
// that every URL (a missing file, a non-file URL) gets the not-registered error, several URLs give one error holding all of
// them, an empty or NULL array calls the handler with no error, and the other scopes behave the same.
void CTFontManagerUnregisterFontURLs(CFArrayRef fontURLs, CTFontManagerScope scope, bool (^registrationHandler)(CFArrayRef errors, bool done))
{
    if (registrationHandler == NULL) return;
    CFArrayRef errors;
    if (fontURLs == NULL || CFArrayGetCount(fontURLs) == 0) {
        errors = CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
    } else {
        const void *keys[] = {CFSTR("NSLocalizedDescription"), CFSTR("CTFontManagerErrorFontURLs"), CFSTR("NSLocalizedFailureReason")};
        CFArrayRef urls = CFArrayCreateCopy(NULL, fontURLs);
        const void *values[] = {CFSTR("The file is not registered in the specified scope."), urls, CFSTR("Font unregistration was unsuccessful.")};
        CFDictionaryRef info = CFDictionaryCreate(NULL, keys, values, 3, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        CFRelease(urls);
        CFErrorRef error = CFErrorCreate(NULL, CFSTR("com.apple.CoreText.CTFontManagerErrorDomain"), 201, info);
        errors = CFArrayCreate(NULL, (const void **)&error, 1, &kCFTypeArrayCallBacks);
        CFRelease(error);
        CFRelease(info);
    }
    registrationHandler(errors, true);
    CFRelease(errors);
}

// Not probed or not reproducible without a font registry, so each prints its name and aborts instead of answering with
// an invented value. CTFontManagerGetScopeForURL answered Persistent (2) for an installed system font and Process (1) for
// a font registered in the process (probe1:74, 93): the first needs the list of installed font files, the second a
// registry that CTFontManagerRegisterFontsForURL does not have here (#517 adds one). CTFontManagerEnableFontDescriptors
// was not probed.
static void notImplemented(const char *name)
{
    fprintf(stderr, "CoreText: %s is not implemented\n", name);
    abort();
}

CTFontManagerScope CTFontManagerGetScopeForURL(CFURLRef fontURL)
{
    notImplemented(__func__);
    return kCTFontManagerScopeNone;
}

void CTFontManagerEnableFontDescriptors(CFArrayRef descriptors, bool enable)
{
    notImplemented(__func__);
}
