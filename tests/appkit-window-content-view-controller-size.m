/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// A window takes its content size from its content view controller: the size of the controller's view, else
// preferredContentSize when the view has no frame, else the view's fitting size. -setContentViewController: on an
// existing window resized nothing, so an NSHostingController (or any controller whose view has its own size) left the
// window at its old size, or squeezed, instead of the view's size. The view must not be resized on the way.
#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <objc/runtime.h>
#include <stdio.h>

static int failures;

static void expect(BOOL condition, const char *what) {
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", what);
        failures++;
    }
}

static NSSize contentSize(NSWindow *window) {
    return [window contentRectForFrameRect: [window frame]].size;
}

@interface IntrinsicView : NSView
@end
@implementation IntrinsicView
- (NSSize) intrinsicContentSize {
    return NSMakeSize(310, 170);
}
@end

// Records every size the view is given, to catch a view squeezed to the window's old size and grown back.
@interface RecordingView : NSView
@property(nonatomic, retain) NSMutableArray *sizes;
@end
@implementation RecordingView
- (void) setFrame: (NSRect) frame {
    [self.sizes addObject: [NSValue valueWithSize: frame.size]];
    [super setFrame: frame];
}
- (void) setFrameSize: (NSSize) size {
    [self.sizes addObject: [NSValue valueWithSize: size]];
    [super setFrameSize: size];
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        Dl_info info;
        if (dladdr((void *) objc_getClass("NSWindow"), &info))
            printf("AppKit image: %s\n", info.dli_fname);

        NSViewController *framed = [[NSViewController alloc] init];
        [framed setView: [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 320, 240)] autorelease]];
        NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 200, 200)
                                                       styleMask: NSTitledWindowMask
                                                         backing: NSBackingStoreBuffered
                                                           defer: YES];
        [window setContentViewController: framed];
        expect(NSEqualSizes(contentSize(window), NSMakeSize(320, 240)),
               "setContentViewController: gives the window the size of the view");
        expect(NSEqualSizes([[window contentView] frame].size, NSMakeSize(320, 240)),
               "the content view fills the window");

        NSViewController *framedPreferred = [[NSViewController alloc] init];
        [framedPreferred setView: [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 320, 240)] autorelease]];
        [framedPreferred setPreferredContentSize: NSMakeSize(400, 300)];
        [window setContentViewController: framedPreferred];
        expect(NSEqualSizes(contentSize(window), NSMakeSize(320, 240)),
               "the view's frame wins over preferredContentSize");

        NSViewController *preferred = [[NSViewController alloc] init];
        [preferred setView: [[[NSView alloc] initWithFrame: NSZeroRect] autorelease]];
        [preferred setPreferredContentSize: NSMakeSize(400, 300)];
        [window setContentViewController: preferred];
        expect(NSEqualSizes(contentSize(window), NSMakeSize(400, 300)),
               "preferredContentSize sizes the window when the view has no frame");

        NSViewController *empty = [[NSViewController alloc] init];
        [empty setView: [[[NSView alloc] initWithFrame: NSZeroRect] autorelease]];
        [window setContentViewController: empty];
        expect(NSEqualSizes(contentSize(window), NSMakeSize(400, 300)),
               "a controller that gives no size leaves the window size alone");

        NSViewController *intrinsic = [[NSViewController alloc] init];
        [intrinsic setView: [[[IntrinsicView alloc] initWithFrame: NSZeroRect] autorelease]];
        NSWindow *fromFitting = [NSWindow windowWithContentViewController: intrinsic];
        expect(NSEqualSizes(contentSize(fromFitting), NSMakeSize(310, 170)),
               "a view with a fitting size and no frame sizes the window by it");
        [window setContentViewController: intrinsic];
        expect(NSEqualSizes(contentSize(window), NSMakeSize(310, 170)),
               "setContentViewController: uses the fitting size of a frameless view");

        // The incoming view is never resized on the way (autoresizing is not invertible), and the outgoing view keeps
        // its size, so a controller shown again gives the window the size it had.
        NSViewController *subviews = [[NSViewController alloc] init];
        RecordingView *root = [[[RecordingView alloc] initWithFrame: NSMakeRect(0, 0, 320, 240)] autorelease];
        root.sizes = [NSMutableArray array];
        NSView *pinned = [[[NSView alloc] initWithFrame: NSMakeRect(200, 10, 100, 20)] autorelease];
        [pinned setAutoresizingMask: NSViewMinXMargin];
        [root addSubview: pinned];
        [subviews setView: root];
        NSViewController *other = [[NSViewController alloc] init];
        [other setView: [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 400, 300)] autorelease]];
        NSWindow *small = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 150, 100)
                                                      styleMask: NSTitledWindowMask
                                                        backing: NSBackingStoreBuffered
                                                          defer: YES];
        [small setContentViewController: subviews];
        BOOL onlyOwnSize = YES;
        for (NSValue *size in root.sizes)
            if (!NSEqualSizes([size sizeValue], NSMakeSize(320, 240)))
                onlyOwnSize = NO;
        expect(onlyOwnSize, "the incoming view is never given another size than its own");
        expect(NSEqualRects([pinned frame], NSMakeRect(200, 10, 100, 20)),
               "an autoresizing subview keeps its frame when the window takes the view's size");
        NSUInteger sizesBefore = [root.sizes count];
        [small setContentViewController: other];
        expect([root.sizes count] == sizesBefore, "the outgoing view is not given a size at all");
        expect(NSEqualSizes(contentSize(small), NSMakeSize(400, 300)), "the window takes the second controller's size");
        expect(NSEqualSizes([root frame].size, NSMakeSize(320, 240)), "the outgoing view keeps its size");
        [small setContentViewController: subviews];
        expect(NSEqualSizes(contentSize(small), NSMakeSize(320, 240)),
               "a controller shown again gives the window the size it had");
        expect(NSEqualRects([pinned frame], NSMakeRect(200, 10, 100, 20)),
               "the outgoing view's subviews are not resized either");
        [small release];
        [subviews release];
        [other release];

        NSWindow *fromFrame = [NSWindow windowWithContentViewController: framed];
        expect(NSEqualSizes(contentSize(fromFrame), NSMakeSize(320, 240)),
               "windowWithContentViewController: still uses the view's frame");

        [window release];
        [framed release];
        [framedPreferred release];
        [preferred release];
        [empty release];
        [intrinsic release];
    }
    printf("window content view controller size: %s\n", failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}
