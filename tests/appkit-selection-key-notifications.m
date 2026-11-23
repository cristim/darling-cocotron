/*
Guest test: the selection of a table or outline view is announced to KVO observers once per change, under the key the bindings
observe (selectedRowIndexes on a table, selectedRowIndexes and selectedIndexPaths on an outline view), also for an application's SUBCLASS.
selectedIndexPaths was registered with +setKeys:triggerChangeNotificationsForDependentKey: in NSOutlineView's +initialize. The guest's
Foundation keeps that table per class, so a subclass that defines its own +initialize (as the test's does) was never registered and
never notified selectedIndexPaths: a folder list bound to a tree controller did not tell it that the selection had changed.

Deletion probe: remove +keyPathsForValuesAffectingSelectedIndexPaths and the outline path count reports FAIL (0).
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

// Defines its own +initialize, as an application subclass may.
@interface SubOutlineView : NSOutlineView @end
@implementation SubOutlineView + (void)initialize {} @end

@interface Counter : NSObject { @public int rows; int paths; }
@end
@implementation Counter
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)x {
    if ([k isEqualToString:@"selectedRowIndexes"]) rows++; else if ([k isEqualToString:@"selectedIndexPaths"]) paths++;
}
@end

@interface TableSource : NSObject @end
@implementation TableSource
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return 3; }
- (id)tableView:(NSTableView *)t objectValueForTableColumn:(NSTableColumn *)c row:(NSInteger)r { return @"x"; }
@end

@interface OutlineSource : NSObject @end
@implementation OutlineSource
- (NSInteger)outlineView:(NSOutlineView *)v numberOfChildrenOfItem:(id)item { return item == nil ? 3 : 0; }
- (id)outlineView:(NSOutlineView *)v child:(NSInteger)i ofItem:(id)item { return [NSNumber numberWithInteger:i]; }
- (BOOL)outlineView:(NSOutlineView *)v isItemExpandable:(id)item { return NO; }
- (id)outlineView:(NSOutlineView *)v objectValueForTableColumn:(NSTableColumn *)c byItem:(id)item { return @"x"; }
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    Counter *counter = [[[Counter alloc] init] autorelease];

    NSTableView *table = [[[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    NSTableColumn *column = [[[NSTableColumn alloc] initWithIdentifier:@"c"] autorelease];
    [table addTableColumn:column];
    TableSource *tableSource = [[[TableSource alloc] init] autorelease];
    [table setDataSource:tableSource];
    [table addObserver:counter forKeyPath:@"selectedRowIndexes" options:0 context:NULL];
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    expect(counter->rows == 1, "table: one selectedRowIndexes notification for one selection change");
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    expect(counter->rows == 1, "table: selecting the same row again notifies nothing");
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:2] byExtendingSelection:NO];
    expect(counter->rows == 2, "table: a second change notifies once more");
    [table removeObserver:counter forKeyPath:@"selectedRowIndexes"];

    counter->rows = 0;
    NSOutlineView *outline = [[[SubOutlineView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    NSTableColumn *ocolumn = [[[NSTableColumn alloc] initWithIdentifier:@"c"] autorelease];
    [outline addTableColumn:ocolumn];
    [outline setOutlineTableColumn:ocolumn];
    OutlineSource *outlineSource = [[[OutlineSource alloc] init] autorelease];
    [outline setDataSource:outlineSource];
    [outline addObserver:counter forKeyPath:@"selectedRowIndexes" options:0 context:NULL];
    [outline addObserver:counter forKeyPath:@"selectedIndexPaths" options:0 context:NULL];
    [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    expect(counter->rows == 1, "outline: one selectedRowIndexes notification per change");
    expect(counter->paths == 1, "outline subclass: one selectedIndexPaths notification per change");
    [outline removeObserver:counter forKeyPath:@"selectedRowIndexes"];
    [outline removeObserver:counter forKeyPath:@"selectedIndexPaths"];

    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
