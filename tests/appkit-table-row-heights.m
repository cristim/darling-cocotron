/*
Guest test: a table view uses the heights its delegate answers (-tableView:heightOfRow:) for the row rectangles. The height cache was
resized on reload but its count was never updated, so every row kept the standard height (a note list with 56 pt rows was laid out
with 17 pt rows, and its cells were squeezed).

Deletion probe: remove the count update in -noteHeightOfRowsWithIndexesChanged: and the rectangles report the standard height (FAIL).
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface HeightSource : NSObject @end
@implementation HeightSource
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return 3; }
- (id)tableView:(NSTableView *)t objectValueForTableColumn:(NSTableColumn *)c row:(NSInteger)r { return @"x"; }
- (CGFloat)tableView:(NSTableView *)t heightOfRow:(NSInteger)row { return row == 0 ? 28 : 56; }
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSTableView *table = [[[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 200, 300)] autorelease];
    [table addTableColumn:[[[NSTableColumn alloc] initWithIdentifier:@"c"] autorelease]];
    HeightSource *source = [[[HeightSource alloc] init] autorelease];
    [table setDataSource:source];
    [table setDelegate:(id)source];
    [table reloadData];
    CGFloat spacing = [table intercellSpacing].height;
    expect([table rectOfRow:0].size.height == 28 + spacing, "row 0 has the height the delegate answers");
    expect([table rectOfRow:1].size.height == 56 + spacing, "row 1 has the height the delegate answers");
    expect([table rectOfRow:1].origin.y == 28 + spacing, "row 1 starts below row 0");
    expect([table rectOfRow:2].origin.y == 28 + 56 + 2 * spacing, "row 2 starts below rows 0 and 1");
    [table setRowHeight:20];
    expect([table rectOfRow:1].size.height == 56 + spacing, "setRowHeight: does not override the delegate's heights");
    NSRect last = [table rectOfRow:2];
    expect([table rowAtPoint:NSMakePoint(10, last.origin.y + 5)] == 2, "a point inside row 2 maps to row 2");
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
