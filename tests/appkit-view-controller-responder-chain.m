/*
Guest test: a view controller is in the responder chain between its view and the view's superview.
Notes defines its Format and Edit actions (block quote, text style, ...) on its editor view controller, not on a view; the
menu command sends the action up the chain from the text view, and Cocotron's chain went view -> superview -> window, skipping
the controller, so the action was never delivered (sendAction returned NO).
Deletion probe: remove the _darlingUpdateNextResponder call in setSuperview and the chain checks report FAIL.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface ChainController : NSViewController {
@public
    int pings;
}
- (void)ping:(id)sender;
@end
@implementation ChainController
- (void)ping:(id)sender { pings++; }
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSView *outer = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200)];
        NSView *controlled = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
        NSView *leaf = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)];
        ChainController *controller = [[ChainController alloc] initWithNibName:nil bundle:nil];

        [controlled addSubview:leaf];
        [outer addSubview:controlled];
        [controller setView:controlled];

        expect([controlled nextResponder] == controller, "the controller is the view's next responder");
        expect([controller nextResponder] == outer, "the controller's next responder is the view's superview");
        expect([leaf nextResponder] == controlled, "a plain subview still goes to its superview");
        expect([leaf tryToPerform:@selector(ping:) with:nil] && controller->pings == 1,
               "an action sent from a subview reaches the controller");

        [controlled removeFromSuperview];
        expect([controller nextResponder] == nil, "removing the view detaches the controller from the old superview");
        NSView *another = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200)];
        [another addSubview:controlled];
        expect([controller nextResponder] == another, "adding the view elsewhere re-links the controller");

        // The legacy wiring of apps that predate controllers in the chain must not make a cycle (an action search would never end).
        [controller setNextResponder:[controlled nextResponder]];
        [controlled setNextResponder:controller];
        expect([controller nextResponder] == another, "an app's own nextResponder assignment cannot make the controller its own next responder");
        expect(![leaf tryToPerform:@selector(noSuchActionAnywhere:) with:nil], "an action nobody handles ends the search");

        [controller setView:[[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 5, 5)] autorelease]];
        expect([controlled nextResponder] == another, "replacing the view hands the old one back to its superview");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
