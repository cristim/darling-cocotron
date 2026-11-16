// NSTreeNode.mutableChildNodes (public AppKit API; developer.apple.com/documentation/appkit/nstreenode/mutablechildren):
// "A mutable array that provides read-write access to the receiver's child nodes. Nodes that are inserted into this
// array have their parent nodes set to the receiver. Nodes that are removed from this array automatically have their
// parent node set to nil. The array that is returned is observable using key-value observing."
// Notes' own NSTreeNode subclass (ICMHTMLPersistentFolderTreeNode) calls it. Failures print FAIL and exit 1.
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

        // A node outlives its removal from the array only through the caller's reference.
        NSTreeNode *owner = [[NSTreeNode alloc] initWithRepresentedObject:@"owner"];
        NSTreeNode *child = [NSTreeNode treeNodeWithRepresentedObject:@"child"];
        [[owner mutableChildNodes] addObject:child];
        [owner release];
        expect([child parentNode] == nil, @"children of a released node do not point at it");

        NSLog(@"PASS: tree node mutable child nodes");
    }
    return 0;
}
