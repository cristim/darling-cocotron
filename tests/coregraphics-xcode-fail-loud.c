// CFLAGS: -Wall -Wextra -Werror -framework CoreGraphics
// Copyright (C) 2026 Darling developers
//
// The private functions Xcode imports are there, and a call aborts instead of inventing a result. Darling only.
#include <dlfcn.h>
#include <signal.h>
#include <stdio.h>
#include <sys/wait.h>
#include <unistd.h>

int main(void) {
    static const char *const names[] = {
        "CGColorConversionInfoIterateFunctionsWithCallbacks",
        "CGColorMatrixGetMatrix",
        "CGColorTRCGetFunction",
        "CGColorTRCGetGammaID",
        "CGColorTransformConvertData",
        "CGImageGetImageProvider",
        "CGImageProviderCopyIOSurface",
    };
    int failures = 0;
    void *image = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_NOW);
    if (!image) {
        printf("FAIL %s\n", dlerror());
        return 1;
    }
    for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
        void (*function)(void) = (void (*)(void)) dlsym(image, names[i]);
        if (!function) {
            printf("FAIL %s is missing\n", names[i]);
            failures++;
            continue;
        }
        fflush(stdout);
        pid_t child = fork();
        if (child == 0) {
            function();
            _exit(0);
        }
        int status = 0;
        if (child < 0 || waitpid(child, &status, 0) != child || !WIFSIGNALED(status) || WTERMSIG(status) != SIGABRT) {
            printf("FAIL %s does not abort\n", names[i]);
            failures++;
        }
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
