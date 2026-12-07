/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * A toolbar item group shows its subitems as the segments of a segmented control (NSToolbarItemGroup
 * documentation): a segment for each subitem with its image, or its label when it has none; the selection mode
 * says how the segments track the mouse (select one, select any, momentary); a click on a segment sets selectedIndex
 * and sends the group's own action to the group's own target, with the group as sender; setSelectedIndex: selects
 * the segment in a select-one group. The target and action the group answers are the ones set on it, not the
 * control's. Only a group made by a factory has the control (its view); a plain group and a view the
 * application sets are left alone.
 *
 * Needs a display (X11 or Wayland). No ARC. Prints PASS/FAIL lines.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>

#pragma clang diagnostic ignored "-Wunguarded-availability-new"

static int failures;

static void expect(BOOL ok, const char *what) {
    printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok)
        failures++;
}

@interface Receiver : NSObject {
@public
    int count;
    id lastSender;
}
- (void) groupAction: (id) sender;
@end

@implementation Receiver
- (void) groupAction: (id) sender {
    count++;
    lastSender = sender;
}
@end

static NSImage *image(void) {
    return [[[NSImage alloc] initWithSize: NSMakeSize(8, 8)] autorelease];
}

static NSToolbarItemGroup *groupWith(NSToolbarItemGroupSelectionMode mode, Receiver *receiver) {
    return [NSToolbarItemGroup groupWithItemIdentifier: @"G"
                                                images: [NSArray arrayWithObjects: image(), image(), image(), nil]
                                         selectionMode: mode
                                                labels: nil
                                                target: receiver
                                                action: @selector(groupAction:)];
}

static NSEvent *mouse(NSEventType type, NSPoint inWindow, NSWindow *window) {
    return [NSEvent mouseEventWithType: type
                              location: inWindow
                         modifierFlags: 0
                             timestamp: [[NSProcessInfo processInfo] systemUptime]
                          windowNumber: [window windowNumber]
                               context: nil
                           eventNumber: 0
                            clickCount: 1
                              pressure: 1];
}

// Clicks the middle of segment `index` of the control, which is the content view of the window.
static void clickSegment(NSSegmentedControl *control, NSInteger index) {
    NSRect bounds = [control bounds];
    CGFloat width = NSWidth(bounds) / [control segmentCount];
    NSPoint point = [control convertPoint: NSMakePoint(NSMinX(bounds) + width * (index + 0.5), NSMidY(bounds)) toView: nil];
    NSWindow *window = [control window];
    NSEvent *event;

    [NSApp postEvent: mouse(NSEventTypeLeftMouseUp, point, window) atStart: NO];
    [window sendEvent: mouse(NSEventTypeLeftMouseDown, point, window)];
    while ((event = [NSApp nextEventMatchingMask: NSEventMaskAny untilDate: nil inMode: NSDefaultRunLoopMode dequeue: YES]))
        [NSApp sendEvent: event];
}

static NSWindow *windowHolding(NSView *view) {
    NSWindow *window = [[[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 400, 100)
                                                    styleMask: NSWindowStyleMaskBorderless
                                                      backing: NSBackingStoreBuffered
                                                        defer: NO] autorelease];

    [window setReleasedWhenClosed: NO];
    [view setFrame: NSMakeRect(20, 20, 300, 24)];
    [[window contentView] addSubview: view];
    [window displayIfNeeded];
    return window;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        Receiver *receiver = [[[Receiver alloc] init] autorelease];

        NSToolbarItemGroup *group = groupWith(NSToolbarItemGroupSelectionModeSelectOne, receiver);
        NSSegmentedControl *control = (NSSegmentedControl *) [group view];
        expect([control isKindOfClass: [NSSegmentedControl class]], "a group with subitems has a segmented control as its view");
        expect([control segmentCount] == 3, "one segment per subitem");
        expect([control imageForSegment: 0] != nil && [control imageForSegment: 2] != nil, "a segment shows its subitem's image");
        expect([control trackingMode] == NSSegmentSwitchTrackingSelectOne, "select-one mode tracks select-one");
        expect([group target] == receiver && [group action] == @selector(groupAction:),
               "the group answers the target and action set on it");
        expect([control selectedSegment] == -1, "no segment is selected at first");

        [group setSelectionMode: NSToolbarItemGroupSelectionModeSelectAny];
        expect([control trackingMode] == NSSegmentSwitchTrackingSelectAny, "select-any mode tracks select-any");
        [group setSelectionMode: NSToolbarItemGroupSelectionModeMomentary];
        expect([control trackingMode] == NSSegmentSwitchTrackingMomentary, "momentary mode tracks momentary");
        [group setSelectionMode: NSToolbarItemGroupSelectionModeSelectOne];

        [group setSelectedIndex: 1];
        expect([control selectedSegment] == 1, "setSelectedIndex: selects the segment");

        NSToolbarItemGroup *labelled = [NSToolbarItemGroup groupWithItemIdentifier: @"L"
                                                                            images: [NSArray arrayWithObjects: image(), image(), nil]
                                                                     selectionMode: NSToolbarItemGroupSelectionModeSelectOne
                                                                            labels: [NSArray arrayWithObjects: @"One", @"Two", nil]
                                                                            target: nil
                                                                            action: NULL];
        NSToolbarItem *bare = [[[NSToolbarItem alloc] initWithItemIdentifier: @"a"] autorelease];
        [bare setLabel: @"Bare"];
        [labelled setSubitems: [NSArray arrayWithObjects: bare, [[labelled subitems] objectAtIndex: 1], nil]];
        control = (NSSegmentedControl *) [labelled view];
        expect([[control labelForSegment: 0] isEqualToString: @"Bare"], "a subitem without an image shows its label");
        expect([control imageForSegment: 1] != nil, "a subitem with an image shows it");
        [labelled setSubitems: [NSArray array]];
        expect([labelled view] == nil, "a group without subitems has no view");

        NSToolbarItemGroup *plain = [[[NSToolbarItemGroup alloc] initWithItemIdentifier: @"P"] autorelease];
        [plain setSubitems: [NSArray arrayWithObjects: bare, nil]];
        expect([plain view] == nil, "a group made with initWithItemIdentifier: has no control");
        NSView *own = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 10, 10)] autorelease];
        NSToolbarItemGroup *mine = groupWith(NSToolbarItemGroupSelectionModeSelectOne, receiver);
        [mine setView: own];
        [mine setSelectionMode: NSToolbarItemGroupSelectionModeSelectAny];
        [mine setSelectedIndex: 1];
        [mine setSubitems: [NSArray arrayWithObjects: bare, nil]];
        expect([mine view] == own, "a view the application set is kept");

        // clicks
        group = groupWith(NSToolbarItemGroupSelectionModeSelectOne, receiver);
        control = (NSSegmentedControl *) [group view];
        NSWindow *window = windowHolding(control);
        clickSegment(control, 2);
        expect([group selectedIndex] == 2, "a click on segment 2 sets selectedIndex 2");
        expect(receiver->count == 1 && receiver->lastSender == group, "the group's action went to its target once, from the group");
        clickSegment(control, 0);
        expect([group selectedIndex] == 0 && receiver->count == 2, "a click on segment 0 sets selectedIndex 0 and sends again");

        // a copy has a control of its own
        NSToolbarItemGroup *copy = [[group copy] autorelease];
        expect([copy view] != nil && [copy view] != [group view] && [(NSSegmentedControl *) [copy view] segmentCount] == 3,
               "a copy has a segmented control of its own");
        expect([(NSSegmentedControl *) [copy view] target] == copy, "the copy's control sends to the copy");
        [window close];
    }
    printf("%s\n", failures ? "FAILED" : "ALL PASSED");
    return failures != 0;
}
