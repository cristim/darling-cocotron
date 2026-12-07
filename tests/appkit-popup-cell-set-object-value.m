/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * The object value of a pop-up button cell is the index of its selected item. Setting it selects by that
 * index for a number, by title for a string, and selects nothing for nil, a number beyond the items or
 * below 0, and a title no item has. A cell-based table gives its pop-up data cell the data source's value
 * this way, so a nil value selects nothing instead of item 0.
 *
 * Observed on macOS 26.1 through the public API (tier 2, Mac probe P35, section A rows "1 item,
 * setObjectValue:@0 / @1 / @5 / @-1 / nil / @\"item0\"" and "0 items, setObjectValue:@0", and "1 item,
 * setObjectValue:@2 then 3 items added").
 *
 * No display needed. No ARC. Prints PASS/FAIL lines.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;

static void expect(BOOL ok, const char *what) {
    printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok)
        failures++;
}

static NSPopUpButtonCell *cellWithItems(NSInteger n) {
    NSPopUpButtonCell *c = [[[NSPopUpButtonCell alloc] initTextCell: @"" pullsDown: NO] autorelease];

    for (NSInteger i = 0; i < n; i++)
        [c addItemWithTitle: [NSString stringWithFormat: @"item%ld", (long) i]];
    return c;
}

static void check(const char *what, NSPopUpButtonCell *c, NSInteger index) {
    char line[160];

    snprintf(line, sizeof line, "%s: index %ld, objectValue %ld", what, (long) [c indexOfSelectedItem],
             (long) [[c objectValue] integerValue]);
    expect([c indexOfSelectedItem] == index && [[c objectValue] integerValue] == index, line);
}

@interface Source : NSObject <NSTableViewDataSource, NSOutlineViewDataSource> {
@public
    id value;
}
@end

@implementation Source
- (NSInteger) numberOfRowsInTableView: (NSTableView *) table {
    return 1;
}
- (id) tableView: (NSTableView *) table objectValueForTableColumn: (NSTableColumn *) column row: (NSInteger) row {
    return value;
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
    return value;
}
@end

static NSInteger tableIndexForValue(id value, BOOL outline) {
    Source *source = [[[Source alloc] init] autorelease];
    NSPopUpButtonCell *c = cellWithItems(3);
    NSTableView *table = [[[outline ? [NSOutlineView class] : [NSTableView class] alloc]
            initWithFrame: NSMakeRect(0, 0, 200, 40)] autorelease];
    NSTableColumn *column = [[[NSTableColumn alloc] initWithIdentifier: @"c"] autorelease];

    source->value = value;
    [column setDataCell: c];
    [table addTableColumn: column];
    if (outline) {
        [(NSOutlineView *) table setOutlineTableColumn: column];
        [(NSOutlineView *) table setDataSource: source];
    } else {
        [table setDataSource: source];
    }
    [table reloadData];
    return [(NSPopUpButtonCell *) [table preparedCellAtColumn: 0 row: 0] indexOfSelectedItem];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSPopUpButtonCell *c;

        c = cellWithItems(1);
        [c setObjectValue: @0];
        check("1 item, setObjectValue:@0", c, 0);
        c = cellWithItems(1);
        [c setObjectValue: @1];
        check("1 item, setObjectValue:@1", c, -1);
        c = cellWithItems(1);
        [c setObjectValue: @5];
        check("1 item, setObjectValue:@5", c, -1);
        c = cellWithItems(1);
        [c setObjectValue: @-1];
        check("1 item, setObjectValue:@-1", c, -1);
        c = cellWithItems(1);
        [c setObjectValue: nil];
        check("1 item, setObjectValue:nil", c, -1);
        c = cellWithItems(1);
        [c setObjectValue: @"item0"];
        check("1 item, setObjectValue:@\"item0\"", c, 0);
        c = cellWithItems(1);
        [c setObjectValue: @"nothing"];
        check("1 item, setObjectValue:@\"nothing\" (no such title; not observed on macOS)", c, -1);
        c = cellWithItems(0);
        [c setObjectValue: @0];
        check("0 items, setObjectValue:@0", c, -1);
        c = cellWithItems(1);
        [c setObjectValue: @2];
        [c addItemWithTitle: @"item1"];
        [c addItemWithTitle: @"item2"];
        check("1 item, setObjectValue:@2 then 3 items added", c, 0);

        c = cellWithItems(3);
        [c setObjectValue: @2];
        expect([[c titleOfSelectedItem] isEqualToString: @"item2"] && [[c title] isEqualToString: @"item2"],
               "setObjectValue:@2 shows the title of item 2");
        [c setObjectValue: nil];
        expect([c titleOfSelectedItem] == nil, "setObjectValue:nil leaves no selected item title");

        // the state of the cell is not the selection: a button's click handling toggles it after a selection
        c = cellWithItems(3);
        [c selectItemAtIndex: 2];
        [c setState: ![c state]];
        expect([c indexOfSelectedItem] == 2 && [c state] == 1, "setState: after selecting item 2 keeps item 2 selected");
        c = [[[NSPopUpButtonCell alloc] initTextCell: @"Foo" pullsDown: NO] autorelease];
        expect([[c title] isEqualToString: @"Foo"] && [c indexOfSelectedItem] == 0 && [c numberOfItems] == 1,
               "a cell made with initTextCell:pullsDown: keeps its title and selects its item");
        NSPopUpButton *button = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(0, 0, 100, 24) pullsDown: NO] autorelease];
        [button addItemsWithTitles: [NSArray arrayWithObjects: @"a", @"b", @"c", nil]];
        [button selectItemAtIndex: 2];
        [[button cell] setState: ![[button cell] state]];
        expect([button indexOfSelectedItem] == 2 && [[button titleOfSelectedItem] isEqualToString: @"c"],
               "a pop-up button keeps its selection after its cell's state is toggled");

        c = [[[NSPopUpButtonCell alloc] initTextCell: @"" pullsDown: YES] autorelease];
        [c addItemWithTitle: @"item0"];
        [c addItemWithTitle: @"item1"];
        [c setTitle: @"Pull"];
        expect([[c title] isEqualToString: @"Pull"], "a pull-down cell keeps the title set by setTitle:");

        for (int outline = 0; outline < 2; outline++) {
            const char *kind = outline ? "outline view" : "table";
            char line[96];

            snprintf(line, sizeof line, "%s, value 2 selects item 2", kind);
            expect(tableIndexForValue(@2, outline) == 2, line);
            snprintf(line, sizeof line, "%s, value 9 selects nothing", kind);
            expect(tableIndexForValue(@9, outline) == -1, line);
            snprintf(line, sizeof line, "%s, nil value selects nothing", kind);
            expect(tableIndexForValue(nil, outline) == -1, line);
            snprintf(line, sizeof line, "%s, string value selects the item with that title", kind);
            expect(tableIndexForValue(@"item1", outline) == 1, line);
        }
    }
    printf("%s\n", failures ? "FAILED" : "ALL PASSED");
    return failures != 0;
}
