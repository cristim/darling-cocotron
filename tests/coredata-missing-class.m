// CFLAGS: -framework Foundation -framework CoreData
// SPDX-License-Identifier: MIT
//
// An entity whose managed object class is not loaded gets plain NSManagedObjects; the store keys have the values
// observed on macOS 26.1, and a store type is still found in metadata that uses the keys earlier Darling builds
// wrote. Prints PASS when everything holds; the exit code is the number of failed checks.

#import <Foundation/Foundation.h>
#import <CoreData/CoreData.h>
#include <stdio.h>

static int failures;
#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

@interface OldKeysStore : NSPersistentStore
@end
@implementation OldKeysStore
+ (NSDictionary *) metadataForPersistentStoreWithURL: (NSURL *) url error: (NSError **) error {
    return @{@"NSStoreTypeKey": @"OldKeys", @"NSStoreUUIDKey": @"u"};
}
- (BOOL) load: (NSError **) error {
    // the store type was found; there is nothing to load
    if (error) *error = [NSError errorWithDomain: NSCocoaErrorDomain code: NSPersistentStoreOpenError userInfo: nil];
    return NO;
}
@end

int main(void) {
    @autoreleasepool {
        CHECK([NSStoreTypeKey isEqual: @"NSStoreType"] && [NSStoreUUIDKey isEqual: @"NSStoreUUID"]);

        NSAttributeDescription *name = [[[NSAttributeDescription alloc] init] autorelease];
        [name setName: @"name"];
        [name setAttributeType: NSStringAttributeType];
        NSEntityDescription *entity = [[[NSEntityDescription alloc] init] autorelease];
        [entity setName: @"Entry"];
        [entity setManagedObjectClassName: @"NoSuchModule.Entry"];
        [entity setProperties: @[name]];
        NSManagedObjectModel *model = [[[NSManagedObjectModel alloc] init] autorelease];
        [model setEntities: @[entity]];
        NSPersistentStoreCoordinator *psc = [[[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel: model] autorelease];
        NSError *error = nil;
        CHECK([psc addPersistentStoreWithType: NSInMemoryStoreType configuration: nil URL: nil options: nil error: &error] != nil);
        NSManagedObjectContext *context = [[[NSManagedObjectContext alloc] init] autorelease];
        [context setPersistentStoreCoordinator: psc];
        NSManagedObject *entry = [NSEntityDescription insertNewObjectForEntityForName: @"Entry" inManagedObjectContext: context];
        [entry setValue: @"x" forKey: @"name"];
        CHECK([entry isMemberOfClass: [NSManagedObject class]] && [[entry valueForKey: @"name"] isEqual: @"x"]);
        CHECK([context save: &error]);

        [NSPersistentStoreCoordinator registerStoreClass: [OldKeysStore class] forStoreType: @"OldKeys"];
        NSPersistentStoreCoordinator *old = [[[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel: model] autorelease];
        error = nil;
        [old addPersistentStoreWithType: nil configuration: nil URL: [NSURL fileURLWithPath: @"/nonexistent/old-keys"] options: nil error: &error];
        // OldKeysStore was chosen and its load: ran
        CHECK(error != nil && [error code] == NSPersistentStoreOpenError);
    }
    if (failures == 0) puts("PASS");
    return failures;
}
