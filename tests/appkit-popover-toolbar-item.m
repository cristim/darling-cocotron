/*
 * Guest test: -[NSPopover showRelativeToToolbarItem:] positions the popover
 * below a toolbar item (using its custom view, flipped or unflipped, or its
 * enclosing toolbar item view), raises NSInvalidArgumentException for nil,
 * and raises NSInternalInconsistencyException for a detached item.
 */
#import <AppKit/AppKit.h>
#include <math.h>
#include <objc/runtime.h>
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

@interface NonKeyChildPanel : NSPanel
@end
@implementation NonKeyChildPanel
- (BOOL) canBecomeKeyWindow { return NO; }
@end

@interface NSObject (WaylandPopupTestHooks)
- (id) platformWindow;
- (BOOL) isPopoverPanel;
- (id) _keyboardTargetWindow;
@end

@interface IntrinsicPopoverView : NSView {
@public
    NSSize _intrinsic;
}
@end
@implementation IntrinsicPopoverView
- (instancetype) initWithFrame: (NSRect) frame {
    if ((self = [super initWithFrame: frame]))
        _intrinsic = NSMakeSize(180, 120);
    return self;
}
- (NSSize) intrinsicContentSize { return _intrinsic; }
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
    expect([installed performSelector:@selector(_view)] == enclosing && enclosing != nil,
           "standard toolbar item _view returns _enclosingView");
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

    // Zero-frame content view falls back to fittingSize/intrinsicContentSize
    NSViewController *intrinsicVC = [[[NSViewController alloc] init] autorelease];
    IntrinsicPopoverView *intrinsicContent = [[[IntrinsicPopoverView alloc] initWithFrame:NSZeroRect] autorelease];
    [intrinsicVC setView:intrinsicContent];
    NSPopover *intrinsicPop = [[[NSPopover alloc] init] autorelease];
    [intrinsicPop setContentViewController:intrinsicVC];
    [intrinsicPop showRelativeToToolbarItem:installed];
    NSRect intrinsicFrame = [[intrinsicContent window] frame];
    expect([intrinsicPop isShown] &&
           fabs(NSWidth(intrinsicFrame) - 180.0) <= 1.0 &&
           fabs(NSHeight(intrinsicFrame) - 120.0) <= 1.0,
           "showRelativeToToolbarItem: falls back to fittingSize when contentSize and frame are zero");
    [intrinsicPop close];

    // Re-show after intrinsicContentSize changes
    intrinsicContent->_intrinsic = NSMakeSize(220, 150);
    [intrinsicPop showRelativeToToolbarItem:installed];
    NSRect reshowFrame = [[intrinsicContent window] frame];
    expect(fabs(NSWidth(reshowFrame) - 220.0) <= 1.0 &&
           fabs(NSHeight(reshowFrame) - 150.0) <= 1.0,
           "re-show picks up updated intrinsicContentSize");
    [intrinsicPop close];

    // Partial contentSize overrides only the specified axis
    [intrinsicPop setContentSize:NSMakeSize(260, 0)];
    [intrinsicPop showRelativeToToolbarItem:installed];
    NSRect partialFrame = [[intrinsicContent window] frame];
    expect(fabs(NSWidth(partialFrame) - 260.0) <= 1.0 &&
           fabs(NSHeight(partialFrame) - 150.0) <= 1.0,
           "partial contentSize preserves intrinsic height");
    [intrinsicPop close];

    // Explicit contentSize overrides both frame and intrinsicContentSize
    [intrinsicPop setContentSize:NSMakeSize(300, 160)];
    [intrinsicPop showRelativeToToolbarItem:installed];
    NSRect explicitFrame = [[intrinsicContent window] frame];
    expect(fabs(NSWidth(explicitFrame) - 300.0) <= 1.0 &&
           fabs(NSHeight(explicitFrame) - 160.0) <= 1.0,
           "explicit contentSize overrides frame and intrinsicContentSize");
    [intrinsicPop close];

    // Single-axis NSViewNoIntrinsicMetric uses frame for the unspecified axis
    NSViewController *singleAxisVC = [[[NSViewController alloc] init] autorelease];
    IntrinsicPopoverView *singleAxisView = [[[IntrinsicPopoverView alloc] initWithFrame:NSMakeRect(0, 0, 50, 90)] autorelease];
    singleAxisView->_intrinsic = NSMakeSize(160, NSViewNoIntrinsicMetric);
    [singleAxisVC setView:singleAxisView];
    NSPopover *singleAxisPop = [[[NSPopover alloc] init] autorelease];
    [singleAxisPop setContentViewController:singleAxisVC];
    [singleAxisPop showRelativeToToolbarItem:installed];
    NSRect singleAxisFrame = [[singleAxisView window] frame];
    expect(fabs(NSWidth(singleAxisFrame) - 160.0) <= 1.0 &&
           fabs(NSHeight(singleAxisFrame) - 90.0) <= 1.0,
           "single-axis NSViewNoIntrinsicMetric falls back to frame height");
    [singleAxisPop close];

    // Zero-frame with NSViewNoIntrinsicMetric clamps to >= 1.0
    NSViewController *zeroVC = [[[NSViewController alloc] init] autorelease];
    NSView *zeroView = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
    [zeroVC setView:zeroView];
    NSPopover *zeroPop = [[[NSPopover alloc] init] autorelease];
    [zeroPop setContentViewController:zeroVC];
    [zeroPop showRelativeToToolbarItem:installed];
    NSRect zeroFrame = [[zeroView window] frame];
    expect(NSWidth(zeroFrame) >= 1.0 && NSHeight(zeroFrame) >= 1.0,
           "zero-frame with no intrinsic size clamps to >= 1.0");
    [zeroPop close];

    // NSToolbarItem isVisible and NSPopover appearance / effectiveAppearance
    expect([installed isVisible], "installed toolbar item in visible toolbar isVisible == YES");
    [installed setHidden:YES];
    expect(![installed isVisible], "hidden toolbar item isVisible == NO");
    [installed setHidden:NO];
    expect(![detached isVisible], "detached toolbar item isVisible == NO");
    [toolbar setVisible:NO];
    expect(![installed isVisible], "toolbar item isVisible == NO when toolbar is hidden");
    [toolbar setVisible:YES];
    expect([installed isVisible], "toolbar item isVisible == YES when toolbar is visible again");

    NSPopover *unshownPop = [[[NSPopover alloc] init] autorelease];
    expect([unshownPop effectiveAppearance] != nil,
           "unshown popover effectiveAppearance falls back to non-nil drawing appearance");

    NSAppearance *dark = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    [win setAppearance:dark];
    [popover showRelativeToToolbarItem:installed];
    expect([[[popover effectiveAppearance] name] isEqualToString:NSAppearanceNameDarkAqua] &&
           [[[[content window] effectiveAppearance] name] isEqualToString:NSAppearanceNameDarkAqua] &&
           [[[content effectiveAppearance] name] isEqualToString:NSAppearanceNameDarkAqua],
           "popover, panel, and content view inherit parent window DarkAqua");
    NSAppearance *aqua = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    [popover setAppearance:aqua];
    expect([[[popover effectiveAppearance] name] isEqualToString:NSAppearanceNameAqua] &&
           [[[[content window] effectiveAppearance] name] isEqualToString:NSAppearanceNameAqua],
           "popover explicit appearance overrides parent window appearance and updates panel");
    [popover setAppearance:nil];
    expect([[[popover effectiveAppearance] name] isEqualToString:NSAppearanceNameDarkAqua] &&
           [[[[content window] effectiveAppearance] name] isEqualToString:NSAppearanceNameDarkAqua],
           "resetting popover appearance to nil reverts to parent window DarkAqua");
    [popover close];

    // Popover extending above screen visibleFrame flips below anchor
    NSScreen *scr = [win screen] ?: [NSScreen mainScreen];
    if (scr != nil && NSHeight([scr visibleFrame]) > 200.0) {
        NSRect vis = [scr visibleFrame];
        NSWindow *topWin = [[[NSWindow alloc] initWithContentRect:NSMakeRect(NSMinX(vis) + 100, NSMaxY(vis) - 60, 200, 60)
                                                        styleMask:NSWindowStyleMaskBorderless
                                                          backing:NSBackingStoreBuffered
                                                            defer:NO] autorelease];
        [topWin orderFront:nil];
        NSView *anchorView = [[[NSView alloc] initWithFrame:NSMakeRect(50, 10, 40, 40)] autorelease];
        [[topWin contentView] addSubview:anchorView];
        [popover showRelativeToRect:[anchorView bounds] ofView:anchorView preferredEdge:NSRectEdgeMaxY];
        NSRect topPop = [[content window] frame];
        expect(NSMaxY(topPop) <= NSMaxY(vis) + 1.0,
               "popover extending above visibleFrame flips/clamps inside screen bounds");
        [popover close];
        [topWin close];
    }

    // Transient popover closes on outside mouseDown and Escape keyDown
    [popover setBehavior:NSPopoverBehaviorTransient];
    [popover showRelativeToToolbarItem:installed];
    expect([popover isShown], "transient popover shown before outside click");
    NSEvent *outsideClick = [NSEvent mouseEventWithType:NSLeftMouseDown
                                               location:NSMakePoint(10, 10)
                                          modifierFlags:0
                                              timestamp:0
                                           windowNumber:[win windowNumber]
                                                context:nil
                                            eventNumber:0
                                             clickCount:1
                                               pressure:1.0];
    [NSApp sendEvent:outsideClick];
    expect(![popover isShown], "transient popover closes on outside mouseDown");

    [popover showRelativeToToolbarItem:installed];
    expect([popover isShown], "transient popover shown before Escape");
    NSEvent *escapeKey = [NSEvent keyEventWithType:NSKeyDown
                                          location:NSZeroPoint
                                     modifierFlags:0
                                         timestamp:0
                                      windowNumber:[[content window] windowNumber]
                                           context:nil
                                        characters:@"\x1b"
                               charactersIgnoringModifiers:@"\x1b"
                                         isARepeat:NO
                                           keyCode:53];
    [NSApp sendEvent:escapeKey];
    expect(![popover isShown], "transient popover closes on Escape");

    [win makeKeyAndOrderFront:nil];
    NonKeyChildPanel *childPanel = [[[NonKeyChildPanel alloc]
            initWithContentRect:NSMakeRect(120, 120, 200, 140)
                      styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskFullSizeContentView
                        backing:NSBackingStoreBuffered
                          defer:NO] autorelease];
    [win addChildWindow:childPanel ordered:NSWindowAbove];
    id childPlatform = [childPanel respondsToSelector:@selector(platformWindow)]
                               ? [childPanel platformWindow]
                               : nil;
    if ([childPlatform respondsToSelector:@selector(isPopoverPanel)]) {
        expect([childPlatform isPopoverPanel],
               "non-key child NSPanel attached to parentWindow is classified as isPopoverPanel");
    }
    id display = [NSClassFromString(@"NSDisplay") performSelector:@selector(currentDisplay)];
    if ([display respondsToSelector:@selector(_keyboardTargetWindow)] && childPlatform != nil) {
        Ivar kbIvar = class_getInstanceVariable(object_getClass(display), "_keyboardWindow");
        id prevKb = kbIvar ? object_getIvar(display, kbIvar) : nil;
        if (kbIvar)
            object_setIvar(display, kbIvar, childPlatform);
        expect([display _keyboardTargetWindow] == [win platformWindow],
               "_keyboardTargetWindow routes keyboard input to keyWindow when non-key child panel has keyboard focus");
        if (kbIvar)
            object_setIvar(display, kbIvar, prevKb);
    }
    [win removeChildWindow:childPanel];

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
