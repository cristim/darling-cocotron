// Notes keeps its database in the container of the group group.com.apple.notes and reports that it cannot access its data
// when -containerURLForSecurityApplicationGroupIdentifier: answers nil. The documented macOS answer is
// ~/Library/Group Containers/<group-id>, created on first use, for any identifier (GUESS: entitlement not checked,
// identifiers that are not one path component are refused).
#import <AppKit/AppKit.h>
#include <stdlib.h>
#include <sys/stat.h>

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

@interface NSFileManager (AppGroupContainerUnderTest)
- (NSURL *)containerURLForSecurityApplicationGroupIdentifier:(NSString *)groupIdentifier;
@end

int main(void)
{
    @autoreleasepool
    {
        NSFileManager *manager = [NSFileManager defaultManager];
        expect([manager respondsToSelector:@selector(containerURLForSecurityApplicationGroupIdentifier:)], @"NSFileManager answers containerURLForSecurityApplicationGroupIdentifier:");
        NSString *groupsPath = [NSHomeDirectoryForUser(NSUserName()) stringByAppendingPathComponent:@"Library/Group Containers"];
        NSString *identifier = [NSString stringWithFormat:@"group.darling.test.appgroup.%d", (int)getpid()];
        NSString *expected = [groupsPath stringByAppendingPathComponent:identifier];
        NSURL *url = [manager containerURLForSecurityApplicationGroupIdentifier:identifier];
        expect(url != nil, @"a group the app does not belong to still gets a URL");
        expect([url isFileURL], @"the container URL is a file URL");
        expect([[url path] isEqualToString:expected], [NSString stringWithFormat:@"the container is Library/Group Containers/<id> in the user's home, got %@", [url path]]);
        struct stat st;
        expect(stat([expected fileSystemRepresentation], &st) == 0 && S_ISDIR(st.st_mode), @"the container directory exists after the lookup");
        expect((st.st_mode & 0777) == 0700, [NSString stringWithFormat:@"the container directory is private (0700), got %o", (unsigned)(st.st_mode & 0777)]);

        NSString *marker = [expected stringByAppendingPathComponent:@"marker"];
        expect([@"kept" writeToFile:marker atomically:NO encoding:NSUTF8StringEncoding error:NULL], @"a file can be written into the container");
        NSURL *again = [manager containerURLForSecurityApplicationGroupIdentifier:identifier];
        expect([[again path] isEqualToString:expected], @"a second lookup answers the same directory");
        expect([manager fileExistsAtPath:marker], @"a second lookup keeps the contents of the container");

        NSString *otherIdentifier = [identifier stringByAppendingString:@".other"];
        NSURL *other = [manager containerURLForSecurityApplicationGroupIdentifier:otherIdentifier];
        expect(other != nil && ![[other path] isEqualToString:expected], @"two groups get two containers");

        expect([manager containerURLForSecurityApplicationGroupIdentifier:@""] == nil, @"an empty identifier gets no container");
        expect([manager containerURLForSecurityApplicationGroupIdentifier:@"../escape"] == nil, @"an identifier with a slash gets no container");
        expect([manager containerURLForSecurityApplicationGroupIdentifier:@".."] == nil, @"the identifier .. gets no container");
        expect(![manager fileExistsAtPath:[groupsPath stringByAppendingPathComponent:@"../escape"]], @"a refused identifier creates nothing");

        [manager removeItemAtPath:expected error:NULL];
        [manager removeItemAtPath:[groupsPath stringByAppendingPathComponent:otherIdentifier] error:NULL];
        NSLog(@"PASS: application group container");
    }
    return 0;
}
