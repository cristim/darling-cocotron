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
    refuser.allowResign = YES;

    NSTextField *tf = [[[NSTextField alloc] initWithFrame:NSMakeRect(10, 10, 120, 24)] autorelease];
    [[win contentView] addSubview:tf];
    expect([win makeFirstResponder:tf] && [tf currentEditor] != nil && [win firstResponder] == [tf currentEditor],
           "makeFirstResponder: on editable NSTextField activates field editor");
    [tf setStringValue:@"hello"];
    expect([tf currentEditor] != nil && [win firstResponder] == [tf currentEditor] &&
           [[[tf currentEditor] string] isEqualToString:@"hello"],
           "setStringValue: on active NSTextField updates field editor without abortEditing");
    NSAttributedString *attr = [[[NSAttributedString alloc] initWithString:@"world"] autorelease];
    [tf setAttributedStringValue:attr];
    NSTextView *editorView = (NSTextView *)[tf currentEditor];
    expect(editorView != nil && [win firstResponder] == editorView &&
           [[editorView string] isEqualToString:@"world"] &&
           [[[editorView textStorage] attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] isEqual:[tf font]],
           "setAttributedStringValue: on active NSTextField updates field editor and preserves font without abortEditing");
    [tf setObjectValue:@"obj"];
    expect([tf currentEditor] != nil && [win firstResponder] == [tf currentEditor] &&
           [[[tf currentEditor] string] isEqualToString:@"obj"],
           "setObjectValue: on active NSTextField updates field editor without abortEditing");

    NSRect contentRect = NSMakeRect(0, 0, 200, 100);
    NSRect chromelessFullSize = [NSWindow frameRectForContentRect:contentRect
                                                        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskFullSizeContentView];
    NSRect titledFullSize = [NSWindow frameRectForContentRect:contentRect
                                                    styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskFullSizeContentView];
    expect(NSEqualSizes(chromelessFullSize.size, contentRect.size),
           "NSWindowStyleMaskTitled|NSWindowStyleMaskFullSizeContentView without buttons adds no title bar height");
    expect(titledFullSize.size.height > contentRect.size.height,
           "NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskFullSizeContentView keeps title bar height");

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
