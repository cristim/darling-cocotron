// CFLAGS: -framework Foundation -framework CoreData
// SPDX-License-Identifier: MIT
//
// -destroyPersistentStoreAtURL: and -replacePersistentStoreAtURL:: the store files go and come, a replacement that
// cannot be made keeps the destination, symbolic links are followed and -wal and -shm go with the store. Prints
// PASS when everything holds; the exit code is the number of failed checks.

#include <sys/stat.h>
#include <unistd.h>
#import <Foundation/Foundation.h>
#import <CoreData/CoreData.h>
#include <stdio.h>

static int failures;
#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

int main(void) {
    @autoreleasepool {
        // destroy and replace: the SQLite files go and come
        NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent: [NSString stringWithFormat: @"cd-additions-%d", (int) getpid()]];
        NSFileManager *fm = [NSFileManager defaultManager];
        [fm createDirectoryAtPath: dir withIntermediateDirectories: YES attributes: nil error: NULL];
        NSString *a = [dir stringByAppendingPathComponent: @"a.sqlite"], *b = [dir stringByAppendingPathComponent: @"b.sqlite"];
        [@"A" writeToFile: a atomically: NO encoding: NSUTF8StringEncoding error: NULL];
        [@"A-wal" writeToFile: [a stringByAppendingString: @"-wal"] atomically: NO encoding: NSUTF8StringEncoding error: NULL];
        [@"B" writeToFile: b atomically: NO encoding: NSUTF8StringEncoding error: NULL];
        NSManagedObjectModel *model = [[[NSManagedObjectModel alloc] init] autorelease];
        NSEntityDescription *thing = [[[NSEntityDescription alloc] init] autorelease];
        [thing setName: @"Thing"];
        [model setEntities: @[thing]];
        NSError *error = nil;
        NSPersistentStoreCoordinator *psc = [[[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel: model] autorelease];
        CHECK([psc replacePersistentStoreAtURL: [NSURL fileURLWithPath: b] destinationOptions: nil
                withPersistentStoreFromURL: [NSURL fileURLWithPath: a] sourceOptions: nil storeType: NSSQLiteStoreType error: &error]);
        CHECK([[NSString stringWithContentsOfFile: b encoding: NSUTF8StringEncoding error: NULL] isEqual: @"A"]);
        CHECK([fm fileExistsAtPath: [b stringByAppendingString: @"-wal"]]);
        CHECK([psc destroyPersistentStoreAtURL: [NSURL fileURLWithPath: a] withType: NSSQLiteStoreType options: nil error: &error]);
        CHECK(![fm fileExistsAtPath: a] && ![fm fileExistsAtPath: [a stringByAppendingString: @"-wal"]]);
        // the same file as source and destination is refused and kept
        error = nil;
        CHECK(![psc replacePersistentStoreAtURL: [NSURL fileURLWithPath: b] destinationOptions: nil
                withPersistentStoreFromURL: [NSURL fileURLWithPath: b] sourceOptions: nil storeType: NSSQLiteStoreType error: &error] && error != nil);
        CHECK([fm fileExistsAtPath: b]);
        // a directory at the store's path is not removed
        NSString *folder = [dir stringByAppendingPathComponent: @"folder.sqlite"];
        [fm createDirectoryAtPath: folder withIntermediateDirectories: YES attributes: nil error: NULL];
        [@"keep" writeToFile: [folder stringByAppendingPathComponent: @"f"] atomically: NO encoding: NSUTF8StringEncoding error: NULL];
        error = nil;
        CHECK(![psc destroyPersistentStoreAtURL: [NSURL fileURLWithPath: folder] withType: NSSQLiteStoreType options: nil error: &error] && error != nil);
        CHECK([fm fileExistsAtPath: [folder stringByAppendingPathComponent: @"f"]]);
        // destroying a store that is added removes it from the coordinator first
        NSError *addError = nil;
        NSString *c = [dir stringByAppendingPathComponent: @"c.sqlite"];
        NSPersistentStore *added = [psc addPersistentStoreWithType: NSSQLiteStoreType configuration: nil URL: [NSURL fileURLWithPath: c]
                                                           options: nil error: &addError];
        CHECK(added != nil);
        if (added != nil) {
            CHECK([[psc persistentStores] count] == 1);
            CHECK([psc destroyPersistentStoreAtURL: [NSURL fileURLWithPath: c] withType: NSSQLiteStoreType options: nil error: &error]);
            CHECK([[psc persistentStores] count] == 0 && ![fm fileExistsAtPath: c]);
        }
        // a missing source fails before the destination is touched; the destination keeps all its files
        NSString *missing = [dir stringByAppendingPathComponent: @"missing.sqlite"];
        NSString *d = [dir stringByAppendingPathComponent: @"d.sqlite"];
        [@"D" writeToFile: d atomically: NO encoding: NSUTF8StringEncoding error: NULL];
        [@"D-wal" writeToFile: [d stringByAppendingString: @"-wal"] atomically: NO encoding: NSUTF8StringEncoding error: NULL];
        error = nil;
        CHECK(![psc replacePersistentStoreAtURL: [NSURL fileURLWithPath: d] destinationOptions: nil
                withPersistentStoreFromURL: [NSURL fileURLWithPath: missing] sourceOptions: nil storeType: NSSQLiteStoreType error: &error] && error != nil);
        CHECK([[NSString stringWithContentsOfFile: d encoding: NSUTF8StringEncoding error: NULL] isEqual: @"D"]);
        CHECK([fm fileExistsAtPath: [d stringByAppendingString: @"-wal"]]);
        // a replacement that succeeds leaves no temporary file, and drops the destination's -wal that the source lacks
        NSString *e = [dir stringByAppendingPathComponent: @"e.sqlite"];
        [@"E" writeToFile: e atomically: NO encoding: NSUTF8StringEncoding error: NULL];
        CHECK([psc replacePersistentStoreAtURL: [NSURL fileURLWithPath: d] destinationOptions: nil
                withPersistentStoreFromURL: [NSURL fileURLWithPath: e] sourceOptions: nil storeType: NSSQLiteStoreType error: &error]);
        CHECK([[NSString stringWithContentsOfFile: d encoding: NSUTF8StringEncoding error: NULL] isEqual: @"E"]);
        CHECK(![fm fileExistsAtPath: [d stringByAppendingString: @"-wal"]]);
        for (NSString *name in [fm contentsOfDirectoryAtPath: dir error: NULL])
            CHECK(![name hasPrefix: @".replace"]);
        // a source that is a symbolic link (absolute) is copied as the store it points to, not as a link
        NSString *real = [dir stringByAppendingPathComponent: @"real.sqlite"], *link = [dir stringByAppendingPathComponent: @"link.sqlite"];
        NSString *g = [dir stringByAppendingPathComponent: @"g.sqlite"];
        [@"R" writeToFile: real atomically: NO encoding: NSUTF8StringEncoding error: NULL];
        [@"R-wal" writeToFile: [real stringByAppendingString: @"-wal"] atomically: NO encoding: NSUTF8StringEncoding error: NULL];   // beside the target, not the link
        CHECK(symlink([real fileSystemRepresentation], [link fileSystemRepresentation]) == 0);
        CHECK([psc replacePersistentStoreAtURL: [NSURL fileURLWithPath: g] destinationOptions: nil
                withPersistentStoreFromURL: [NSURL fileURLWithPath: link] sourceOptions: nil storeType: NSSQLiteStoreType error: &error]);
        struct stat st;
        CHECK(lstat([g fileSystemRepresentation], &st) == 0 && S_ISREG(st.st_mode));
        CHECK([[NSString stringWithContentsOfFile: g encoding: NSUTF8StringEncoding error: NULL] isEqual: @"R"]);
        CHECK([[NSString stringWithContentsOfFile: [g stringByAppendingString: @"-wal"] encoding: NSUTF8StringEncoding error: NULL] isEqual: @"R-wal"]);
        [fm removeItemAtPath: dir error: NULL];

    }
    if (failures == 0) puts("PASS");
    return failures;
}
