// The file-coordination daemon Darling ships does not answer the protocol the system Foundation's NSFileCoordinator uses, so any claim
// made through it never returns. Creating the shared application sets the default NSFileCoordinatorDoesNothing (the name Notes' log
// reports) as a registered default, which keeps an explicit user setting in force.
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;

static void report(BOOL ok, const char *what)
{
    fprintf(stderr, "%s: %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok)
        failures++;
}

int main(void)
{
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSString *key = @"NSFileCoordinatorDoesNothing";
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    report(![defaults boolForKey: key], "not set before the application exists");
    [NSApplication sharedApplication];
    report([defaults boolForKey: key], "set once the shared application exists");
    report([[[defaults volatileDomainForName: NSRegistrationDomain] objectForKey: key] boolValue], "it is a registered default");
    [defaults setBool: NO forKey: key];
    report(![defaults boolForKey: key], "an explicit setting wins");
    [defaults removeObjectForKey: key];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
