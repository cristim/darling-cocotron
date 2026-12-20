/*
Guest test: an outline view with a view-based delegate. -outlineView:viewForTableColumn:item: supplies the cell view of a row (what
-viewAtColumn:row:makeIfNecessary: returns and what is drawn), and -outlineView:heightOfRowByItem: the row height. Only the table
view's counterparts (-tableView:viewForTableColumn:row: and -tableView:heightOfRow:) were honored, so an outline view had no cell
views at all (a folder sidebar of a note app stayed empty) and used the standard row height.

A view-based delegate supplies no object value (the data source answers nil), yet the cells of a nested item are indented.
An outline delegate that implements only the table view's methods does not get them called (as in AppKit).

Deletion probe: remove the outline overrides and viewAtColumn:row: answers nil (FAIL) and the rows have the standard height (FAIL);
remove the "|| [self _delegateProvidesCellViews]" in -frameOfCellAtColumn:row: and the indentation check fails.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

// The outline view identifies items by pointer, so the items are stable objects.
@interface OutlineViews : NSObject { @public int asked; NSArray *roots; NSString *child; } @end
@implementation OutlineViews
- (id)init { if ((self = [super init])) { roots = [[NSArray alloc] initWithObjects:[NSString stringWithFormat:@"item%d", 0], [NSString stringWithFormat:@"item%d", 1], nil]; child = [[NSString alloc] initWithString:@"child"]; } return self; }
- (NSInteger)outlineView:(NSOutlineView *)v numberOfChildrenOfItem:(id)item { return item == nil ? 2 : (item == [roots objectAtIndex:0] ? 1 : 0); }
- (id)outlineView:(NSOutlineView *)v child:(NSInteger)i ofItem:(id)item { return item == nil ? [roots objectAtIndex:i] : child; }
- (BOOL)outlineView:(NSOutlineView *)v isItemExpandable:(id)item { return item == [roots objectAtIndex:0]; }
- (id)outlineView:(NSOutlineView *)v objectValueForTableColumn:(NSTableColumn *)c byItem:(id)item { return nil; }
- (NSView *)outlineView:(NSOutlineView *)v viewForTableColumn:(NSTableColumn *)c item:(id)item {
    asked++;
    NSTextField *field = [[[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 100, 20)] autorelease];
    [field setStringValue:item];
    return field;
}
// The table view's own delegate method: an outline view does not call it.
- (CGFloat)tableView:(NSTableView *)t heightOfRow:(NSInteger)row { return 99; }
- (CGFloat)outlineView:(NSOutlineView *)v heightOfRowByItem:(id)item { return item == [roots objectAtIndex:0] ? 30 : 44; }
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSOutlineView *outline = [[[NSOutlineView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200)] autorelease];
    NSTableColumn *column = [[[NSTableColumn alloc] initWithIdentifier:@"c"] autorelease];
    [outline addTableColumn:column];
    [outline setOutlineTableColumn:column];
    OutlineViews *views = [[[OutlineViews alloc] init] autorelease];
    [outline setDataSource:views];
    [outline setDelegate:views];
    [outline reloadData];
    expect([outline numberOfRows] == 2, "two rows");
    [outline expandItem:[views->roots objectAtIndex:0]];
    expect([outline numberOfRows] == 3, "three rows once item0 is expanded");
    NSView *cell = [outline viewAtColumn:0 row:2 makeIfNecessary:YES];
    expect([cell isKindOfClass:[NSTextField class]], "the cell view of a row comes from outlineView:viewForTableColumn:item:");
    expect([[(NSTextField *)cell stringValue] isEqual:@"item1"], "and is made for the item of that row (the item after the expanded one)");
    expect(views->asked > 0, "the delegate was asked");
    CGFloat spacing = [outline intercellSpacing].height;
    expect([outline rectOfRow:0].size.height == 30 + spacing, "row 0 has the height of outlineView:heightOfRowByItem:");
    expect([outline rectOfRow:1].size.height == 44 + spacing, "the child row has the height of outlineView:heightOfRowByItem:, not of tableView:heightOfRow:");
    expect([outline levelForRow:1] == 1 && [outline levelForRow:0] == 0, "the child is one level in");
    expect([outline frameOfCellAtColumn:0 row:1].origin.x > [outline frameOfCellAtColumn:0 row:0].origin.x,
           "the cell of the nested item is indented although the data source gives no object value");
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
