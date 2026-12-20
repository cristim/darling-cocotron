/*
Guest test: a split view controller gives each item the thickness its view had when it joined the split view (a nib sizes the
view), clamped to the item's minimum and maximum, unless the item has a preferred thickness fraction; the item with the lowest
holding priority takes the rest, also when the window grows. The note-taking app's main window has three items (folder list,
note list, editor) whose nib views are 220, 280 and 731 wide; the note list used to get its minimum, 200. The items join one at
a time, and the split view may already have its size then: an item that is the flexible one while the others join must still get
its join width once it no longer is.

Deletion probe: make _layoutSplitViewItems use the minimum for an item's first thickness again and the 280 and 220 checks fail.
*/
#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, NSString *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", [name UTF8String]);
    if (!pass) failures++;
}

static NSSplitViewItem *item(CGFloat nibWidth, CGFloat min, CGFloat max, NSLayoutPriority holding) {
    NSViewController *controller = [[[NSViewController alloc] initWithNibName:nil bundle:nil] autorelease];
    controller.view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, nibWidth, 500)] autorelease];
    NSSplitViewItem *it = [NSSplitViewItem splitViewItemWithViewController:controller];
    it.minimumThickness = min;
    it.maximumThickness = max;
    it.holdingPriority = holding;
    return it;
}

static CGFloat width(NSSplitViewController *split, NSUInteger index) {
    return NSWidth([[[split.splitViewItems objectAtIndex:index] viewController].view frame]);
}

int main(void) {
    @autoreleasepool {
        NSSplitViewController *split = [[NSSplitViewController alloc] initWithNibName:nil bundle:nil];
        [split addSplitViewItem:item(220, 200, 300, 260)];
        [split addSplitViewItem:item(280, 200, 500, 249)];
        [split addSplitViewItem:item(731, 300, -1, 248)];
        NSSplitView *view = (NSSplitView *)split.view;
        [view setFrame:NSMakeRect(0, 0, 1000, 600)];
        expect(fabs(width(split, 0) - 220) < .5, [NSString stringWithFormat:@"folder list keeps its nib width (got %g)", width(split, 0)]);
        expect(fabs(width(split, 1) - 280) < .5, [NSString stringWithFormat:@"note list keeps its nib width (got %g)", width(split, 1)]);
        expect(fabs(width(split, 2) - (1000 - 10 - 220 - 280)) < .5,
               [NSString stringWithFormat:@"the lowest holding priority takes the rest (got %g)", width(split, 2)]);
        [view setFrame:NSMakeRect(0, 0, 1276, 590)];
        expect(fabs(width(split, 0) - 220) < .5 && fabs(width(split, 1) - 280) < .5, @"a wider window leaves the first two alone");
        expect(fabs(width(split, 2) - (1276 - 10 - 220 - 280)) < .5, @"and gives the editor the extra width");
        [split release];

        // The split view has its size before the items join, as one decoded from a nib has: items added to a loaded split view, and items
        // joined by loadView.
        for (int loaded = 0; loaded < 2; loaded++) {
            split = [[NSSplitViewController alloc] initWithNibName:nil bundle:nil];
            NSSplitView *sized = [[[NSSplitView alloc] initWithFrame:NSMakeRect(0, 0, 1276, 590)] autorelease];
            [sized setVertical:YES];
            split.splitView = sized;
            NSArray *items = @[ item(220, 200, 300, 260), item(280, 200, 500, 249), item(731, 300, -1, 248) ];
            if (loaded) (void)split.view;
            for (NSSplitViewItem *it in items) [split addSplitViewItem:it];
            if (!loaded) (void)split.view;
            NSString *how = loaded ? @"items added to a loaded split view" : @"items joined by loadView";
            expect(fabs(width(split, 0) - 220) < .5 && fabs(width(split, 1) - 280) < .5 && fabs(width(split, 2) - 766) < .5,
                   [NSString stringWithFormat:@"%@: 220/280/rest with a sized split view (got %g %g %g)", how, width(split, 0),
                                              width(split, 1), width(split, 2)]);
            if (!loaded) {
                // Once every item has joined, the current frames rule: the editor, no longer the flexible item after the note list's
                // holding priority drops below it, keeps its width instead of going back to the 731 its nib gave it.
                [[items objectAtIndex:1] setHoldingPriority:100];
                [split removeSplitViewItem:[items objectAtIndex:0]];
                expect(fabs(width(split, 1) - 766) < .5,
                       [NSString stringWithFormat:@"a former flexible item keeps its width, not its nib width (got %g)", width(split, 1)]);
            }
            [split release];
        }

        // A nib width outside the limits is clamped; no view size means the minimum.
        split = [[NSSplitViewController alloc] initWithNibName:nil bundle:nil];
        [split addSplitViewItem:item(900, 200, 300, 260)];
        [split addSplitViewItem:item(0, 200, 500, 249)];
        [split addSplitViewItem:item(100, 300, -1, 248)];
        view = (NSSplitView *)split.view;
        [view setFrame:NSMakeRect(0, 0, 1000, 600)];
        expect(fabs(width(split, 0) - 300) < .5, @"an item's width is clamped to its maximum");
        expect(fabs(width(split, 1) - 200) < .5, @"an item whose view has no width gets its minimum");
        [split release];

        // A preferred thickness fraction wins over the view's own width.
        split = [[NSSplitViewController alloc] initWithNibName:nil bundle:nil];
        NSSplitViewItem *sized = item(220, 100, 800, 250);
        sized.preferredThicknessFraction = 0.25;
        [split addSplitViewItem:sized];
        [split addSplitViewItem:item(400, 100, -1, 240)];
        view = (NSSplitView *)split.view;
        [view setFrame:NSMakeRect(0, 0, 1005, 600)];
        expect(fabs(width(split, 0) - 250) < .5, [NSString stringWithFormat:@"preferred fraction of the space (got %g)", width(split, 0)]);
        [split release];
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
