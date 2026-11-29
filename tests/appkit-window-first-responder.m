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

@interface KVOTextFieldObserver : NSObject
@property (nonatomic, retain) id lastOldValue;
@property (nonatomic, retain) id lastNewValue;
@end
@implementation KVOTextFieldObserver
- (void)dealloc {
    [_lastOldValue release];
    [_lastNewValue release];
    [super dealloc];
}
- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context
{
    self.lastOldValue = [change objectForKey:NSKeyValueChangeOldKey];
    self.lastNewValue = [change objectForKey:NSKeyValueChangeNewKey];
}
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
    [tf setAlignment:NSTextAlignmentRight];
    [[win contentView] addSubview:tf];
    KVOTextFieldObserver *kvoObs = [[[KVOTextFieldObserver alloc] init] autorelease];
    [tf addObserver:kvoObs
         forKeyPath:@"objectValue"
            options:NSKeyValueObservingOptionOld | NSKeyValueObservingOptionNew
            context:NULL];
    expect([win makeFirstResponder:tf] && [tf currentEditor] != nil && [win firstResponder] == [tf currentEditor],
           "makeFirstResponder: on editable NSTextField activates field editor");
    [tf setStringValue:@"hello"];
    NSTextView *editorView = (NSTextView *)[tf currentEditor];
    NSParagraphStyle *pStyle = [[editorView textStorage] attribute:NSParagraphStyleAttributeName atIndex:0 effectiveRange:NULL];
    expect([tf currentEditor] != nil && [win firstResponder] == [tf currentEditor] &&
           [[tf stringValue] isEqualToString:@"hello"] &&
           [[[tf currentEditor] string] isEqualToString:@"hello"] &&
           [kvoObs.lastNewValue isEqual:@"hello"] &&
           pStyle != nil && [pStyle alignment] == NSTextAlignmentRight,
           "setStringValue: on active NSTextField updates field editor, KVO, and paragraph alignment without abortEditing");
    NSAttributedString *attr = [[[NSAttributedString alloc] initWithString:@"world"] autorelease];
    [tf setAttributedStringValue:attr];
    expect(editorView != nil && [win firstResponder] == editorView &&
           [[tf objectValue] isKindOfClass:[NSAttributedString class]] &&
           [[editorView string] isEqualToString:@"world"] &&
           [kvoObs.lastOldValue isEqual:@"hello"] &&
           [[[editorView textStorage] attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] isEqual:[tf font]],
           "setAttributedStringValue: on active NSTextField updates field editor, KVO old value, and preserves font without abortEditing");
    [tf setObjectValue:@"obj"];
    expect([tf currentEditor] != nil && [win firstResponder] == [tf currentEditor] &&
           [[tf stringValue] isEqualToString:@"obj"] &&
           [[[tf currentEditor] string] isEqualToString:@"obj"] &&
           [kvoObs.lastOldValue isEqual:attr] &&
           [kvoObs.lastNewValue isEqual:@"obj"],
           "setObjectValue: on active NSTextField updates field editor and KVO without abortEditing");
    [tf removeObserver:kvoObs forKeyPath:@"objectValue"];

    NSRect contentRect = NSMakeRect(0, 0, 200, 100);
    NSRect chromelessFullSize = [NSPanel frameRectForContentRect:contentRect
                                                        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskFullSizeContentView];
    NSRect titledFullSize = [NSPanel frameRectForContentRect:contentRect
                                                    styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskFullSizeContentView];
    expect(NSEqualSizes(chromelessFullSize.size, contentRect.size),
           "NSWindowStyleMaskTitled|NSWindowStyleMaskFullSizeContentView without buttons adds no title bar height");
    expect(titledFullSize.size.height > contentRect.size.height,
           "NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskFullSizeContentView keeps title bar height");

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
