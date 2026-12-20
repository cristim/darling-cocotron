// NSTreeNode.mutableChildNodes (public AppKit API; developer.apple.com/documentation/appkit/nstreenode/mutablechildren):
// "A mutable array that provides read-write access to the receiver's child nodes. Nodes that are inserted into this
// array have their parent nodes set to the receiver. Nodes that are removed from this array automatically have their
// parent node set to nil. The array that is returned is observable using key-value observing."
// An application's own NSTreeNode subclass calls it (Notes does, while its main window nib loads). Failures print FAIL and exit 1.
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

@interface NSTreeNode (MutableChildNodesUnderTest)
- (NSMutableArray *)mutableChildNodes;
@end

@interface FolderNode : NSTreeNode
@end
@implementation FolderNode
@end

@interface ChildrenObserver : NSObject
{
@public
    int changes;
    int removals;
    int insertions;
}
@end
@implementation ChildrenObserver
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    changes++;
    NSKeyValueChange kind = [[change objectForKey:NSKeyValueChangeKindKey] unsignedIntegerValue];
    if (kind == NSKeyValueChangeInsertion) insertions++;
    if (kind == NSKeyValueChangeRemoval) removals++;
}
@end

int main(void)
{
    @autoreleasepool
    {
        NSTreeNode *parent = [NSTreeNode treeNodeWithRepresentedObject:@"parent"];
        expect([parent respondsToSelector:@selector(mutableChildNodes)], @"NSTreeNode answers mutableChildNodes");

        NSMutableArray *kids = [parent mutableChildNodes];
        expect(kids != nil && [kids isKindOfClass:[NSMutableArray class]], @"mutableChildNodes is an NSMutableArray");
        expect([kids count] == 0 && [parent isLeaf], @"a new node has no mutable children and is a leaf");

        NSTreeNode *a = [NSTreeNode treeNodeWithRepresentedObject:@"a"];
        NSTreeNode *b = [NSTreeNode treeNodeWithRepresentedObject:@"b"];
        NSTreeNode *c = [NSTreeNode treeNodeWithRepresentedObject:@"c"];
        [kids addObject:a];
        expect([a parentNode] == parent, @"an inserted node gets the receiver as its parent");
        expect([[parent childNodes] count] == 1 && [[parent childNodes] objectAtIndex:0] == a, @"an inserted node shows in childNodes");
        expect(![parent isLeaf], @"a node with a child is not a leaf");
        expect([kids count] == 1, @"the array obtained before the insertion is live");

        [[parent mutableChildNodes] insertObject:b atIndex:0];
        expect([[parent childNodes] objectAtIndex:0] == b && [[parent childNodes] objectAtIndex:1] == a, @"insertObject:atIndex: keeps the position");
        expect([b parentNode] == parent && [a parentNode] == parent, @"both children point at the receiver");
        NSUInteger indexes[1] = {1};
        expect([[a indexPath] isEqual:[NSIndexPath indexPathWithIndexes:indexes length:1]], @"the index path of the second child is [1]");
        expect([parent descendantNodeAtIndexPath:[a indexPath]] == a, @"descendantNodeAtIndexPath: finds the inserted node");

        [[parent mutableChildNodes] replaceObjectAtIndex:0 withObject:c];
        expect([b parentNode] == nil, @"a replaced node loses its parent");
        expect([c parentNode] == parent && [[parent childNodes] objectAtIndex:0] == c, @"the replacement gets the receiver as parent");

        [[parent mutableChildNodes] removeObjectAtIndex:1];
        expect([a parentNode] == nil, @"a removed node gets nil as its parent");
        expect([[parent childNodes] count] == 1 && [[parent childNodes] objectAtIndex:0] == c, @"a removed node leaves childNodes");

        NSTreeNode *grandchild = [NSTreeNode treeNodeWithRepresentedObject:@"g"];
        [[c mutableChildNodes] addObject:grandchild];
        expect([grandchild parentNode] == c && [c parentNode] == parent, @"a grandchild chains to its ancestors");
        expect([[grandchild indexPath] length] == 2, @"the grandchild index path has two components");

        [[parent mutableChildNodes] removeAllObjects];
        expect([c parentNode] == nil && [parent isLeaf], @"removeAllObjects clears the parents and makes the receiver a leaf");

        // Notes' own class is a subclass; it reaches the method through inheritance.
        FolderNode *folder = [[[FolderNode alloc] initWithRepresentedObject:@"folder"] autorelease];
        NSTreeNode *note = [NSTreeNode treeNodeWithRepresentedObject:@"note"];
        [[folder mutableChildNodes] addObject:note];
        expect([note parentNode] == folder && [[folder childNodes] count] == 1, @"a subclass instance accepts children through mutableChildNodes");

        // "The array that is returned is observable using key-value observing."
        NSTreeNode *observed = [NSTreeNode treeNodeWithRepresentedObject:@"observed"];
        ChildrenObserver *observer = [[[ChildrenObserver alloc] init] autorelease];
        [observed addObserver:observer forKeyPath:@"childNodes" options:NSKeyValueObservingOptionNew context:NULL];
        NSTreeNode *x = [NSTreeNode treeNodeWithRepresentedObject:@"x"];
        [[observed mutableChildNodes] addObject:x];
        expect(observer->insertions == 1 && observer->changes == 1, [NSString stringWithFormat:@"an insertion into mutableChildNodes notifies the observers of childNodes once, got %d insertions of %d changes", observer->insertions, observer->changes]);
        [[observed mutableChildNodes] removeObjectAtIndex:0];
        expect(observer->removals == 1 && observer->changes == 2, [NSString stringWithFormat:@"a removal from mutableChildNodes notifies the observers of childNodes once, got %d removals of %d changes", observer->removals, observer->changes]);
        [observed removeObserver:observer forKeyPath:@"childNodes"];

        // The array proxy may keep the receiver alive until its pool drains; after that a released node leaves no dangling parent.
        NSTreeNode *child = [[NSTreeNode treeNodeWithRepresentedObject:@"child"] retain];
        @autoreleasepool
        {
            NSTreeNode *owner = [[NSTreeNode alloc] initWithRepresentedObject:@"owner"];
            [[owner mutableChildNodes] addObject:child];
            [owner release];
        }
        expect([child parentNode] == nil, @"children of a released node do not point at it");
        [child release];

        // Only nodes can be children: anything else would get a parent link written into foreign memory.
        NSTreeNode *strict = [NSTreeNode treeNodeWithRepresentedObject:@"strict"];
        BOOL raised = NO;
        @try { [[strict mutableChildNodes] addObject:[NSMutableArray array]]; }
        @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
        expect(raised, @"inserting a non-node raises NSInvalidArgumentException");
        expect([[strict childNodes] count] == 0, @"a refused insert leaves childNodes empty");

        // Reorders of the array reach NSTreeNode as a remove and an insert of nodes that are already children.
        NSTreeNode *re = [NSTreeNode treeNodeWithRepresentedObject:@"reorder"];
        NSTreeNode *ra = [NSTreeNode treeNodeWithRepresentedObject:@"a"], *rb = [NSTreeNode treeNodeWithRepresentedObject:@"b"], *rc = [NSTreeNode treeNodeWithRepresentedObject:@"c"];
        [[re mutableChildNodes] addObjectsFromArray:[NSArray arrayWithObjects:ra, rb, rc, nil]];
        [[re mutableChildNodes] exchangeObjectAtIndex:0 withObjectAtIndex:2];
        expect([[re childNodes] count] == 3 && [[re childNodes] objectAtIndex:0] == rc && [[re childNodes] objectAtIndex:2] == ra, @"exchanging two children reorders them");
        expect([ra parentNode] == re && [rc parentNode] == re && [rb parentNode] == re, @"an exchange keeps every child attached");
        [[re mutableChildNodes] replaceObjectAtIndex:0 withObject:rb];
        expect([[re childNodes] count] == 3 && [rb parentNode] == re, @"replacing a child with a sibling keeps the sibling attached");
        [[re mutableChildNodes] removeAllObjects];
        expect([ra parentNode] == nil && [rb parentNode] == nil && [rc parentNode] == nil, @"after the reorders, removing everything clears every parent");

        // GUESS: no cycles
        raised = NO;
        @try { [[strict mutableChildNodes] addObject:strict]; }
        @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
        expect(raised, @"a node cannot be its own child");
        NSTreeNode *top = [NSTreeNode treeNodeWithRepresentedObject:@"top"], *low = [NSTreeNode treeNodeWithRepresentedObject:@"low"];
        [[top mutableChildNodes] addObject:low];
        raised = NO;
        @try { [[low mutableChildNodes] addObject:top]; }
        @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
        expect(raised && [top parentNode] == nil && [[low childNodes] count] == 0, @"a node cannot be a child of its own descendant");

        // GUESS: a node that already has a parent is moved, never a child of two nodes.
        NSTreeNode *moved = [[NSTreeNode treeNodeWithRepresentedObject:@"moved"] retain];
        NSTreeNode *newParent = [NSTreeNode treeNodeWithRepresentedObject:@"new parent"];
        @autoreleasepool
        {
            NSTreeNode *oldParent = [[NSTreeNode alloc] initWithRepresentedObject:@"old parent"];
            [[oldParent mutableChildNodes] addObject:moved];
            [[newParent mutableChildNodes] addObject:moved];
            expect([moved parentNode] == newParent, @"a moved node gets the new parent");
            expect([[oldParent childNodes] count] == 0 && [oldParent isLeaf], @"a moved node leaves the old parent's childNodes");
            expect([[newParent childNodes] count] == 1, @"a moved node is a child of the new parent only");
            [oldParent release];
        }
        expect([moved parentNode] == newParent, @"releasing the old parent does not touch the moved node's new parent");
        [moved release];

        NSLog(@"PASS: tree node mutable child nodes");
    }
    return 0;
}
