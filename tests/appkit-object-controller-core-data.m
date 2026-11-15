// NSObjectController, NSArrayController and NSTreeController in entity mode: the managed object context, the entity
// name, the fetch predicate, the default fetch request, fetchWithRequest:merge:error:, fetch: and the fetch at
// awakeFromNib. Stock applications set the context of a tree controller in code (Notes does in the awakeFromNib of
// its main window controller); before this the call was an unrecognized selector.
#import <AppKit/AppKit.h>
#import <CoreData/CoreData.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

static BOOL raises(void (^block)(void))
{
    @try
    {
        block();
    }
    @catch (NSException *exception)
    {
        return YES;
    }
    return NO;
}

@interface CountingTreeController : NSTreeController
@property (nonatomic) int prepareCalls;
@end

@implementation CountingTreeController
- (void)prepareContent
{
    self.prepareCalls++;
}
@end

// A coder that holds the keys an object controller reads and nothing else.
@interface KeyCoder : NSCoder
{
    NSDictionary *_values;
}
- (instancetype)initWithValues:(NSDictionary *)values;
@end

@implementation KeyCoder
- (instancetype)initWithValues:(NSDictionary *)values
{
    if ((self = [super init]))
        _values = [values retain];
    return self;
}
- (BOOL)allowsKeyedCoding { return YES; }
- (BOOL)containsValueForKey:(NSString *)key { return _values[key] != nil; }
- (id)decodeObjectForKey:(NSString *)key { return _values[key]; }
- (BOOL)decodeBoolForKey:(NSString *)key { return [_values[key] boolValue]; }
@end

static NSManagedObjectContext *makeContext(void)
{
    NSEntityDescription *folder = [[NSEntityDescription alloc] init];
    [folder setName:@"Folder"];
    NSEntityDescription *note = [[NSEntityDescription alloc] init];
    [note setName:@"Note"];
    for (NSEntityDescription *entity in @[ folder, note ])
    {
        NSAttributeDescription *name = [[NSAttributeDescription alloc] init];
        [name setName:@"name"];
        [name setAttributeType:NSStringAttributeType];
        [name setOptional:YES];
        [entity setProperties:@[ name ]];
    }
    NSManagedObjectModel *model = [[NSManagedObjectModel alloc] init];
    [model setEntities:@[ folder, note ]];
    NSPersistentStoreCoordinator *coordinator = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:model];
    NSError *error = nil;
    expect([coordinator addPersistentStoreWithType:NSInMemoryStoreType configuration:nil URL:nil options:nil error:&error] != nil,
           [NSString stringWithFormat:@"in-memory store: %@", error]);
    NSManagedObjectContext *context = [[NSManagedObjectContext alloc] init];
    [context setPersistentStoreCoordinator:coordinator];
    for (NSString *name in @[ @"Alpha", @"Beta", @"Gamma" ])
    {
        NSManagedObject *object = [NSEntityDescription insertNewObjectForEntityForName:@"Folder" inManagedObjectContext:context];
        [object setValue:name forKey:@"name"];
    }
    NSManagedObject *stray = [NSEntityDescription insertNewObjectForEntityForName:@"Note" inManagedObjectContext:context];
    [stray setValue:@"Stray" forKey:@"name"];
    return context;
}

static NSFetchRequest *folderRequest(NSManagedObjectContext *context, NSString *name)
{
    NSFetchRequest *request = [[[NSFetchRequest alloc] init] autorelease];
    [request setEntity:[NSEntityDescription entityForName:@"Folder" inManagedObjectContext:context]];
    if (name != nil)
        [request setPredicate:[NSPredicate predicateWithFormat:@"name == %@", name]];
    return request;
}

static NSArray *names(NSArray *objects)
{
    return [[objects valueForKey:@"name"] sortedArrayUsingSelector:@selector(compare:)];
}

int main(void)
{
    @autoreleasepool
    {
        NSManagedObjectContext *context = makeContext();
        NSArray *allFolders = @[ @"Alpha", @"Beta", @"Gamma" ];

        // Accessors.
        NSTreeController *tree = [[NSTreeController alloc] init];
        expect([tree managedObjectContext] == nil && [tree entityName] == nil && [tree fetchPredicate] == nil, @"a new controller has no entity mode state");
        expect(![tree usesLazyFetching], @"lazy fetching is off by default");
        [tree setManagedObjectContext:context];
        [tree setEntityName:@"Folder"];
        NSPredicate *notBeta = [NSPredicate predicateWithFormat:@"name != %@", @"Beta"];
        [tree setFetchPredicate:notBeta];
        [tree setUsesLazyFetching:YES];
        expect([tree managedObjectContext] == context, @"the managed object context is kept");
        expect([[tree entityName] isEqualToString:@"Folder"], @"the entity name is kept");
        expect([[tree fetchPredicate] isEqual:notBeta], @"the fetch predicate is kept");
        expect([tree usesLazyFetching], @"lazy fetching is kept");
        NSMutableString *mutableName = [NSMutableString stringWithString:@"Folder"];
        [tree setEntityName:mutableName];
        [mutableName setString:@"Note"];
        expect([[tree entityName] isEqualToString:@"Folder"], @"the entity name is copied");

        // The default fetch request.
        NSFetchRequest *request = [tree defaultFetchRequest];
        expect([[[request entity] name] isEqualToString:@"Folder"], @"the default request is for the entity name");
        expect([[request predicate] isEqual:notBeta], @"the default request carries the fetch predicate");
        NSTreeController *bare = [[NSTreeController alloc] init];
        expect(raises(^{ (void)[bare defaultFetchRequest]; }), @"no context and no entity name: the default request raises");
        [bare setManagedObjectContext:context];
        expect(raises(^{ (void)[bare defaultFetchRequest]; }), @"no entity name: the default request raises");
        [bare setEntityName:@"NoSuchEntity"];
        expect(raises(^{ (void)[bare defaultFetchRequest]; }), @"an entity the model does not have: the default request raises");

        // fetchWithRequest:merge:error: on a tree controller: the content is the array of fetched objects.
        NSError *error = nil;
        expect([tree fetchWithRequest:nil merge:NO error:&error], [NSString stringWithFormat:@"fetch failed: %@", error]);
        expect([[tree content] isKindOfClass:[NSArray class]], @"a tree controller's content is an array");
        expect([names([tree content]) isEqualToArray:(@[ @"Alpha", @"Gamma" ])], @"the fetch predicate filters the content");
        expect([[[tree arrangedObjects] childNodes] count] == 2, @"the arranged tree has a node for each fetched object");

        // An explicit request wins over the default one; merge:NO replaces the content.
        NSFetchRequest *all = folderRequest(context, nil);
        expect([tree fetchWithRequest:all merge:NO error:&error], @"explicit fetch");
        expect([names([tree content]) isEqualToArray:allFolders], @"an explicit request is not filtered by the fetch predicate");
        NSFetchRequest *onlyGamma = folderRequest(context, @"Gamma");
        expect([tree fetchWithRequest:onlyGamma merge:NO error:&error], @"narrow fetch");
        expect([names([tree content]) isEqualToArray:(@[ @"Gamma" ])], @"merge:NO replaces the content");

        // merge:YES keeps the content and adds the objects it does not hold.
        NSFetchRequest *onlyAlpha = folderRequest(context, @"Alpha");
        expect([tree fetchWithRequest:onlyAlpha merge:YES error:&error], @"merge fetch");
        expect([names([tree content]) isEqualToArray:(@[ @"Alpha", @"Gamma" ])], @"merge:YES adds to the content");
        expect([tree fetchWithRequest:all merge:YES error:&error], @"merge fetch of all");
        expect([[tree content] count] == 3, @"merge:YES does not hold an object twice");

        // The same for an array controller.
        NSArrayController *array = [[NSArrayController alloc] init];
        [array setManagedObjectContext:context];
        [array setEntityName:@"Folder"];
        expect([array fetchWithRequest:nil merge:NO error:&error], @"array controller fetch");
        expect([names([array arrangedObjects]) isEqualToArray:allFolders], @"an array controller arranges the fetched objects");

        // No context: fetchWithRequest raises.
        NSArrayController *noContext = [[NSArrayController alloc] init];
        expect(raises(^{ [noContext fetchWithRequest:all merge:NO error:NULL]; }), @"no context: fetchWithRequest raises");

        // A controller with one content object takes the one fetched object and refuses several.
        NSObjectController *single = [[NSObjectController alloc] initWithContent:nil];
        [single setManagedObjectContext:context];
        [single setEntityName:@"Folder"];
        expect([single fetchWithRequest:onlyGamma merge:NO error:&error], @"single fetch");
        expect([[[single content] valueForKey:@"name"] isEqualToString:@"Gamma"], @"the one fetched object is the content");
        expect(raises(^{ [single fetchWithRequest:all merge:NO error:NULL]; }), @"several fetched objects for one content object raise");

        // fetch: is deferred to the next run loop iteration and raises at once without a context.
        NSTreeController *deferred = [[NSTreeController alloc] init];
        [deferred setManagedObjectContext:context];
        [deferred setEntityName:@"Folder"];
        [deferred fetch:nil];
        expect([[deferred content] count] == 0, @"fetch: does not fetch before the run loop turns");
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
        expect([names([deferred content]) isEqualToArray:allFolders], @"fetch: fetches in the next run loop iteration");
        expect(raises(^{ [noContext fetch:nil]; }), @"no context: fetch: raises");

        // awakeFromNib: with automaticallyPreparesContent and a context the content is fetched; without a context
        // prepareContent runs.
        CountingTreeController *awake = [[CountingTreeController alloc] init];
        [awake setAutomaticallyPreparesContent:YES];
        [awake awakeFromNib];
        expect(awake.prepareCalls == 1, @"no context: awakeFromNib prepares the content");
        [awake setManagedObjectContext:context];
        [awake setEntityName:@"Folder"];
        [awake awakeFromNib];
        expect(awake.prepareCalls == 1, @"a context: awakeFromNib does not call prepareContent");
        expect([names([awake content]) isEqualToArray:allFolders], @"a context: awakeFromNib fetches the content");
        CountingTreeController *quiet = [[CountingTreeController alloc] init];
        [quiet setManagedObjectContext:context];
        [quiet setEntityName:@"Folder"];
        [quiet awakeFromNib];
        expect(quiet.prepareCalls == 0 && [[quiet content] count] == 0, @"automaticallyPreparesContent off: awakeFromNib does nothing");

        // The entity name and fetch predicate come from the nib.
        KeyCoder *coder = [[KeyCoder alloc] initWithValues:@{ @"NSEntityName" : @"Folder", @"NSFetchPredicate" : notBeta }];
        NSTreeController *decoded = [[NSTreeController alloc] initWithCoder:coder];
        expect([[decoded entityName] isEqualToString:@"Folder"] && [[decoded fetchPredicate] isEqual:notBeta], @"the nib's entity name and fetch predicate are read");

        NSLog(@"PASS: object controller entity mode");
    }
    return 0;
}
