/*
 * Guest test: NSTreeController insertion/removal/capability methods (including
 * sortDescriptors, unsorted multi-selection, and immutable NSArray content)
 * and view-based NSOutlineView editColumn:row:withEvent:select:.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface TreeNodeModel : NSObject {
    NSString *_name;
    NSMutableArray *_children;
}
@property (copy) NSString *name;
@property (retain) NSMutableArray *children;
@end

@implementation TreeNodeModel
@synthesize name = _name;
@synthesize children = _children;
- (instancetype) init {
    if ((self = [super init])) {
        _name = [@"Untitled" copy];
        _children = [[NSMutableArray alloc] init];
    }
    return self;
}
- (void) dealloc {
    [_name release];
    [_children release];
    [super dealloc];
}
@end

@interface ViewOutlineDelegate : NSObject <NSOutlineViewDataSource, NSOutlineViewDelegate> {
@public
    NSMutableArray *_roots;
    NSTableCellView *_createdCell;
    BOOL _editableField;
}
@end

@implementation ViewOutlineDelegate
- (instancetype) init {
    if ((self = [super init]))
        _editableField = YES;
    return self;
}
- (void) dealloc {
    [_roots release];
    [_createdCell release];
    [super dealloc];
}
- (NSInteger) outlineView: (NSOutlineView *) ov numberOfChildrenOfItem: (id) item {
    (void)ov;
    return item == nil ? [_roots count] : [[(TreeNodeModel *)item children] count];
}
- (BOOL) outlineView: (NSOutlineView *) ov isItemExpandable: (id) item {
    (void)ov; (void)item;
    return YES;
}
- (id) outlineView: (NSOutlineView *) ov child: (NSInteger) index ofItem: (id) item {
    (void)ov;
    return item == nil ? [_roots objectAtIndex: index]
                       : [[(TreeNodeModel *)item children] objectAtIndex: index];
}
- (NSView *) outlineView: (NSOutlineView *) ov viewForTableColumn: (NSTableColumn *) col item: (id) item {
    (void)ov; (void)col;
    NSTableCellView *cell = [[[NSTableCellView alloc] initWithFrame: NSMakeRect(0, 0, 180, 20)] autorelease];
    NSTextField *tf = [[[NSTextField alloc] initWithFrame: NSMakeRect(0, 0, 180, 20)] autorelease];
    [tf setEditable: _editableField];
    [tf setStringValue: [(TreeNodeModel *)item name]];
    [cell setTextField: tf];
    [cell addSubview: tf];
    [_createdCell release];
    _createdCell = [cell retain];
    return cell;
}
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];

    // 1. NSTreeController insertion/removal/capabilities
    NSAutoreleasePool *tcPool = [NSAutoreleasePool new];
    NSTreeController *tc = [[NSTreeController alloc] init];
    [tc setObjectClass: [TreeNodeModel class]];
    [tc setChildrenKeyPath: @"children"];
    [tc setEditable: YES];
    [tc setSelectsInsertedObjects: YES];

    expect([tc canAdd] && [tc canInsert] && ![tc canInsertChild],
           "canAdd/canInsert YES and canInsertChild NO with empty selection");

    [tc add: nil];
    expect([[[tc arrangedObjects] childNodes] count] == 1 && [[tc selectedNodes] count] == 1,
           "add: inserts root object and selects it");
    expect([tc canInsertChild], "canInsertChild YES with single selection");

    [tc addChild: nil];
    NSTreeNode *rootNode = [[[tc arrangedObjects] childNodes] objectAtIndex: 0];
    expect([[rootNode childNodes] count] == 1,
           "addChild: inserts child under selected node");

    [tc remove: nil];
    NSTreeNode *rootAfterRemove = [[[tc arrangedObjects] childNodes] objectAtIndex: 0];
    expect([[rootAfterRemove childNodes] count] == 0,
           "remove: deletes selected child node");
    [tc release];
    [tcPool drain];

    // 2. Sorted removal removes the arranged object, not the wrong backing index
    NSAutoreleasePool *tcPool2 = [NSAutoreleasePool new];
    NSTreeController *tc2 = [[[NSTreeController alloc] init] autorelease];
    [tc2 setObjectClass: [TreeNodeModel class]];
    [tc2 setChildrenKeyPath: @"children"];
    [tc2 setEditable: YES];
    TreeNodeModel *z = [[[TreeNodeModel alloc] init] autorelease];
    [z setName: @"Zulu"];
    TreeNodeModel *a = [[[TreeNodeModel alloc] init] autorelease];
    [a setName: @"Alpha"];
    [tc2 setContent: [NSArray arrayWithObjects: z, a, nil]]; // non-mutable NSArray
    [tc2 setSortDescriptors: [NSArray arrayWithObject: [NSSortDescriptor sortDescriptorWithKey: @"name" ascending: YES]]];
    [tc2 removeObjectAtArrangedObjectIndexPath: [NSIndexPath indexPathWithIndex: 0]]; // Alpha
    expect([[tc2 content] count] == 1 && [[tc2 content] objectAtIndex: 0] == z,
           "sortDescriptors + removeObjectAtArrangedObjectIndexPath: removes arranged Alpha, leaves Zulu");

    // 3. Unsorted multi-selection remove (with autoreleased controller drained via pool):
    TreeNodeModel *b = [[[TreeNodeModel alloc] init] autorelease];
    [b setName: @"Bravo"];
    TreeNodeModel *c = [[[TreeNodeModel alloc] init] autorelease];
    [c setName: @"Charlie"];
    [tc2 setSortDescriptors: nil];
    [tc2 setContent: [NSMutableArray arrayWithObjects: a, b, c, nil]];
    [tc2 setSelectionIndexPaths: [NSArray arrayWithObjects:
                                     [NSIndexPath indexPathWithIndex: 2],
                                     [NSIndexPath indexPathWithIndex: 0], nil]];
    expect([[[tc2 selection] valueForKey: @"name"] isEqual: NSMultipleValuesMarker],
           "selection proxy reads selected objects before dealloc");
    [tc2 remove: nil];
    expect([[tc2 content] count] == 1 && [[tc2 content] objectAtIndex: 0] == b,
           "unsorted multi-selection remove: deletes both selected items cleanly");
    [b retain];
    [tcPool2 drain];
    [b setName: @"MutatedAfterControllerDealloc"];
    expect([[b name] isEqualToString: @"MutatedAfterControllerDealloc"],
           "mutating previously selected model after NSTreeController dealloc does not crash");
    [b release];

    // 4. View-based NSOutlineView editColumn:row:withEvent:select:
    NSWindow *win = [[[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 300, 200)
                                                 styleMask: NSWindowStyleMaskTitled
                                                   backing: NSBackingStoreBuffered
                                                     defer: NO] autorelease];
    NSOutlineView *ov = [[[NSOutlineView alloc] initWithFrame: NSMakeRect(0, 0, 280, 180)] autorelease];
    NSTableColumn *col = [[[NSTableColumn alloc] initWithIdentifier: @"name"] autorelease];
    [col setEditable: YES];
    [ov addTableColumn: col];
    [ov setOutlineTableColumn: col];

    ViewOutlineDelegate *del = [[[ViewOutlineDelegate alloc] init] autorelease];
    TreeNodeModel *m = [[[TreeNodeModel alloc] init] autorelease];
    [m setName: @"Folder"];
    del->_roots = [[NSMutableArray alloc] initWithObjects: m, nil];
    [ov setDataSource: del];
    [ov setDelegate: del];
    [win setContentView: ov];
    [win orderFront: nil];
    [ov reloadData];

    // Before first draw, editing must attach cellView and focus its textField's editor
    BOOL threw = NO;
    @try {
        [ov editColumn: 0 row: 0 withEvent: nil select: YES];
    } @catch (NSException *ex) {
        threw = YES;
        fprintf(stderr, "unexpected exception: %s\n", [[ex description] UTF8String]);
    }
    id fr = [win firstResponder];
    BOOL editorFocused = [fr isKindOfClass: [NSText class]] &&
                         [(NSText *)fr delegate] == [del->_createdCell textField];
    expect(!threw && del->_createdCell != nil && [del->_createdCell superview] == ov && editorFocused,
           "view-based NSOutlineView editColumn: attaches cellView and focuses textField editor");

    // Non-editable textField in view-based NSOutlineView must not throw
    del->_editableField = NO;
    [ov reloadData];
    BOOL threwNonEdit = NO;
    @try {
        [ov editColumn: 0 row: 0 withEvent: nil select: YES];
    } @catch (NSException *ex) {
        threwNonEdit = YES;
    }
    expect(!threwNonEdit,
           "view-based NSOutlineView with non-editable textField does not throw");

    [ov setDataSource: nil];
    [ov setDelegate: nil];
    [win close];
    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
