/*
Guest test for the small AppKit surface Notes' TextKit 2 editor needs at launch (gesture recognizer settings, the text attachment
class registry, the input source locale, NSTextFinder state, the find bar container of NSScrollView, text view settings, the
private symbol image). It checks values and behavior, not only that a selector exists.

Deletion probe: remove a method and the run stops with an unrecognized selector (the old catch-all stubs answered everything as void);
remove the setter's state or notification and the matching check reports FAIL.
*/
#import <AppKit/AppKit.h>
#import <AppKit/NSClickGestureRecognizer.h>
#import <AppKit/NSPressGestureRecognizer.h>
#include <stdio.h>

// Settings of NSTextView that are not in the public headers, declared here to call them.
@interface NSTextView (SurfaceTest)
- (BOOL)usesRolloverButtonForSelection;
- (void)setUsesRolloverButtonForSelection:(BOOL)flag;
- (NSInteger)writingToolsBehavior;
- (void)setWritingToolsBehavior:(NSInteger)behavior;
- (NSUInteger)writingToolsAllowedInputOptions;
- (void)setWritingToolsAllowedInputOptions:(NSUInteger)options;
- (NSInteger)mathExpressionCompletionType;
- (void)setMathExpressionCompletionType:(NSInteger)type;
@end
@interface NSImage (SurfaceTest)
+ (id)imageWithPrivateSystemSymbolName:(NSString *)name accessibilityDescription:(NSString *)description;
@end

@interface CountingObserver : NSObject { @public int count; }
@end
@implementation CountingObserver
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context { count++; }
@end
@interface FileAttachment : NSTextAttachment
@end
@implementation FileAttachment
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];

    NSClickGestureRecognizer *click = [[[NSClickGestureRecognizer alloc] init] autorelease];
    [click setNumberOfClicksRequired:2]; [click setNumberOfTouchesRequired:3]; [click setButtonMask:2];
    expect([click numberOfClicksRequired] == 2 && [click numberOfTouchesRequired] == 3 && [click buttonMask] == 2,
          "click recognizer settings are kept");
    NSPressGestureRecognizer *press = [[[NSPressGestureRecognizer alloc] init] autorelease];
    [press setMinimumPressDuration:1.25]; [press setAllowableMovement:4]; [press setNumberOfTouchesRequired:2]; [press setButtonMask:4];
    expect([press minimumPressDuration] == 1.25 && [press allowableMovement] == 4 && [press numberOfTouchesRequired] == 2 &&
          [press buttonMask] == 4, "press recognizer settings are kept");
    NSClickGestureRecognizer *other = [[[NSClickGestureRecognizer alloc] init] autorelease];
    expect([other numberOfClicksRequired] == 1, "settings are per recognizer");

    NSTextView *textView = [[[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 100, 40)] autorelease];
    [textView setUsesRolloverButtonForSelection:YES]; [textView setWritingToolsBehavior:2];
    [textView setWritingToolsAllowedInputOptions:5]; [textView setMathExpressionCompletionType:3];
    expect([textView usesRolloverButtonForSelection] && [textView writingToolsBehavior] == 2 &&
          [textView writingToolsAllowedInputOptions] == 5 && [textView mathExpressionCompletionType] == 3,
          "text view settings are kept");
    NSTextView *plain = [[[NSTextView alloc] initWithFrame:NSZeroRect] autorelease];
    expect(![plain usesRolloverButtonForSelection] && [plain writingToolsBehavior] == 0, "text view settings default to off");

    [NSTextAttachment registerTextAttachmentClass:[FileAttachment class] forFileType:@"public.surface-test"];
    expect([NSTextAttachment textAttachmentClassForFileType:@"public.surface-test"] == [FileAttachment class],
          "attachment class registered for a file type");
    expect([NSTextAttachment textAttachmentClassForFileType:@"public.never-registered"] == Nil, "unregistered file type has no class");
    BOOL raised = NO;
    @try { [NSTextAttachment registerTextAttachmentClass:[NSObject class] forFileType:@"public.surface-test-2"]; }
    @catch (NSException *e) { raised = YES; }
    expect(raised, "a class that is not a text attachment is rejected (GUESS: not documented)");

    NSString *locale = [NSTextInputContext localeForInputSource:@"com.apple.keylayout.US"];
    expect([locale isKindOfClass:[NSString class]], "input source locale is a string");
    expect([NSTextInputContext localeForInputSource:nil] == nil, "no input source has no locale");

    NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    NSTextFinder *finder = [[[NSTextFinder alloc] init] autorelease];
    [finder setFindBarContainer:scroll]; [finder setIncrementalSearchingEnabled:YES]; [finder setIncrementalSearchingShouldDimContentView:YES];
    expect([finder findBarContainer] == scroll && [finder isIncrementalSearchingEnabled] &&
          [finder incrementalSearchingShouldDimContentView], "text finder settings are kept");
    expect([finder incrementalMatchRanges] != nil && [[finder incrementalMatchRanges] count] == 0, "no match ranges by default");
    expect(![finder validateAction:NSTextFinderActionNextMatch], "no finder action is valid (nothing searches yet)");
    [finder setFindIndicatorNeedsUpdate:YES];
    expect([finder findIndicatorNeedsUpdate], "find indicator flag is kept");
    NSView *bar = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 20)] autorelease];
    [scroll setFindBarView:bar]; [scroll setFindBarPosition:NSScrollViewFindBarPositionBelowContent];
    expect([scroll findBarView] == bar && [scroll findBarPosition] == NSScrollViewFindBarPositionBelowContent,
           "find bar view and position are kept");

    CountingObserver *observer = [[[CountingObserver alloc] init] autorelease];
    [scroll addObserver:observer forKeyPath:@"findBarVisible" options:0 context:NULL];
    expect(![scroll isFindBarVisible], "find bar starts hidden");
    [scroll setFindBarVisible:YES];
    expect([scroll isFindBarVisible] && observer->count == 1, "showing the find bar notifies observers exactly once");
    expect([[finder valueForKeyPath:@"findBarContainer.findBarVisible"] boolValue], "key path through the container reads the state");
    [scroll removeObserver:observer forKeyPath:@"findBarVisible"];

    NSImage *symbol = [NSImage imageWithPrivateSystemSymbolName:@"doc" accessibilityDescription:@"document"];
    expect(symbol != nil, "private symbol image is made");

    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
