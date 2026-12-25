// CFLAGS: -framework Foundation -framework CoreData
#include <unistd.h>
#include <string.h>
// SPDX-License-Identifier: MIT
//
// Opening a compiled model package whose VersionInfo.plist has no NSManagedObjectModel_CurrentVersionName,
// as momc writes it for a model of one version (XcodeCloudKit's XcodeCloudCoreDataModel.momd has this
// layout). The one .mom in the package is the model. INFERRED: macOS behaves the same for a package
// with a single .mom; the layout was read off a data file, no Apple code was run.
// Also pins that the decoded graph of entities, properties and inverse relationships (a cycle) is
// complete, that a property is optional only where the archive says so, and that a store takes
// objects of the model. Usage: coredata-momd-no-version Model.momd (from make-fixture.py). Prints PASS
// when everything holds; the exit code is the number of failed checks.

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <CoreData/CoreData.h>
#include <stdio.h>
#include <dlfcn.h>

static int failures;
#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

// Prints the file the CoreData image was loaded from, to tell which build ran.
static void printCoreDataImage(void) {
    Dl_info info;
    void *symbol = (void *) &NSStoreTypeKey;
    void *method = (void *) class_getMethodImplementation(NSClassFromString(@"NSManagedObjectModel"), @selector(entities));
    printf("CoreData image: %s (symbol %p, method %p)\n",
           dladdr(symbol, &info) && info.dli_fname ? info.dli_fname :
           (dladdr(method, &info) && info.dli_fname ? info.dli_fname : "unknown"), symbol, method);
}

static int realMain(int argc, char **argv) {
    printCoreDataImage();
    if (argc != 2) return 99;
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSURL *url = [NSURL fileURLWithPath: [NSString stringWithUTF8String: argv[1]]];
        NSManagedObjectModel *model = [[[NSManagedObjectModel alloc] initWithContentsOfURL: url] autorelease];
        CHECK(model != nil);
        if (model == nil) { printf("FAIL: no model\n"); return 1; }

        NSEntityDescription *parent = [[model entitiesByName] objectForKey: @"Parent"];
        NSEntityDescription *child = [[model entitiesByName] objectForKey: @"Child"];
        CHECK([[model entities] count] == 2);
        CHECK(parent != nil && child != nil);
        CHECK([parent managedObjectModel] == model && [child managedObjectModel] == model);

        NSDictionary *attrs = [parent attributesByName];
        CHECK([[attrs objectForKey: @"title"] attributeType] == NSStringAttributeType);
        CHECK(![[attrs objectForKey: @"title"] isOptional]);
        CHECK([[attrs objectForKey: @"note"] isOptional]);
        CHECK([[[child attributesByName] objectForKey: @"when"] attributeType] == NSDateAttributeType);

        NSRelationshipDescription *children = [[parent relationshipsByName] objectForKey: @"children"];
        NSRelationshipDescription *owner = [[child relationshipsByName] objectForKey: @"owner"];
        CHECK([children entity] == parent && [owner entity] == child);
        CHECK([children destinationEntity] == child && [owner destinationEntity] == parent);
        CHECK([children inverseRelationship] == owner && [owner inverseRelationship] == children);
        CHECK([children isToMany] && ![owner isToMany]);
        CHECK([children isOptional] && ![owner isOptional]);
        CHECK([children deleteRule] == NSCascadeDeleteRule && [owner deleteRule] == NSNullifyDeleteRule);

        // a package with a second .mom has no sole model: the version cannot be told
        NSString *copy = [NSTemporaryDirectory() stringByAppendingPathComponent:
                [NSString stringWithFormat: @"momd-two-%d.momd", (int) getpid()]];
        CHECK([fm copyItemAtPath: [url path] toPath: copy error: NULL]);
        CHECK([fm copyItemAtPath: [[url path] stringByAppendingPathComponent: @"Model.mom"]
                          toPath: [copy stringByAppendingPathComponent: @"Other.mom"] error: NULL]);
        CHECK([[[NSManagedObjectModel alloc] initWithContentsOfURL: [NSURL fileURLWithPath: copy]] autorelease] == nil);
        [fm removeItemAtPath: copy error: NULL];

        NSPersistentStoreCoordinator *psc =
                [[[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel: model] autorelease];
        NSError *error = nil;
        CHECK([psc addPersistentStoreWithType: NSInMemoryStoreType configuration: nil URL: nil options: nil error: &error] != nil);
        NSManagedObjectContext *context = [[[NSManagedObjectContext alloc] init] autorelease];
        [context setPersistentStoreCoordinator: psc];

        NSFetchRequest *request = [NSFetchRequest fetchRequestWithEntityName: @"Parent"];
        NSArray *none = [context executeFetchRequest: request error: &error];
        CHECK(none != nil && [none count] == 0);

        NSManagedObject *p = [NSEntityDescription insertNewObjectForEntityForName: @"Parent" inManagedObjectContext: context];
        [p setValue: @"first" forKey: @"title"];
        NSManagedObject *c = [NSEntityDescription insertNewObjectForEntityForName: @"Child" inManagedObjectContext: context];
        [c setValue: [NSDate date] forKey: @"when"];
        [c setValue: p forKey: @"owner"];
        CHECK([context save: &error]);
        NSArray *found = [context executeFetchRequest: request error: &error];
        CHECK([found count] == 1 && [[[found objectAtIndex: 0] valueForKey: @"title"] isEqual: @"first"]);
        CHECK([[[found objectAtIndex: 0] valueForKey: @"children"] count] == 1);
        // the title is required, the note is not
        NSManagedObject *bad = [NSEntityDescription insertNewObjectForEntityForName: @"Parent" inManagedObjectContext: context];
        CHECK(![context save: &error]);
        [context deleteObject: bad];
        CHECK([context save: &error]);
    }
    if (failures == 0) puts("PASS");
    return failures;
}

static const unsigned char fixtureModel[] = {98,112,108,105,115,116,48,48,212,1,2,3,4,5,6,215,217,89,36,97,114,99,104,105,118,101,114,88,36,111,98,106,101,99,116,115,84,36,116,111,112,88,36,118,101,114,115,105,111,110,95,16,15,78,83,75,101,121,101,100,65,114,99,104,105,118,101,114,175,16,66,7,8,15,18,22,25,28,31,34,37,40,42,51,73,80,81,82,101,110,118,133,140,146,149,153,153,154,155,155,154,156,156,157,158,158,159,81,159,159,158,80,80,153,155,158,160,168,174,175,178,153,186,81,156,159,188,194,197,198,201,156,205,80,81,207,212,85,36,110,117,108,108,210,9,10,11,12,88,36,99,108,97,115,115,101,115,90,36,99,108,97,115,115,110,97,109,101,163,12,13,14,95,16,19,78,83,77,117,116,97,98,108,101,68,105,99,116,105,111,110,97,114,121,92,78,83,68,105,99,116,105,111,110,97,114,121,88,78,83,79,98,106,101,99,116,210,9,10,16,17,162,17,14,87,78,83,65,114,114,97,121,210,9,10,19,20,163,20,21,14,95,16,22,78,83,65,116,116,114,105,98,117,116,101,68,101,115,99,114,105,112,116,105,111,110,95,16,21,78,83,80,114,111,112,101,114,116,121,68,101,115,99,114,105,112,116,105,111,110,210,9,10,23,24,163,24,21,14,95,16,25,78,83,82,101,108,97,116,105,111,110,115,104,105,112,68,101,115,99,114,105,112,116,105,111,110,210,9,10,26,27,162,27,14,95,16,19,78,83,69,110,116,105,116,121,68,101,115,99,114,105,112,116,105,111,110,210,9,10,29,30,162,30,14,95,16,20,78,83,77,97,110,97,103,101,100,79,98,106,101,99,116,77,111,100,101,108,210,9,10,32,33,162,33,14,95,16,23,78,83,70,101,116,99,104,73,110,100,101,120,68,101,115,99,114,105,112,116,105,111,110,210,9,10,35,36,162,36,14,95,16,30,78,83,70,101,116,99,104,73,110,100,101,120,69,108,101,109,101,110,116,68,101,115,99,114,105,112,116,105,111,110,210,9,10,38,39,162,39,14,85,78,83,83,101,116,210,9,10,41,13,162,13,14,212,43,44,45,46,47,48,49,50,86,36,99,108,97,115,115,90,78,83,69,110,116,105,116,105,101,115,95,16,23,78,83,70,101,116,99,104,82,101,113,117,101,115,116,84,101,109,112,108,97,116,101,115,95,16,20,78,83,86,101,114,115,105,111,110,73,100,101,110,116,105,102,105,101,114,115,128,6,128,64,128,0,128,65,220,43,52,53,54,55,30,56,57,58,59,60,61,62,63,64,65,66,67,68,65,69,70,71,72,95,16,20,78,83,67,108,97,115,115,78,97,109,101,70,111,114,69,110,116,105,116,121,95,16,17,78,83,67,111,109,112,111,117,110,100,73,110,100,101,120,101,115,92,78,83,69,110,116,105,116,121,78,97,109,101,95,16,24,78,83,70,101,116,99,104,73,110,100,101,120,68,101,115,99,114,105,112,116,105,111,110,115,92,78,83,80,114,111,112,101,114,116,105,101,115,95,16,20,78,83,82,101,110,97,109,105,110,103,73,100,101,110,116,105,102,105,101,114,93,78,83,83,117,98,101,110,116,105,116,105,101,115,93,78,83,83,117,112,101,114,101,110,116,105,116,121,90,78,83,85,115,101,114,73,110,102,111,95,16,21,78,83,86,101,114,115,105,111,110,72,97,115,104,77,111,100,105,102,105,101,114,128,5,128,41,128,22,128,14,128,51,128,11,128,45,128,23,128,0,128,21,128,0,220,43,52,53,54,55,30,56,57,58,59,60,61,62,74,64,75,76,67,77,75,69,78,71,79,128,52,128,15,128,61,128,55,128,0,128,0,86,80,97,114,101,110,116,85,67,104,105,108,100,218,43,83,84,85,86,87,88,57,89,90,91,92,93,94,95,96,97,98,99,100,95,16,15,78,83,65,116,116,114,105,98,117,116,101,84,121,112,101,95,16,25,78,83,65,116,116,114,105,98,117,116,101,86,97,108,117,101,67,108,97,115,115,78,97,109,101,94,78,83,68,101,102,97,117,108,116,86,97,108,117,101,88,78,83,69,110,116,105,116,121,90,78,83,70,108,97,103,115,75,101,121,94,78,83,80,114,111,112,101,114,116,121,78,97,109,101,95,16,22,78,83,86,97,108,117,101,84,114,97,110,115,102,111,114,109,101,114,78,97,109,101,82,95,80,128,3,17,2,188,128,26,128,0,128,12,16,0,128,24,128,25,128,0,16,241,219,43,83,84,85,86,87,102,88,57,89,90,91,92,103,104,95,96,105,106,107,108,109,92,78,83,73,115,79,112,116,105,111,110,97,108,128,29,128,0,9,128,27,128,28,128,0,16,243,218,43,83,84,85,86,87,88,57,89,90,91,111,112,113,114,96,115,116,117,100,17,3,132,128,32,128,0,128,13,128,30,128,31,128,0,221,43,119,120,86,121,102,122,123,88,57,124,125,90,126,127,114,95,128,105,96,96,129,130,131,132,100,92,78,83,68,101,108,101,116,101,82,117,108,101,95,16,19,78,83,68,101,115,116,105,110,97,116,105,111,110,69,110,116,105,116,121,95,16,21,78,83,73,110,118,101,114,115,101,82,101,108,97,116,105,111,110,115,104,105,112,90,78,83,77,97,120,67,111,117,110,116,90,78,83,77,105,110,67,111,117,110,116,95,16,24,95,78,83,68,101,115,116,105,110,97,116,105,111,110,69,110,116,105,116,121,78,97,109,101,95,16,26,95,78,83,73,110,118,101,114,115,101,82,101,108,97,116,105,111,110,115,104,105,112,78,97,109,101,128,4,16,2,128,20,128,33,128,34,128,36,128,35,220,43,119,120,86,121,122,123,88,57,124,125,90,126,134,95,114,135,134,96,136,137,138,139,100,16,1,128,19,128,37,128,38,128,40,128,39,211,43,141,142,143,144,145,87,78,83,46,107,101,121,115,90,78,83,46,111,98,106,101,99,116,115,128,10,160,160,210,43,142,147,148,128,2,160,211,43,141,142,150,151,152,128,1,160,160,85,116,105,116,108,101,88,78,83,83,116,114,105,110,103,84,110,111,116,101,84,119,104,101,110,86,78,83,68,97,116,101,88,99,104,105,108,100,114,101,110,85,111,119,110,101,114,211,43,141,142,150,161,165,163,162,163,164,128,42,128,43,128,44,163,166,167,135,128,16,128,17,213,43,169,33,170,88,171,105,172,96,173,91,78,83,65,115,99,101,110,100,105,110,103,95,16,23,78,83,70,101,116,99,104,73,110,100,101,120,69,108,101,109,101,110,116,84,121,112,101,128,8,128,49,128,50,88,98,121,80,97,114,101,110,116,210,43,142,147,176,161,177,128,46,213,43,86,179,180,181,182,95,183,184,185,95,16,15,78,83,73,110,100,101,120,69,108,101,109,101,110,116,115,91,78,83,73,110,100,101,120,78,97,109,101,95,16,23,78,83,80,97,114,116,105,97,108,73,110,100,101,120,80,114,101,100,105,99,97,116,101,128,7,128,48,128,47,128,0,210,43,142,147,187,161,172,211,43,141,142,150,189,192,162,190,191,128,53,128,54,162,193,128,128,18,213,43,169,33,170,88,171,105,195,96,196,128,59,128,60,87,98,121,67,104,105,108,100,210,43,142,147,199,161,200,128,56,213,43,86,179,180,181,182,114,202,203,204,128,58,128,57,128,0,210,43,142,147,206,161,195,211,43,141,142,150,208,211,162,209,210,128,62,128,63,162,95,114,210,43,142,213,214,128,9,160,209,216,67,84,114,111,111,116,18,0,1,134,160,0,8,0,17,0,27,0,36,0,41,0,50,0,68,0,137,0,143,0,148,0,157,0,168,0,172,0,194,0,207,0,216,0,221,0,224,0,232,0,237,0,241,1,10,1,34,1,39,1,43,1,71,1,76,1,79,1,101,1,106,1,109,1,132,1,137,1,140,1,166,1,171,1,174,1,207,1,212,1,215,1,221,1,226,1,229,1,238,1,245,2,0,2,26,2,49,2,51,2,53,2,55,2,57,2,82,2,105,2,125,2,138,2,165,2,178,2,201,2,215,2,229,2,240,3,8,3,10,3,12,3,14,3,16,3,18,3,20,3,22,3,24,3,26,3,28,3,30,3,55,3,57,3,59,3,61,3,63,3,65,3,67,3,74,3,80,3,101,3,119,3,147,3,162,3,171,3,182,3,197,3,222,3,225,3,227,3,230,3,232,3,234,3,236,3,238,3,240,3,242,3,244,3,246,4,13,4,26,4,28,4,30,4,31,4,33,4,35,4,37,4,39,4,60,4,63,4,65,4,67,4,69,4,71,4,73,4,75,4,102,4,115,4,137,4,161,4,172,4,183,4,210,4,239,4,241,4,243,4,245,4,247,4,249,4,251,4,253,5,22,5,24,5,26,5,28,5,30,5,32,5,34,5,41,5,49,5,60,5,62,5,63,5,64,5,69,5,71,5,72,5,79,5,81,5,82,5,83,5,89,5,98,5,103,5,108,5,115,5,124,5,130,5,137,5,141,5,143,5,145,5,147,5,151,5,153,5,155,5,166,5,178,5,204,5,206,5,208,5,210,5,219,5,224,5,226,5,228,5,239,6,1,6,13,6,39,6,41,6,43,6,45,6,47,6,52,6,54,6,61,6,64,6,66,6,68,6,71,6,73,6,84,6,86,6,88,6,96,6,101,6,103,6,105,6,116,6,118,6,120,6,122,6,127,6,129,6,136,6,139,6,141,6,143,6,146,6,151,6,153,6,154,6,157,6,162,0,0,0,0,0,0,2,1,0,0,0,0,0,0,0,218,0,0,0,0,0,0,0,0,0,0,0,0,0,0,6,167};
static const unsigned char fixtureInfo[] = {98,112,108,105,115,116,48,48,210,1,2,3,6,95,16,37,78,83,77,97,110,97,103,101,100,79,98,106,101,99,116,77,111,100,101,108,95,86,101,114,115,105,111,110,67,104,101,99,107,115,117,109,115,95,16,34,78,83,77,97,110,97,103,101,100,79,98,106,101,99,116,77,111,100,101,108,95,86,101,114,115,105,111,110,72,97,115,104,101,115,209,4,5,85,77,111,100,101,108,84,65,65,65,65,209,4,7,210,8,9,10,11,85,67,104,105,108,100,86,80,97,114,101,110,116,79,16,32,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,79,16,32,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,8,13,53,90,93,99,104,107,112,118,125,160,0,0,0,0,0,0,1,1,0,0,0,0,0,0,0,12,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,195};

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent: [NSString stringWithFormat: @"momd-%d/Model.momd", getpid()]];
    if (![[NSFileManager defaultManager] createDirectoryAtPath: dir withIntermediateDirectories: YES attributes: nil error: NULL]) return 98;
    if (![[NSData dataWithBytes: fixtureModel length: sizeof fixtureModel] writeToFile: [dir stringByAppendingPathComponent: @"Model.mom"] atomically: NO]) return 97;
    if (![[NSData dataWithBytes: fixtureInfo length: sizeof fixtureInfo] writeToFile: [dir stringByAppendingPathComponent: @"VersionInfo.plist"] atomically: NO]) return 96;
    char *args[] = {"test", strdup([dir fileSystemRepresentation]), NULL};
    int r = realMain(2, args);
    [pool drain];
    return r;
}
