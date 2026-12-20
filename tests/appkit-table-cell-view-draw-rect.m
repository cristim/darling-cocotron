/*
Guest test: a view-based table draws each cell view once, inside the rect being redrawn. The table used to draw a cell view itself,
in full, as it placed the cell, and then the pass over its subviews drew it again. A small dirty rect of the table (the note list's
selected row, where a field's text had changed) cleared the background only inside that rect, while the cell view painted its
whole new text over the old text and used up the fields' own dirty state: old and new text showed on top of each other.

Deletion probe: draw the cell view in -_drawCellViewAtColumn:row: again and the "once" and "inside the dirty rect" checks fail.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, NSString *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", [name UTF8String]);
    if (!pass) failures++;
}

static NSMutableArray *drawn;

@interface RecordingCell : NSView
@property NSInteger row;
@end
@implementation RecordingCell
- (void)drawRect:(NSRect)rect {
    [drawn addObject:[NSArray arrayWithObjects:[NSNumber numberWithInteger:self.row], [NSValue valueWithRect:rect], nil]];
}
@end

@interface Rows : NSObject <NSTableViewDataSource, NSTableViewDelegate>
@end
@implementation Rows
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return 3; }
- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)c row:(NSInteger)row {
    RecordingCell *cell = [[[RecordingCell alloc] initWithFrame:NSMakeRect(0, 0, 200, 20)] autorelease];
    cell.row = row;
    return cell;
}
@end

static NSUInteger drawsOfRow(NSInteger row) {
    NSUInteger n = 0;
    for (NSArray *entry in drawn)
        if ([[entry objectAtIndex:0] integerValue] == row) n++;
    return n;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        drawn = [[NSMutableArray alloc] init];
        NSWindow *window = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 300, 300)
                                                        styleMask:NSWindowStyleMaskTitled
                                                          backing:NSBackingStoreBuffered
                                                            defer:YES] autorelease];
        NSTableView *table = [[[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 200, 120)] autorelease];
        NSTableColumn *column = [[[NSTableColumn alloc] initWithIdentifier:@"c"] autorelease];
        [column setWidth:200];
        [table addTableColumn:column];
        Rows *rows = [[[Rows alloc] init] autorelease];
        [table setDataSource:rows];
        [table setDelegate:rows];
        [[window contentView] addSubview:table];
        [table reloadData];

        [table displayRectIgnoringOpacity:[table bounds]];
        expect(drawsOfRow(0) == 1 && drawsOfRow(1) == 1 && drawsOfRow(2) == 1,
               [NSString stringWithFormat:@"a full redraw draws each cell view once (%lu %lu %lu)", (unsigned long)drawsOfRow(0),
                                          (unsigned long)drawsOfRow(1), (unsigned long)drawsOfRow(2)]);

        [drawn removeAllObjects];
        [table displayRectIgnoringOpacity:NSMakeRect(1, 1, 11, 11)];
        BOOL inside = YES;
        for (NSArray *entry in drawn) {
            NSRect r = [[entry objectAtIndex:1] rectValue];
            if (NSWidth(r) > 11.5 || NSHeight(r) > 11.5) inside = NO;
        }
        expect([drawn count] > 0 && inside, @"a small dirty rect draws the cell view only inside that rect");
        expect(drawsOfRow(1) == 0 && drawsOfRow(2) == 0, @"and the cells outside it are not drawn");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
