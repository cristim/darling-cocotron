/*
 * Guest test: NSTableView selectionIndexes binding <-> selectedRowIndexes KVO/KVC.
 * Verifies two-way sync between NSTableView.selectedRowIndexes and NSArrayController.selectionIndexes,
 * plus safe handling of nil / NSNull values in KVC setSelectedRowIndexes:.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface SelectionObserver : NSObject
@property (nonatomic, assign) int kvoCount;
@property (nonatomic, retain) NSIndexSet *lastIndexes;
@end

@implementation SelectionObserver
- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
    _kvoCount++;
    [_lastIndexes release];
    _lastIndexes = [[object valueForKeyPath:keyPath] copy];
}
- (void)dealloc {
    [_lastIndexes release];
    [super dealloc];
}
@end

@interface DummyDataSource : NSObject <NSTableViewDataSource>
@property (nonatomic, retain) NSArray *items;
@end

@implementation DummyDataSource
- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return (NSInteger)[_items count];
}
- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    return [_items objectAtIndex:(NSUInteger)row];
}
- (void)dealloc {
    [_items release];
    [super dealloc];
}
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];

    NSArray *items = [NSArray arrayWithObjects:@"Note A", @"Note B", @"Note C", nil];
    NSArrayController *controller = [[[NSArrayController alloc] initWithContent:items] autorelease];

    NSTableView *table = [[[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)] autorelease];
    NSTableColumn *col = [[[NSTableColumn alloc] initWithIdentifier:@"title"] autorelease];
    [table addTableColumn:col];
    DummyDataSource *ds = [[[DummyDataSource alloc] init] autorelease];
    ds.items = items;
    [table setDataSource:ds];

    SelectionObserver *obs = [[[SelectionObserver alloc] init] autorelease];
    [table addObserver:obs forKeyPath:@"selectedRowIndexes" options:0 context:NULL];

    [table bind:@"content" toObject:controller withKeyPath:@"arrangedObjects" options:nil];
    [table bind:@"selectionIndexes" toObject:controller withKeyPath:@"selectionIndexes" options:nil];

    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    expect(obs.kvoCount >= 1 && [obs.lastIndexes isEqualToIndexSet:[NSIndexSet indexSetWithIndex:1]],
           "selectRowIndexes notifies KVO observers for selectedRowIndexes");
    expect([[controller selectionIndexes] isEqualToIndexSet:[NSIndexSet indexSetWithIndex:1]],
           "table selectRowIndexes updates bound NSArrayController selectionIndexes");

    [controller setSelectionIndexes:[NSIndexSet indexSetWithIndex:2]];
    expect([[table selectedRowIndexes] isEqualToIndexSet:[NSIndexSet indexSetWithIndex:2]],
           "controller setSelectionIndexes updates bound NSTableView selectedRowIndexes");

    [table setAllowsEmptySelection:NO];
    BOOL threw = NO;
    @try {
        [table setValue:nil forKey:@"selectedRowIndexes"];
    } @catch (NSException *e) {
        threw = YES;
    }
    expect(!threw && [[table selectedRowIndexes] isEqualToIndexSet:[NSIndexSet indexSetWithIndex:0]],
           "KVC nil on selectedRowIndexes falls back to row 0 when empty selection disallowed");

    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    threw = NO;
    @try {
        [table setValue:[NSNull null] forKey:@"selectedRowIndexes"];
    } @catch (NSException *e) {
        threw = YES;
    }
    expect(!threw && [[table selectedRowIndexes] isEqualToIndexSet:[NSIndexSet indexSetWithIndex:0]],
           "KVC NSNull on selectedRowIndexes updates selection to row 0 when empty selection disallowed");

    [table setAllowsEmptySelection:YES];
    [table setValue:nil forKey:@"selectedRowIndexes"];
    expect([[table selectedRowIndexes] count] == 0,
           "KVC nil clears selection when empty selection is allowed");
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    [table setValue:[NSNull null] forKey:@"selectedRowIndexes"];
    expect([[table selectedRowIndexes] count] == 0,
           "KVC NSNull clears selection when empty selection is allowed");

    // Redundant setSelectedRowIndexes: should not fire selection-did-change notification
    __block int notifCount = 0;
    id token = [[NSNotificationCenter defaultCenter] addObserverForName:NSTableViewSelectionDidChangeNotification
                                                                 object:table
                                                                  queue:nil
                                                             usingBlock:^(NSNotification *n) { notifCount++; }];
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    int before = notifCount;
    [table setValue:[NSIndexSet indexSetWithIndex:1] forKey:@"selectedRowIndexes"];
    expect(notifCount == before, "redundant setSelectedRowIndexes: does not post duplicate notification");
    [[NSNotificationCenter defaultCenter] removeObserver:token];

    // Empty table with allowsEmptySelection == NO must not select out-of-bounds row 0
    NSTableView *emptyTable = [[[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    [emptyTable setAllowsEmptySelection:NO];
    [emptyTable setValue:[NSIndexSet indexSet] forKey:@"selectedRowIndexes"];
    expect([[emptyTable selectedRowIndexes] count] == 0 && [emptyTable selectedRow] == -1,
           "empty table with allowsEmptySelection=NO does not select out-of-bounds row 0");

    // NSControl with nil cell returns NSViewNoIntrinsicMetric; NSTableView intrinsicContentSize sums columns and rows
    NSControl *celllessControl = [[[NSControl alloc] initWithFrame:NSMakeRect(0, 0, 50, 50)] autorelease];
    [celllessControl setCell:nil];
    NSSize celllessIntrinsic = [celllessControl intrinsicContentSize];
    expect(celllessIntrinsic.width == NSViewNoIntrinsicMetric && celllessIntrinsic.height == NSViewNoIntrinsicMetric,
           "NSControl without cell returns NSViewNoIntrinsicMetric instead of {0, 0}");

    [col setWidth:120];
    [table setRowHeight:20];
    [table setIntercellSpacing:NSMakeSize(2, 4)];
    NSSize tableIntrinsic = [table intrinsicContentSize];
    expect(tableIntrinsic.width == 122 && tableIntrinsic.height == 3 * 24,
           "NSTableView intrinsicContentSize sums column widths and row heights");
    NSSize emptyIntrinsic = [emptyTable intrinsicContentSize];
    expect(emptyIntrinsic.width == NSViewNoIntrinsicMetric && emptyIntrinsic.height == NSViewNoIntrinsicMetric,
           "NSTableView without rows reports no intrinsic size instead of zero");

    NSScrollView *tableHost = [[[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    [tableHost setDocumentView:table];
    NSSize hostedIntrinsic = [table intrinsicContentSize];
    expect(hostedIntrinsic.width == NSViewNoIntrinsicMetric && hostedIntrinsic.height == NSViewNoIntrinsicMetric,
           "NSTableView inside a scroll view reports no intrinsic size");
    [tableHost setDocumentView:nil];

    // A table nested below the document view is still hosted by the scroll view.
    NSView *wrapper = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    [wrapper addSubview:table];
    [tableHost setDocumentView:wrapper];
    NSSize nestedIntrinsic = [table intrinsicContentSize];
    expect(nestedIntrinsic.width == NSViewNoIntrinsicMetric && nestedIntrinsic.height == NSViewNoIntrinsicMetric,
           "NSTableView nested below a scroll view's document view reports no intrinsic size");
    [table removeFromSuperview];
    [tableHost setDocumentView:nil];

    // NSScroller updates isVertical when resized from horizontal/square nib bounds to vertical
    NSScroller *scroller = [[[NSScroller alloc] initWithFrame:NSMakeRect(0, 0, 100, 15)] autorelease];
    expect(![scroller isVertical], "horizontal scroller reports isVertical == NO");
    [scroller setFrame:NSMakeRect(0, 0, 15, 200)];
    expect([scroller isVertical], "scroller resized to vertical frame updates isVertical == YES");

    // NSScrollView setAutohidesScrollers:YES re-tiles and hides unneeded scrollers
    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200)] autorelease];
    NSView *doc = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    [sv setDocumentView:doc];
    [sv setHasVerticalScroller:YES];
    [sv setAutohidesScrollers:YES];
    expect([[sv verticalScroller] isHidden],
           "setAutohidesScrollers:YES immediately tiles and hides vertical scroller when document fits");

    [table removeObserver:obs forKeyPath:@"selectedRowIndexes"];
    [table unbind:@"selectionIndexes"];
    [table unbind:@"content"];

    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
