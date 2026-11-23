/*
Guest test: a view-based table or outline view gives the cell views the delegate made their row's NSBackgroundStyle (public
NSBackgroundStyle documentation): when the view is made and whenever the selection or the focus changes; Emphasized for a selected
row of a table that has the focus in the key window, Normal otherwise. An application's cell classes retint their labels in
-setBackgroundStyle:, which was never sent. The selected row is filled with the accent selection colour (not the pure blue of the
backend's selectedControlColor), and the controls inside a cell view follow the style: text in a system colour turns white when emphasized.

Deletion probes: remove -_applyBackgroundStyleToCellView:row: from -_cellViewFromDelegate:column:row: and the make-time check fails;
remove -_updateCellViewBackgroundStyles from -_setSelectedRowIndexes: and the selection checks fail; make -_selectionHighlightColor
return selectedControlColor and the colour check fails; remove passBackgroundStyle() in -_applyBackgroundStyleToCellView:row: and the label
checks fail; make the table not re-evaluate after -resignFirstResponder and the focus-inside-the-table check fails; make
followsBackgroundStyle() answer YES for any named colour and the systemRed check fails.
The selection-change update walks the cell views made so far (those of the rows drawn since the last reload), not every row.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface NSTableView (BackgroundStyleProbe)
- (BOOL)_selectionIsEmphasized;
- (NSColor *)_selectionHighlightColor;
- (void)_updateCellViewBackgroundStyles;
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

// Records what the table sends, as an application's cell class that retints its labels would receive it.
@interface RecordingCell : NSTableCellView { @public NSMutableArray *styles; } @end
@implementation RecordingCell
- (void)setBackgroundStyle:(NSInteger)style {
    if (styles == nil) styles = [NSMutableArray new];
    [styles addObject:[NSNumber numberWithInteger:style]];
    [super setBackgroundStyle:style];
}
@end

// A cell view built by an application: its own -setBackgroundStyle: does not call super, as an application's retinting may not.
@interface LabelCell : NSView { @public NSTextField *label; NSTextField *custom; NSImageView *image; NSNumber *received; } @end
@implementation LabelCell
- (id)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        label = [[[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 50, 20)] autorelease];
        [label setStringValue:@"Notes"];
        [label setTextColor:[NSColor labelColor]];
        custom = [[[NSTextField alloc] initWithFrame:NSMakeRect(50, 0, 50, 20)] autorelease];
        [custom setStringValue:@"Count"];
        [custom setTextColor:[NSColor colorWithCalibratedRed:1 green:0 blue:0 alpha:1]];
        image = [[[NSImageView alloc] initWithFrame:NSMakeRect(100, 0, 20, 20)] autorelease];
        [self addSubview:label];
        [self addSubview:custom];
        [self addSubview:image];
    }
    return self;
}
- (void)setBackgroundStyle:(NSInteger)style { [received release]; received = [[NSNumber numberWithInteger:style] retain]; }
@end

@interface FocusView : NSView @end
@implementation FocusView
- (BOOL)acceptsFirstResponder { return YES; }
@end

static void spin(NSTimeInterval seconds) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

// The window server is not needed: the test says whether the table has the focus.
@interface FocusedTable : NSTableView { @public BOOL focused; } @end
@implementation FocusedTable
- (BOOL)_selectionIsEmphasized { return focused; }
@end
@interface FocusedOutline : NSOutlineView { @public BOOL focused; } @end
@implementation FocusedOutline
- (BOOL)_selectionIsEmphasized { return focused; }
@end

@interface Delegate : NSObject <NSTableViewDataSource, NSTableViewDelegate, NSOutlineViewDataSource, NSOutlineViewDelegate> @end
@implementation Delegate
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return 3; }
- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)c row:(NSInteger)row {
    if (row == 2)
        return [[[LabelCell alloc] initWithFrame:NSMakeRect(0, 0, 120, 20)] autorelease];
    return [[[RecordingCell alloc] initWithFrame:NSMakeRect(0, 0, 100, 20)] autorelease];
}
- (NSInteger)outlineView:(NSOutlineView *)o numberOfChildrenOfItem:(id)item { return item ? 0 : 2; }
- (id)outlineView:(NSOutlineView *)o child:(NSInteger)index ofItem:(id)item { return [NSString stringWithFormat:@"item%ld", (long)index]; }
- (BOOL)outlineView:(NSOutlineView *)o isItemExpandable:(id)item { return NO; }
- (id)outlineView:(NSOutlineView *)o objectValueForTableColumn:(NSTableColumn *)c byItem:(id)item { return nil; }
- (NSView *)outlineView:(NSOutlineView *)o viewForTableColumn:(NSTableColumn *)c item:(id)item {
    return [[[RecordingCell alloc] initWithFrame:NSMakeRect(0, 0, 100, 20)] autorelease];
}
@end

static RecordingCell *cellAt(NSTableView *table, NSInteger row) {
    return (RecordingCell *)[table viewAtColumn:0 row:row makeIfNecessary:YES];
}

static NSArray *log_(NSInteger style) { return [NSArray arrayWithObject:[NSNumber numberWithInteger:style]]; }

static BOOL isPureBlue(NSColor *color) {
    NSColor *rgb = [color colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    if (rgb == nil) return YES;
    return [rgb redComponent] < 0.01 && [rgb greenComponent] < 0.01 && [rgb blueComponent] > 0.99;
}

static CGFloat redOf(NSColor *color) {
    return [[color colorUsingColorSpaceName:NSCalibratedRGBColorSpace] redComponent];
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    Delegate *delegate = [[Delegate new] autorelease];

    FocusedTable *table = [[[FocusedTable alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)] autorelease];
    [table addTableColumn:[[[NSTableColumn alloc] initWithIdentifier:@"c"] autorelease]];
    [table setDataSource:delegate];
    [table setDelegate:delegate];
    [table setAllowsEmptySelection:YES];
    [table reloadData];
    table->focused = YES;

    RecordingCell *first = cellAt(table, 0);
    RecordingCell *second = cellAt(table, 1);
    expect([first->styles isEqual:log_(NSBackgroundStyleNormal)], "a made cell view is given NSBackgroundStyleNormal once");
    expect([second->styles isEqual:log_(NSBackgroundStyleNormal)], "so is the cell view of another row");

    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    expect([[first->styles lastObject] integerValue] == NSBackgroundStyleEmphasized, "selecting a row of a focused table emphasizes its cell view");
    expect([first backgroundStyle] == NSBackgroundStyleEmphasized, "the cell view reports the style");
    expect([second->styles count] == 1, "the cell view of an unselected row is not sent anything again");

    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    expect([[first->styles lastObject] integerValue] == NSBackgroundStyleNormal, "the row that lost the selection goes back to normal");
    expect([[second->styles lastObject] integerValue] == NSBackgroundStyleEmphasized, "the newly selected row is emphasized");

    table->focused = NO;
    [table _updateCellViewBackgroundStyles];
    expect([[second->styles lastObject] integerValue] == NSBackgroundStyleNormal, "a selected row of a table without the focus is normal");
    NSUInteger count = [second->styles count];
    [table _updateCellViewBackgroundStyles];
    expect([second->styles count] == count, "an unchanged style is not sent again");
    table->focused = YES;
    [table _updateCellViewBackgroundStyles];
    expect([[second->styles lastObject] integerValue] == NSBackgroundStyleEmphasized, "the table getting the focus emphasizes the selection");

    NSTableView *plain = [[[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    expect(![plain _selectionIsEmphasized], "a table outside any window is not emphasized");

    // The selection colour.
    NSColor *emphasized = [table _selectionHighlightColor];
    expect(!isPureBlue(emphasized), "the emphasized selection colour is not pure blue");
    expect(!isPureBlue([NSColor selectedContentBackgroundColor]) && [emphasized isEqual:[NSColor selectedContentBackgroundColor]],
           "it is the selected content background colour");
    table->focused = NO;
    NSColor *unemphasized = [table _selectionHighlightColor];
    expect([unemphasized isEqual:[NSColor unemphasizedSelectedContentBackgroundColor]] && redOf(unemphasized) > 0.5,
           "a table without the focus shows a light selection");

    // An outline view does the same.
    FocusedOutline *outline = [[[FocusedOutline alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)] autorelease];
    NSTableColumn *column = [[[NSTableColumn alloc] initWithIdentifier:@"o"] autorelease];
    [outline addTableColumn:column];
    [outline setOutlineTableColumn:column];
    [outline setDataSource:delegate];
    [outline setDelegate:delegate];
    [outline setAllowsEmptySelection:YES];
    [outline reloadData];
    outline->focused = YES;
    RecordingCell *item = cellAt(outline, 0);
    expect([item->styles isEqual:log_(NSBackgroundStyleNormal)], "an outline's cell view is given the normal style when made");
    [outline selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    expect([[item->styles lastObject] integerValue] == NSBackgroundStyleEmphasized, "selecting an outline row emphasizes its cell view");

    // The controls inside a cell view follow the style, whatever the cell view's class does in -setBackgroundStyle:.
    table->focused = YES;
    LabelCell *own = (LabelCell *)[table viewAtColumn:0 row:2 makeIfNecessary:YES];
    expect([own isKindOfClass:[LabelCell class]], "the delegate's third cell view is a plain view that does not pass the style on");
    expect([[own->label cell] backgroundStyle] == NSBackgroundStyleNormal, "its label starts normal");
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:2] byExtendingSelection:NO];
    expect([own->received integerValue] == NSBackgroundStyleEmphasized, "the cell view itself is sent the style");
    expect([[own->label cell] backgroundStyle] == NSBackgroundStyleEmphasized && [[own->image cell] backgroundStyle] == NSBackgroundStyleEmphasized,
           "the table passes the style to the label and the image inside it");
    NSColor *shown = [[[[own->label cell] attributedStringValue] attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL]
                         colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    expect(shown != nil && [shown redComponent] > 0.99 && [shown greenComponent] > 0.99 && [shown blueComponent] > 0.99,
           "a label in a system text colour is drawn white on an emphasized row");
    NSColor *kept = [[[[own->custom cell] attributedStringValue] attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL]
                        colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    expect(kept != nil && [kept redComponent] > 0.99 && [kept greenComponent] < 0.01, "a label with a colour the application chose keeps it");
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    NSColor *normal = [[[[own->label cell] attributedStringValue] attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL]
                          colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    expect([[own->label cell] backgroundStyle] == NSBackgroundStyleNormal && normal != nil && [normal redComponent] < 0.5,
           "and back to its own colour once the row is not selected");

    // Colours the application chose inside an attributed value, and system colours that are not label colours, are kept.
    NSTextFieldCell *rich = [[[NSTextFieldCell alloc] initTextCell:@""] autorelease];
    NSMutableAttributedString *text = [[[NSMutableAttributedString alloc] initWithString:@"plain link label"] autorelease];
    [text addAttribute:NSForegroundColorAttributeName value:[NSColor colorWithCalibratedRed:1 green:0 blue:0 alpha:1] range:NSMakeRange(6, 4)];
    [text addAttribute:NSForegroundColorAttributeName value:[NSColor labelColor] range:NSMakeRange(11, 5)];
    [rich setAttributedStringValue:text];
    [rich setBackgroundStyle:NSBackgroundStyleEmphasized];
    NSAttributedString *shownText = [rich attributedStringValue];
    NSColor *(^colorAt)(NSUInteger) = ^NSColor *(NSUInteger at) {
        return [[shownText attribute:NSForegroundColorAttributeName atIndex:at effectiveRange:NULL] colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    };
    expect(colorAt(0) != nil && [colorAt(0) greenComponent] > 0.99, "a range without a colour is white on an emphasized row");
    expect(colorAt(7) != nil && [colorAt(7) redComponent] > 0.99 && [colorAt(7) greenComponent] < 0.01, "a range the application coloured keeps its colour");
    expect(colorAt(12) != nil && [colorAt(12) greenComponent] > 0.99, "a range in a label colour turns white");
    NSTextFieldCell *systemRed = [[[NSTextFieldCell alloc] initTextCell:@"x"] autorelease];
    [systemRed setTextColor:[NSColor systemRedColor]];
    [systemRed setBackgroundStyle:NSBackgroundStyleEmphasized];
    NSColor *redShown = [[[systemRed attributedStringValue] attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL]
                            colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    expect(redShown != nil && [redShown greenComponent] < 0.5, "a system colour that is not a label colour (systemRed) is kept");

    // The real focus path, with no override: a window that is key, the table that gets and loses the focus, and a view inside the
    // table (a field being edited in a cell) that takes the focus from it.
    [NSApplication sharedApplication];
    NSWindow *window = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 300, 200) styleMask:NSWindowStyleMaskTitled
                                                      backing:NSBackingStoreBuffered defer:YES] autorelease];
    NSTableView *live = [[[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)] autorelease];
    [live addTableColumn:[[[NSTableColumn alloc] initWithIdentifier:@"l"] autorelease]];
    [live setDataSource:delegate];
    [live setDelegate:delegate];
    [live setAllowsEmptySelection:YES];
    [window setContentView:live];
    [live reloadData];
    RecordingCell *liveCell = cellAt(live, 0);
    [live selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    expect([liveCell backgroundStyle] == NSBackgroundStyleNormal, "a selected row of a window that is not key is normal");
    [window makeFirstResponder:live];
    expect([liveCell backgroundStyle] == NSBackgroundStyleNormal, "the focus without a key window is still normal");
    [window becomeKeyWindow];
    expect([window isKeyWindow] && [liveCell backgroundStyle] == NSBackgroundStyleEmphasized, "the window becoming key emphasizes the selected row");
    FocusView *inner = [[[FocusView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
    [live addSubview:inner];
    [window makeFirstResponder:inner];
    spin(0.1);
    expect([liveCell backgroundStyle] == NSBackgroundStyleEmphasized, "the focus moving to a view inside the table keeps the row emphasized");
    [window makeFirstResponder:live];
    [window makeFirstResponder:nil];
    expect([liveCell backgroundStyle] == NSBackgroundStyleNormal, "the table losing the focus makes the row normal");
    spin(0.1);
    expect([liveCell backgroundStyle] == NSBackgroundStyleNormal, "and it stays normal once the window has settled");

    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
