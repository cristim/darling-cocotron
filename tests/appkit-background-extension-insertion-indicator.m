#import <AppKit/AppKit.h>
#include <stdio.h>

#define EXPECT(cond, msg) do { if (!(cond)) { printf("FAIL: %s\n", msg); return 1; } } while (0)

// The members are the ones Apple's documentation lists. What is not in the public documentation is marked GUESS:
// defaults, enum raw values and what the views draw. Classes are resolved
// by name so that a build without them prints a FAIL line instead of failing to link.
// NSColor has no isEqual: here, so colors that went through a copy or an archive are compared by components.
static BOOL sameColor(NSColor *a, NSColor *b) {
    NSColor *x = [a colorUsingColorSpaceName: NSCalibratedRGBColorSpace], *y = [b colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
    return x != nil && y != nil && [x redComponent] == [y redComponent] && [x greenComponent] == [y greenComponent] &&
           [x blueComponent] == [y blueComponent] && [x alphaComponent] == [y alphaComponent];
}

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
    Class background = NSClassFromString(@"NSBackgroundExtensionView"), indicator = NSClassFromString(@"NSTextInsertionIndicator");
    EXPECT(background != Nil && indicator != Nil, "NSBackgroundExtensionView and NSTextInsertionIndicator exist");
    EXPECT([background isSubclassOfClass: [NSView class]] && [indicator isSubclassOfClass: [NSView class]],
           "both are NSViews");

    NSBackgroundExtensionView *extension = [[background alloc] initWithFrame: NSMakeRect(0, 0, 100, 50)];
    NSView *content = [[[NSView alloc] initWithFrame: NSMakeRect(5, 5, 10, 10)] autorelease];
    EXPECT(extension.automaticallyPlacesContentView && extension.contentView == nil,
           "GUESS: a new extension view places its content automatically");
    extension.contentView = content;
    EXPECT(content.superview == extension && NSEqualRects(content.frame, [extension bounds]),
           "GUESS: the content view is added and fills the bounds");
    [extension setFrameSize: NSMakeSize(120, 60)];
    EXPECT(NSEqualRects(content.frame, NSMakeRect(0, 0, 120, 60)), "GUESS: the content view follows a resize");
    extension.automaticallyPlacesContentView = NO;
    content.frame = NSMakeRect(2, 2, 3, 3);
    [extension setFrameSize: NSMakeSize(130, 60)];
    EXPECT(NSEqualRects(content.frame, NSMakeRect(2, 2, 3, 3)),
           "GUESS: with automatic placement off the content view keeps its frame");
    NSView *second = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 1, 1)] autorelease];
    extension.contentView = second;
    EXPECT(content.superview == nil && second.superview == extension, "replacing the content view removes the old one");
    NSView *holder = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)] autorelease];
    [holder addSubview: second];
    extension.contentView = content;
    EXPECT(second.superview == holder, "replacing a content view that was moved elsewhere leaves it where it is");

    NSTextInsertionIndicator *bar = [[indicator alloc] initWithFrame: NSMakeRect(0, 0, 4, 20)];
    EXPECT(bar.displayMode == NSTextInsertionIndicatorDisplayModeAutomatic, "GUESS: a new indicator is automatic");
    EXPECT(NSTextInsertionIndicatorDisplayModeHidden == 1 && NSTextInsertionIndicatorDisplayModeVisible == 2 &&
           NSTextInsertionIndicatorAutomaticModeOptionsShowEffectsView == 1 &&
           NSTextInsertionIndicatorAutomaticModeOptionsShowWhileTracking == 2, "GUESS: enum raw values");
    EXPECT(sameColor(bar.color, [NSColor textInsertionPointColor]), "GUESS: the default color is textInsertionPointColor");
    NSColor *blue = [NSColor colorWithCalibratedRed: 0 green: 0 blue: 1 alpha: 1];
    bar.color = blue;
    EXPECT([bar.color isEqual: blue], "the color is stored");
    bar.color = nil;
    EXPECT(sameColor(bar.color, [NSColor textInsertionPointColor]), "GUESS: a nil color restores the default");
    __block int inserted = 0;
    bar.effectsViewInserter = ^(NSView *view) { inserted++; };
    bar.effectsViewInserter(nil);
    EXPECT(inserted == 1, "the effects view inserter is stored");
    bar.automaticModeOptions = NSTextInsertionIndicatorAutomaticModeOptionsShowWhileTracking;
    EXPECT(bar.automaticModeOptions == NSTextInsertionIndicatorAutomaticModeOptionsShowWhileTracking, "options are stored");
    bar.color = blue;
    NSBitmapImageRep *barRep = drawn(bar);
    EXPECT(alphaAt(barRep, 1, 12) != 0 && alphaAt(barRep, 1, 5) != 0 && alphaAt(barRep, 1, 19) != 0,
           "GUESS: automatic mode draws a bar, as tall as the frame (documented), 1 point wide");
    EXPECT(alphaAt(barRep, 0, 12) == 0 && alphaAt(barRep, 3, 12) == 0,
           "the bar is narrow and centered horizontally in the frame (documented), not a filled frame");
    bar.displayMode = NSTextInsertionIndicatorDisplayModeHidden;
    EXPECT(alphaAt(drawn(bar), 1, 12) == 0, "a hidden indicator draws nothing");
    bar.displayMode = NSTextInsertionIndicatorDisplayModeVisible;
    EXPECT(alphaAt(drawn(bar), 1, 12) != 0, "a visible indicator draws");

    [pool drain];
    printf("PASS: NSBackgroundExtensionView, NSTextInsertionIndicator\n");
    return 0;
}
