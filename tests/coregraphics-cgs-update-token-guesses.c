#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>

// CGSDisableUpdateToken and CGSReenableUpdateToken (Calendar imports them). OBSERVED on a real Mac (macOS 26.1,
// stubs_f1_probe1.c section tokens): disable returned a nonzero value, reenable given that value returned 0, and
// reenable again returned 0. The rest is a GUESS (not in the public documentation, not observed): the nonzero value
// is a token, distinct per call, and re-enable accepts any value, including an unbalanced call. Messages say which.
typedef int64_t (*TokenFn)(uint32_t, uint64_t, uint64_t);

static int failures;
#define EXPECT(condition, message) \
    do { if (!(condition)) { printf("FAIL: %s\n", message); failures++; } } while (0)

int main(void) {
    TokenFn disable = (TokenFn) dlsym(RTLD_DEFAULT, "CGSDisableUpdateToken");
    TokenFn reenable = (TokenFn) dlsym(RTLD_DEFAULT, "CGSReenableUpdateToken");
    if (disable == NULL || reenable == NULL) { printf("FAIL: the update token functions are exported\n"); return 1; }
    int64_t first = disable(1, 7, 0);
    EXPECT(first != 0, "observed on a real Mac: disabling updates returns a nonzero value");
    EXPECT(reenable(1, (uint64_t) first, 0) == 0, "observed on a real Mac: re-enabling with that value returns 0");
    EXPECT(reenable(1, (uint64_t) first, 0) == 0, "observed on a real Mac: re-enabling again returns 0");
    int64_t second = disable(1, 7, 0), third = disable(1, 7, 0);
    EXPECT(second != 0 && third != 0 && second != first && third != second, "GUESS: every disable returns a different nonzero token");
    EXPECT(reenable(1, (uint64_t) third, 0) == 0 && reenable(1, (uint64_t) second, 0) == 0, "GUESS: nested tokens are re-enabled in any order");
    EXPECT(reenable(1, 12345, 0) == 0, "GUESS: re-enabling with a value that was never returned is not an error");
    if (failures == 0) printf("PASS: the update token guesses\n");
    return failures ? 1 : 0;
}
