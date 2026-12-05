// Copyright (C) 2026 Lubos Dolezel
//
// The look of the controls of an open panel:
//  - the back and forward buttons show the chevron images of NSImageNameGoBackTemplate and NSImageNameGoForwardTemplate
//    and no text;
//  - the Options button that discloses an accessory view is a momentary push button: it stays in the off state while
//    the view is disclosed, so that it is not drawn as the default button, which is the Open button;
//  - the sidebar rows start with an icon: the pixels of the icon's square differ from the sidebar's background.
// Needs a display.
#import <AppKit/AppKit.h>
#include <stdio.h>

// accessoryViewDisclosed is declared by the newer AppKit headers only.
@interface NSObject (AccessoryViewDisclosedTest)
- (BOOL) isAccessoryViewDisclosed;
@end

static int failures;
#define CHECK(...) do { if (!(__VA_ARGS__)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

static void spin(NSTimeInterval seconds) {
    [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: seconds]];
}

static void collect(NSView *view, Class cls, NSMutableArray *out) {
    if ([view isKindOfClass: cls])
        [out addObject: view];
    for (NSView *sub in [view subviews])
        collect(sub, cls, out);
}

static NSArray *viewsOf(NSWindow *window, Class cls) {
    NSMutableArray *out = [NSMutableArray array];
    collect([window contentView], cls, out);
    return out;
}

static NSButton *buttonTitled(NSWindow *window, NSString *title) {
    for (NSButton *button in viewsOf(window, [NSButton class]))
        if ([[button title] isEqual: title])
            return button;
    return nil;
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSOpenPanel *panel = [NSOpenPanel openPanel];
        NSView *accessory = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 300, 40)] autorelease];
        [panel setAccessoryView: accessory];
        [panel beginWithCompletionHandler: ^(NSModalResponse r) {}];
        spin(0.5);

        // the navigation buttons: a chevron image, no text
        NSImage *back = [NSImage imageNamed: NSImageNameGoBackTemplate];
        NSImage *forward = [NSImage imageNamed: NSImageNameGoForwardTemplate];
        int found = 0;
        for (NSButton *button in viewsOf(panel, [NSButton class])) {
            if ([button action] == NSSelectorFromString(@"goBack:")) {
                CHECK([button image] == back);
                CHECK([[button title] length] == 0);
                CHECK([button imagePosition] == NSImageOnly);
                found++;
            } else if ([button action] == NSSelectorFromString(@"goForward:")) {
                CHECK([button image] == forward);
                CHECK([[button title] length] == 0);
                found++;
            }
        }
        CHECK(found == 2);

        // the Options button
        NSButton *options = buttonTitled(panel, @"Options");
        CHECK(options != nil);
        if (options != nil) {
            [options performClick: nil];
            spin(0.3);
            CHECK([(id) panel isAccessoryViewDisclosed]);
            CHECK([options state] == NSOffState);
            CHECK([[options keyEquivalent] length] == 0);
            [options performClick: nil];
            spin(0.3);
            CHECK(![(id) panel isAccessoryViewDisclosed]);
        }
        NSButton *open = buttonTitled(panel, @"Open");
        CHECK(open != nil && [[open keyEquivalent] isEqual: @"\r"]);

        // the sidebar: an icon before the first row's name
        NSTableView *sidebar = nil;
        for (NSTableView *table in viewsOf(panel, [NSTableView class]))
            if (![table isKindOfClass: [NSOutlineView class]])
                sidebar = table;
        CHECK(sidebar != nil && [sidebar numberOfRows] > 0);
        if (sidebar != nil && [sidebar numberOfRows] > 0) {
            [sidebar deselectAll: nil];
            NSRect row = [sidebar rectOfRow: 1];
            NSRect iconRect = NSMakeRect(NSMinX(row) + 6, NSMidY(row) - 8, 16, 16);
            NSBitmapImageRep *rep = [sidebar bitmapImageRepForCachingDisplayInRect: [sidebar bounds]];
            [sidebar cacheDisplayInRect: [sidebar bounds] toBitmapImageRep: rep];
            NSColor *background = [[sidebar backgroundColor] colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
            int differing = 0;
            for (int x = (int) NSMinX(iconRect); x < NSMaxX(iconRect); x++)
                for (int y = (int) NSMinY(iconRect); y < NSMaxY(iconRect); y++) {
                    NSColor *c = [[rep colorAtX: x y: y] colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
                    if (fabs([c redComponent] - [background redComponent]) > 0.05 ||
                        fabs([c greenComponent] - [background greenComponent]) > 0.05 ||
                        fabs([c blueComponent] - [background blueComponent]) > 0.05)
                        differing++;
                }
            CHECK(differing > 20);
        }
        [panel cancel: nil];
    }
    puts(failures ? "FAILED" : "PASSED");
    return failures != 0;
}
