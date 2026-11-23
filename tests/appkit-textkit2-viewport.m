/*
Guest test: the TextKit 2 viewport layout controller and the line segments of a text layout manager.
- NSTextViewportLayoutController: made on first use, reports the viewport to its delegate, keeps a rendering surface updater.
- NSTextLayoutManager enumerates the line segments of a range.

Deletion probes: remove -textViewportLayoutController and the run stops with an unrecognized selector; make the segment enumeration
report nothing and the segment checks fail; add the line rect origin to the baseline again and the baseline checks fail; drop the
-ensureLayoutForRange: at the top of the enumeration and the insertion point checks on a fresh layout fail (GUESS: the geometry
expectations are relative, not exact, because they depend on the guest's fonts).
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface ViewportDelegate : NSObject <NSTextViewportLayoutControllerDelegate> { @public int will, did, asked; }
@end
@implementation ViewportDelegate
- (NSRect)viewportBoundsForTextViewportLayoutController:(NSTextViewportLayoutController *)c { asked++; return NSMakeRect(0, 10, 200, 300); }
- (void)textViewportLayoutController:(NSTextViewportLayoutController *)c configureRenderingSurfaceForTextLayoutFragment:(NSTextLayoutFragment *)f {}
- (void)textViewportLayoutControllerWillLayout:(NSTextViewportLayoutController *)c { will++; }
- (void)textViewportLayoutControllerDidLayout:(NSTextViewportLayoutController *)c { did++; }
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

// One text layout manager over a storage with the given text; segments are collected as (x, y, width, baseline) per call.
typedef struct { int calls; NSRect first, second; CGFloat baseline1, baseline2; BOOL hadRange; } Segments;

static NSTextLayoutManager *layoutFor(NSString *text, NSTextContentStorage **contentOut, NSTextContainer **containerOut) {
    NSTextContainer *container = [[NSTextContainer alloc] initWithSize:NSMakeSize(300, 1000)];
    NSTextContentStorage *content = [[NSTextContentStorage alloc] init];
    NSTextLayoutManager *manager = [[NSTextLayoutManager alloc] init];
    [content addTextLayoutManager:manager];
    [manager setTextContainer:container];
    if ([text length])
        [[content textStorage] replaceCharactersInRange:NSMakeRange(0, 0) withString:text];
    *contentOut = content;
    *containerOut = container;
    return manager;
}

static Segments segmentsAt(NSTextLayoutManager *manager, NSUInteger from, NSUInteger length, NSTextLayoutManagerSegmentOptions options, BOOL stopAfterFirst) {
    __block Segments result = {0};
    id<NSTextLocation> start = [[manager documentRange] location];
    id<NSTextLocation> a = [manager locationFromLocation:start withOffset:from];
    id<NSTextLocation> b = [manager locationFromLocation:start withOffset:from + length];
    NSTextRange *range = [[[NSTextRange alloc] initWithLocation:a endLocation:b] autorelease];
    [manager enumerateTextSegmentsInRange:range type:NSTextLayoutManagerSegmentTypeStandard options:options
        usingBlock:^BOOL(NSTextRange *r, NSRect frame, CGFloat baseline, NSTextContainer *c) {
            if (result.calls == 0) { result.first = frame; result.baseline1 = baseline; result.hadRange = r != nil; }
            else if (result.calls == 1) { result.second = frame; result.baseline2 = baseline; }
            result.calls++;
            return !stopAfterFirst; }];
    return result;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSTextContentStorage *content = nil, *content2 = nil, *content3 = nil, *content4 = nil;
    NSTextContainer *container = nil, *container2 = nil, *container3 = nil, *container4 = nil;
    NSTextLayoutManager *manager = layoutFor(@"hello world", &content, &container);

    // Line segments of a range.
    Segments seg = segmentsAt(manager, 0, 5, 0, NO);
    expect(seg.calls == 1 && seg.first.size.width > 0 && seg.hadRange, "a range on one line has one segment with a width and a range");
    expect(seg.first.origin.y >= 0 && seg.baseline1 > seg.first.origin.y && seg.baseline1 <= NSMaxY(seg.first), "its baseline lies inside its frame");
    seg = segmentsAt(manager, 0, 5, NSTextLayoutManagerSegmentOptionsRangeNotRequired, NO);
    expect(seg.calls == 1 && !seg.hadRange, "RangeNotRequired gives no range");

    // The insertion point: one zero-width segment, to the right of the earlier ones, also before any other layout call.
    NSTextLayoutManager *fresh = layoutFor(@"hello world", &content2, &container2);
    Segments at0 = segmentsAt(fresh, 0, 0, 0, NO);
    Segments at3 = segmentsAt(manager, 3, 0, 0, NO);
    Segments at11 = segmentsAt(manager, 11, 0, 0, NO);
    expect(at0.calls == 1 && at0.first.size.width == 0 && at0.first.size.height > 0, "an empty range at 0 is one zero-width segment, laid out on demand");
    expect(at3.calls == 1 && at3.first.origin.x > at0.first.origin.x, "the insertion point at 3 is right of the one at 0");
    expect(at11.calls == 1 && at11.first.origin.x > at3.first.origin.x, "the one at the end of the text is further right");

    // Two lines: the second segment is below the first, with its own baseline.
    NSTextLayoutManager *lines = layoutFor(@"a\nb", &content3, &container3);
    seg = segmentsAt(lines, 0, 3, 0, NO);
    expect(seg.calls == 2 && seg.second.origin.y > seg.first.origin.y, "two lines give two segments, the second below the first");
    expect(seg.baseline2 > seg.baseline1 && seg.baseline2 > seg.second.origin.y && seg.baseline2 <= NSMaxY(seg.second), "and the second baseline lies inside the second frame");
    seg = segmentsAt(lines, 0, 3, 0, YES);
    expect(seg.calls == 1, "a block answering NO ends the enumeration");
    Segments afterNewline = segmentsAt(layoutFor(@"hello\n", &content4, &container4), 6, 0, 0, NO);
    expect(afterNewline.calls == 1 && afterNewline.first.origin.y > 0, "the insertion point after a newline is on the next line");

    NSTextContentStorage *content5 = nil; NSTextContainer *container5 = nil;
    NSTextLayoutManager *empty = layoutFor(@"", &content5, &container5);
    Segments emptyAt0 = segmentsAt(empty, 0, 0, 0, NO);
    expect(emptyAt0.calls == 1 && emptyAt0.first.size.height > 0, "an empty text storage still has an insertion point segment");
    [empty release]; [content5 release]; [container5 release];

    // Viewport controller.
    NSTextViewportLayoutController *viewport = [manager textViewportLayoutController];
    expect(viewport != nil && viewport == [manager textViewportLayoutController], "the viewport controller is made once");
    ViewportDelegate *delegate = [[ViewportDelegate alloc] init];
    [viewport setDelegate:delegate];
    [viewport layoutViewport];
    expect(delegate->will == 1 && delegate->did == 1 && delegate->asked == 1, "layoutViewport calls the delegate");
    expect(NSEqualRects([viewport viewportBounds], NSMakeRect(0, 10, 200, 300)), "and takes the viewport bounds from it");
    expect([viewport viewportRange] != nil && [[viewport viewportRange] isEqualToTextRange:[manager documentRange]], "and reports the document as the viewport range");
    [viewport adjustViewportByVerticalOffset:5];
    expect([viewport viewportBounds].origin.y == 15, "adjustViewportByVerticalOffset: moves the viewport");
    id surface = [[[NSObject alloc] init] autorelease];
    [viewport setRenderingSurfaceUpdater:surface];
    expect([viewport renderingSurfaceUpdater] == surface, "the rendering surface updater is kept");
    NSMutableArray *mutableUpdater = [NSMutableArray array];
    [viewport setRenderingSurfaceUpdater:mutableUpdater];
    expect([viewport renderingSurfaceUpdater] == mutableUpdater, "an object that can be copied is retained, not copied");
    __block int blockCalls = 0;
    void (^updater)(void) = ^{ blockCalls++; };
    [viewport setRenderingSurfaceUpdater:updater];
    void (^kept)(void) = [viewport renderingSurfaceUpdater];
    kept();
    expect(blockCalls == 1, "a block set as the updater is kept (copied)");
    [viewport setDelegate:nil];
    [delegate release];

    [manager release]; [fresh release]; [lines release];
    [content release]; [content2 release]; [content3 release]; [content4 release];
    [container release]; [container2 release]; [container3 release]; [container4 release];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
