// NSView safe area (public API since macOS 11; developer.apple.com/documentation/appkit/nsview/additionalsafeareainsets,
// safeareainsets, safearearect). Documented: additionalSafeAreaInsets adjusts the view's safe area; safeAreaInsets is the
// superview's safe area plus the additional insets and is 0 when the view is not installed in a window; safeAreaRect is the
// unobscured rectangle in the view's coordinate system. GUESS: the superview's insets are inherited unchanged; in a flipped
// view top is the minimum y. Notes sends -setAdditionalSafeAreaInsets: to its folder list's scroll view while its main window
// nib is loaded. Failures print FAIL and exit 1.
#import <AppKit/AppKit.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

@interface NSView (SafeAreaUnderTest)
@property NSEdgeInsets additionalSafeAreaInsets;
@property (readonly) NSEdgeInsets safeAreaInsets;
@property (readonly) NSRect safeAreaRect;
@end

// A view that claims to be in a window without one, so the in-window arithmetic is testable without a window server.
// The claim starts after the hierarchy is built, because adding a subview to a view with a window talks to the window.
static BOOL gClaimWindow = NO;
@interface WindowedView : NSView
@end
@implementation WindowedView
- (NSWindow *)window { return gClaimWindow ? (NSWindow *)[NSNull null] : [super window]; }
@end

@interface FlippedWindowedView : WindowedView
@end
@implementation FlippedWindowedView
- (BOOL)isFlipped { return YES; }
@end

static BOOL sameInsets(NSEdgeInsets a, NSEdgeInsets b) { return a.top == b.top && a.left == b.left && a.bottom == b.bottom && a.right == b.right; }
static NSString *describe(NSEdgeInsets i) { return [NSString stringWithFormat:@"{t%g l%g b%g r%g}", i.top, i.left, i.bottom, i.right]; }

int main(void)
{
    @autoreleasepool
    {
        NSView *view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
        expect([view respondsToSelector:@selector(setAdditionalSafeAreaInsets:)], @"NSView answers setAdditionalSafeAreaInsets:");
        expect([view respondsToSelector:@selector(additionalSafeAreaInsets)] && [view respondsToSelector:@selector(safeAreaInsets)] && [view respondsToSelector:@selector(safeAreaRect)], @"NSView answers the safe area getters");

        NSEdgeInsets zero = {0, 0, 0, 0};
        expect(sameInsets([view additionalSafeAreaInsets], zero), @"the additional insets are zero by default");

        NSEdgeInsets mine = {1, 2, 3, 4};
        [view setAdditionalSafeAreaInsets:mine];
        expect(sameInsets([view additionalSafeAreaInsets], mine), [NSString stringWithFormat:@"the additional insets read back what was set, got %@", describe([view additionalSafeAreaInsets])]);
        NSView *other = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
        expect(sameInsets([other additionalSafeAreaInsets], zero), @"the additional insets belong to one view");
        [view setAdditionalSafeAreaInsets:zero];
        expect(sameInsets([view additionalSafeAreaInsets], zero), @"the additional insets can be set back to zero");

        // not in a window: the safe area insets are 0 whatever was set, and the rectangle is the bounds
        [view setAdditionalSafeAreaInsets:mine];
        NSView *child = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
        [view addSubview:child];
        expect(sameInsets([view safeAreaInsets], zero) && sameInsets([child safeAreaInsets], zero), @"without a window the safe area insets are zero");
        [view setBounds:NSMakeRect(5, 6, 100, 100)];
        expect(NSEqualRects([view safeAreaRect], NSMakeRect(5, 6, 100, 100)), @"without a window the safe area rectangle is the bounds");

        // in a window: the superview's safe area plus the view's own additional insets
        WindowedView *parent = [[[WindowedView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
        WindowedView *kid = [[[WindowedView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200)] autorelease];
        [parent addSubview:kid];
        NSEdgeInsets parentInsets = {10, 20, 30, 40};
        [parent setAdditionalSafeAreaInsets:parentInsets];
        gClaimWindow = YES;
        expect(sameInsets([parent safeAreaInsets], parentInsets), [NSString stringWithFormat:@"a root view's safe area is its additional insets, got %@", describe([parent safeAreaInsets])]);
        expect(sameInsets([kid safeAreaInsets], parentInsets), [NSString stringWithFormat:@"a subview inherits the superview's safe area, got %@", describe([kid safeAreaInsets])]);
        NSEdgeInsets kidInsets = {1, 2, 3, 4};
        [kid setAdditionalSafeAreaInsets:kidInsets];
        NSEdgeInsets sum = {11, 22, 33, 44};
        expect(sameInsets([kid safeAreaInsets], sum), [NSString stringWithFormat:@"a subview adds its own insets to the superview's, got %@", describe([kid safeAreaInsets])]);
        expect(sameInsets([parent safeAreaInsets], parentInsets), @"a subview's insets do not change the superview's");

        // two levels below the root: the insets of every ancestor add up, not only the parent's own additional insets
        WindowedView *leaf = [[[WindowedView alloc] initWithFrame:NSMakeRect(0, 0, 20, 20)] autorelease];
        gClaimWindow = NO;   // adding a subview to a view with a window talks to the window
        [kid addSubview:leaf];
        gClaimWindow = YES;
        NSEdgeInsets leafInsets = {100, 200, 300, 400};
        [leaf setAdditionalSafeAreaInsets:leafInsets];
        NSEdgeInsets total = {111, 222, 333, 444};
        expect(sameInsets([leaf safeAreaInsets], total), [NSString stringWithFormat:@"a sub-subview adds its insets to those of all its ancestors, got %@", describe([leaf safeAreaInsets])]);

        // top is the maximum y in an unflipped view, the minimum y in a flipped one
        NSRect rect = [kid safeAreaRect];
        expect(NSEqualRects(rect, NSMakeRect(22, 33, 200 - 22 - 44, 200 - 11 - 33)), [NSString stringWithFormat:@"the safe area rectangle of an unflipped view is the bounds minus the insets, got %@", NSStringFromRect(rect)]);
        FlippedWindowedView *flipped = [[[FlippedWindowedView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200)] autorelease];
        [flipped setAdditionalSafeAreaInsets:kidInsets];
        rect = [flipped safeAreaRect];
        expect(NSEqualRects(rect, NSMakeRect(2, 1, 200 - 2 - 4, 200 - 1 - 3)), [NSString stringWithFormat:@"the safe area rectangle of a flipped view puts top at the minimum y, got %@", NSStringFromRect(rect)]);

        NSLog(@"PASS: view safe area");
    }
    return 0;
}
