// Notes keeps its database in the container of the group group.com.apple.notes and shows "Notes can't access its data"
// when -containerURLForSecurityApplicationGroupIdentifier: answers nil. The documented answer is
// ~/Library/Group Containers/<group-id>. Everything below the documented URL form is a GUESS (QUIRK in
// AppKit/NSFileManagerAppGroupContainer.m): Darling treats every group as entitled and creates the directory, with mode
// 0700; an identifier that is empty, ".", ".." or contains a slash is refused.
// The test runs in a fresh HOME of its own and removes it on every exit path, so it never touches the real home.
#import <AppKit/AppKit.h>
#include <ftw.h>
#include <stdlib.h>
#include <sys/stat.h>

static NSString *scratchHome;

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
        exit(1);   // the atexit handler removes the scratch home
    }
}

@interface NSFileManager (AppGroupContainerUnderTest)
- (NSURL *)containerURLForSecurityApplicationGroupIdentifier:(NSString *)groupIdentifier;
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
        scratchHome = [NSString stringWithUTF8String:template];
        atexit(removeScratchHome);
        setenv("HOME", template, 1);

        NSFileManager *manager = [NSFileManager defaultManager];
        expect([manager respondsToSelector:@selector(containerURLForSecurityApplicationGroupIdentifier:)], @"NSFileManager answers containerURLForSecurityApplicationGroupIdentifier:");
        NSString *home = NSHomeDirectoryForUser(NSUserName());
        expect([home isEqualToString:scratchHome], @"the lookup's home is the scratch HOME");
        NSString *groupsPath = [home stringByAppendingPathComponent:@"Library/Group Containers"];
        NSString *identifier = @"group.darling.test.appgroup";
        NSString *expected = [groupsPath stringByAppendingPathComponent:identifier];
        expect(![manager fileExistsAtPath:groupsPath], @"the fresh home has no Library/Group Containers yet");

        NSURL *url = [manager containerURLForSecurityApplicationGroupIdentifier:identifier];
        expect(url != nil, @"any group identifier gets a URL (GUESS: every group is treated as entitled)");
        expect([url isFileURL], @"the container URL is a file URL");
        expect([[url path] isEqualToString:expected], [NSString stringWithFormat:@"the container is Library/Group Containers/<id> in the user's home, got %@", [url path]]);
        struct stat st;
        expect(stat([expected fileSystemRepresentation], &st) == 0 && S_ISDIR(st.st_mode), @"the container directory exists after the lookup, with the missing Library/Group Containers above it");
        expect((st.st_mode & 0777) == 0700, [NSString stringWithFormat:@"the container directory is private, mode 0700 (GUESS), got %o", (unsigned)(st.st_mode & 0777)]);

        NSString *marker = [expected stringByAppendingPathComponent:@"marker"];
        expect([@"kept" writeToFile:marker atomically:NO encoding:NSUTF8StringEncoding error:NULL], @"a file can be written into the container");
        NSURL *again = [manager containerURLForSecurityApplicationGroupIdentifier:identifier];
        expect([[again path] isEqualToString:expected], @"a second lookup answers the same directory");
        expect([manager fileExistsAtPath:marker], @"a second lookup keeps the contents of the container");

        NSURL *other = [manager containerURLForSecurityApplicationGroupIdentifier:[identifier stringByAppendingString:@".other"]];
        expect(other != nil && ![[other path] isEqualToString:expected], @"two groups get two containers");

        // an unusual but valid single path component is served, not refused
        NSURL *odd = [manager containerURLForSecurityApplicationGroupIdentifier:@"a..b"];
        expect(odd != nil && [[odd lastPathComponent] isEqualToString:@"a..b"], @"the identifier a..b, a single path component, gets a container");

        expect([manager containerURLForSecurityApplicationGroupIdentifier:@""] == nil, @"an empty identifier gets no container (GUESS)");
        expect([manager containerURLForSecurityApplicationGroupIdentifier:@"."] == nil, @"the identifier . gets no container (GUESS)");
        expect([manager containerURLForSecurityApplicationGroupIdentifier:@".."] == nil, @"the identifier .. gets no container (GUESS)");
        expect([manager containerURLForSecurityApplicationGroupIdentifier:@"../escape"] == nil, @"an identifier with a slash gets no container (GUESS)");
        expect(![manager fileExistsAtPath:[home stringByAppendingPathComponent:@"Library/escape"]], @"a refused identifier creates nothing");

        NSLog(@"PASS: application group container");
    }
    return 0;
}
