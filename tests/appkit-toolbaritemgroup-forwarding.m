/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * A toolbar item forwards its enabled state, tag and image to its view when the view has matching accessors
 * (NSToolbarItem.view documentation), so a group made by a factory passes them to the segmented control it shows.
 * The group keeps answering what was set on it when that control is replaced: a new set of subitems makes a new
 * control, and a copy gets a control of its own, and neither may reset the group's enabled state, tag or image.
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

static NSImage *image(void) {
    return [[[NSImage alloc] initWithSize: NSMakeSize(8, 8)] autorelease];
}

static NSToolbarItemGroup *newGroup(void) {
    return [NSToolbarItemGroup groupWithItemIdentifier: @"G"
                                                images: [NSArray arrayWithObjects: image(), image(), nil]
                                         selectionMode: NSToolbarItemGroupSelectionModeSelectOne
                                                labels: nil
                                                target: nil
                                                action: NULL];
}

static NSArray *twoSubitems(void) {
    NSToolbarItem *a = [[[NSToolbarItem alloc] initWithItemIdentifier: @"a"] autorelease];
    NSToolbarItem *b = [[[NSToolbarItem alloc] initWithItemIdentifier: @"b"] autorelease];

    [a setImage: image()];
    [b setImage: image()];
    return [NSArray arrayWithObjects: a, b, nil];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];

        // the documented forwarding: the group's state is the control's while the control is its view
        NSToolbarItemGroup *group = newGroup();
        NSSegmentedControl *control = (NSSegmentedControl *) [group view];
        NSImage *icon = image();
        expect([group isEnabled] && [control isEnabled], "a new group and its control are enabled");
        [group setEnabled: NO];
        expect(![control isEnabled] && ![group isEnabled], "setEnabled: on the group reaches the control");
        [group setTag: 7];
        expect([control tag] == 7 && [group tag] == 7, "setTag: on the group reaches the control");
        [group setImage: icon];
        expect([group image] == icon, "the group answers the image set on it");

        // a new set of subitems makes a new control; the group keeps what was set on it
        [group setSubitems: twoSubitems()];
        NSSegmentedControl *rebuilt = (NSSegmentedControl *) [group view];
        expect(rebuilt != nil && rebuilt != control, "new subitems make a new control");
        expect(![group isEnabled] && ![rebuilt isEnabled], "the group is still disabled after new subitems");
        expect([group tag] == 7 && [rebuilt tag] == 7, "the group still has its tag after new subitems");
        expect([group image] == icon, "the group still has its image after new subitems");

        // state set while the group has no control reaches the control it gets later
        NSToolbarItemGroup *late = newGroup();
        [late setSubitems: [NSArray array]];
        expect([late view] == nil, "a group without subitems has no control");
        [late setEnabled: NO];
        [late setTag: 3];
        [late setSubitems: twoSubitems()];
        expect(![late isEnabled] && [late tag] == 3, "state set before the control existed is on the control");
        expect(![(NSSegmentedControl *) [late view] isEnabled] && [(NSSegmentedControl *) [late view] tag] == 3,
               "the later control has it");

        // a copy has a control of its own that carries the state
        NSToolbarItemGroup *copy = [[group copy] autorelease];
        expect([copy view] != [group view] && [copy view] != nil, "a copy has a control of its own");
        expect(![copy isEnabled] && [copy tag] == 7, "a copy of a disabled group with a tag is disabled and has the tag");
        expect([copy image] != nil, "a copy keeps an image");

        // a view the application set is not touched
        NSButton *button = [[[NSButton alloc] initWithFrame: NSMakeRect(0, 0, 10, 10)] autorelease];
        NSToolbarItemGroup *mine = newGroup();
        [mine setView: button];
        [mine setEnabled: NO];
        [mine setSubitems: twoSubitems()];
        expect([mine view] == button && ![button isEnabled], "an application view stays and keeps the state it was given");
    }
    printf("%s\n", failures ? "FAILED" : "ALL PASSED");
    return failures != 0;
}
