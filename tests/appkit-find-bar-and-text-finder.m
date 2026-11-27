/*
 * Guest test: NSScrollView findBar layout (AboveHorizontalRuler / BelowContent),
 * NSTextFinder validateAction:/performAction:, and NSTextView usesFindBar.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];

    NSWindow *win = [[[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 400, 300)
                                                 styleMask: NSWindowStyleMaskTitled
                                                   backing: NSBackingStoreBuffered
                                                     defer: NO] autorelease];
    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 0, 400, 300)] autorelease];
    [sv setHasVerticalScroller: YES];
    NSTextView *tv = [[[NSTextView alloc] initWithFrame: NSMakeRect(0, 0, 380, 280)] autorelease];
    [tv setString: @"alpha beta alpha gamma"];
    [tv setUsesFindBar: YES];
    [sv setDocumentView: tv];
    [win setContentView: sv];
    [win orderFront: nil];

    // 1. NSScrollView findBar layout
    CGFloat baseClipH = [[sv contentView] frame].size.height;
    NSView *customBar = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 400, 30)] autorelease];
    [sv setFindBarView: customBar];
    [sv setFindBarVisible: YES];
    expect([customBar superview] == sv &&
           NSEqualRects([customBar frame], NSMakeRect(0, 0, 400, 30)) &&
           [[sv contentView] frame].origin.y == 30.0 &&
           [[sv contentView] frame].size.height == baseClipH - 30.0,
           "NSScrollView places top findBar and shrinks clipView below it");

    [sv setFindBarPosition: NSScrollViewFindBarPositionBelowContent];
    expect([customBar frame].origin.y == 270.0 &&
           [[sv contentView] frame].origin.y == 0.0 &&
           [[sv contentView] frame].size.height == baseClipH - 30.0,
           "NSScrollViewBelowContent places findBar at bottom and shrinks clipView height");

    [sv setFindBarVisible: NO];
    expect([customBar superview] == nil &&
           [[sv contentView] frame].size.height == baseClipH,
           "setFindBarVisible:NO removes bar and restores clipView height");

    [sv setFindBarView: nil];
    [sv setFindBarPosition: NSScrollViewFindBarPositionAboveHorizontalRuler];

    // 1b. AboveContent with horizontal ruler and small bounds clamps without overflow
    [sv setHasHorizontalRuler: YES];
    [sv setRulersVisible: YES];
    [sv setFindBarPosition: NSScrollViewFindBarPositionAboveContent];
    [sv setFindBarView: customBar];
    [sv setFindBarVisible: YES];
    CGFloat rulerH = [[sv horizontalRulerView] requiredThickness];
    expect([customBar frame].origin.y == rulerH &&
           NSMaxY([customBar frame]) <= [sv bounds].size.height,
           "AboveContent places findBar below horizontal ruler without overflow");
    [sv setFrame: NSMakeRect(0, 0, 400, rulerH + 10.0)];
    expect(NSMaxY([customBar frame]) <= [sv bounds].size.height &&
           [customBar frame].size.height == 10.0,
           "AboveContent clamps findBar height on small bounds");
    [sv setFrame: NSMakeRect(0, 0, 400, 300)];
    [sv setRulersVisible: NO];
    [sv setHasHorizontalRuler: NO];
    [sv setFindBarVisible: NO];
    [sv setFindBarView: nil];
    [sv setFindBarPosition: NSScrollViewFindBarPositionAboveHorizontalRuler];

    // 2. NSTextFinder validateAction: & incremental search / range safety
    NSTextFinder *standalone = [[[NSTextFinder alloc] init] autorelease];
    expect(![standalone validateAction: NSTextFinderActionShowFindInterface],
           "NSTextFinder validateAction: NO without client/container");
    [standalone setClient: (id<NSTextFinderClient>) tv];
    [standalone setFindBarContainer: sv];
    [standalone setIncrementalSearchingEnabled: YES];
    expect([standalone validateAction: NSTextFinderActionShowFindInterface] &&
           [standalone validateAction: NSTextFinderActionNextMatch] &&
           [standalone validateAction: NSTextFinderActionPreviousMatch] &&
           [standalone validateAction: NSTextFinderActionHideFindInterface],
           "NSTextFinder validateAction: YES with client and container");

    // Incremental search extends from currentRange.location without jumping past match
    [tv setSelectedRange: NSMakeRange(0, 1)]; // "a"
    [standalone performAction: NSTextFinderActionShowFindInterface];
    [[(NSTextField *)[[[sv findBarView] subviews] lastObject] window] makeFirstResponder: nil];
    NSTextField *searchField = nil;
    for (NSView *sub in [[sv findBarView] subviews]) {
        if ([sub isKindOfClass: [NSTextField class]] && [(NSTextField *)sub isEditable]) {
            searchField = (NSTextField *)sub;
            break;
        }
    }
    [searchField setStringValue: @"al"];
    [(id<NSTextFieldDelegate>)[sv findBarView] controlTextDidChange: nil];
    expect(NSEqualRanges([tv selectedRange], NSMakeRange(0, 2)),
           "Incremental search stays anchored at first 'alpha' while typing");
    BOOL cancelHandled = [(id<NSTextFieldDelegate>)[sv findBarView] control: searchField
                                                                    textView: tv
                                                         doCommandBySelector: @selector(cancel:)];
    expect(cancelHandled && ![sv isFindBarVisible],
           "Escape cancel: selector closes find bar");
    [sv setFindBarView: nil];

    // Out-of-bounds / NSNotFound selectedRange must not raise NSRangeException
    BOOL threwRange = NO;
    @try {
        [tv setSelectedRange: NSMakeRange(NSNotFound, 0)];
        [standalone performAction: NSTextFinderActionPreviousMatch];
        [standalone performAction: NSTextFinderActionSetSearchString];
    } @catch (NSException *ex) {
        threwRange = YES;
    }
    expect(!threwRange,
           "PreviousMatch/SetSearchString handle NSNotFound selectedRange without NSRangeException");

    // 3. NSTextView usesFindBar + performFindPanelAction:
    [tv setSelectedRange: NSMakeRange(0, 5)]; // "alpha"
    NSMenuItem *showItem = [[[NSMenuItem alloc] initWithTitle: @"Find" action: NULL keyEquivalent: @""] autorelease];
    [showItem setTag: NSTextFinderActionShowFindInterface];
    [tv performFindPanelAction: showItem];
    expect([sv isFindBarVisible] && [sv findBarView] != nil && [[sv findBarView] superview] == sv,
           "NSTextView performFindPanelAction:ShowFindInterface shows inline find bar");

    id fr = [win firstResponder];
    BOOL searchFocused = [fr isKindOfClass: [NSText class]] &&
                         [[(NSText *) fr string] isEqualToString: @"alpha"];
    expect(searchFocused,
           "ShowFindInterface seeds search field from selection and focuses it");

    NSView *bar = [sv findBarView];
    NSBitmapImageRep *rep = [bar bitmapImageRepForCachingDisplayInRect: [bar bounds]];
    [bar cacheDisplayInRect: [bar bounds] toBitmapImageRep: rep];
    NSButton *doneBtn = nil;
    for (NSView *sub in [bar subviews]) {
        if ([sub isKindOfClass: [NSButton class]] && [[(NSButton *)sub title] isEqualToString: @"Done"]) {
            doneBtn = (NSButton *)sub;
            break;
        }
    }
    BOOL buttonHasPixels = NO;
    unsigned char *px = [rep bitmapData];
    NSInteger bpr = [rep bytesPerRow];
    if (doneBtn != nil && px != NULL && bpr > 0) {
        NSRect bf = [doneBtn frame];
        NSInteger bgY = 16;
        unsigned char *bg = px + bgY * bpr + 2 * 4;
        NSInteger rowY = (NSInteger)[bar bounds].size.height - (NSInteger)NSMidY(bf);
        for (NSInteger colX = (NSInteger)NSMinX(bf); colX < (NSInteger)NSMaxX(bf); colX += 2) {
            unsigned char *p = px + rowY * bpr + colX * 4;
            if (p[0] != bg[0] || p[1] != bg[1] || p[2] != bg[2]) {
                buttonHasPixels = YES;
                break;
            }
        }
    }
    expect(doneBtn != nil && buttonHasPixels,
           "Find bar Done button renders visible pixels in bar");

    // Overlapping visible later sibling must defer opaqueAncestor past the covered view
    NSView *overlay = [[[NSView alloc] initWithFrame: [sv bounds]] autorelease];
    [sv addSubview: overlay];
    NSView *oa = [tv opaqueAncestor];
    expect(oa != nil && oa != tv && oa != [sv contentView],
           "NSTextView opaqueAncestor walks past covered ancestors when a later sibling overlaps");
    [overlay removeFromSuperview];
    expect([tv opaqueAncestor] == tv,
           "NSTextView opaqueAncestor returns tv once overlapping sibling is removed");

    NSMenuItem *nextItem = [[[NSMenuItem alloc] initWithTitle: @"Next" action: NULL keyEquivalent: @""] autorelease];
    [nextItem setTag: NSTextFinderActionNextMatch];
    [tv performFindPanelAction: nextItem];
    expect(NSEqualRanges([tv selectedRange], NSMakeRange(11, 5)),
           "NextMatch advances selection to second 'alpha'");

    NSMenuItem *prevItem = [[[NSMenuItem alloc] initWithTitle: @"Previous" action: NULL keyEquivalent: @""] autorelease];
    [prevItem setTag: NSTextFinderActionPreviousMatch];
    [tv performFindPanelAction: prevItem];
    expect(NSEqualRanges([tv selectedRange], NSMakeRange(0, 5)),
           "PreviousMatch moves selection back to first 'alpha'");

    NSMenuItem *hideItem = [[[NSMenuItem alloc] initWithTitle: @"Hide" action: NULL keyEquivalent: @""] autorelease];
    [hideItem setTag: NSTextFinderActionHideFindInterface];
    [tv performFindPanelAction: hideItem];
    expect(![sv isFindBarVisible] && [win firstResponder] == tv,
           "HideFindInterface hides find bar and restores firstResponder to NSTextView");

    [win close];
    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
