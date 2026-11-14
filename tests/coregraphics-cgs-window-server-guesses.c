#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>

// GUESS (not in the public documentation, not observed): the window server (CGS) functions QuickTime Player and TV
// import, answered as if there were one implicit space and no window server to send notifications. Every EXPECT
// below pins a GUESS, so a real Mac that answers differently makes the message say what to change. The only
// prototype with a permitted source is CGSRegisterConnectionNotifyProc (WebKit's WindowServerConnection.mm); the
// mask bits of CGSCopySpaces are the ones Mozilla's widget/cocoa/nsCocoaWindow.mm lines 116-123 declare for the
// sibling CGSCopySpacesForWindows (Current 1, Others 2, User 4). The hot key, capture exclusion and space
// creation functions are not here: they stay fail-loud (tests/coregraphics-sweep-fail-loud.c).
static int failures;
#define EXPECT(condition, message) \
    do { if (!(condition)) { printf("FAIL (GUESS): %s\n", message); failures++; } } while (0)

typedef int64_t (*NotifyFn)(uint32_t, void *, uint32_t, void *);
typedef int64_t (*Status4Fn)(uint32_t, uint64_t, uint64_t, uint64_t);
typedef CFArrayRef (*CopyFn)(uint32_t, uint32_t);

static void *symbol(const char *name) {
    void *function = dlsym(RTLD_DEFAULT, name);
    if (function == NULL) { printf("FAIL: %s is not exported\n", name); failures++; }
    return function;
}

static int g_handlerCalls;
static void handler(uint32_t type, void *data, uint32_t length, void *arg, uint32_t connection) { g_handlerCalls++; }

// The identifiers in spaces, or -1 when it is NULL or holds a non-number.
static int describe(CFArrayRef spaces, int64_t *first) {
    if (spaces == NULL) return -1;
    for (CFIndex i = 0; i < CFArrayGetCount(spaces); i++) {
        if (CFGetTypeID(CFArrayGetValueAtIndex(spaces, i)) != CFNumberGetTypeID()) return -1;
    }
    if (CFArrayGetCount(spaces) > 0) CFNumberGetValue((CFNumberRef) CFArrayGetValueAtIndex(spaces, 0), kCFNumberSInt64Type, first);
    return (int) CFArrayGetCount(spaces);
}

int main(void) {
    NotifyFn registerProc = (NotifyFn) symbol("CGSRegisterConnectionNotifyProc");
    Status4Fn removeProc = (Status4Fn) symbol("CGSRemoveConnectionNotifyProc");
    Status4Fn showSpaces = (Status4Fn) symbol("CGSShowSpaces");
    Status4Fn hideSpaces = (Status4Fn) symbol("CGSHideSpaces");
    Status4Fn removeWindows = (Status4Fn) symbol("CGSRemoveWindowsFromSpaces");
    Status4Fn setLevel = (Status4Fn) symbol("CGSSpaceSetAbsoluteLevel");
    CopyFn copySpaces = (CopyFn) symbol("CGSCopySpaces");
    if (failures) return 1;

    EXPECT(registerProc(1, (void *) handler, 900 + 6, NULL) == 0, "GUESS: registering a connection handler succeeds (WebKit requires success)");
    EXPECT(g_handlerCalls == 0, "GUESS: a handler is never called, there is no window server to send notifications");
    EXPECT(removeProc(1, (uint64_t) (uintptr_t) handler, 900 + 6, 0) == 0, "GUESS: removing a handler succeeds");
    EXPECT(showSpaces(1, 0, 0, 0) == 0, "GUESS: showing spaces succeeds");
    EXPECT(hideSpaces(1, 0, 0, 0) == 0, "GUESS: hiding spaces succeeds");
    EXPECT(removeWindows(1, 0, 0, 0) == 0, "GUESS: removing windows from spaces succeeds");
    EXPECT(setLevel(1, 2, 3, 0) == 0, "GUESS: setting a space level succeeds");

    // Mask bits: Current 1, Others 2, User 4. One implicit space with identifier 1, current and a user space.
    struct { uint32_t mask; int count; const char *name; } masks[] = {
        { 1, 1, "Current" }, { 4, 1, "User" }, { 5, 1, "Current and User" }, { 7, 1, "all" }, { 0xFFFF, 1, "all and more" },
        { 2, 0, "Others only" }, { 0, 0, "none" },
    };
    for (size_t i = 0; i < sizeof masks / sizeof masks[0]; i++) {
        CFArrayRef spaces = copySpaces(1, masks[i].mask);
        int64_t first = 0;
        int count = describe(spaces, &first);
        char message[160];
        snprintf(message, sizeof message, "GUESS: mask '%s' (%#x) lists %d space(s) of CFNumbers, not %d", masks[i].name, masks[i].mask, masks[i].count, count);
        EXPECT(count == masks[i].count, message);
        if (masks[i].count == 1) {
            snprintf(message, sizeof message, "GUESS: the one implicit space has identifier 1 (Mozilla: space identifiers start at 1), mask '%s'", masks[i].name);
            EXPECT(first == 1, message);
        }
        if (spaces) CFRelease(spaces);
    }

    if (failures == 0) printf("PASS: the window server guesses\n");
    return failures ? 1 : 0;
}
