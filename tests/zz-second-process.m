// CFLAGS: -framework Foundation -framework AppKit
// Where a second application stops while its parent, with a window, waits for it.
#import <AppKit/AppKit.h>
#include <unistd.h>
#include <pthread.h>
#include <execinfo.h>
#include <signal.h>
static void step(const char *s) { printf("DIAG %d %s\n", getpid(), s); }
static void trace(int sig) { void *f[60]; int n = backtrace(f, 60); backtrace_symbols_fd(f, n, 1); _exit(9); }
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
static int run(NSArray *args)
{
    NSTask *t = [NSTask launchedTaskWithLaunchPath:[[NSBundle mainBundle] executablePath] arguments:args];
    [t waitUntilExit];
    printf("DIAG child %s ended: %d\n", [[args description] UTF8String], [t terminationStatus]);
    return [t terminationStatus];
}
int main(int argc, char **argv)
{
    setvbuf(stdout, NULL, _IOLBF, 0);
    @autoreleasepool {
        if (argc > 1) {
            signal(SIGALRM, trace); alarm(15); step("child main"); gui(); return 0;
        }
        NSArray *dir = [NSArray arrayWithObjects:@"-AppleTextDirection", @"YES", @"-NSForceRightToLeftWritingDirection", @"YES", nil];
        run([NSArray arrayWithObject:@"child"]);
        run(dir);
        gui();
        run([NSArray arrayWithObject:@"child"]);
        run(dir);
    }
    return 0;
}
