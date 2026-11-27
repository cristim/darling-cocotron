/*
 * Guest test: Notes AppKit support methods:
 * - NSScrollView hasBottomShadow / setHasBottomShadow:
 * - NSTableView draggingDestinationFeedbackStyle and rowViewAtRow:makeIfNecessary:
 * - NSViewController nib-less view creation
 * - NSTextView +_supportsWritingTools and -textCheckingController
 */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface StaticRowsDataSource : NSObject <NSTableViewDataSource>
@end
@implementation StaticRowsDataSource
- (NSInteger) numberOfRowsInTableView: (NSTableView *) tv { (void)tv; return 3; }
- (id) tableView: (NSTableView *) tv objectValueForTableColumn: (NSTableColumn *) col row: (NSInteger) row {
    (void)tv; (void)col;
    return [NSString stringWithFormat: @"Row %ld", (long)row];
}
@end

@interface NiblessSubViewController : NSViewController
@end
@implementation NiblessSubViewController
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];

    // 1. NSScrollView hasBottomShadow
    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 0, 200, 200)] autorelease];
    expect([sv hasBottomShadow] == NO, "NSScrollView hasBottomShadow defaults to NO");
    [sv setHasBottomShadow: YES];
    expect([sv hasBottomShadow] == YES, "NSScrollView setHasBottomShadow:YES round-trips");
    [sv setHasBottomShadow: NO];
    expect([sv hasBottomShadow] == NO, "NSScrollView setHasBottomShadow:NO round-trips");

    // 2. NSTableView draggingDestinationFeedbackStyle & rowViewAtRow:makeIfNecessary:
    NSTableView *tv = [[[NSTableView alloc] initWithFrame: NSMakeRect(0, 0, 200, 100)] autorelease];
    StaticRowsDataSource *ds = [[[StaticRowsDataSource alloc] init] autorelease];
    NSTableColumn *col = [[[NSTableColumn alloc] initWithIdentifier: @"col"] autorelease];
    [tv addTableColumn: col];
    [tv setDataSource: ds];
    [tv reloadData];
    expect([tv draggingDestinationFeedbackStyle] == NSTableViewDraggingDestinationFeedbackStyleRegular,
           "NSTableView draggingDestinationFeedbackStyle defaults to Regular");
    [tv setDraggingDestinationFeedbackStyle: NSTableViewDraggingDestinationFeedbackStyleSourceList];
    expect([tv draggingDestinationFeedbackStyle] == NSTableViewDraggingDestinationFeedbackStyleSourceList,
           "NSTableView setDraggingDestinationFeedbackStyle: round-trips");
    expect([tv rowViewAtRow: -1 makeIfNecessary: YES] == nil,
           "rowViewAtRow:-1 makeIfNecessary:YES returns nil");
    expect([tv rowViewAtRow: 99 makeIfNecessary: YES] == nil,
           "rowViewAtRow:99 makeIfNecessary:YES returns nil");
    expect([tv rowViewAtRow: 0 makeIfNecessary: NO] == nil,
           "rowViewAtRow:0 makeIfNecessary:NO returns nil");
    NSTableRowView *rowView = [tv rowViewAtRow: 1 makeIfNecessary: YES];
    expect(rowView != nil && [rowView isKindOfClass: [NSTableRowView class]] &&
           NSEqualRects([rowView frame], [tv rectOfRow: 1]),
           "rowViewAtRow:1 makeIfNecessary:YES returns NSTableRowView with rectOfRow: frame");

    // 3. NSViewController nib-less view creation (base class and subclass)
    NSViewController *vc = [[[NSViewController alloc] init] autorelease];
    NSView *vcView = [vc view];
    expect(vcView != nil && [vcView isKindOfClass: [NSView class]],
           "nib-less NSViewController creates an empty NSView");
    NiblessSubViewController *subVC = [[[NiblessSubViewController alloc] init] autorelease];
    NSView *subView = [subVC view];
    expect(subView != nil && [subView isKindOfClass: [NSView class]],
           "nib-less NSViewController subclass creates an empty NSView");

    // 4. NSTextView _supportsWritingTools & textCheckingController
    expect([NSTextView _supportsWritingTools] == NO,
           "+[NSTextView _supportsWritingTools] returns NO");
    NSTextView *textView = [[[NSTextView alloc] initWithFrame: NSMakeRect(0, 0, 200, 100)] autorelease];
    NSTextCheckingController *tcc1 = [textView textCheckingController];
    NSTextCheckingController *tcc2 = [textView textCheckingController];
    expect(tcc1 != nil && tcc1 == tcc2 && [tcc1 client] == textView,
           "textCheckingController is cached and points to its textView client");
    [(id)tcc1 performSelector: @selector(invalidate)];

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
