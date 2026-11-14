#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>

// GUESS (not in the public documentation, not observed): CGSDisableUpdateToken and CGSReenableUpdateToken (Calendar
// imports them) are a balanced pair that holds screen updates back and releases them again; with no window server
// there is nothing to hold back, so both succeed with 0 and have no effect. The calls pass arguments of the kinds a
// connection and a window identifier could be, and a mismatched sequence (re-enable first, twice) because the
// real contract for an unbalanced pair is unknown: the guess is that neither is an error here. Every EXPECT message
// says GUESS so that a real Mac that answers differently names what to change.
typedef int64_t (*TokenFn)(uint32_t, uint64_t, uint64_t);

static int failures;
#define EXPECT(condition, message) \
    do { if (!(condition)) { printf("FAIL (GUESS): %s\n", message); failures++; } } while (0)

int main(void) {
    TokenFn disable = (TokenFn) dlsym(RTLD_DEFAULT, "CGSDisableUpdateToken");
    TokenFn reenable = (TokenFn) dlsym(RTLD_DEFAULT, "CGSReenableUpdateToken");
    if (disable == NULL || reenable == NULL) { printf("FAIL: the update token functions are exported\n"); return 1; }
    EXPECT(disable(1, 7, 0) == 0, "GUESS: disabling updates succeeds with 0");
    EXPECT(reenable(1, 7, 0) == 0, "GUESS: re-enabling updates succeeds with 0");
    EXPECT(disable(1, 7, 0) == 0 && disable(1, 7, 0) == 0, "GUESS: nested disables succeed");
    EXPECT(reenable(1, 7, 0) == 0 && reenable(1, 7, 0) == 0, "GUESS: nested re-enables succeed");
    EXPECT(reenable(1, 7, 0) == 0, "GUESS: an unbalanced re-enable is not an error");
    if (failures == 0) printf("PASS: the update token guesses\n");
    return failures ? 1 : 0;
}
