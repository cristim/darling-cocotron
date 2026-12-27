// CFLAGS: -fobjc-arc -framework Foundation -framework CoreData
// Attributes of NSUUIDAttributeType in the SQLite, XML and in-memory stores. Public API only.
// This test passes on macOS 26.7.3. Not checked, because Darling differs: in a saved SQLite store macOS matches a
// UUID string in a predicate, raises for NSData in one and leaves nil values out of "!="; it sorts fetches by the
// UUID; SQLite takes a string as the default of a UUID attribute and reads a UUID back; a batch update whose
// expression gives nil writes it even into a non-optional attribute.
#import <CoreData/CoreData.h>
#include <stdio.h>
#include <unistd.h>
#include <execinfo.h>
#include <signal.h>

static int failures;
#define T printf("trace %s %d\n", __func__, __LINE__)
static void crashed(int sig) {
    void *frames[64];
    char head[] = "CRASH signal 00\n";
    head[13] += sig / 10, head[14] += sig % 10;
    write(1, head, sizeof(head) - 1);
    backtrace_symbols_fd(frames, backtrace(frames, 64), 1);
    _exit(128 + sig);
}
#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

@interface UUIDItem : NSManagedObject
@property (nonatomic, retain) NSUUID *uuid;
@end
@implementation UUIDItem
@dynamic uuid;
@end

static NSUUID *first, *second, *fallback;

static NSAttributeDescription *attribute(NSString *name, NSAttributeType type, BOOL optional, id value) {
    T; NSAttributeDescription *a = [NSAttributeDescription new];
    T; a.name = name;
    T; a.attributeType = type;
    T; a.optional = optional;
    T; a.defaultValue = value;
    T; return a;
}

static NSManagedObjectModel *model(void) {
    T; NSEntityDescription *entity = [NSEntityDescription new];
    T; entity.name = @"Item";
    T; entity.managedObjectClassName = @"UUIDItem";
    T; entity.properties = @[ attribute(@"name", NSStringAttributeType, YES, nil), attribute(@"uuid", NSUUIDAttributeType, YES, nil),
                           attribute(@"preset", NSUUIDAttributeType, NO, fallback) ];
    T; NSManagedObjectModel *m = [NSManagedObjectModel new];
    T; m.entities = @[ entity ];
    T; return m;
}

static NSManagedObjectContext *context(NSPersistentStoreCoordinator *coordinator) {
    T; NSManagedObjectContext *c = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    T; c.persistentStoreCoordinator = coordinator;
    T; return c;
}

static NSPersistentStoreCoordinator *openStore(NSManagedObjectModel *m, NSString *type, NSURL *url) {
    T; NSPersistentStoreCoordinator *coordinator = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:m];
    T; NSError *error = nil;
    T; if (![coordinator addPersistentStoreWithType:type configuration:nil URL:url options:nil error:&error]) {
        T; printf("FAIL no %s store: %ld\n", type.UTF8String, (long)error.code);
        T; failures++;
        T; return nil;
    }
    T; return coordinator;
}

static NSArray *fetch(NSManagedObjectContext *c, NSString *format, id argument) {
    T; NSFetchRequest *request = [NSFetchRequest fetchRequestWithEntityName:@"Item"];
    T; if (format)
        request.predicate = [NSPredicate predicateWithFormat:format argumentArray:argument ? @[ argument ] : @[]];
    T; request.sortDescriptors = @[ [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES] ];
    T; NSError *error = nil;
    T; NSArray *found = [c executeFetchRequest:request error:&error];
    T; CHECK(found != nil);
    T; return found;
}

static NSArray *names(NSManagedObjectContext *c, NSString *format, id argument) {
    T; return [fetch(c, format, argument) valueForKey:@"name"];
}

static BOOL raises(void (^block)(void)) {
    T; @try {
        T; block();
    } @catch (NSException *exception) {
        T; return [exception.name isEqual:NSInvalidArgumentException];
    }
    T; return NO;
}

static void checkPredicates(NSManagedObjectContext *c, BOOL stringNeverMatches) {
    T; CHECK([names(c, @"uuid == %@", first) isEqual:@[ @"a" ]]);
    T; CHECK([names(c, @"uuid > %@", first) isEqual:@[ @"b" ]]);
    T; CHECK([names(c, @"uuid IN %@", @[ first, second ]) isEqual:(@[ @"a", @"b" ])]);
    T; CHECK([names(c, @"uuid == nil", nil) isEqual:@[ @"c" ]]);
    T; CHECK([names(c, @"uuid != nil", nil) isEqual:(@[ @"a", @"b" ])]);
    T; if (stringNeverMatches) {
        T; CHECK([names(c, @"uuid != %@", first) isEqual:(@[ @"b", @"c" ])]);
        T; CHECK([names(c, @"uuid == %@", first.UUIDString) isEqual:@[]]);
    }
}

static NSBatchUpdateRequest *batchUpdate(NSString *key, id value) {
    T; NSBatchUpdateRequest *request = [NSBatchUpdateRequest batchUpdateRequestWithEntityName:@"Item"];
    T; request.propertiesToUpdate = @{key : value};
    T; request.resultType = NSUpdatedObjectsCountResultType;
    T; return request;
}

static void checkBatchValue(NSURL *url, NSString *key, id value, id expected) {
    T; NSManagedObjectContext *c = context(openStore(model(), NSSQLiteStoreType, url));
    T; NSError *error = nil;
    T; NSBatchUpdateResult *result = (NSBatchUpdateResult *)[c executeRequest:batchUpdate(key, value) error:&error];
    T; CHECK([result.result isEqual:@3]);
    T; for (NSManagedObject *item in fetch(context(openStore(model(), NSSQLiteStoreType, url)), nil, nil))
        CHECK(expected ? [[item valueForKey:key] isEqual:expected] : [item valueForKey:key] == nil);
}

static void checkBatchUpdates(NSURL *url) {
    T; NSString *string = second.UUIDString;
    T; checkBatchValue(url, @"uuid", first, first);
    T; checkBatchValue(url, @"uuid", string, second);
    T; checkBatchValue(url, @"uuid", [NSExpression expressionForConstantValue:first], first);
    T; checkBatchValue(url, @"uuid", [NSExpression expressionForConstantValue:string], second);
    T; checkBatchValue(url, @"uuid", [NSExpression expressionForKeyPath:@"preset"], fallback);
    T; checkBatchValue(url, @"uuid", [NSNull null], nil);
    T; checkBatchValue(url, @"uuid", first, first);
    T; checkBatchValue(url, @"uuid", [NSExpression expressionForConstantValue:nil], nil);
    T; NSManagedObjectContext *c = context(openStore(model(), NSSQLiteStoreType, url));
    T; for (id wrong in @[ @"junk", [NSData dataWithBytes:"0123456789abcdef" length:16], @5 ])
        CHECK(raises(^{ [c executeRequest:batchUpdate(@"uuid", wrong) error:NULL]; }));
    T; CHECK(raises(^{ [c executeRequest:batchUpdate(@"preset", [NSNull null]) error:NULL]; }));

    // the expression reads what the other key had before the update
    NSBatchUpdateRequest *both = batchUpdate(@"preset", first);
    T; both.propertiesToUpdate = @{@"preset" : first, @"uuid" : [NSExpression expressionForKeyPath:@"preset"]};
    T; CHECK([[(NSBatchUpdateResult *)[c executeRequest:both error:NULL] result] isEqual:@3]);
    T; for (NSManagedObject *item in fetch(context(openStore(model(), NSSQLiteStoreType, url)), nil, nil))
        CHECK([[item valueForKey:@"preset"] isEqual:first] && [[item valueForKey:@"uuid"] isEqual:fallback]);
}

static void checkStore(NSString *type) {
    T; BOOL memory = [type isEqual:NSInMemoryStoreType], sqlite = [type isEqual:NSSQLiteStoreType];
    T; NSURL *url = memory ? nil : [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"cd-uuid-%d-%@", getpid(), type]]];
    T; if (url)
        [[NSFileManager defaultManager] removeItemAtURL:url error:NULL];
    T; NSPersistentStoreCoordinator *coordinator = openStore(model(), type, url);
    T; if (!coordinator)
        return;
    T; NSManagedObjectContext *c = context(coordinator);
    T; NSMutableArray *items = [NSMutableArray array];
    T; for (NSString *name in @[ @"a", @"b", @"c" ]) {
        T; UUIDItem *item = [NSEntityDescription insertNewObjectForEntityForName:@"Item" inManagedObjectContext:c];
        T; [item setValue:name forKey:@"name"];
        T; CHECK([[item valueForKey:@"preset"] isEqual:fallback]);
        T; [items addObject:item];
    }
    T; UUIDItem *a = items[0], *b = items[1], *last = items[2];
    T; [a setValue:first forKey:@"uuid"];
    T; b.uuid = second;
    T; CHECK([b.uuid isEqual:second] && [[b valueForKey:@"uuid"] isEqual:second]);

    T; for (id wrong in @[ first.UUIDString, [NSData dataWithBytes:"0123456789abcdef" length:16], @5 ]) {
        T; CHECK(raises(^{ [last setValue:wrong forKey:@"uuid"]; }));
        T; CHECK(raises(^{ last.uuid = wrong; }));
        T; id value = wrong;
        T; CHECK([last validateValue:&value forKey:@"uuid" error:NULL]);
    }
    T; CHECK(last.uuid == nil);
    T; last.uuid = first;
    T; [last setValue:[NSNull null] forKey:@"uuid"];
    T; CHECK([last valueForKey:@"uuid"] == nil);
    T; checkPredicates(c, YES);
    T; NSError *error = nil;
    T; CHECK([c save:&error]);

    T; NSManagedObjectContext *again = context(memory ? coordinator : openStore(model(), type, url));
    T; if (!again.persistentStoreCoordinator)
        return;
    T; NSArray *found = fetch(again, nil, nil);
    T; CHECK(found.count == 3);
    T; if (found.count != 3)
        return;
    T; CHECK([[found[0] valueForKey:@"uuid"] isKindOfClass:[NSUUID class]]);
    T; CHECK([[found[0] valueForKey:@"uuid"] isEqual:first] && [[found[1] valueForKey:@"uuid"] isEqual:second]);
    T; CHECK([found[2] valueForKey:@"uuid"] == nil && [[found[2] valueForKey:@"preset"] isEqual:fallback]);
    T; checkPredicates(again, !sqlite);

    T; NSFetchRequest *request = [NSFetchRequest fetchRequestWithEntityName:@"Item"];
    T; request.resultType = NSDictionaryResultType;
    T; request.propertiesToFetch = @[ @"uuid" ];
    T; request.predicate = [NSPredicate predicateWithFormat:@"name == 'b'"];
    T; CHECK([[again executeFetchRequest:request error:&error] isEqual:@[ @{@"uuid" : second} ]]);

    T; [found[0] setValue:nil forKey:@"uuid"];
    T; CHECK([again save:&error]);
    T; NSManagedObjectContext *third = context(memory ? coordinator : openStore(model(), type, url));
    T; CHECK([names(third, @"uuid == nil", nil) isEqual:(@[ @"a", @"c" ])]);
    T; if (sqlite)
        checkBatchUpdates(url);
    T; if (url)
        [[NSFileManager defaultManager] removeItemAtURL:url error:NULL];
}

static void checkModel(void) {
    T; NSAttributeDescription *uuid = attribute(@"uuid", NSUUIDAttributeType, YES, nil);
    T; CHECK(NSUUIDAttributeType == 1100);
    T; CHECK([uuid.attributeValueClassName isEqual:@"NSUUID"]);
    T; CHECK(![uuid.versionHash isEqual:attribute(@"uuid", NSStringAttributeType, YES, nil).versionHash]);

    T; NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:model() requiringSecureCoding:NO error:NULL];
    T; NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingFromData:archive error:NULL];
    T; unarchiver.requiresSecureCoding = NO;
    T; NSManagedObjectModel *back = [unarchiver decodeObjectForKey:NSKeyedArchiveRootObjectKey];
    T; NSDictionary *attributes = [back.entitiesByName[@"Item"] attributesByName];
    T; CHECK([attributes[@"uuid"] attributeType] == NSUUIDAttributeType);
    T; CHECK([[attributes[@"uuid"] attributeValueClassName] isEqual:@"NSUUID"]);
    T; CHECK([[attributes[@"preset"] defaultValue] isEqual:fallback]);
    T; CHECK([back.entityVersionHashesByName isEqual:model().entityVersionHashesByName]);
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    static char stack[65536];
    stack_t alternate = { .ss_sp = stack, .ss_size = sizeof(stack) };
    sigaltstack(&alternate, NULL);
    struct sigaction action = { .sa_handler = crashed, .sa_flags = SA_ONSTACK };
    sigaction(SIGSEGV, &action, NULL);
    sigaction(SIGBUS, &action, NULL);
    T; @autoreleasepool {
        T; first = [[NSUUID alloc] initWithUUIDString:@"11111111-1111-1111-1111-111111111111"];
        T; second = [[NSUUID alloc] initWithUUIDString:@"22222222-ABCD-2222-2222-222222222222"];
        T; fallback = [[NSUUID alloc] initWithUUIDString:@"33333333-3333-3333-3333-333333333333"];
        T; for (NSString *type in @[ NSSQLiteStoreType, NSXMLStoreType, NSInMemoryStoreType ]) {
            T; @try {
                T; checkStore(type);
            } @catch (NSException *exception) {
                T; printf("FAIL %s: %s\n", type.UTF8String, exception.description.UTF8String);
                T; failures++;
            }
        }
        T; checkModel();
    }
    T; if (!failures)
        printf("PASS\n");
    T; return failures;
}
