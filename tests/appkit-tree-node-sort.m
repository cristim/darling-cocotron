// -[NSTreeNode sortWithSortDescriptors:recursively:] (public AppKit API; developer.apple.com/documentation/appkit/
// nstreenode/sort(with:recursively:)): "Sorts the receiver's subtree using the values of the represented objects with
// the specified sort descriptors." The first descriptor is the primary key and later ones refine ties (NSArray sortedArray(using:)).
// GUESS (not in the public documentation): equal nodes keep their order, an empty descriptor list changes nothing. Failures print FAIL and exit 1.
#import <AppKit/AppKit.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

@interface NSTreeNode (SortUnderTest)
- (NSMutableArray *)mutableChildNodes;
- (void)sortWithSortDescriptors:(NSArray *)sortDescriptors recursively:(BOOL)recursively;
@end

static NSTreeNode *node(NSDictionary *model) { return [NSTreeNode treeNodeWithRepresentedObject:model]; }
static NSDictionary *item(NSString *name, int rank) { return [NSDictionary dictionaryWithObjectsAndKeys:name, @"name", [NSNumber numberWithInt:rank], @"rank", nil]; }

static NSString *names(NSTreeNode *parent)
{
    NSMutableArray *list = [NSMutableArray array];
    for (NSTreeNode *child in [parent childNodes])
        [list addObject:[[child representedObject] objectForKey:@"name"]];
    return [list componentsJoinedByString:@","];
}

static NSTreeNode *tree(NSArray *models)
{
    NSTreeNode *root = [NSTreeNode treeNodeWithRepresentedObject:item(@"root", 0)];
    for (NSDictionary *model in models)
        [[root mutableChildNodes] addObject:node(model)];
    return root;
}

@interface SortObserver : NSObject
{
@public
    int changes;
}
@end
@implementation SortObserver
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    changes++;
}
@end

// A subclass that keeps its model out of the base class's storage: sorting must ask for the represented object.
@interface ModelNode : NSTreeNode
{
    NSDictionary *model;
}
- (instancetype)initWithModel:(NSDictionary *)aModel;
@end
@implementation ModelNode
- (instancetype)initWithModel:(NSDictionary *)aModel
{
    if ((self = [super initWithRepresentedObject:nil])) model = [aModel retain];
    return self;
}
- (void)dealloc { [model release]; [super dealloc]; }
- (id)representedObject { return model; }
@end

int main(void)
{
    @autoreleasepool
    {
        NSTreeNode *probe = tree([NSArray array]);
        expect([probe respondsToSelector:@selector(sortWithSortDescriptors:recursively:)], @"NSTreeNode answers sortWithSortDescriptors:recursively:");

        NSSortDescriptor *byName = [[[NSSortDescriptor alloc] initWithKey:@"name" ascending:YES] autorelease];
        NSSortDescriptor *byNameDown = [[[NSSortDescriptor alloc] initWithKey:@"name" ascending:NO] autorelease];
        NSSortDescriptor *byRank = [[[NSSortDescriptor alloc] initWithKey:@"rank" ascending:YES] autorelease];

        NSArray *models = [NSArray arrayWithObjects:item(@"c", 1), item(@"a", 2), item(@"b", 1), nil];
        NSTreeNode *root = tree(models);
        [root sortWithSortDescriptors:[NSArray arrayWithObject:byName] recursively:NO];
        expect([names(root) isEqualToString:@"a,b,c"], [NSString stringWithFormat:@"an ascending sort orders the children, got %@", names(root)]);
        for (NSTreeNode *child in [root childNodes])
            expect([child parentNode] == root, @"sorting keeps every child attached to the receiver");
        expect([[[[root childNodes] objectAtIndex:0] indexPath] indexAtPosition:0] == 0, @"the index path follows the new order");

        [root sortWithSortDescriptors:[NSArray arrayWithObject:byNameDown] recursively:NO];
        expect([names(root) isEqualToString:@"c,b,a"], [NSString stringWithFormat:@"a descending sort reverses the order, got %@", names(root)]);

        root = tree(models);
        [root sortWithSortDescriptors:[NSArray arrayWithObjects:byRank, byName, nil] recursively:NO];
        expect([names(root) isEqualToString:@"b,c,a"], [NSString stringWithFormat:@"a later descriptor orders the nodes an earlier one ties, got %@", names(root)]);

        // ties keep the order they had, which is deliberately not the name order
        root = tree([NSArray arrayWithObjects:item(@"z", 1), item(@"x", 1), item(@"y", 1), nil]);
        [root sortWithSortDescriptors:[NSArray arrayWithObject:byRank] recursively:NO];
        expect([names(root) isEqualToString:@"z,x,y"], [NSString stringWithFormat:@"equal nodes keep their order, got %@", names(root)]);

        root = tree(models);
        [root sortWithSortDescriptors:[NSArray array] recursively:NO];
        expect([names(root) isEqualToString:@"c,a,b"], @"an empty descriptor list leaves the order alone");

        // The subtree: grandchildren are sorted only when recursively is YES.
        root = tree([NSArray arrayWithObjects:item(@"q", 1), item(@"p", 2), nil]);
        NSTreeNode *first = [[root childNodes] objectAtIndex:0];
        NSTreeNode *n = node(item(@"n", 1));
        [[first mutableChildNodes] addObject:n];
        [[first mutableChildNodes] addObject:node(item(@"m", 1))];
        [[n mutableChildNodes] addObject:node(item(@"b", 1))];
        [[n mutableChildNodes] addObject:node(item(@"a", 1))];
        [root sortWithSortDescriptors:[NSArray arrayWithObject:byName] recursively:NO];
        expect([names(root) isEqualToString:@"p,q"], @"a non-recursive sort still sorts the receiver's children");
        expect([names(first) isEqualToString:@"n,m"] && [names(n) isEqualToString:@"b,a"], [NSString stringWithFormat:@"a non-recursive sort leaves the grandchildren alone, got %@ and %@", names(first), names(n)]);
        [root sortWithSortDescriptors:[NSArray arrayWithObject:byName] recursively:YES];
        expect([names(first) isEqualToString:@"m,n"], [NSString stringWithFormat:@"a recursive sort orders the grandchildren, got %@", names(first)]);
        expect([names(n) isEqualToString:@"a,b"], [NSString stringWithFormat:@"a recursive sort orders every level below, got %@", names(n)]);
        expect([names(root) isEqualToString:@"p,q"], @"a recursive sort keeps the receiver's own order");

        // The reorder is one change of childNodes for key-value observers.
        root = tree(models);
        SortObserver *observer = [[[SortObserver alloc] init] autorelease];
        [root addObserver:observer forKeyPath:@"childNodes" options:0 context:NULL];
        [root sortWithSortDescriptors:[NSArray arrayWithObject:byName] recursively:NO];
        [root removeObserver:observer forKeyPath:@"childNodes"];
        expect(observer->changes == 1, [NSString stringWithFormat:@"a sort notifies the observers of childNodes once, got %d", observer->changes]);

        // The represented object comes from the accessor, not from the storage of NSTreeNode.
        NSTreeNode *remapped = tree([NSArray array]);
        for (NSString *name in [NSArray arrayWithObjects:@"c", @"a", @"b", nil])
            [[remapped mutableChildNodes] addObject:[[[ModelNode alloc] initWithModel:item(name, 1)] autorelease]];
        [remapped sortWithSortDescriptors:[NSArray arrayWithObject:byName] recursively:NO];
        expect([names(remapped) isEqualToString:@"a,b,c"], [NSString stringWithFormat:@"sorting asks the node for its represented object, got %@", names(remapped)]);

        // A leaf and a node with a single child have nothing to sort.
        NSTreeNode *leaf = tree([NSArray array]);
        [leaf sortWithSortDescriptors:[NSArray arrayWithObject:byName] recursively:YES];
        expect([leaf isLeaf], @"sorting a leaf keeps it a leaf");
        NSTreeNode *single = tree([NSArray arrayWithObject:item(@"only", 1)]);
        [single sortWithSortDescriptors:[NSArray arrayWithObject:byName] recursively:YES];
        expect([names(single) isEqualToString:@"only"] && [[[single childNodes] objectAtIndex:0] parentNode] == single, @"sorting a node with a single child keeps it");

        NSLog(@"PASS: tree node sort");
    }
    return 0;
}
