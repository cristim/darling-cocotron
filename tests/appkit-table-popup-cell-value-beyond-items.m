/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * A cell-based table gives its cells the values from the data source before it lets the delegate prepare them in
 * -tableView:willDisplayCell:forTableColumn:row: (documented order), and a delegate may fill a pop-up cell's menu
 * there. A pop-up data cell can therefore have fewer items than the index the data source answers while the table
 * sets the value. Preparing and drawing such a row must not raise; an index that names an item selects it.
 *
 * Whether a pop-up cell on macOS leaves nothing selected for an index beyond its items is not observed (Mac probe
 * P35 pending): that line is marked INFERENCE and states only what our table does.
 *
 * Needs a display (X11 or Wayland). No ARC. Prints PASS/FAIL lines.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <string.h>

static int failures;

static void expect(BOOL ok, const char *what) {
    printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok)
        failures++;
}

@interface Probe : NSObject <NSTableViewDataSource, NSTableViewDelegate, NSOutlineViewDataSource, NSOutlineViewDelegate> {
@public
    NSPopUpButtonCell *cell;
    NSInteger value;
    NSInteger itemsBeforeDisplay;
    NSInteger itemsAtDisplay;
}
@end

@implementation Probe
static void fill(NSPopUpButtonCell *c, NSInteger n) {
    [c removeAllItems];
    for (NSInteger i = 0; i < n; i++)
        [c addItemWithTitle: [NSString stringWithFormat: @"item%ld", (long) i]];
}
- (NSInteger) numberOfRowsInTableView: (NSTableView *) table {
    return 1;
}
- (id) tableView: (NSTableView *) table objectValueForTableColumn: (NSTableColumn *) column row: (NSInteger) row {
    return [NSNumber numberWithInteger: value];
}
- (NSCell *) tableView: (NSTableView *) table dataCellForTableColumn: (NSTableColumn *) column row: (NSInteger) row {
    if (column == nil) // a full-width row cell is asked for first: none
        return nil;
    fill(cell, itemsBeforeDisplay);
    return cell;
}
- (void) tableView: (NSTableView *) table willDisplayCell: (id) displayed forTableColumn: (NSTableColumn *) column row: (NSInteger) row {
    fill(cell, itemsAtDisplay);
}
- (NSInteger) outlineView: (NSOutlineView *) outline numberOfChildrenOfItem: (id) item {
    return item == nil ? 1 : 0;
}
- (id) outlineView: (NSOutlineView *) outline child: (NSInteger) index ofItem: (id) item {
    return @"root";
}
- (BOOL) outlineView: (NSOutlineView *) outline isItemExpandable: (id) item {
    return NO;
}
- (id) outlineView: (NSOutlineView *) outline objectValueForTableColumn: (NSTableColumn *) column byItem: (id) item {
    return [self tableView: nil objectValueForTableColumn: column row: 0];
}
- (NSCell *) outlineView: (NSOutlineView *) outline dataCellForTableColumn: (NSTableColumn *) column item: (id) item {
    return [self tableView: nil dataCellForTableColumn: column row: 0];
}
- (void) outlineView: (NSOutlineView *) outline willDisplayCell: (id) displayed forTableColumn: (NSTableColumn *) column item: (id) item {
    [self tableView: nil willDisplayCell: displayed forTableColumn: column row: 0];
}
@end

// Prepares the cell of row 0 and draws the table; returns the raised exception name, or nil.
static NSString *run(BOOL outline, NSInteger value, NSInteger itemsBefore, NSInteger itemsAtDisplay, NSInteger *selected) {
    Probe *probe = [[Probe new] autorelease];
    probe->cell = [[[NSPopUpButtonCell alloc] initTextCell: @"" pullsDown: NO] autorelease];
    probe->value = value;
    probe->itemsBeforeDisplay = itemsBefore;
    probe->itemsAtDisplay = itemsAtDisplay;

    NSTableView *table = [[[outline ? [NSOutlineView class] : [NSTableView class] alloc]
            initWithFrame: NSMakeRect(0, 0, 200, 40)] autorelease];
    NSTableColumn *column = [[[NSTableColumn alloc] initWithIdentifier: @"c"] autorelease];

    [column setDataCell: probe->cell];
    [table addTableColumn: column];
    if (outline) {
        [(NSOutlineView *) table setOutlineTableColumn: column];
        [(NSOutlineView *) table setDataSource: probe];
        [(NSOutlineView *) table setDelegate: probe];
        [(NSOutlineView *) table reloadData];
    } else {
        [table setDataSource: probe];
        [table setDelegate: probe];
    }
    NSWindow *window = [[[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 200, 40)
                                                    styleMask: NSBorderlessWindowMask
                                                      backing: NSBackingStoreBuffered
                                                        defer: NO] autorelease];
    [window setReleasedWhenClosed: NO];
    [[window contentView] addSubview: table];

    @try {
        NSPopUpButtonCell *prepared = (NSPopUpButtonCell *) [table preparedCellAtColumn: 0 row: 0];
        *selected = [prepared indexOfSelectedItem];
        NSBitmapImageRep *rep = [table bitmapImageRepForCachingDisplayInRect: [table bounds]];
        [table cacheDisplayInRect: [table bounds] toBitmapImageRep: rep];
    } @catch (NSException *e) {
        return [e name];
    }
    return nil;
}

int main(void) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    NSAutoreleasePool *pool = [NSAutoreleasePool new];

    [NSApplication sharedApplication];
    for (int outline = 0; outline < 2; outline++) {
        const char *kind = outline ? "outline view" : "table view";
        char what[160];
        NSInteger selected = -2;
        NSString *raised;

        raised = run(outline, 5, 1, 3, &selected);
        snprintf(what, sizeof what, "%s: a value beyond the items of the pop-up data cell does not raise (%s)", kind,
                 raised ? [raised UTF8String] : "no exception");
        expect(raised == nil, what);
        // INFERENCE (tier 3): macOS was not observed for this.
        snprintf(what, sizeof what, "%s: INFERENCE: an index beyond the items selects nothing (index %ld)", kind,
                 (long) selected);
        expect(selected == -1, what);

        raised = run(outline, 2, 3, 3, &selected);
        snprintf(what, sizeof what, "%s: a value that names an item selects it (index %ld, raised %s)", kind,
                 (long) selected, raised ? [raised UTF8String] : "none");
        expect(raised == nil && selected == 2, what);

        raised = run(outline, 0, 1, 3, &selected);
        snprintf(what, sizeof what, "%s: value 0 selects the first item of a one item menu (index %ld)", kind,
                 (long) selected);
        expect(raised == nil && selected == 0, what);
    }
    [pool release];
    return failures ? 1 : 0;
}
