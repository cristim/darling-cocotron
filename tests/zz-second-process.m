// CFLAGS: -framework Foundation -framework AppKit
// Where a second application stops while its parent, with a window, waits for it.
#import <AppKit/AppKit.h>
#include <unistd.h>
#include <pthread.h>
#include <execinfo.h>
#include <signal.h>
#include <spawn.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/wait.h>
static void step(const char *s) { dprintf(1, "DIAG %d %s\n", getpid(), s); }
static pthread_t mainThread;
static void trace(int sig) { if (!pthread_equal(pthread_self(), mainThread)) { pthread_kill(mainThread, sig); return; } void *f[60]; int n = backtrace(f, 60); backtrace_symbols_fd(f, n, 1); _exit(9); }
static void gui(void)
{
    [NSApplication sharedApplication]; step("sharedApplication");
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular]; step("policy");
    [NSApp finishLaunching]; step("finishLaunching");
    [NSApp activateIgnoringOtherApps:YES]; step("activate");
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 300, 200) styleMask:NSWindowStyleMaskTitled
                                                backing:NSBackingStoreBuffered defer:NO]; step("window");
    [w makeKeyAndOrderFront:nil]; step("front");
}
extern char **environ;
static void show(const char *what, const char *file, int status)
{
    printf("DIAG == %s ended: %d\n", what, status);
    NSString *text = [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:file] encoding:NSUTF8StringEncoding error:NULL];
    printf("%s\n", text ? [text UTF8String] : "(no file)");
}
static void run(const char *what, const char *file)
{
    NSTask *t = [NSTask launchedTaskWithLaunchPath:[[NSBundle mainBundle] executablePath]
                                         arguments:[NSArray arrayWithObject:[NSString stringWithUTF8String:file]]];
    [t waitUntilExit];
    show(what, file, [t terminationStatus]);
}
static void spawn(const char *what, const char *file)
{
    const char *exe = [[[NSBundle mainBundle] executablePath] fileSystemRepresentation];
    char *args[] = {(char *)exe, (char *)file, NULL};
    pid_t pid; int status = -1, r = posix_spawn(&pid, exe, NULL, NULL, args, environ);
    if (r == 0) waitpid(pid, &status, 0);
    show(what, file, r ? -r : status);
}
int main(int argc, char **argv)
{
    setvbuf(stdout, NULL, _IOLBF, 0);
    mainThread = pthread_self();
    @autoreleasepool {
        if (argc > 1) {
            sigset_t mask; sigprocmask(SIG_BLOCK, NULL, &mask);
            struct stat st; int r1 = fstat(1, &st);
            int fd = open(argv[1], O_WRONLY | O_CREAT | O_TRUNC, 0644);
            dprintf(fd, "DIAG stdout fstat=%d mode=%o mask=%x pgrp=%d sid=%d\n", r1, r1 ? 0 : st.st_mode, (unsigned)mask, getpgrp(), getsid(0));
            dup2(fd, 1); dup2(fd, 2);
            signal(SIGALRM, trace); alarm(15); step("child main"); gui(); return 0;
        }
        spawn("posix_spawn, no window", "out-1");
        run("NSTask, no window", "out-2");
        gui();
        spawn("posix_spawn, window", "out-3");
        run("NSTask, window", "out-4");
    }
    return 0;
}
