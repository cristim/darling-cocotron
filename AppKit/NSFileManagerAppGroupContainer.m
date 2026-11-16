// Application group containers.
//
// The documented answer of -[NSFileManager containerURLForSecurityApplicationGroupIdentifier:] on macOS is a URL of the
// form ~/Library/Group Containers/<application-group-id>; the URL is returned even for an invalid group, and the
// directory of a valid group is created by the system the first time it is needed (developer.apple.com, FileManager
// containerURL(forSecurityApplicationGroupIdentifier:)). Under Darling the Foundation that applications see answers nil
// for every group, observed through the public API for the Notes group and for a made-up one. An application that keeps
// its database in its group container (Notes) then has no data stack and shows "Notes can't access its data".
//
// QUIRK: when the Foundation implementation answers nil, answer ~/Library/Group Containers/<group-id>, created here.
// Evidence: documentation for the URL form (tier 1); black-box observation of the nil answer (tier 2). GUESS, inference
// tier, needs maintainer sign-off: Darling treats every group as entitled, because it has no entitlement model, so the
// directory is created even where the documentation says an invalid group's directory does not exist and cannot be
// created; the mode 0700 is undocumented; an identifier that is empty, ".", "..", or contains "/" is refused (nil and a
// log line) instead of being resolved outside Group Containers. Not implemented: the Library/Application Support,
// Library/Caches and Library/Preferences subdirectories that the documentation says the system creates as well.
// Test: tests/appkit-app-group-container.m and tests/appkit-app-group-container-original-first.m.
//
// Why a constructor and not a category: this is a replacement of a method of another framework, so the order in which
// the runtime attaches categories would decide the winner (the documentation calls that order undefined). The
// constructor calls the implementation it finds first and falls back only on nil, so a container manager that answers
// for real wins whatever its load order. Processes that do not link AppKit still get the Foundation answer: the proper
// home of this behaviour is Darling's Foundation, which has no such method today.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static IMP originalLookup;

static NSURL *darlingGroupContainerURL(NSFileManager *manager, NSString *groupIdentifier)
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
    if (![manager createDirectoryAtPath:path withIntermediateDirectories:YES attributes:[NSDictionary dictionaryWithObject:[NSNumber numberWithUnsignedLong:0700] forKey:NSFilePosixPermissions] error:&error])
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
            NSLog(@"NSFileManager: serving the container of application group %@ from the user's Library (no container manager, entitlement not checked)", groupIdentifier);
        }
    }
    return [NSURL fileURLWithPath:path isDirectory:YES];
}

static NSURL *containerURLForSecurityApplicationGroupIdentifier(id self, SEL _cmd, NSString *groupIdentifier)
{
    if (originalLookup != NULL)
    {
        NSURL *url = ((NSURL * (*)(id, SEL, NSString *))originalLookup)(self, _cmd, groupIdentifier);
        if (url != nil)
            return url;
    }
    return darlingGroupContainerURL(self, groupIdentifier);
}

__attribute__((constructor)) static void installAppGroupContainerFallback(void)
{
    SEL selector = @selector(containerURLForSecurityApplicationGroupIdentifier:);
    Method method = class_getInstanceMethod([NSFileManager class], selector);
    if (method == NULL)
        class_addMethod([NSFileManager class], selector, (IMP)containerURLForSecurityApplicationGroupIdentifier, "@@:@");
    else
        originalLookup = method_setImplementation(method, (IMP)containerURLForSecurityApplicationGroupIdentifier);
}
