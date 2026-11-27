/*
 * Guest test: NSView effectiveAppearance falls back to _window.effectiveAppearance
 * and propagates as [NSAppearance currentDrawingAppearance] during drawRect:
 * and updateLayer.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface AppearanceTestView : NSView {
@public
    BOOL _wantsLayerUpdate;
    BOOL _drew;
    BOOL _updatedLayer;
    NSAppearanceName _drawAppearanceName;
    NSAppearanceName _updateAppearanceName;
}
@end

@implementation AppearanceTestView
- (void) dealloc {
    [_drawAppearanceName release];
    [_updateAppearanceName release];
    [super dealloc];
}
- (BOOL) wantsUpdateLayer { return _wantsLayerUpdate; }
- (void) updateLayer {
    _updatedLayer = YES;
    [_updateAppearanceName release];
    _updateAppearanceName = [[[NSAppearance currentDrawingAppearance] name] copy];
}
- (void) drawRect: (NSRect) dirtyRect {
    (void)dirtyRect;
    _drew = YES;
    [_drawAppearanceName release];
    _drawAppearanceName = [[[NSAppearance currentDrawingAppearance] name] copy];
}
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];

    NSAppearance *dark = [NSAppearance appearanceNamed: NSAppearanceNameDarkAqua];
    NSAppearance *aqua = [NSAppearance appearanceNamed: NSAppearanceNameAqua];

    AppearanceTestView *windowless = [[[AppearanceTestView alloc] initWithFrame: NSMakeRect(0, 0, 20, 20)] autorelease];
    expect([[[windowless effectiveAppearance] name] isEqualToString: [[NSAppearance currentAppearance] name]],
           "windowless view falls back to [NSAppearance currentAppearance]");

    NSWindow *win = [[[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 200, 200)
                                                 styleMask: NSWindowStyleMaskTitled
                                                   backing: NSBackingStoreBuffered
                                                     defer: NO] autorelease];
    [win setAppearance: dark];

    AppearanceTestView *rootView = [[[AppearanceTestView alloc] initWithFrame: NSMakeRect(0, 0, 200, 200)] autorelease];
    [win setContentView: rootView];
    expect([[[rootView effectiveAppearance] name] isEqualToString: NSAppearanceNameDarkAqua],
           "rootView inherits window.effectiveAppearance");

    AppearanceTestView *childView = [[[AppearanceTestView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
    [childView setAppearance: aqua];
    [rootView addSubview: childView];
    expect([[[childView effectiveAppearance] name] isEqualToString: NSAppearanceNameAqua],
           "childView explicit appearance overrides window appearance");

    AppearanceTestView *grandchildView = [[[AppearanceTestView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)] autorelease];
    [childView addSubview: grandchildView];
    expect([[[grandchildView effectiveAppearance] name] isEqualToString: NSAppearanceNameAqua],
           "grandchildView inherits childView Aqua over window DarkAqua");

    NSAppearanceName beforeDisplay = [[[[NSAppearance currentDrawingAppearance] name] copy] autorelease];
    [win orderFront: nil];
    [rootView setNeedsDisplay: YES];
    [childView setNeedsDisplay: YES];
    [grandchildView setNeedsDisplay: YES];
    [win displayIfNeeded];

    expect(rootView->_drew && [rootView->_drawAppearanceName isEqualToString: NSAppearanceNameDarkAqua],
           "drawRect: sees window DarkAqua as currentDrawingAppearance");
    expect(childView->_drew && [childView->_drawAppearanceName isEqualToString: NSAppearanceNameAqua],
           "drawRect: sees childView Aqua as currentDrawingAppearance");
    expect(grandchildView->_drew && [grandchildView->_drawAppearanceName isEqualToString: NSAppearanceNameAqua],
           "drawRect: sees grandchildView inherited Aqua as currentDrawingAppearance");
    expect([[[NSAppearance currentDrawingAppearance] name] isEqualToString: beforeDisplay],
           "currentDrawingAppearance is restored after displayIfNeeded");

    AppearanceTestView *layerView = [[[AppearanceTestView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)] autorelease];
    layerView->_wantsLayerUpdate = YES;
    [layerView setWantsLayer: YES];
    [rootView addSubview: layerView];
    [layerView setNeedsDisplay: YES];
    [win displayIfNeeded];
    expect(layerView->_updatedLayer && [layerView->_updateAppearanceName isEqualToString: NSAppearanceNameDarkAqua],
           "updateLayer sees inherited DarkAqua as currentDrawingAppearance");
    expect([[[NSAppearance currentDrawingAppearance] name] isEqualToString: beforeDisplay],
           "currentDrawingAppearance is restored after updateLayer displayIfNeeded");

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
