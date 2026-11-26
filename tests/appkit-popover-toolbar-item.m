/*
 * Guest test: -[NSPopover showRelativeToToolbarItem:] positions the popover
 * below a toolbar item (using its custom view, flipped or unflipped, or its
 * enclosing toolbar item view), raises NSInvalidArgumentException for nil,
 * and raises NSInternalInconsistencyException for a detached item.
 */
#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <unistd.h>

@interface NSToolbarItem (TestInternal)
- (NSView *) _enclosingView;
@end

@interface FlippedToolbarView : NSView
@end
@implementation FlippedToolbarView
- (BOOL) isFlipped { return YES; }
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

static void pumpEvents(NSTimeInterval seconds) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([until timeIntervalSinceNow] > 0) {
        NSEvent *ev = [NSApp nextEventMatchingMask:NSAnyEventMask
                                         untilDate:until
                                            inMode:NSDefaultRunLoopMode
                                           dequeue:YES];
        if (ev != nil)
            [NSApp sendEvent:ev];
    }
}

static BOOL anchoredBelow(NSRect popFrame, NSRect anchorScreen) {
    return fabs(NSMaxY(popFrame) - NSMinY(anchorScreen)) <= 1.0 &&
           fabs(NSMidX(popFrame) - NSMidX(anchorScreen)) <= 1.0;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];

    NSWindow *win = [[[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 400, 300)
                                                 styleMask:NSWindowStyleMaskTitled
                                                   backing:NSBackingStoreBuffered
                                                     defer:NO] autorelease];
    [win orderFront:nil];
    pumpEvents(0.05);

    NSToolbar *toolbar = [[[NSToolbar alloc] initWithIdentifier:@"TestToolbar"] autorelease];
    [win setToolbar:toolbar];
    [toolbar insertItemWithItemIdentifier:@"FormatItem" atIndex:0];
    NSToolbarItem *installed = [[toolbar items] objectAtIndex:0];

    NSViewController *vc = [[[NSViewController alloc] init] autorelease];
    NSView *content = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 140, 80)] autorelease];
    [vc setView:content];

    NSPopover *popover = [[[NSPopover alloc] init] autorelease];
    [popover setContentViewController:vc];

    BOOL threw = NO;
    @try {
        [popover showRelativeToToolbarItem:installed];
    } @catch (NSException *ex) {
        threw = YES;
        fprintf(stderr, "unexpected exception: %s\n", [[ex description] UTF8String]);
    }
    NSView *enclosing = [installed _enclosingView];
    NSRect stdAnchor = [win convertRectToScreen:[enclosing convertRect:[enclosing bounds] toView:nil]];
    NSRect popFrame = [[content window] frame];
    expect(!threw && [popover isShown] && anchoredBelow(popFrame, stdAnchor),
           "showRelativeToToolbarItem: shows popover anchored below standard toolbar item");
    [popover close];
    expect(![popover isShown], "close hides popover");

    // Custom unflipped view
    NSView *unflipped = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 40, 24)] autorelease];
    [installed setView:unflipped];
    [popover showRelativeToToolbarItem:installed];
    NSRect unflippedAnchor = [win convertRectToScreen:[unflipped convertRect:[unflipped bounds] toView:nil]];
    NSRect unflippedPop = [[content window] frame];
    expect([popover isShown] && anchoredBelow(unflippedPop, unflippedAnchor),
           "showRelativeToToolbarItem: positions anchored below custom unflipped view");
    [popover close];

    // Custom flipped view
    FlippedToolbarView *flipped = [[[FlippedToolbarView alloc] initWithFrame:NSMakeRect(0, 0, 40, 24)] autorelease];
    [installed setView:flipped];
    [popover showRelativeToToolbarItem:installed];
    NSRect flippedAnchor = [win convertRectToScreen:[flipped convertRect:[flipped bounds] toView:nil]];
    NSRect flippedPop = [[content window] frame];
    expect([popover isShown] && anchoredBelow(flippedPop, flippedAnchor),
           "showRelativeToToolbarItem: positions anchored below custom flipped view");
    [popover close];

    // Nil toolbar item
    BOOL threwNil = NO;
    @try {
        [popover showRelativeToToolbarItem:nil];
    } @catch (NSException *ex) {
        threwNil = [[ex name] isEqualToString:NSInvalidArgumentException];
    }
    expect(threwNil, "showRelativeToToolbarItem:nil raises NSInvalidArgumentException");

    // Detached toolbar item (not in any window)
    NSToolbarItem *detached = [[[NSToolbarItem alloc] initWithItemIdentifier:@"Detached"] autorelease];
    BOOL threwDetached = NO;
    @try {
        [popover showRelativeToToolbarItem:detached];
    } @catch (NSException *ex) {
        threwDetached = [[ex name] isEqualToString:NSInternalInconsistencyException];
    }
    expect(threwDetached, "showRelativeToToolbarItem:detached raises NSInternalInconsistencyException");

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
