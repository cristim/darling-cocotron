// The application group lookup of AppKit's fallback (AppKit/NSFileManagerAppGroupContainer.m) must ask the implementation
// that was there first and answer on its own only when that answers nil, so a container manager that answers for real
// wins. A category of this executable stands in for that implementation: the runtime attaches it when the images are
// mapped, before AppKit's constructor looks for the method. The test runs in a fresh HOME of its own and removes it on every
// exit path.
#import <AppKit/AppKit.h>
#include <ftw.h>
#include <stdlib.h>

static int standInCalls;

static char scratchPath[64];

static int removeEntry(const char *path, const struct stat *st, int flag, struct FTW *info)
{
    return remove(path);
}

// plain C, because it runs from atexit
static void removeScratchHome(void)
{
    if (scratchPath[0] != 0)
        nftw(scratchPath, removeEntry, 16, FTW_DEPTH | FTW_PHYS);
}

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

@implementation NSFileManager (StandInContainerManager)

- (NSURL *)containerURLForSecurityApplicationGroupIdentifier:(NSString *)groupIdentifier
{
    standInCalls++;
    if (self != [NSFileManager defaultManager])
        return nil;   // the fallback must call it on the receiver it was given
    if ([groupIdentifier isEqualToString:@"group.darling.test.real"])
        return [NSURL fileURLWithPath:@"/darling-test-real-container" isDirectory:YES];
    return nil;
}

@end

int main(void)
{
    @autoreleasepool
    {
        char template[] = "/tmp/darling-appgroup-test-XXXXXX";
        if (mkdtemp(template) == NULL)
        {
            NSLog(@"FAIL: cannot create a scratch home");
            return 1;
        }
        strlcpy(scratchPath, template, sizeof scratchPath);
        atexit(removeScratchHome);
        setenv("HOME", template, 1);

        NSFileManager *manager = [NSFileManager defaultManager];
        NSString *groups = [NSHomeDirectoryForUser(NSUserName()) stringByAppendingPathComponent:@"Library/Group Containers"];

        NSURL *real = [manager containerURLForSecurityApplicationGroupIdentifier:@"group.darling.test.real"];
        expect([[real path] isEqualToString:@"/darling-test-real-container"], [NSString stringWithFormat:@"an answer of the implementation that was there first wins, got %@", [real path]]);
        expect(standInCalls == 1, [NSString stringWithFormat:@"that implementation is asked once per lookup, asked %d times", standInCalls]);
        expect(![manager fileExistsAtPath:[groups stringByAppendingPathComponent:@"group.darling.test.real"]], @"no directory is created for an answered group");

        NSURL *unknown = [manager containerURLForSecurityApplicationGroupIdentifier:@"group.darling.test.unknown"];
        expect(standInCalls == 2, @"the implementation that was there first is asked before the fallback");
        expect(unknown != nil && [[unknown path] isEqualToString:[groups stringByAppendingPathComponent:@"group.darling.test.unknown"]], @"a nil answer falls back to Library/Group Containers/<id>");
        BOOL isDirectory = NO;
        expect([manager fileExistsAtPath:[unknown path] isDirectory:&isDirectory] && isDirectory, @"the fallback creates the directory");

        NSLog(@"PASS: application group container, original first");
    }
    return 0;
}
