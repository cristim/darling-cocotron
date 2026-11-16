// -[NSTreeNode sortWithSortDescriptors:recursively:] (public AppKit API; developer.apple.com/documentation/appkit/
// nstreenode/sort(with:recursively:)): "Sorts the receiver's subtree using the values of the represented objects with
// the specified sort descriptors." GUESS (not in the public documentation): the descriptors apply in order, equal nodes
// keep their order, an empty descriptor list changes nothing. Failures print FAIL and exit 1.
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

        root = tree([NSArray arrayWithObjects:item(@"x", 1), item(@"y", 1), item(@"z", 1), nil]);
        [root sortWithSortDescriptors:[NSArray arrayWithObject:byRank] recursively:NO];
        expect([names(root) isEqualToString:@"x,y,z"], [NSString stringWithFormat:@"equal nodes keep their order, got %@", names(root)]);

        root = tree(models);
        [root sortWithSortDescriptors:[NSArray array] recursively:NO];
        expect([names(root) isEqualToString:@"c,a,b"], @"an empty descriptor list leaves the order alone");

        // The subtree: grandchildren are sorted only when recursively is YES.
        root = tree([NSArray arrayWithObjects:item(@"q", 1), item(@"p", 2), nil]);
        NSTreeNode *first = [[root childNodes] objectAtIndex:0];
        [[first mutableChildNodes] addObject:node(item(@"n", 1))];
        [[first mutableChildNodes] addObject:node(item(@"m", 1))];
        [root sortWithSortDescriptors:[NSArray arrayWithObject:byName] recursively:NO];
        expect([names(root) isEqualToString:@"p,q"], @"a non-recursive sort still sorts the receiver's children");
        expect([names(first) isEqualToString:@"n,m"], [NSString stringWithFormat:@"a non-recursive sort leaves the grandchildren alone, got %@", names(first)]);
        [root sortWithSortDescriptors:[NSArray arrayWithObject:byName] recursively:YES];
        expect([names(first) isEqualToString:@"m,n"], [NSString stringWithFormat:@"a recursive sort orders the grandchildren, got %@", names(first)]);
        expect([names(root) isEqualToString:@"p,q"], @"a recursive sort keeps the receiver's own order");

        // The reorder is one change of childNodes for key-value observers.
        root = tree(models);
        SortObserver *observer = [[[SortObserver alloc] init] autorelease];
        [root addObserver:observer forKeyPath:@"childNodes" options:0 context:NULL];
        [root sortWithSortDescriptors:[NSArray arrayWithObject:byName] recursively:NO];
        [root removeObserver:observer forKeyPath:@"childNodes"];
        expect(observer->changes == 1, [NSString stringWithFormat:@"a sort notifies the observers of childNodes once, got %d", observer->changes]);

        // A leaf and a node with a single child have nothing to sort.
        NSTreeNode *leaf = tree([NSArray array]);
        [leaf sortWithSortDescriptors:[NSArray arrayWithObject:byName] recursively:YES];
        expect([leaf isLeaf], @"sorting a leaf keeps it a leaf");

        NSLog(@"PASS: tree node sort");
    }
    return 0;
}
