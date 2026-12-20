#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>

// The window server (CGS) functions QuickTime Player and TV import. The notify registration and removal results are
// OBSERVED on a real Mac (macOS 26.1, stubs_f1_probe1.c section notify: all four calls returned 0); the handler
// never being called and the space calls (show, hide, remove windows, set level: accepted, no effect) are
// GUESSes, not in the public documentation and not observed, with GUESS in the message. The only permitted
// prototype is CGSRegisterConnectionNotifyProc's (WebKit's WindowServerConnection.mm). CGSCopySpaces,
// the hot key, capture exclusion and space creation functions are not here: they stay fail-loud
// (tests/coregraphics-sweep-fail-loud.c).
static int failures;
#define EXPECT(condition, message) \
    do { if (!(condition)) { printf("FAIL: %s\n", message); failures++; } } while (0)

typedef int64_t (*NotifyFn)(uint32_t, void *, uint32_t, void *);
typedef int64_t (*Status4Fn)(uint32_t, uint64_t, uint64_t, uint64_t);

static void *symbol(const char *name) {
    void *function = dlsym(RTLD_DEFAULT, name);
    if (function == NULL) { printf("FAIL: %s is not exported\n", name); failures++; }
    return function;
}

static int g_handlerCalls;
static void handler(uint32_t type, void *data, uint32_t length, void *arg, uint32_t connection) { g_handlerCalls++; }

int main(void) {
    NotifyFn registerProc = (NotifyFn) symbol("CGSRegisterConnectionNotifyProc");
    Status4Fn removeProc = (Status4Fn) symbol("CGSRemoveConnectionNotifyProc");
    Status4Fn showSpaces = (Status4Fn) symbol("CGSShowSpaces");
    Status4Fn hideSpaces = (Status4Fn) symbol("CGSHideSpaces");
    Status4Fn removeWindows = (Status4Fn) symbol("CGSRemoveWindowsFromSpaces");
    Status4Fn setLevel = (Status4Fn) symbol("CGSSpaceSetAbsoluteLevel");
    if (failures) return 1;

    EXPECT(registerProc(1, (void *) handler, 900 + 6, NULL) == 0, "observed on a real Mac: registering a connection handler returns 0");
    EXPECT(g_handlerCalls == 0, "GUESS: a handler is never called, there is no window server to send notifications");
    EXPECT(removeProc(1, (uint64_t) (uintptr_t) handler, 900 + 6, 0) == 0, "observed on a real Mac: removing a handler returns 0");
    EXPECT(removeProc(1, (uint64_t) (uintptr_t) handler, 900 + 6, 0) == 0, "observed on a real Mac: removing it again returns 0");
    EXPECT(registerProc(1, NULL, 900 + 6, NULL) == 0, "observed on a real Mac: registering a NULL handler returns 0");
    EXPECT(showSpaces(1, 0, 0, 0) == 0, "GUESS: showing spaces succeeds");
    EXPECT(hideSpaces(1, 0, 0, 0) == 0, "GUESS: hiding spaces succeeds");
    EXPECT(removeWindows(1, 0, 0, 0) == 0, "GUESS: removing windows from spaces succeeds");
    EXPECT(setLevel(1, 2, 3, 0) == 0, "GUESS: setting a space level succeeds");

    if (failures == 0) printf("PASS: the window server guesses\n");
    return failures ? 1 : 0;
}
