// CFLAGS: -framework Foundation -framework AppKit -fobjc-arc
#import <Foundation/Foundation.h>
#include <stdio.h>
int main(void) {
    @autoreleasepool {
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        NSString *domain = NSBundle.mainBundle.bundleIdentifier ?: NSProcessInfo.processInfo.processName;
        NSString *key = @"cl-notes-probe";
        // Look at the domain once first, as the toolbar test did.
        [defaults persistentDomainForName: domain];
        [defaults setObject: @"x" forKey: key];
        int merged = defaults.dictionaryRepresentation[key] != nil;
        int before = [defaults persistentDomainForName: domain][key] != nil;
        [defaults synchronize];
        int after = [defaults persistentDomainForName: domain][key] != nil;
        printf("merged=%d domain-before-sync=%d domain-after-sync=%d\n", merged, before, after);
        [defaults removeObjectForKey: key];
        [defaults synchronize];
        return !(merged && before && after);
    }
}
