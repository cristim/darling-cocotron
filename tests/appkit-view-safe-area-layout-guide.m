// CFLAGS: -fno-objc-arc -framework Foundation -framework AppKit -lobjc
#import <AppKit/AppKit.h>
#import <AppKit/NSLayoutGuide.h>
#include <math.h>
#include <stdio.h>
#include <sys/resource.h>

@interface NSView (SafeAreaLayoutGuideTest)
- (NSLayoutGuide *) safeAreaLayoutGuide;
@end

static int failures;

static void expect(BOOL ok, const char *what)
{
    if (!ok) {
        fprintf(stderr, "FAIL: %s\n", what);
        failures++;
    }
}

static void expectRect(NSRect r, CGFloat x, CGFloat y, CGFloat w, CGFloat h, const char *what)
{
    if (fabs(r.origin.x - x) > 0.01 || fabs(r.origin.y - y) > 0.01 ||
        fabs(r.size.width - w) > 0.01 || fabs(r.size.height - h) > 0.01) {
        fprintf(stderr, "FAIL: %s: got (%g,%g,%g,%g) expected (%g,%g,%g,%g)\n",
                what, r.origin.x, r.origin.y, r.size.width, r.size.height, x, y, w, h);
        failures++;
    }
}

static void pinToGuide(NSView *child, NSLayoutGuide *guide)
{
    [child setTranslatesAutoresizingMaskIntoConstraints: NO];
    [NSLayoutConstraint activateConstraints: [NSArray arrayWithObjects:
        [[child leftAnchor] constraintEqualToAnchor: [guide leftAnchor]],
        [[child rightAnchor] constraintEqualToAnchor: [guide rightAnchor]],
        [[child topAnchor] constraintEqualToAnchor: [guide topAnchor]],
        [[child bottomAnchor] constraintEqualToAnchor: [guide bottomAnchor]],
        nil]];
}

@interface FlippedSafeAreaGuideView : NSView
@end
@implementation FlippedSafeAreaGuideView
- (BOOL) isFlipped { return YES; }
@end

@interface AlignedSafeAreaView : NSView
@end
@implementation AlignedSafeAreaView
- (NSEdgeInsets) alignmentRectInsets { return NSEdgeInsetsMake(2, 4, 3, 5); }
@end

int main(void)
{
    struct rlimit rl = {0, 0};
    setrlimit(RLIMIT_CORE, &rl);

    @autoreleasepool {
        [NSApplication sharedApplication];

        NSView *probe = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 200, 120)] autorelease];
        if (![probe respondsToSelector: @selector(safeAreaLayoutGuide)]) {
            fprintf(stderr, "FAIL: NSView does not respond to -safeAreaLayoutGuide\n");
            return 1;
        }

        // 1. Identity, ownership, initial frame before layout, and private lists.
        [probe setAdditionalSafeAreaInsets: NSEdgeInsetsMake(10, 20, 5, 15)];
        NSLayoutGuide *g1 = [probe safeAreaLayoutGuide];
        NSLayoutGuide *g2 = [probe safeAreaLayoutGuide];
        expect(g1 != nil && g1 == g2, "safeAreaLayoutGuide is non-nil and stable");
        expect([g1 owningView] == probe && [g1 identifier] != nil, "owningView and identifier");
        expect([g1 leadingAnchor] != nil && [g1 trailingAnchor] != nil &&
               [g1 topAnchor] != nil && [g1 bottomAnchor] != nil, "anchors non-nil");
        expectRect([g1 frame], 20, 5, 165, 105, "initial frame matches safeAreaRect before layout");
        expect(![[probe layoutGuides] containsObject: g1], "guide not exposed in layoutGuides");
        expect([[probe constraints] count] == 0, "internal constraints not exposed in constraints");

        [probe removeLayoutGuide: g1];
        [probe removeConstraints: [probe constraints]];
        expect([g1 owningView] == probe, "removeLayoutGuide does not detach safeAreaLayoutGuide");

        // 2. Zero insets and non-zero additionalSafeAreaInsets (unflipped & flipped).
        [probe setAdditionalSafeAreaInsets: NSEdgeInsetsMake(0, 0, 0, 0)];
        NSView *child = [[[NSView alloc] initWithFrame: NSZeroRect] autorelease];
        [probe addSubview: child];
        pinToGuide(child, g1);
        [probe layoutSubtreeIfNeeded];
        expectRect([g1 frame], 0, 0, 200, 120, "zero insets guide frame");
        expectRect([child frame], 0, 0, 200, 120, "zero insets pinned child frame");

        [probe setAdditionalSafeAreaInsets: NSEdgeInsetsMake(10, 20, 5, 15)];
        [probe layoutSubtreeIfNeeded];
        expectRect([g1 frame], 20, 5, 165, 105, "unflipped insets guide frame");
        expectRect([child frame], 20, 5, 165, 105, "unflipped insets pinned child frame");

        FlippedSafeAreaGuideView *flipped = [[[FlippedSafeAreaGuideView alloc] initWithFrame: NSMakeRect(0, 0, 200, 120)] autorelease];
        NSLayoutGuide *fg = [flipped safeAreaLayoutGuide];
        NSView *fchild = [[[NSView alloc] initWithFrame: NSZeroRect] autorelease];
        [flipped addSubview: fchild];
        pinToGuide(fchild, fg);
        [flipped setAdditionalSafeAreaInsets: NSEdgeInsetsMake(10, 20, 5, 15)];
        [flipped layoutSubtreeIfNeeded];
        expectRect([fg frame], 20, 10, 165, 105, "flipped insets guide frame");
        expectRect([fchild frame], 20, 10, 165, 105, "flipped insets pinned child frame");

        // 3. Bug 1A: growing parent insets converges child and grandchild in one layout pass.
        NSLayoutGuide *cg = [child safeAreaLayoutGuide];
        NSView *grandchild = [[[NSView alloc] initWithFrame: NSZeroRect] autorelease];
        [child addSubview: grandchild];
        pinToGuide(grandchild, cg);
        [probe setAdditionalSafeAreaInsets: NSEdgeInsetsMake(4, 8, 6, 12)];
        [probe layoutSubtreeIfNeeded];
        expectRect([child frame], 8, 6, 180, 110, "smaller parent insets child frame");
        expectRect([cg frame], 0, 0, 180, 110, "smaller parent insets child guide");
        expectRect([grandchild frame], 0, 0, 180, 110, "smaller parent insets grandchild");

        [probe setAdditionalSafeAreaInsets: NSEdgeInsetsMake(20, 30, 20, 30)];
        [probe layoutSubtreeIfNeeded];
        expectRect([child frame], 30, 20, 140, 80, "grown parent insets child frame");
        expectRect([cg frame], 0, 0, 140, 80, "grown parent insets child guide");
        expectRect([grandchild frame], 0, 0, 140, 80, "grown parent insets grandchild");

        // 4. Inherited overlap, Bug 1B (frame move), and Bug 1C (reparenting).
        NSView *overlap = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 200, 120)] autorelease];
        [probe addSubview: overlap];
        NSLayoutGuide *og = [overlap safeAreaLayoutGuide];
        [probe layoutSubtreeIfNeeded];
        expectRect([og frame], 30, 20, 140, 80, "inherited overlap guide frame");

        [overlap setFrame: NSMakeRect(10, 5, 180, 110)];
        [probe layoutSubtreeIfNeeded];
        expectRect([og frame], 20, 15, 140, 80, "moved overlap guide frame");

        NSView *plainParent = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 200, 120)] autorelease];
        [plainParent addSubview: overlap];
        [plainParent layoutSubtreeIfNeeded];
        expectRect([og frame], 0, 0, 180, 110, "reparented overlap guide clears insets");

        // 5. Non-zero alignmentRectInsets must not double-inset guide.
        AlignedSafeAreaView *aligned = [[[AlignedSafeAreaView alloc] initWithFrame: NSMakeRect(0, 0, 200, 120)] autorelease];
        [aligned setAdditionalSafeAreaInsets: NSEdgeInsetsMake(10, 20, 5, 15)];
        NSLayoutGuide *ag = [aligned safeAreaLayoutGuide];
        [aligned layoutSubtreeIfNeeded];
        expectRect([ag frame], 20, 5, 165, 105, "alignmentRectInsets not double-inset");

        // 6. 0x0 view with large insets does not raise or go negative.
        NSView *tiny = [[[NSView alloc] initWithFrame: NSZeroRect] autorelease];
        [tiny setAdditionalSafeAreaInsets: NSEdgeInsetsMake(10, 20, 5, 15)];
        NSLayoutGuide *tg = [tiny safeAreaLayoutGuide];
        BOOL threw = NO;
        @try { [tiny layoutSubtreeIfNeeded]; } @catch (NSException *ex) { (void)ex; threw = YES; }
        expect(!threw, "0x0 view with large insets lays out without raising");
        expect([tg frame].size.width >= 0 && [tg frame].size.height >= 0, "0x0 guide non-negative");

        // 7. Deallocation clears owningView without retain cycle.
        NSLayoutGuide *retainedGuide = nil;
        @autoreleasepool {
            NSView *temp = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 80, 60)];
            retainedGuide = [[temp safeAreaLayoutGuide] retain];
            [temp release];
        }
        expect([retainedGuide owningView] == nil, "owningView cleared on dealloc");
        [retainedGuide release];
    }

    if (failures > 0) {
        fprintf(stderr, "FAILED %d\n", failures);
        return 1;
    }
    printf("PASS: appkit-view-safe-area-layout-guide\n");
    return 0;
}
