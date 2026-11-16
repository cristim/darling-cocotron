/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#import <AppKit/NSTreeNode.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSIndexPath.h>
#import <Foundation/NSSortDescriptor.h>

@implementation NSTreeNode

+ (instancetype) treeNodeWithRepresentedObject: (id) modelObject {
    return [[[self alloc] initWithRepresentedObject: modelObject] autorelease];
}

- (instancetype) initWithRepresentedObject: (id) modelObject {
    if ((self = [super init]))
        _representedObject = [modelObject retain];
    return self;
}

- (void) dealloc {
    // Children can outlive their parent; don't leave them pointing at it.
    for (NSTreeNode *child in _childNodes)
        child->_parentNode = nil;
    [_childNodes release];
    [_representedObject release];
    [super dealloc];
}

- (id) representedObject {
    return _representedObject;
}

- (NSTreeNode *) parentNode {
    return _parentNode;
}

- (NSArray *) childNodes {
    return _childNodes ? (NSArray *) _childNodes : [NSArray array];
}

// Documented: nodes inserted into mutableChildNodes get the receiver as parent, removed nodes get nil, and the array is
// key-value observable. The array is the KVC proxy for "childNodes", driven by the indexed accessors below.
- (NSMutableArray *) mutableChildNodes {
    return [self mutableArrayValueForKey: @"childNodes"];
}

- (NSUInteger) countOfChildNodes {
    return [[self childNodes] count];
}

- (id) objectInChildNodesAtIndex: (NSUInteger) index {
    return [[self childNodes] objectAtIndex: index];
}

- (void) insertObject: (NSTreeNode *) node inChildNodesAtIndex: (NSUInteger) index {
    if (![node isKindOfClass: [NSTreeNode class]])
        [NSException raise: NSInvalidArgumentException
                    format: @"%@: only NSTreeNode objects can be child nodes, got %@", [self class], [node class]];
    // GUESS (not in the public documentation): a node cannot become a child of itself or of one of its descendants.
    for (NSTreeNode *ancestor = self; ancestor != nil; ancestor = ancestor->_parentNode)
        if (ancestor == node)
            [NSException raise: NSInvalidArgumentException
                        format: @"%@: a node cannot be a child of itself or of its descendants", [self class]];

    // Asking for childNodes first lets a subclass that loads its children lazily (_NSTreeControllerNode) do it now;
    // loading after the insert would overwrite the array and lose the new node.
    [self childNodes];
    [[node retain] autorelease];
    // GUESS: a node that has another parent is moved, so it is never a child of two nodes. A node that is already a
    // child of the receiver is left where it is: array reorders (exchange, replace with a sibling) reach here as a
    // remove and an insert, in either order, and must work.
    NSTreeNode *oldParent = node->_parentNode;
    if (oldParent != nil && oldParent != self) {
        NSUInteger oldIndex = [[oldParent childNodes] indexOfObjectIdenticalTo: node];
        if (oldIndex != NSNotFound)
            [[oldParent mutableChildNodes] removeObjectAtIndex: oldIndex];
    }
    if (_childNodes == nil)
        _childNodes = [[NSMutableArray alloc] init];
    [_childNodes insertObject: node atIndex: index];
    node->_parentNode = self;
}

- (void) removeObjectFromChildNodesAtIndex: (NSUInteger) index {
    [self childNodes];   // lazy load, see insertObject:inChildNodesAtIndex:
    NSTreeNode *node = [_childNodes objectAtIndex: index];
    [[node retain] autorelease];
    [_childNodes removeObjectAtIndex: index];
    // a reorder inserts before it removes, so the node may still be in the array
    if ([_childNodes indexOfObjectIdenticalTo: node] == NSNotFound)
        node->_parentNode = nil;
}

- (BOOL) isLeaf {
    return [[self childNodes] count] == 0;
}

- (NSIndexPath *) indexPath {
    NSUInteger depth = 0;
    for (NSTreeNode *node = self; node->_parentNode; node = node->_parentNode)
        depth++;

    NSUInteger indexes[depth > 0 ? depth : 1];
    NSUInteger position = depth;
    for (NSTreeNode *node = self; node->_parentNode; node = node->_parentNode)
        indexes[--position] =
                [node->_parentNode->_childNodes indexOfObjectIdenticalTo: node];
    return [NSIndexPath indexPathWithIndexes: indexes length: depth];
}

- (NSTreeNode *) descendantNodeAtIndexPath: (NSIndexPath *) indexPath {
    NSTreeNode *node = self;
    NSUInteger i, length = [indexPath length];

    for (i = 0; i < length && node != nil; i++) {
        NSArray *children = [node childNodes];
        NSUInteger index = [indexPath indexAtPosition: i];
        node = index < [children count] ? [children objectAtIndex: index] : nil;
    }
    return node;
}

// Documented: sorts the child nodes by the values of their represented objects with the descriptors, and the subtrees
// too when recursively is YES. The first descriptor is the primary key and later ones refine ties, as for
// -[NSArray sortedArrayUsingDescriptors:] (developer.apple.com, NSArray sortedArray(using:)).
// GUESS (not in the public documentation): equal nodes keep their order; an empty descriptor list leaves the order alone;
// the reorder is one KVO change of childNodes.
- (void) sortWithSortDescriptors: (NSArray *) sortDescriptors recursively: (BOOL) recursively {
    [self childNodes];   // lazy load, see insertObject:inChildNodesAtIndex:
    if ([sortDescriptors count] == 0 || _childNodes == nil)
        return;

    [self willChangeValueForKey: @"childNodes"];
    [_childNodes sortWithOptions: NSSortStable
                 usingComparator: ^NSComparisonResult(NSTreeNode *a, NSTreeNode *b) {
        for (NSSortDescriptor *descriptor in sortDescriptors) {
            NSComparisonResult result = [descriptor compareObject: [a representedObject]
                                                         toObject: [b representedObject]];
            if (result != NSOrderedSame)
                return result;
        }
        return NSOrderedSame;
    }];
    [self didChangeValueForKey: @"childNodes"];

    if (recursively)
        for (NSTreeNode *child in _childNodes)
            [child sortWithSortDescriptors: sortDescriptors recursively: YES];
}

@end
