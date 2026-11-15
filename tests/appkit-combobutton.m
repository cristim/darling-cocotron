#import <AppKit/AppKit.h>
#include <stdio.h>

#define EXPECT(cond, msg) do { if (!(cond)) { printf("FAIL: %s\n", msg); return 1; } } while (0)

// The members are the ones Apple's documentation lists. What is not in the public documentation is marked GUESS:
// defaults, enum raw values, click routing, the nil-menu replacement, and what the views draw. Classes are resolved
// by name so that a build without it prints a FAIL line instead of failing to link.
@interface Target : NSObject
@property NSInteger clicks;
- (void) click: (id) sender;
@end
@implementation Target
- (void) click: (id) sender { self.clicks++; }
@end

// A menu delegate: -[NSMenu popUpContextMenu:...] calls -update first, so an empty menu counts pop-ups without a window.
@interface MenuProbe : NSObject <NSMenuDelegate>
@property NSInteger updates;
@end
@implementation MenuProbe
- (void) menuNeedsUpdate: (NSMenu *) menu { self.updates++; }
@end

@interface NSComboButton (TestHook)
- (void) clickAtPoint: (NSPoint) point event: (NSEvent *) event;
@end

static unsigned char alphaAt(NSBitmapImageRep *rep, int x, int y) {
    return [rep bitmapData][y * [rep bytesPerRow] + x * 4 + 3];
}

static NSBitmapImageRep *drawn(NSView *view) {
    NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL pixelsWide: 80 pixelsHigh: 24
        bitsPerSample: 8 samplesPerPixel: 4 hasAlpha: YES isPlanar: NO colorSpaceName: NSDeviceRGBColorSpace
        bytesPerRow: 0 bitsPerPixel: 0] autorelease];
    [NSGraphicsContext setCurrentContext: [NSGraphicsContext graphicsContextWithBitmapImageRep: rep]];
    [view drawRect: [view bounds]];
    [NSGraphicsContext setCurrentContext: nil];
    return rep;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    Class combo = NSClassFromString(@"NSComboButton");
    EXPECT(combo != Nil, "NSComboButton exists");
    EXPECT([combo isSubclassOfClass: [NSControl class]], "NSComboButton is an NSControl");

    Target *target = [[Target new] autorelease];
    NSMenu *menu = [[[NSMenu alloc] initWithTitle: @"m"] autorelease];
    NSImage *image = [[[NSImage alloc] initWithSize: NSMakeSize(8, 8)] autorelease];
    NSComboButton *button = [combo comboButtonWithTitle: @"Send" menu: menu target: target action: @selector(click:)];
    EXPECT([button.title isEqual: @"Send"] && button.menu == menu && button.target == target &&
           button.action == @selector(click:) && button.image == nil, "factory: title, menu, target, action");
    EXPECT(button.style == NSComboButtonStyleSplit, "the default style is split (documented)");
    EXPECT(button.imageScaling == NSImageScaleProportionallyDown, "GUESS: the default image scaling is proportional-down");
    EXPECT(NSComboButtonStyleSplit == 0 && NSComboButtonStyleUnified == 1, "GUESS: style raw values split 0, unified 1");
    NSComboButton *withImage = [combo comboButtonWithImage: image menu: menu target: nil action: NULL];
    EXPECT(withImage.image == image && [withImage.title isEqual: @""], "image factory: image set, title empty");
    NSComboButton *both = [combo comboButtonWithTitle: @"T" image: image menu: nil target: nil action: NULL];
    EXPECT([both.title isEqual: @"T"] && both.image == image, "title and image factory");
    EXPECT(both.menu != nil && [both.menu numberOfItems] == 0, "GUESS: a nil menu becomes an empty menu");
    [button performClick: nil];
    EXPECT(target.clicks == 1, "performClick: sends the action");
    EXPECT([button isEnabled], "GUESS: a new combo button is enabled");
    [button setEnabled: NO];
    [button performClick: nil];
    EXPECT(![button isEnabled] && target.clicks == 1, "GUESS: a disabled combo button ignores performClick:");
    [button setEnabled: YES];
    EXPECT([withImage action] == NULL, "no action set");
    [withImage performClick: nil];
    button.title = nil;
    EXPECT([button.title isEqual: @""], "GUESS: a nil title becomes empty");

    MenuProbe *probe = [[MenuProbe new] autorelease];
    menu.delegate = probe;
    [button clickAtPoint: NSMakePoint(10, 12) event: nil];
    EXPECT(target.clicks == 2 && probe.updates == 0, "split: a click on the title or image sends the action and does not pop the menu");
    [button clickAtPoint: NSMakePoint(75, 12) event: nil];
    EXPECT(target.clicks == 2 && probe.updates == 1, "GUESS: split: a click on the trailing menu control pops the menu and sends no action");
    button.style = NSComboButtonStyleUnified;
    EXPECT(button.style == NSComboButtonStyleUnified, "the style is stored");
    NSEvent *up = [NSEvent mouseEventWithType: NSLeftMouseUp location: NSMakePoint(75, 12) modifierFlags: 0 timestamp: 0
                                 windowNumber: 0 context: nil eventNumber: 1 clickCount: 1 pressure: 0];
    [NSApp postEvent: up atStart: YES];
    [button clickAtPoint: NSMakePoint(75, 12) event: nil];
    EXPECT(target.clicks == 3 && probe.updates == 1, "unified: a click released at once sends the action; there is no menu control to click");
    [button clickAtPoint: NSMakePoint(10, 12) event: nil];
    EXPECT(target.clicks == 3 && probe.updates == 2, "GUESS: unified: a press held without release for 0.5 s pops the menu and sends no action");
    button.style = NSComboButtonStyleSplit;
    NSBitmapImageRep *rep = drawn(button);
    EXPECT(alphaAt(rep, 3, 12) != 0,
           "GUESS: the button draws a bezel (not Apple's artwork)");

    [pool drain];
    printf("PASS: NSComboButton\n");
    return 0;
}
