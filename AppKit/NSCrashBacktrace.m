// DARLING_APPKIT_CRASH_BACKTRACE=1: a crash (SIGSEGV, SIGBUS, SIGABRT, SIGILL) writes the faulting registers and the frames reached by
// following the frame pointers to stderr, with the image and the symbol of each address. Darling's own crash report names only the
// images of pc and lr, and a core dump is not kept.
#include <dlfcn.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ucontext.h>
#include <unistd.h>

static void writeAddress(const char *what, void *address) {
    Dl_info info;
    char line[512];
    if (address != NULL && dladdr(address, &info) != 0 && info.dli_fname != NULL)
        snprintf(line, sizeof line, "crash-backtrace %s %p %s +0x%lx %s\n", what, address, info.dli_fname,
                 (unsigned long) ((char *) address - (char *) info.dli_fbase), info.dli_sname != NULL ? info.dli_sname : "");
    else
        snprintf(line, sizeof line, "crash-backtrace %s %p\n", what, address);
    write(STDERR_FILENO, line, strlen(line));
}

static void handleCrash(int signalNumber, siginfo_t *info, void *context) {
    ucontext_t *state = context;
    char line[256];
    snprintf(line, sizeof line, "crash-backtrace signal %d fault address %p\n", signalNumber, info->si_addr);
    write(STDERR_FILENO, line, strlen(line));
    writeAddress("pc", (void *) state->uc_mcontext->__ss.__pc);
    writeAddress("lr", (void *) state->uc_mcontext->__ss.__lr);
    snprintf(line, sizeof line, "crash-backtrace x0 %p x1 %p x2 %p x19 %p x20 %p\n", (void *) state->uc_mcontext->__ss.__x[0],
             (void *) state->uc_mcontext->__ss.__x[1], (void *) state->uc_mcontext->__ss.__x[2], (void *) state->uc_mcontext->__ss.__x[19],
             (void *) state->uc_mcontext->__ss.__x[20]);
    write(STDERR_FILENO, line, strlen(line));
    void **frame = (void **) state->uc_mcontext->__ss.__fp;
    for (int i = 0; i < 48 && frame != NULL && ((uintptr_t) frame & 7) == 0 && (uintptr_t) frame > 0x10000; i++) {
        writeAddress("frame", frame[1]);
        frame = (void **) frame[0];
    }
    _exit(128 + signalNumber);
}

__attribute__((constructor)) static void installCrashBacktrace(void) {
    if (getenv("DARLING_APPKIT_CRASH_BACKTRACE") == NULL)
        return;
    struct sigaction action;
    memset(&action, 0, sizeof action);
    action.sa_sigaction = handleCrash;
    action.sa_flags = SA_SIGINFO;
    int signals[] = {SIGSEGV, SIGBUS, SIGABRT, SIGILL};
    for (size_t i = 0; i < sizeof signals / sizeof signals[0]; i++)
        sigaction(signals[i], &action, NULL);
}
