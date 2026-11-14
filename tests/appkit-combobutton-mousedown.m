#import <AppKit/AppKit.h>
#include <stdio.h>

#define EXPECT(cond, msg) do { if (!(cond)) { printf("FAIL: %s\n", msg); return 1; } } while (0)

// Drives -[NSComboButton mouseDown:] with a synthetic NSEvent in a window (not in the public documentation: the
// split-style menu control is the trailing 20 points, GUESS; clicking the title or image sends the action, documented).
// Kept apart from tests/appkit-combobutton.m so that a stand-in without windows only loses this file.
@interface Target : NSObject
@property NSInteger clicks;
- (void) click: (id) sender;
@end
@implementation Target
- (void) click: (id) sender { self.clicks++; }
@end

@interface MenuProbe : NSObject <NSMenuDelegate>
@property NSInteger updates;
@end
@implementation MenuProbe
- (void) menuNeedsUpdate: (NSMenu *) menu { self.updates++; }
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    Class combo = NSClassFromString(@"NSComboButton");
    EXPECT(combo != Nil, "NSComboButton exists");
    Target *target = [[Target new] autorelease];
    MenuProbe *probe = [[MenuProbe new] autorelease];
    NSMenu *menu = [[[NSMenu alloc] initWithTitle: @"m"] autorelease];
    menu.delegate = probe;
    NSComboButton *button = [combo comboButtonWithTitle: @"Send" menu: menu target: target action: @selector(click:)];
    button.frame = NSMakeRect(0, 0, 80, 24);
    NSWindow *window = [[[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 200, 100)
                                                    styleMask: NSWindowStyleMaskTitled backing: NSBackingStoreBuffered defer: YES] autorelease];
    [[window contentView] addSubview: button];
    NSInteger number = [window windowNumber];
    NSEvent *(^down)(CGFloat) = ^NSEvent *(CGFloat x) {
        return [NSEvent mouseEventWithType: NSLeftMouseDown location: NSMakePoint(x, 12) modifierFlags: 0 timestamp: 0
                              windowNumber: number context: nil eventNumber: 1 clickCount: 1 pressure: 1];
    };
    [button mouseDown: down(10)];
    EXPECT(target.clicks == 1 && probe.updates == 0, "split: a mouse-down on the title sends the action");
    [button mouseDown: down(75)];
    EXPECT(target.clicks == 1 && probe.updates == 1, "GUESS: split: a mouse-down on the trailing menu control pops the menu");
    [button setEnabled: NO];
    [button mouseDown: down(10)];
    [button mouseDown: down(75)];
    EXPECT(target.clicks == 1 && probe.updates == 1, "GUESS: a disabled button ignores mouse-downs");
    [pool drain];
    printf("PASS: NSComboButton mouseDown\n");
    return 0;
}
