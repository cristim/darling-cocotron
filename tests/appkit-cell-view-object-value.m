// A cell view the delegate of a table or outline view returns is given the object of its row, at every request: the data source's
// object, or for an outline's tree node without one the node's represented object. The delegate does not set it (Notes' sidebar
// leaves it to the table), so before this a cell's bound label stayed empty.
//
// Deletion probes: remove the -setObjectValue: in -[NSTableView _cellViewFromDelegate:column:row:] and every check fails; remove the
// represented-object fallback in -[NSOutlineView _objectValueForCellViewAtColumn:row:] and the tree node checks fail.
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expectTrue(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

// Hands back the same cell view for every row, as a delegate that reuses views does.
@interface Source : NSObject <NSOutlineViewDataSource, NSOutlineViewDelegate, NSTableViewDataSource, NSTableViewDelegate>
@property (retain) NSArray *nodes;
@property (retain) NSTableCellView *reused;
@property BOOL answersObjects;
@end
@implementation Source
- (NSInteger)outlineView:(NSOutlineView *)o numberOfChildrenOfItem:(id)item { return item ? 0 : [self.nodes count]; }
- (id)outlineView:(NSOutlineView *)o child:(NSInteger)index ofItem:(id)item { return [self.nodes objectAtIndex:index]; }
- (BOOL)outlineView:(NSOutlineView *)o isItemExpandable:(id)item { return NO; }
- (id)outlineView:(NSOutlineView *)o objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item {
    return self.answersObjects ? [@"data source: " stringByAppendingString:[(NSTreeNode *)item representedObject]] : nil;
}
- (NSView *)outlineView:(NSOutlineView *)o viewForTableColumn:(NSTableColumn *)column item:(id)item {
    return self.reused ? self.reused : [[[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 100, 20)] autorelease];
}
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return [self.nodes count]; }
- (id)tableView:(NSTableView *)t objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    return [@"row " stringByAppendingString:[(NSTreeNode *)[self.nodes objectAtIndex:row] representedObject]];
}
- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    return self.reused ? self.reused : [[[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 100, 20)] autorelease];
}
@end

static NSTableCellView *cellAt(NSTableView *table, NSInteger row) {
    return (NSTableCellView *)[table viewAtColumn:0 row:row makeIfNecessary:YES];
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    Source *source = [[Source new] autorelease];
    source.nodes = @[[NSTreeNode treeNodeWithRepresentedObject:@"Notes"], [NSTreeNode treeNodeWithRepresentedObject:@"Work"]];

    NSOutlineView *outline = [[[NSOutlineView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)] autorelease];
    NSTableColumn *column = [[[NSTableColumn alloc] initWithIdentifier:@"c"] autorelease];
    [outline addTableColumn:column];
    [outline setOutlineTableColumn:column];
    [outline setDataSource:source];
    [outline setDelegate:source];
    [outline reloadData];
    expectTrue([[cellAt(outline, 0) objectValue] isEqual:@"Notes"] && [[cellAt(outline, 1) objectValue] isEqual:@"Work"],
               "an outline without a data source object shows each tree node's represented object");

    source.answersObjects = YES;
    [outline reloadData];
    expectTrue([[cellAt(outline, 0) objectValue] isEqual:@"data source: Notes"], "the data source's object comes first");

    source.answersObjects = NO;
    source.reused = [[[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 100, 20)] autorelease];
    [outline reloadData];
    (void)cellAt(outline, 0);
    NSTableCellView *second = cellAt(outline, 1);
    expectTrue(second == source.reused && [[second objectValue] isEqual:@"Work"], "a view the delegate reuses is given the new row's object, not the old one");

    source.reused = nil;
    NSTableView *table = [[[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)] autorelease];
    [table addTableColumn:[[[NSTableColumn alloc] initWithIdentifier:@"t"] autorelease]];
    [table setDataSource:source];
    [table setDelegate:source];
    [table reloadData];
    expectTrue([[cellAt(table, 1) objectValue] isEqual:@"row Work"], "a table's cell view shows the data source's object for its row");
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
