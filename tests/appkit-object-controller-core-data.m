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

@interface CountingRequestTreeController : NSTreeController
@property (nonatomic) int requests;
@end

@implementation CountingRequestTreeController
- (NSFetchRequest *)defaultFetchRequest
{
    self.requests++;
    return [super defaultFetchRequest];
}
@end

@interface CountingTreeController : NSTreeController
@property (nonatomic) int prepareCalls;
@end

@implementation CountingTreeController
- (void)prepareContent
{
    self.prepareCalls++;
}
@end

// A context over a model with two entities and a few dictionaries standing for managed objects: this tree's CoreData has no
// programmatic model builder, and what is under test is how the controller builds and runs the request.
@interface FakeContext : NSManagedObjectContext
{
    NSPersistentStoreCoordinator *_fakeCoordinator;
    NSArray *_rows;
}
@property (nonatomic) BOOL failNextFetch;
@property (nonatomic) int fetches;
- (instancetype)initFake;
@end

@implementation FakeContext
- (instancetype)initFake
{
    if ((self = [super init]))
    {
        NSEntityDescription *folder = [[NSEntityDescription alloc] init];
        [folder setName:@"Folder"];
        NSEntityDescription *note = [[NSEntityDescription alloc] init];
        [note setName:@"Note"];
        NSManagedObjectModel *model = [[NSManagedObjectModel alloc] init];
        [model setEntities:@[ folder, note ]];
        _fakeCoordinator = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:model];
        NSMutableArray *rows = [NSMutableArray array];
        for (NSString *name in @[ @"Alpha", @"Beta", @"Gamma" ])
            [rows addObject:[@{ @"entity" : @"Folder", @"name" : name } mutableCopy]];
        [rows addObject:[@{ @"entity" : @"Note", @"name" : @"Stray" } mutableCopy]];
        _rows = [rows retain];
    }
    return self;
}
- (NSPersistentStoreCoordinator *)persistentStoreCoordinator { return _fakeCoordinator; }
- (NSArray *)executeFetchRequest:(NSFetchRequest *)request error:(NSError **)error
{
    self.fetches++;
    if (self.failNextFetch)
    {
        self.failNextFetch = NO;
        if (error != NULL)
            *error = [NSError errorWithDomain:@"FakeContext" code:7 userInfo:nil];
        return nil;
    }
    NSPredicate *entity = [NSPredicate predicateWithFormat:@"entity == %@", [[request entity] name]];
    NSArray *rows = [_rows filteredArrayUsingPredicate:entity];
    return [request predicate] != nil ? [rows filteredArrayUsingPredicate:[request predicate]] : rows;
}
@end

static NSManagedObjectContext *makeContext(void)
{
    return [[FakeContext alloc] initFake];
}

// A fetch that must work: a raise or a NO is reported as a FAIL line, not left to crash the test.
static BOOL fetched(NSObjectController *controller, NSFetchRequest *request, BOOL merge)
{
    NSError *error = nil;
    BOOL ok = NO;
    @try
    {
        ok = [controller fetchWithRequest:request merge:merge error:&error];
    }
    @catch (NSException *exception)
    {
        expect(NO, [NSString stringWithFormat:@"%@ fetch raised: %@", [controller class], [exception reason]]);
    }
    return ok;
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
        expect([tree respondsToSelector:@selector(setManagedObjectContext:)], @"NSTreeController answers setManagedObjectContext:");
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

        // GUESS (inference tier): fetchWithRequest:merge:error: on a tree controller: the content is the array of fetched objects.
        NSError *error = nil;
        expect(fetched(tree, nil, NO), @"fetch with the default request");
        expect([[tree content] isKindOfClass:[NSArray class]], @"a tree controller's content is an array");
        expect([names([tree content]) isEqualToArray:(@[ @"Alpha", @"Gamma" ])], @"the fetch predicate filters the content");
        expect([[[tree arrangedObjects] childNodes] count] == 2, @"the arranged tree has a node for each fetched object");

        // An explicit request wins over the default one; merge:NO replaces the content.
        NSFetchRequest *all = folderRequest(context, nil);
        expect(fetched(tree, all, NO), @"explicit fetch");
        expect([names([tree content]) isEqualToArray:allFolders], @"an explicit request is not filtered by the fetch predicate");
        NSFetchRequest *onlyGamma = folderRequest(context, @"Gamma");
        expect(fetched(tree, onlyGamma, NO), @"narrow fetch");
        expect([names([tree content]) isEqualToArray:(@[ @"Gamma" ])], @"merge:NO replaces the content");

        // merge:YES keeps the content and adds the objects it does not hold.
        NSFetchRequest *onlyAlpha = folderRequest(context, @"Alpha");
        expect(fetched(tree, onlyAlpha, YES), @"merge fetch");
        expect([names([tree content]) isEqualToArray:(@[ @"Alpha", @"Gamma" ])], @"merge:YES adds to the content");
        expect(fetched(tree, all, YES), @"merge fetch of all");
        expect([[tree content] count] == 3, @"merge:YES does not hold an object twice");

        // merge:YES keeps content that is not an array: a set (a to-many relationship) or a single root object.
        NSDictionary *stray = @{ @"entity" : @"Folder", @"name" : @"Zeta" };
        NSTreeController *setContent = [[NSTreeController alloc] init];
        [setContent setManagedObjectContext:context];
        [setContent setEntityName:@"Folder"];
        [setContent setContent:[NSSet setWithObject:stray]];
        expect(fetched(setContent, onlyGamma, YES), @"merge into set content");
        expect([[setContent content] isKindOfClass:[NSArray class]], @"merge into set content gives an array");
        for (id row in [setContent content])
            expect([row isKindOfClass:[NSDictionary class]], @"merge:YES unpacks the set content into its objects");
        expect([names([setContent content]) isEqualToArray:(@[ @"Gamma", @"Zeta" ])], @"merge:YES keeps the objects of set content");
        NSTreeController *rootContent = [[NSTreeController alloc] init];
        [rootContent setManagedObjectContext:context];
        [rootContent setEntityName:@"Folder"];
        [rootContent setContent:stray];
        expect(fetched(rootContent, onlyGamma, YES), @"merge into single root content");
        expect([[rootContent content] isKindOfClass:[NSArray class]], @"merge into a single root gives an array");
        expect([names([rootContent content]) isEqualToArray:(@[ @"Gamma", @"Zeta" ])], @"merge:YES keeps a single root object");

        // merge:YES into a controller with no content just takes the fetched objects.
        NSTreeController *empty = [[NSTreeController alloc] init];
        [empty setManagedObjectContext:context];
        [empty setEntityName:@"Folder"];
        expect(fetched(empty, onlyGamma, YES), @"merge into no content");
        expect([names([empty content]) isEqualToArray:(@[ @"Gamma" ])], @"merge:YES into no content gives the fetched objects");

        // The same for an array controller.
        NSArrayController *array = [[NSArrayController alloc] init];
        [array setManagedObjectContext:context];
        [array setEntityName:@"Folder"];
        expect(fetched(array, nil, NO), @"array controller fetch");
        expect([names([array arrangedObjects]) isEqualToArray:allFolders], @"an array controller arranges the fetched objects");

        // No context: fetchWithRequest raises.
        NSArrayController *noContext = [[NSArrayController alloc] init];
        expect(raises(^{ [noContext fetchWithRequest:all merge:NO error:NULL]; }), @"no context: fetchWithRequest raises");

        // A failing request answers NO with the context's error and leaves the content as it was.
        FakeContext *failing = (FakeContext *)context;
        NSUInteger before = [[tree content] count];
        failing.failNextFetch = YES;
        error = nil;
        expect(![tree fetchWithRequest:all merge:NO error:&error], @"a failing fetch answers NO");
        expect([[error domain] isEqualToString:@"FakeContext"] && [error code] == 7, @"the context's error is handed back");
        expect([[tree content] count] == before, @"a failing fetch leaves the content");

        // GUESS (inference tier): a controller with one content object takes the one fetched object and refuses several.
        NSObjectController *single = [[NSObjectController alloc] initWithContent:nil];
        [single setManagedObjectContext:context];
        [single setEntityName:@"Folder"];
        expect(fetched(single, onlyGamma, NO), @"single fetch");
        id one = [single content];
        expect(one != nil && ![one isKindOfClass:[NSArray class]] && [[one valueForKey:@"name"] isEqualToString:@"Gamma"], @"the one fetched object is the content");
        expect(raises(^{ [single fetchWithRequest:all merge:NO error:NULL]; }), @"several fetched objects for one content object raise");
        expect(fetched(single, folderRequest(context, @"Nobody"), NO), @"empty fetch for one content object");
        expect([single content] == nil, @"no fetched object: the content is nil");

        // fetch: is deferred to the next run loop iteration and raises at once without a context.
        NSTreeController *deferred = [[NSTreeController alloc] init];
        [deferred setManagedObjectContext:context];
        [deferred setEntityName:@"Folder"];
        [deferred fetch:nil];
        expect([[deferred content] count] == 0, @"fetch: does not fetch before the run loop turns");
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
        expect([names([deferred content]) isEqualToArray:allFolders], @"fetch: fetches in the next run loop iteration");
        expect(raises(^{ [noContext fetch:nil]; }), @"no context: fetch: raises");
        // fetch: asks for the default fetch request once (the documented customization point is a subclass override).
        CountingRequestTreeController *counting = [[CountingRequestTreeController alloc] init];
        [counting setManagedObjectContext:context];
        [counting setEntityName:@"Folder"];
        [counting fetch:nil];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
        expect(counting.requests == 1, @"fetch: builds the default fetch request once");
        expect([[counting content] count] == 3, @"fetch: with the counted request fetched");

        // fetch: replaces the content (merge:NO) and a failing fetch is reported without raising.
        NSTreeController *replacing = [[NSTreeController alloc] init];
        [replacing setManagedObjectContext:context];
        [replacing setEntityName:@"Folder"];
        [replacing setContent:@[ stray ]];
        [replacing fetch:nil];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
        expect([names([replacing content]) isEqualToArray:allFolders], @"fetch: replaces the existing content");
        FakeContext *flaky = (FakeContext *)context;
        flaky.failNextFetch = YES;
        [replacing fetch:nil];
        BOOL turnRaised = NO;
        @try
        {
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
        }
        @catch (NSException *exception)
        {
            turnRaised = YES;
        }
        // GUESS (the documentation presents the error as a sheet): a failing fetch: is logged and does not raise out of the run
        // loop timer callout, which would leave the timer armed and marked firing.
        expect(!turnRaised, @"a failing fetch: does not raise out of the run loop turn");
        expect([[replacing content] count] == 3, @"a failing fetch: leaves the content");
        expect(flaky.fetches > 0 && !flaky.failNextFetch, @"a failing fetch: reached the context");

        // Any exception of the deferred fetch stays inside the turn: the context cleared between fetch: and the turn, and
        // several objects for a single content object controller.
        NSTreeController *cleared = [[NSTreeController alloc] init];
        [cleared setManagedObjectContext:context];
        [cleared setEntityName:@"Folder"];
        [cleared fetch:nil];
        [cleared setManagedObjectContext:nil];
        BOOL clearedRaised = NO;
        @try
        {
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
        }
        @catch (NSException *exception)
        {
            clearedRaised = YES;
        }
        expect(!clearedRaised, @"fetch: with the context cleared before the turn does not raise out of the run loop turn");
        NSObjectController *crowded = [[NSObjectController alloc] initWithContent:nil];
        [crowded setManagedObjectContext:context];
        [crowded setEntityName:@"Folder"];
        [crowded fetch:nil];
        BOOL crowdedRaised = NO;
        @try
        {
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
        }
        @catch (NSException *exception)
        {
            crowdedRaised = YES;
        }
        expect(!crowdedRaised, @"fetch: for a single content object controller with several objects does not raise out of the run loop turn");
        expect([crowded content] == nil, @"fetch: for a single content object controller with several objects leaves the content");
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];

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
        [awake setContent:@[ stray ]];
        [awake awakeFromNib];
        expect([names([awake content]) isEqualToArray:allFolders], @"a context: awakeFromNib replaces the existing content");
        flaky.failNextFetch = YES;
        expect(raises(^{ [awake awakeFromNib]; }), @"a failing initial fetch raises in awakeFromNib");
        CountingTreeController *quiet = [[CountingTreeController alloc] init];
        [quiet setManagedObjectContext:context];
        [quiet setEntityName:@"Folder"];
        [quiet awakeFromNib];
        expect(quiet.prepareCalls == 0 && [[quiet content] count] == 0, @"automaticallyPreparesContent off: awakeFromNib does nothing");
        CountingTreeController *noEntity = [[CountingTreeController alloc] init];
        [noEntity setAutomaticallyPreparesContent:YES];
        [noEntity setManagedObjectContext:context];
        expect(!raises(^{ [noEntity awakeFromNib]; }), @"a context and no entity name: awakeFromNib does not raise");
        expect(noEntity.prepareCalls == 0 && [[noEntity content] count] == 0, @"a context and no entity name: awakeFromNib fetches and prepares nothing");
        NSError *noEntityError = nil;
        expect([noEntity fetchWithRequest:nil merge:NO error:&noEntityError] && [[noEntity content] count] == 0,
               @"a context and no entity name: the default fetch succeeds with empty content");
        expect(raises(^{ [noEntity defaultFetchRequest]; }), @"a context and no entity name: defaultFetchRequest still raises");

        NSLog(@"PASS: object controller entity mode");
    }
    return 0;
}
