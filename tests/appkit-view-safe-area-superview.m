// Tests -[NSView safeAreaInsets] and -[NSView safeAreaRect] against https://developer.apple.com/documentation/appkit/nsview/safeareainsets
// (paraphrased contract: a subview inherits overlap with its superview's unsafe edge strips plus its own additionalSafeAreaInsets).
#import <AppKit/AppKit.h>
#include <stdarg.h>
#include <stdio.h>

static int failures;
static void expect(BOOL ok, const char *format, ...) __attribute__((format(printf, 2, 3)));
static void expect(BOOL ok, const char *format, ...)
{
    va_list ap;
    va_start(ap, format);
    printf("%s ", ok ? "PASS" : "FAIL");
    vprintf(format, ap);
    printf("\n");
    va_end(ap);
    if (!ok)
        failures++;
}

static BOOL insetsAre(NSEdgeInsets i, CGFloat top, CGFloat left, CGFloat bottom, CGFloat right)
{
    return i.top == top && i.left == left && i.bottom == bottom && i.right == right;
}

@interface FlippedSafeView : NSView
@end
@implementation FlippedSafeView
- (BOOL) isFlipped { return YES; }
@end

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];

        NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 100, 100)
                                                       styleMask: NSWindowStyleMaskBorderless
                                                         backing: NSBackingStoreBuffered
                                                           defer: NO];
        [window setReleasedWhenClosed: NO];
        NSView *container = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
        [[window contentView] addSubview: container];
        NSView *parent = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
        [container addSubview: parent];
        [parent setAdditionalSafeAreaInsets: NSEdgeInsetsMake(10, 20, 5, 15)];
        expect(insetsAre([parent safeAreaInsets], 10, 20, 5, 15),
               "a view whose superview has zero safeAreaInsets reports only its additionalSafeAreaInsets");

        NSView *filling = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
        [parent addSubview: filling];
        expect(insetsAre([filling safeAreaInsets], 10, 20, 5, 15),
               "a subview filling its superview inherits all four edge insets");

        NSView *inside = [[[NSView alloc] initWithFrame: NSMakeRect(30, 40, 40, 40)] autorelease];
        [parent addSubview: inside];
        expect(insetsAre([inside safeAreaInsets], 0, 0, 0, 0),
               "a subview wholly inside the superview safe region gets zero inherited insets");

        NSView *corner = [[[NSView alloc] initWithFrame: NSMakeRect(10, 0, 50, 50)] autorelease];
        [parent addSubview: corner];
        expect(insetsAre([corner safeAreaInsets], 0, 10, 5, 0),
               "a subview partially overlapping the left and bottom strips inherits those overlap depths");

        [inside setAdditionalSafeAreaInsets: NSEdgeInsetsMake(1, 2, 3, 4)];
        expect(insetsAre([inside safeAreaInsets], 1, 2, 3, 4),
               "a subview's additionalSafeAreaInsets apply when inherited insets are zero");
        [corner setAdditionalSafeAreaInsets: NSEdgeInsetsMake(1, 2, 3, 4)];
        expect(insetsAre([corner safeAreaInsets], 1, 12, 8, 4),
               "inherited and additionalSafeAreaInsets sum per visual edge");

        NSView *grandchild = [[[NSView alloc] initWithFrame: NSMakeRect(0, 50, 50, 50)] autorelease];
        [filling addSubview: grandchild];
        expect(insetsAre([grandchild safeAreaInsets], 10, 20, 0, 0),
               "safe-area insets propagate across two levels");
        expect(NSEqualRects([grandchild safeAreaRect], NSMakeRect(20, 0, 30, 40)),
               "safeAreaRect insets the view bounds by safeAreaInsets");

        NSView *flippedParent = [[[FlippedSafeView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
        [container addSubview: flippedParent];
        [flippedParent setAdditionalSafeAreaInsets: NSEdgeInsetsMake(10, 20, 5, 15)];
        NSView *plainChild = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
        [flippedParent addSubview: plainChild];
        expect(insetsAre([plainChild safeAreaInsets], 10, 20, 5, 15),
               "non-flipped child filling a flipped superview preserves visual top/bottom insets");
        NSView *flippedChild = [[[FlippedSafeView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
        [parent addSubview: flippedChild];
        expect(insetsAre([flippedChild safeAreaInsets], 10, 20, 5, 15),
               "flipped child filling a non-flipped superview preserves visual top/bottom insets");
        expect(NSEqualRects([flippedChild safeAreaRect], NSMakeRect(20, 10, 65, 85)),
               "flipped view safeAreaRect offsets origin.y by top inset");

        NSView *partialFlippedChild = [[[FlippedSafeView alloc] initWithFrame: NSMakeRect(10, 85, 50, 15)] autorelease];
        [parent addSubview: partialFlippedChild];
        expect(insetsAre([partialFlippedChild safeAreaInsets], 10, 10, 0, 0),
               "partial-overlap flipped child at visual top-left of non-flipped superview gets top=10 left=10");
        NSView *partialPlainChild = [[[NSView alloc] initWithFrame: NSMakeRect(10, 0, 50, 15)] autorelease];
        [flippedParent addSubview: partialPlainChild];
        expect(insetsAre([partialPlainChild safeAreaInsets], 10, 10, 0, 0),
               "partial-overlap non-flipped child at visual top-left of flipped superview gets top=10 left=10");

        NSView *clipLike = [[[FlippedSafeView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
        [container addSubview: clipLike];
        [clipLike setBoundsOrigin: NSMakePoint(0, 50)];
        NSView *tallDoc = [[[FlippedSafeView alloc] initWithFrame: NSMakeRect(0, 0, 100, 300)] autorelease];
        [clipLike addSubview: tallDoc];
        expect(insetsAre([tallDoc safeAreaInsets], 0, 0, 0, 0),
               "overflowing document subview inside a zero-inset superview gets zero safeAreaInsets");
        [clipLike setAdditionalSafeAreaInsets: NSEdgeInsetsMake(12, 0, 0, 0)];
        [clipLike setBoundsOrigin: NSMakePoint(0, 0)];
        expect(insetsAre([tallDoc safeAreaInsets], 12, 0, 0, 0),
               "overflowing subview inherits only the non-zero top strip and zero on unconstrained overflowing bottom");
        NSView *headerRow = [[[FlippedSafeView alloc] initWithFrame: NSMakeRect(0, 0, 100, 20)] autorelease];
        [clipLike addSubview: headerRow];
        [clipLike setBoundsOrigin: NSMakePoint(0, 55)];
        expect(insetsAre([headerRow safeAreaInsets], 20, 0, 0, 0),
               "subview scrolled completely above a positive top-inset superview stays fully inset");
        [clipLike setBoundsOrigin: NSMakePoint(0, 0)];
        NSView *horizPage2 = [[[FlippedSafeView alloc] initWithFrame: NSMakeRect(120, 0, 50, 100)] autorelease];
        [clipLike addSubview: horizPage2];
        expect(insetsAre([horizPage2 safeAreaInsets], 12, 0, 0, 0),
               "subview overflowing past zero-inset right edge still inherits perpendicular top inset");
        NSView *sideOverflow = [[[FlippedSafeView alloc] initWithFrame: NSMakeRect(120, 0, 50, 100)] autorelease];
        [flippedParent addSubview: sideOverflow];
        expect(insetsAre([sideOverflow safeAreaInsets], 10, 0, 5, 50),
               "subview completely beyond positive right-inset superview boundary clamps right to full width and keeps top/bottom");

        NSView *negLeft = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
        [container addSubview: negLeft];
        [negLeft setAdditionalSafeAreaInsets: NSEdgeInsetsMake(0, -10, 0, 20)];
        expect(NSEqualRects([negLeft safeAreaRect], NSMakeRect(0, 0, 80, 100)),
               "negative inset on one edge clamps independently without shifting opposite safeAreaRect edge");

        NSView *exhausted = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
        [container addSubview: exhausted];
        [exhausted setAdditionalSafeAreaInsets: NSEdgeInsetsMake(60, 70, 60, 70)];
        NSRect exhaustedRect = [exhausted safeAreaRect];
        expect(NSWidth(exhaustedRect) == 0 && NSHeight(exhaustedRect) == 0,
               "exhausted safeAreaInsets clamp safeAreaRect width and height to zero");
        NSView *exhaustedFill = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
        [exhausted addSubview: exhaustedFill];
        expect(insetsAre([exhaustedFill safeAreaInsets], 60, 70, 60, 70),
               "filling child of an exhausted superview does not fabricate a positive safe region via Y-swap");
        NSView *exhaustedMid = [[[NSView alloc] initWithFrame: NSMakeRect(45, 45, 10, 10)] autorelease];
        [exhausted addSubview: exhaustedMid];
        expect(NSWidth([exhaustedMid safeAreaRect]) == 0 && NSHeight([exhaustedMid safeAreaRect]) == 0,
               "child inside overlapped unsafe strips of an exhausted superview has zero safeAreaRect");

        [window close];
        [window release];
    }
    if (failures == 0) {
        printf("ALL PASSED\n");
        return 0;
    }
    printf("FAILED %d\n", failures);
    return 1;
}
