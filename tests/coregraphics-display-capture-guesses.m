#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

// Display and capture queries, the PostScript converter and two style functions. Documented: CGDisplayIsOnline
// (a connected display), CGDirectDisplayCopyCurrentMetalDevice (nullable), CGPSConverterCreate (NULL when a converter
// cannot be created) and CGPSConverterConvert (false when the conversion did not complete): EXPECT_DOC. Not in the
// public documentation, a GUESS (EXPECT_GUESS): no screen capture access is granted and the first request says so on
// stderr, the converter is unavailable and says so on stderr, no callback is ever called, and two different style
// objects cannot be compared (abort naming the function). CGStyleRetain returning its argument and the NULL cases of
// CGStyleEqualToStyle were observed on a real Mac (EXPECT_OBSERVED). Names are looked up with dlsym: the stock link
// line of the harness does not export them.
typedef boolean_t (*IsOnlineFn)(CGDirectDisplayID);
typedef void *(*MetalFn)(CGDirectDisplayID);
typedef bool (*RequestFn)(void);
typedef void *(*PSCreateFn)(void *, const CGPSConverterCallbacks *, CFDictionaryRef);
typedef bool (*PSConvertFn)(void *, CGDataProviderRef, CGDataConsumerRef, CFDictionaryRef);
typedef bool (*PSQueryFn)(void *);
typedef void *(*StyleCreateFn)(void *, void *);
typedef void *(*StyleRetainFn)(void *);
typedef void (*StyleReleaseFn)(void *);
typedef bool (*StyleEqualFn)(void *, void *);

static int failures;
#define EXPECT_DOC(condition, message) \
    do { if (!(condition)) { printf("FAIL (documented contract): %s\n", message); failures++; } } while (0)
#define EXPECT_GUESS(condition, message) \
    do { if (!(condition)) { printf("FAIL (GUESS, not in the public documentation): %s\n", message); failures++; } } while (0)
#define EXPECT_OBSERVED(condition, message) \
    do { if (!(condition)) { printf("FAIL (observed on a real Mac): %s\n", message); failures++; } } while (0)

static unsigned callbackCalls;
static void beginDocument(void *info) { callbackCalls++; }
static void releaseInfo(void *info) { callbackCalls++; }

// Runs fn(a, b) in a child with stderr captured. Returns the exit status in *status and the message in out.
static void capture(void (*fn)(void *, void *), void *a, void *b, int *status, char *out, size_t size) {
    int fds[2];
    pipe(fds);
    fflush(stdout);
    pid_t child = fork();
    if (child == 0) {
        dup2(fds[1], STDERR_FILENO); close(fds[0]); close(fds[1]);
        setrlimit(RLIMIT_CORE, &(struct rlimit){ 0, 0 });
        fn(a, b);
        _exit(0);
    }
    close(fds[1]);
    size_t length = 0; ssize_t got;
    memset(out, 0, size);
    while ((got = read(fds[0], out + length, size - 1 - length)) > 0) length += (size_t) got;
    close(fds[0]);
    waitpid(child, status, 0);
}

static void childRequest(void *a, void *b) { _exit(((RequestFn) a)() ? 1 : 0); }
static void childPSCreate(void *a, void *b) { _exit(((PSCreateFn) a)(NULL, NULL, NULL) == NULL ? 0 : 1); }
static void childStyleEqual(void *a, void *b) { void **pair = a; ((StyleEqualFn) b)(pair[0], pair[1]); }

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    IsOnlineFn isOnline = (IsOnlineFn) dlsym(RTLD_DEFAULT, "CGDisplayIsOnline");
    MetalFn metal = (MetalFn) dlsym(RTLD_DEFAULT, "CGDirectDisplayCopyCurrentMetalDevice");
    RequestFn request = (RequestFn) dlsym(RTLD_DEFAULT, "CGRequestScreenCaptureAccess");
    PSCreateFn psCreate = (PSCreateFn) dlsym(RTLD_DEFAULT, "CGPSConverterCreate");
    PSConvertFn psConvert = (PSConvertFn) dlsym(RTLD_DEFAULT, "CGPSConverterConvert");
    PSQueryFn psAbort = (PSQueryFn) dlsym(RTLD_DEFAULT, "CGPSConverterAbort");
    PSQueryFn psIsConverting = (PSQueryFn) dlsym(RTLD_DEFAULT, "CGPSConverterIsConverting");
    StyleCreateFn styleCreate = (StyleCreateFn) dlsym(RTLD_DEFAULT, "CGStyleCreateShadow");
    StyleRetainFn styleRetain = (StyleRetainFn) dlsym(RTLD_DEFAULT, "CGStyleRetain");
    StyleReleaseFn styleRelease = (StyleReleaseFn) dlsym(RTLD_DEFAULT, "CGStyleRelease");
    StyleEqualFn styleEqual = (StyleEqualFn) dlsym(RTLD_DEFAULT, "CGStyleEqualToStyle");
    if (!isOnline || !metal || !request || !psCreate || !psConvert || !psAbort || !psIsConverting || !styleCreate || !styleRetain || !styleRelease || !styleEqual) {
        printf("FAIL: the display, PostScript and style names are exported\n");
        return 1;
    }
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    char message[512]; int status;

    // CGDisplayIsOnline
    CGDirectDisplayID main = CGMainDisplayID();
    EXPECT_DOC(isOnline(main), "the main display is online");
    EXPECT_DOC(!isOnline(kCGNullDirectDisplay), "kCGNullDirectDisplay is not online");
    EXPECT_DOC(!isOnline(0x7ADBEEF), "an unknown display id is not online");
    uint32_t count = 0;
    CGDirectDisplayID list[16];
    CGGetOnlineDisplayList(16, list, &count);
    int allOnline = count > 0;
    for (uint32_t i = 0; i < count && i < 16; i++)
        if (!isOnline(list[i])) allOnline = 0;
    EXPECT_DOC(allOnline, "every display CGGetOnlineDisplayList lists is online");

    EXPECT_DOC(metal(main) == NULL && metal(0x7ADBEEF) == NULL, "there is no Metal device (nullable result)");

    capture(childRequest, request, NULL, &status, message, sizeof message);
    EXPECT_GUESS(WIFEXITED(status) && WEXITSTATUS(status) == 0, "CGRequestScreenCaptureAccess returns false");
    EXPECT_GUESS(strstr(message, "CGRequestScreenCaptureAccess") != NULL && strstr(message, "not in the public documentation") != NULL, "the request says on stderr that capture is not available");

    // PostScript converter. The first call of the process prints the note, so it is made in a child first.
    capture(childPSCreate, psCreate, NULL, &status, message, sizeof message);
    EXPECT_GUESS(WIFEXITED(status) && WEXITSTATUS(status) == 0 && strstr(message, "CGPSConverterCreate") != NULL && strstr(message, "not in the public documentation") != NULL, "the first converter call says on stderr that PostScript conversion is not available");
    CGPSConverterCallbacks cb = { 0, beginDocument, NULL, NULL, NULL, NULL, NULL, releaseInfo };
    EXPECT_DOC(psCreate(NULL, &cb, NULL) == NULL, "CGPSConverterCreate gives NULL when no converter can be made");
    EXPECT_DOC(psCreate(NULL, NULL, NULL) == NULL, "CGPSConverterCreate with no callbacks gives NULL");
    CGPSConverterCallbacks empty = {0};
    EXPECT_DOC(psCreate(NULL, &empty, NULL) == NULL, "CGPSConverterCreate with an empty callbacks struct gives NULL");
    EXPECT_DOC(!psConvert(NULL, NULL, NULL, NULL), "CGPSConverterConvert reports that no conversion completed");
    EXPECT_GUESS(!psAbort(NULL), "CGPSConverterAbort returns false");
    EXPECT_GUESS(!psIsConverting(NULL), "CGPSConverterIsConverting returns false");
    EXPECT_GUESS(callbackCalls == 0, "no converter callback is ever called");

    // Styles
    void *a = styleCreate(NULL, NULL), *b = styleCreate(NULL, NULL);
    EXPECT_GUESS(a != NULL && b != NULL && a != b, "CGStyleCreateShadow returns distinct objects");
    EXPECT_OBSERVED(styleRetain(a) == a, "CGStyleRetain returns its argument");
    EXPECT_OBSERVED(styleRetain(NULL) == NULL, "CGStyleRetain(NULL) is NULL");
    EXPECT_OBSERVED(styleEqual(NULL, NULL), "two NULL styles are equal");
    EXPECT_OBSERVED(!styleEqual(a, NULL) && !styleEqual(NULL, a), "a style and NULL are not equal");
    EXPECT_GUESS(styleEqual(a, a), "a style equals itself");
    // A style is a CF-compatible object: WebKit adopts it and releases it with CFRelease.
    EXPECT_GUESS(CFGetRetainCount(a) == 2, "after CGStyleCreateShadow and one CGStyleRetain the retain count is 2");
    CFRetain(a);
    EXPECT_GUESS(CFGetRetainCount(a) == 3, "CFRetain works on a style");
    CFRelease(a);
    EXPECT_GUESS(CFGetRetainCount(a) == 2, "CFRelease works on a style");
    void *pair[2] = { a, b };
    capture(childStyleEqual, pair, styleEqual, &status, message, sizeof message);
    EXPECT_GUESS(WIFSIGNALED(status) && WTERMSIG(status) == SIGABRT && strstr(message, "CGStyleEqualToStyle") != NULL, "two different style objects abort naming CGStyleEqualToStyle");
    styleRelease(a);
    EXPECT_GUESS(CFGetRetainCount(a) == 1, "CGStyleRelease drops one reference");
    styleRelease(a); styleRelease(b);

    [pool release];
    if (failures) { printf("%d failure(s)\n", failures); return 1; }
    printf("PASS\n");
    return 0;
}
