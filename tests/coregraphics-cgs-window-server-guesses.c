#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>

// GUESS (not in the public documentation, not observed): the window server (CGS) functions QuickTime Player, TV and
// ColorSync Utility import, answered as if there were one implicit space and no window server to deliver hot keys or
// notifications. Every EXPECT below pins a GUESS, so a real Mac that answers differently makes the message say what
// to change. The only prototype with a permitted source is CGSRegisterConnectionNotifyProc (WebKit's
// WindowServerConnection.mm); the others are the GUESSed prototypes the implementation reads or ignores.
static int failures;
#define EXPECT(condition, message) \
    do { if (!(condition)) { printf("FAIL (GUESS): %s\n", message); failures++; } } while (0)

typedef int (*NotifyFn)(uint32_t, void *, uint32_t, void *);
typedef int (*Status4Fn)(uint32_t, uint64_t, uint64_t, uint64_t);
typedef uint64_t (*CreateFn)(uint32_t, void *, CFDictionaryRef);
typedef int (*DestroyFn)(uint32_t, uint64_t);
typedef CFArrayRef (*CopyFn)(uint32_t, uint32_t);

static void *symbol(const char *name) {
    void *function = dlsym(RTLD_DEFAULT, name);
    if (function == NULL) { printf("FAIL: %s is not exported\n", name); failures++; }
    return function;
}

static int g_handlerCalls;
static void handler(uint32_t type, void *data, uint32_t length, void *arg, uint32_t connection) { g_handlerCalls++; }

static CFIndex indexOf(CFArrayRef spaces, int64_t id) {
    for (CFIndex i = 0; i < CFArrayGetCount(spaces); i++) {
        int64_t value = 0;
        CFNumberGetValue((CFNumberRef) CFArrayGetValueAtIndex(spaces, i), kCFNumberSInt64Type, &value);
        if (value == id) return i;
    }
    return -1;
}

int main(void) {
    NotifyFn registerProc = (NotifyFn) symbol("CGSRegisterConnectionNotifyProc");
    Status4Fn removeProc = (Status4Fn) symbol("CGSRemoveConnectionNotifyProc");
    Status4Fn setHotKey = (Status4Fn) symbol("CGSSetHotKey");
    Status4Fn setHotKeyEnabled = (Status4Fn) symbol("CGSSetHotKeyEnabled");
    Status4Fn removeHotKey = (Status4Fn) symbol("CGSRemoveHotKey");
    Status4Fn excludeShape = (Status4Fn) symbol("CGSSetWindowCaptureExcludeShape");
    Status4Fn showSpaces = (Status4Fn) symbol("CGSShowSpaces");
    Status4Fn hideSpaces = (Status4Fn) symbol("CGSHideSpaces");
    Status4Fn removeWindows = (Status4Fn) symbol("CGSRemoveWindowsFromSpaces");
    Status4Fn setLevel = (Status4Fn) symbol("CGSSpaceSetAbsoluteLevel");
    CreateFn create = (CreateFn) symbol("CGSSpaceCreate");
    DestroyFn destroy = (DestroyFn) symbol("CGSSpaceDestroy");
    CopyFn copySpaces = (CopyFn) symbol("CGSCopySpaces");
    if (failures) return 1;

    int result = registerProc(1, (void *) handler, 900 + 6, NULL);
    EXPECT(result == 0, "GUESS: registering a connection handler succeeds (WebKit requires success)");
    EXPECT(g_handlerCalls == 0, "GUESS: a handler is never called, there is no window server to send notifications");
    EXPECT(removeProc(1, (uint64_t) (uintptr_t) handler, 900 + 6, 0) == 0, "GUESS: removing a handler succeeds");
    EXPECT(setHotKey(1, 7, 0, 0) == 0, "GUESS: setting a hot key succeeds");
    EXPECT(setHotKeyEnabled(1, 7, 1, 0) == 0, "GUESS: enabling a hot key succeeds");
    EXPECT(removeHotKey(1, 7, 0, 0) == 0, "GUESS: removing a hot key succeeds");
    EXPECT(excludeShape(1, 5, 0, 0) == 0, "GUESS: excluding a window shape from captures succeeds");
    EXPECT(showSpaces(1, 0, 0, 0) == 0, "GUESS: showing spaces succeeds");
    EXPECT(hideSpaces(1, 0, 0, 0) == 0, "GUESS: hiding spaces succeeds");
    EXPECT(removeWindows(1, 0, 0, 0) == 0, "GUESS: removing windows from spaces succeeds");
    EXPECT(setLevel(1, 2, 3, 0) == 0, "GUESS: setting a space level succeeds");

    CFArrayRef spaces = copySpaces(1, 0xFFFF);
    EXPECT(spaces != NULL && CFArrayGetCount(spaces) == 1, "GUESS: one implicit space exists at first");
    EXPECT(spaces != NULL && indexOf(spaces, 1) == 0, "GUESS: the implicit space has identifier 1");
    if (spaces) CFRelease(spaces);

    uint64_t a = create(1, NULL, NULL), b = create(1, NULL, NULL);
    EXPECT(a != 0 && a != 1, "GUESS: a created space has a nonzero identifier that is not the implicit space");
    EXPECT(b != 0 && b != 1 && b != a, "GUESS: two created spaces have distinct identifiers");
    spaces = copySpaces(1, 0);
    EXPECT(spaces != NULL && CFArrayGetCount(spaces) == 3, "GUESS: created spaces are listed with the implicit one");
    EXPECT(spaces != NULL && indexOf(spaces, (int64_t) a) == 1 && indexOf(spaces, (int64_t) b) == 2,
           "GUESS: spaces are listed in creation order after the implicit space");
    if (spaces) CFRelease(spaces);

    EXPECT(destroy(1, a) == 0, "GUESS: destroying a created space succeeds");
    spaces = copySpaces(1, 0);
    EXPECT(spaces != NULL && CFArrayGetCount(spaces) == 2 && indexOf(spaces, (int64_t) a) < 0 && indexOf(spaces, (int64_t) b) == 1,
           "GUESS: a destroyed space is no longer listed and the others stay");
    if (spaces) CFRelease(spaces);
    EXPECT(destroy(1, 1) == 0, "GUESS: destroying the implicit space is accepted");
    EXPECT(destroy(1, 987654) == 0, "GUESS: destroying an unknown space is accepted");
    spaces = copySpaces(1, 0);
    EXPECT(spaces != NULL && CFArrayGetCount(spaces) == 2 && indexOf(spaces, 1) == 0, "GUESS: the implicit space cannot be destroyed");
    if (spaces) CFRelease(spaces);
    destroy(1, b);

    if (failures == 0) printf("PASS: the window server guesses\n");
    return failures ? 1 : 0;
}
