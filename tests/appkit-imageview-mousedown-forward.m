/*
Guest test: non-editable NSImageView without an action forwards mouseDown:
to its nextResponder (e.g. an enclosing NSButton), while an NSImageView with
an action handles mouseDown: itself without forwarding.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface ClickTarget : NSObject {
@public
    int buttonClicks;
    int imageClicks;
}
- (void)onButton:(id)sender;
- (void)onImage:(id)sender;
@end

@implementation ClickTarget
- (void)onButton:(id)sender { (void)sender; buttonClicks++; }
- (void)onImage:(id)sender { (void)sender; imageClicks++; }
@end

static void postClick(NSWindow *win, NSView *targetView) {
    NSRect bounds = [targetView bounds];
    NSPoint mid = NSMakePoint(NSMidX(bounds), NSMidY(bounds));
    NSPoint wp = [targetView convertPoint:mid toView:nil];
    NSEvent *down = [NSEvent mouseEventWithType:NSLeftMouseDown
                                        location:wp
                                   modifierFlags:0
                                       timestamp:0.0
                                    windowNumber:[win windowNumber]
                                         context:nil
                                     eventNumber:1
                                      clickCount:1
                                        pressure:1.0f];
    NSEvent *up = [NSEvent mouseEventWithType:NSLeftMouseUp
                                      location:wp
                                 modifierFlags:0
                                     timestamp:0.0
                                  windowNumber:[win windowNumber]
                                       context:nil
                                   eventNumber:2
                                    clickCount:1
                                      pressure:0.0f];
    [NSApp postEvent:up atStart:NO];
    [win sendEvent:down];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *win = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 120)
                                                     styleMask:NSTitledWindowMask
                                                       backing:NSBackingStoreBuffered
                                                         defer:NO] autorelease];
        ClickTarget *tgt = [[[ClickTarget alloc] init] autorelease];

        NSButton *btn = [[[NSButton alloc] initWithFrame:NSMakeRect(20, 20, 40, 40)] autorelease];
        [btn setTarget:tgt];
        [btn setAction:@selector(onButton:)];

        NSImageView *iv = [[[NSImageView alloc] initWithFrame:NSMakeRect(0, 0, 40, 40)] autorelease];
        [iv setEditable:NO];
        [btn addSubview:iv];
        [[win contentView] addSubview:btn];
        [win makeKeyAndOrderFront:nil];

        postClick(win, iv);
        expect(tgt->buttonClicks == 1, "non-editable NSImageView without action forwards click to enclosing NSButton");

        [iv setTarget:tgt];
        [iv setAction:@selector(onImage:)];
        postClick(win, iv);
        expect(tgt->imageClicks == 1 && tgt->buttonClicks == 1,
               "NSImageView with action handles click itself instead of forwarding");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
