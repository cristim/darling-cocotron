#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>

#include <signal.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

// CGSDisableUpdateToken and CGSReenableUpdateToken (Calendar imports them). OBSERVED on a real Mac (macOS 26.1,
// stubs_f1_probe3.txt): disable returned a large positive value (above 1011) that differed between two calls,
// re-enabling each returned 0, and re-enabling with 0 aborted ("Assertion failed: (token != 0)"). The rest is a
// GUESS (not in the public documentation, not observed): the value is a token passed as the second argument, an
// unknown nonzero value and an unbalanced call are accepted, and this implementation's tokens are 0x10000 and up.
// Messages say which.
typedef int64_t (*TokenFn)(uint32_t, uint64_t, uint64_t);

static int failures;
#define EXPECT(condition, message) \
    do { if (!(condition)) { printf("FAIL: %s\n", message); failures++; } } while (0)

int main(void) {
    TokenFn disable = (TokenFn) dlsym(RTLD_DEFAULT, "CGSDisableUpdateToken");
    TokenFn reenable = (TokenFn) dlsym(RTLD_DEFAULT, "CGSReenableUpdateToken");
    if (disable == NULL || reenable == NULL) { printf("FAIL: the update token functions are exported\n"); return 1; }
    int64_t first = disable(1, 7, 0);
    EXPECT(first > 1011, "observed on a real Mac: disabling updates returns a large positive value, above the CGError range");
    EXPECT(reenable(1, (uint64_t) first, 0) == 0, "observed on a real Mac: re-enabling with that token returns 0");
    int64_t second = disable(1, 7, 0);
    EXPECT(second > 1011 && second != first, "observed on a real Mac: a second disable returns a different large positive value");
    EXPECT(reenable(1, (uint64_t) second, 0) == 0, "observed on a real Mac: re-enabling with the second token returns 0");
    EXPECT(reenable(1, (uint64_t) first, 0) == 0, "GUESS: re-enabling a token twice (unbalanced) is accepted");
    EXPECT(reenable(1, 12345, 0) == 0, "GUESS: re-enabling with a value that was never returned is accepted");

    int fds[2];
    pipe(fds);
    fflush(stdout);
    pid_t child = fork();
    if (child == 0) {
        dup2(fds[1], STDERR_FILENO); close(fds[0]); close(fds[1]);
        setrlimit(RLIMIT_CORE, &(struct rlimit){ 0, 0 });
        reenable(1, 0, 0);
        _exit(0);
    }
    close(fds[1]);
    char message[256] = {0}; size_t length = 0; ssize_t got;
    while ((got = read(fds[0], message + length, sizeof message - 1 - length)) > 0) length += (size_t) got;
    close(fds[0]);
    int status = 0; waitpid(child, &status, 0);
    EXPECT(WIFSIGNALED(status) && WTERMSIG(status) == SIGABRT, "observed on a real Mac: re-enabling with the token 0 aborts");
    EXPECT(strstr(message, "token != 0") != NULL && strstr(message, "CGSReenableUpdateToken") != NULL,
           "GUESS: the abort message is the assertion text of the Mac naming this function");
    if (failures == 0) printf("PASS: the update token guesses\n");
    return failures ? 1 : 0;
}
