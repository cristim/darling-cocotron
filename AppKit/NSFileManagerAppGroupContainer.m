// Application group containers. The documented macOS behaviour of -containerURLForSecurityApplicationGroupIdentifier: is a
// URL of the form ~/Library/Group Containers/<group-id>, which the system creates the first time it is needed, and which is
// returned even for a group the app does not belong to ("test that you can access the underlying directory"). The
// Foundation an application sees under Darling answers nil for every group (observed for the Notes group and for a made-up
// one; no container manager daemon exists here, the exact cause is not known), and an application that keeps its database in
// its group container (Notes) then reports that it cannot access its data. A category defined here replaces that answer.
// GUESS (not in the public documentation): the entitlement is not checked, because Darling has no entitlement model, and an
// identifier that is not a single path component is refused instead of being resolved outside Group Containers.
#import <Foundation/Foundation.h>

@implementation NSFileManager (AppGroupContainer)

- (NSURL *)containerURLForSecurityApplicationGroupIdentifier:(NSString *)groupIdentifier
{
    if ([groupIdentifier length] == 0 || [groupIdentifier rangeOfString:@"/"].location != NSNotFound || [groupIdentifier isEqualToString:@"."] || [groupIdentifier isEqualToString:@".."])
    {
        NSLog(@"NSFileManager: refusing application group identifier %@, not a single path component", groupIdentifier);
        return nil;
    }
    NSString *home = NSHomeDirectoryForUser(NSUserName());
    if ([home length] == 0)
    {
        NSLog(@"NSFileManager: no home directory, cannot serve the container of application group %@", groupIdentifier);
        return nil;
    }
    NSString *path = [[home stringByAppendingPathComponent:@"Library/Group Containers"] stringByAppendingPathComponent:groupIdentifier];
    NSError *error = nil;
    if (![self createDirectoryAtPath:path withIntermediateDirectories:YES attributes:[NSDictionary dictionaryWithObject:[NSNumber numberWithUnsignedLong:0700] forKey:NSFilePosixPermissions] error:&error])
    {
        NSLog(@"NSFileManager: cannot create the container of application group %@: %@", groupIdentifier, [error localizedDescription]);
        return nil;
    }
    static NSMutableSet *served;
    @synchronized([NSFileManager class])
    {
        if (served == nil)
            served = [[NSMutableSet alloc] init];
        if (![served containsObject:groupIdentifier])
        {
            [served addObject:groupIdentifier];
            NSLog(@"NSFileManager: serving the container of application group %@ from the user's Library (no containermanagerd, entitlement not checked)", groupIdentifier);
        }
    }
    return [NSURL fileURLWithPath:path isDirectory:YES];
}

@end
