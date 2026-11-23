// A view-based table gives each cell view the table's row size style before its object value, as AppKit does; Notes' folder
// cell view sizes its icon view by that style (it was never told one, so the icon view kept a nib width and no image).
//
// Deletion probe: remove the -setRowSizeStyle: call in -[NSTableView _cellViewFromDelegate:column:row:] and every check fails.
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expectTrue(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface StyleCell : NSTableCellView {
    NSMutableArray *_events;
}
@property (readonly) NSMutableArray *events;
@end
@implementation StyleCell
- (NSMutableArray *) events {
    if (_events == nil)
        _events = [NSMutableArray new];
    return _events;
}
- (void) setRowSizeStyle: (NSInteger) style {
    [[self events] addObject: [NSString stringWithFormat: @"style %ld", (long) style]];
    [super setRowSizeStyle: style];
}
- (void) setObjectValue: (id) value {
    [[self events] addObject: @"object"];
    [super setObjectValue: value];
}
@end

@interface Source : NSObject <NSTableViewDataSource, NSTableViewDelegate>
@end
@implementation Source
- (NSInteger) numberOfRowsInTableView: (NSTableView *) table { return 1; }
- (id) tableView: (NSTableView *) table objectValueForTableColumn: (NSTableColumn *) column row: (NSInteger) row { return @"Notes"; }
- (NSView *) tableView: (NSTableView *) table viewForTableColumn: (NSTableColumn *) column row: (NSInteger) row {
    return [[[StyleCell alloc] initWithFrame: NSMakeRect(0, 0, 100, 20)] autorelease];
}
@end

static NSArray *eventsFor(NSTableViewRowSizeStyle style) {
    NSTableView *table = [[[NSTableView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
    NSTableColumn *column = [[[NSTableColumn alloc] initWithIdentifier: @"c"] autorelease];
    [table addTableColumn: column];
    Source *source = [[Source new] autorelease];
    [table setDataSource: source];
    [table setDelegate: source];
    [table setRowSizeStyle: style];
    [table reloadData];
    StyleCell *cell = (StyleCell *) [table viewAtColumn: 0 row: 0 makeIfNecessary: YES];
    return [cell events];
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSApplicationLoad();
    NSArray *small = eventsFor(NSTableViewRowSizeStyleSmall);
    expectTrue([small count] >= 1 && [[small objectAtIndex: 0] isEqual: @"style 1"], "a small table gives its cell views the small style first");
    NSArray *large = eventsFor(NSTableViewRowSizeStyleLarge);
    expectTrue([large count] >= 1 && [[large objectAtIndex: 0] isEqual: @"style 3"], "a large table gives its cell views the large style");
    NSArray *standard = eventsFor(NSTableViewRowSizeStyleDefault);
    expectTrue([standard count] >= 1 && [[standard objectAtIndex: 0] isEqual: @"style 2"], "a default table gives the medium style, its effective one");
    expectTrue([standard count] >= 2 && [[standard objectAtIndex: 1] isEqual: @"object"], "and then the object value");
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
