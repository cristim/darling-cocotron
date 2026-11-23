/*
Guest test: a view-based table or outline view asks its delegate for a cell view once per cell, not at every draw. Each draw used to
make a new cell view (a nib instance for a nib-based delegate) and add it to the table, and the old ones stayed as subviews that
were drawn again: the next draw cost more and the sidebar of a note app never finished drawing. The views are made again after
a reload or when the row count changes.

Deletion probe: make -_cellViewAtColumn:row: call the delegate every time and the "asked once per cell" and subview checks fail.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface NSTableView (CellViewProbe)
- (void)_drawCellViewAtColumn:(NSInteger)column row:(NSInteger)row;
@end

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
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

static NSUInteger fieldCount(NSView *v) {
    NSUInteger n = 0;
    for (NSView *s in [v subviews]) if ([s isKindOfClass:[NSTextField class]]) n++;
    return n;
}

static void drawAll(NSOutlineView *outline) {
    for (NSInteger r = 0; r < [outline numberOfRows]; r++) [outline _drawCellViewAtColumn:0 row:r];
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
    [outline expandItem:[views->roots objectAtIndex:0]];
    expect([outline numberOfRows] == 3, "three rows");
    views->asked = 0;
    drawAll(outline);
    drawAll(outline);
    drawAll(outline);
    expect(views->asked == 3, "the delegate is asked once per cell however often the rows are drawn");
    expect(fieldCount(outline) == 3, "and the table holds one cell view per row, no orphans");
    NSView *drawn = [outline viewAtColumn:0 row:1 makeIfNecessary:YES];
    expect(drawn != nil && [drawn superview] == outline && views->asked == 3, "viewAtColumn:row: answers the drawn cell view");
    [outline reloadData];
    drawAll(outline);
    expect(views->asked == 6 && fieldCount(outline) == 3, "a reload makes the cell views again and removes the old ones");
    // Changes that keep the row count still discard the cell views.
    [outline moveRowAtIndex:0 toIndex:1];
    expect(fieldCount(outline) == 0, "a row move discards the cell views");
    drawAll(outline);
    [outline reloadItem:[views->roots objectAtIndex:0]];
    expect(fieldCount(outline) == 0, "reloadItem: discards the cell views");
    drawAll(outline);
    [outline beginUpdates];
    [outline endUpdates];
    expect(fieldCount(outline) == 0, "endUpdates discards the cell views");
    drawAll(outline);
    expect([outline viewAtColumn:0 row:0 makeIfNecessary:NO] != nil, "makeIfNecessary NO answers a cell view that exists");
    [outline reloadData];
    expect([outline viewAtColumn:0 row:0 makeIfNecessary:NO] == nil, "and nil for one that does not exist yet");
    [outline collapseItem:[views->roots objectAtIndex:0]];
    expect([outline numberOfRows] == 2 && fieldCount(outline) == 0, "a change of the row count discards the cell views");
    drawAll(outline);
    expect(fieldCount(outline) == 2, "and the rows are drawn with new ones");
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
