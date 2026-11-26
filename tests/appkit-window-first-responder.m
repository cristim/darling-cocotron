/*
 * Guest test: -[NSWindow makeFirstResponder:nil] resigns the current responder,
 * sets the window itself as firstResponder, and returns YES (not NO), without
 * spuriously resigning the window when it is already firstResponder.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface TrackingWindow : NSWindow
@property (nonatomic, assign) int resignCount;
@property (nonatomic, assign) int becomeCount;
@end
@implementation TrackingWindow
- (BOOL)resignFirstResponder { _resignCount++; return [super resignFirstResponder]; }
- (BOOL)becomeFirstResponder { _becomeCount++; return [super becomeFirstResponder]; }
@end

@interface TrackingResponder : NSView
@property (nonatomic, assign) int resignCount;
@property (nonatomic, assign) BOOL allowResign;
@end
@implementation TrackingResponder
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)resignFirstResponder { _resignCount++; return _allowResign; }
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];

    TrackingWindow *win = [[[TrackingWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 200)
                                                               styleMask:NSWindowStyleMaskTitled
                                                                 backing:NSBackingStoreBuffered
                                                                   defer:NO] autorelease];
    TrackingResponder *tv = [[[TrackingResponder alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    tv.allowResign = YES;
    [[win contentView] addSubview:tv];

    expect([win makeFirstResponder:tv] && [win firstResponder] == tv,
           "makeFirstResponder:tv succeeds");
    int winBecomeBefore = win.becomeCount;
    expect([win makeFirstResponder:nil] && [win firstResponder] == win && tv.resignCount == 1 && win.becomeCount == winBecomeBefore + 1,
           "makeFirstResponder:nil resigns tv, makes window firstResponder, and returns YES");

    int winResignBefore = win.resignCount;
    expect([win makeFirstResponder:nil] && [win firstResponder] == win && win.resignCount == winResignBefore,
           "makeFirstResponder:nil when window is already firstResponder does not call resignFirstResponder");

    TrackingResponder *refuser = [[[TrackingResponder alloc] initWithFrame:NSMakeRect(0, 0, 50, 50)] autorelease];
    refuser.allowResign = NO;
    [[win contentView] addSubview:refuser];
    expect([win makeFirstResponder:refuser] && [win firstResponder] == refuser,
           "makeFirstResponder:refuser succeeds");
    expect(![win makeFirstResponder:nil] && [win firstResponder] == refuser && refuser.resignCount == 1,
           "makeFirstResponder:nil returns NO when current responder refuses resign");

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
