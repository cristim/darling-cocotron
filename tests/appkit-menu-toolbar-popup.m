/*
 * Guest test: -[NSMenu popUpMenuPositioningItem:atLocation:inView:] validates
 * positioningItem and detached views, NSSubmenuView computes item rects for
 * positioning, and NSMenuToolbarItem with NULL action stays enabled/disabled
 * appropriately across NSToolbar validateVisibleItems and handles mouseDown:.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

@interface NSToolbarItem (TestInternal)
- (NSView *)_enclosingView;
@end

@interface NSSubmenuView : NSView
- (instancetype)initWithMenu:(NSMenu *)menu;
- (NSRect)rectForMenuItem:(NSMenuItem *)targetItem;
@end

@interface TestMenuToolbarDelegate : NSObject <NSToolbarDelegate> {
    NSMenuToolbarItem *_item;
}
- (instancetype)initWithItem:(NSMenuToolbarItem *)item;
@end

@implementation TestMenuToolbarDelegate
- (instancetype)initWithItem:(NSMenuToolbarItem *)item {
    if ((self = [super init]))
        _item = [item retain];
    return self;
}
- (void)dealloc {
    [_item release];
    [super dealloc];
}
- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar
     itemForItemIdentifier:(NSToolbarItemIdentifier)itemIdentifier
 willBeInsertedIntoToolbar:(BOOL)flag {
    return _item;
}
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];

    NSMenu *emptyMenu = [[[NSMenu alloc] initWithTitle:@"Empty"] autorelease];
    BOOL threw = NO;
    BOOL opened = YES;
    @try {
        opened = [emptyMenu popUpMenuPositioningItem:nil atLocation:NSMakePoint(10, 10) inView:nil];
    } @catch (NSException *ex) {
        threw = YES;
        fprintf(stderr, "unexpected exception: %s\n", [[ex description] UTF8String]);
    }
    expect(!threw && !opened, "popUpMenuPositioningItem: returns NO on empty menu without throwing");

    // Detached view (not in a window) must return NO rather than treating local coords as screen coords.
    NSMenu *nonEmpty = [[[NSMenu alloc] initWithTitle:@"NonEmpty"] autorelease];
    NSMenuItem *first = [nonEmpty addItemWithTitle:@"First" action:NULL keyEquivalent:@""];
    NSMenuItem *second = [nonEmpty addItemWithTitle:@"Second" action:NULL keyEquivalent:@""];
    NSView *detachedView = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 50, 30)] autorelease];
    expect(![nonEmpty popUpMenuPositioningItem:nil atLocation:NSZeroPoint inView:detachedView],
           "popUpMenuPositioningItem:inView: returns NO for detached view");

    // Verify NSSubmenuView rectForMenuItem: ordering for positioningItem.
    NSSubmenuView *subview = [[[NSSubmenuView alloc] initWithMenu:nonEmpty] autorelease];
    NSRect r1 = [subview rectForMenuItem:first];
    NSRect r2 = [subview rectForMenuItem:second];
    expect(!NSIsEmptyRect(r1) && !NSIsEmptyRect(r2) && NSMinY(r2) > NSMinY(r1),
           "NSSubmenuView rectForMenuItem: advances Y for subsequent items");

    // Foreign positioningItem must raise NSInvalidArgumentException.
    NSMenuItem *foreign = [[[NSMenuItem alloc] initWithTitle:@"Foreign" action:NULL keyEquivalent:@""] autorelease];
    BOOL threwForeign = NO;
    @try {
        [nonEmpty popUpMenuPositioningItem:foreign atLocation:NSZeroPoint inView:detachedView];
    } @catch (NSException *ex) {
        threwForeign = [[ex name] isEqualToString:NSInvalidArgumentException];
    }
    expect(threwForeign, "popUpMenuPositioningItem: raises NSInvalidArgumentException for item not in menu");

    // NSMenuToolbarItem with NULL action preserves enabled/disabled state across validateVisibleItems
    // and handles mouseDown: on its enclosing view without throwing.
    NSWindow *win = [[[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 400, 300)
                                                 styleMask:NSWindowStyleMaskTitled
                                                   backing:NSBackingStoreBuffered
                                                     defer:NO] autorelease];
    NSMenuToolbarItem *mti = [[[NSMenuToolbarItem alloc] initWithItemIdentifier:@"ViewOptions"] autorelease];
    TestMenuToolbarDelegate *del = [[[TestMenuToolbarDelegate alloc] initWithItem:mti] autorelease];

    NSToolbar *toolbar = [[[NSToolbar alloc] initWithIdentifier:@"MenuToolbar"] autorelease];
    [toolbar setDelegate:del];
    [toolbar insertItemWithItemIdentifier:@"ViewOptions" atIndex:0];
    [win setToolbar:toolbar];
    [win orderFront:nil];
    [toolbar validateVisibleItems];
    NSToolbarItem *installed = [[toolbar items] count] > 0 ? [[toolbar items] objectAtIndex:0] : nil;
    expect(installed == mti && [installed isEnabled] && [installed action] == NULL,
           "NSMenuToolbarItem with NULL action remains enabled after validateVisibleItems");

    [mti setEnabled:NO];
    [toolbar validateVisibleItems];
    expect(![mti isEnabled], "manually disabled NSMenuToolbarItem stays disabled after validateVisibleItems");
    [mti setEnabled:YES];

    NSView *itemView = [mti _enclosingView];
    NSEvent *down = [NSEvent mouseEventWithType:NSLeftMouseDown
                                       location:[itemView convertPoint:NSMakePoint(5, 5) toView:nil]
                                  modifierFlags:0
                                      timestamp:0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                    eventNumber:1
                                     clickCount:1
                                       pressure:1.0];
    BOOL mouseThrew = NO;
    @try {
        [itemView mouseDown:down];
    } @catch (NSException *ex) {
        mouseThrew = YES;
    }
    expect(!mouseThrew, "NSToolbarItemView mouseDown: on empty NSMenuToolbarItem returns cleanly");

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
