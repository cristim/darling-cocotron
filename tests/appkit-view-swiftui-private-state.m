#import <AppKit/AppKit.h>
#include <stdio.h>

// QUIRK test (inference tier): the private view state SwiftUI sets reads back as set; the "effective" values come from the
// nearest ancestor with a non-zero own value; derived answers follow public state.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

typedef struct { CGFloat first, last; } Offsets;
@interface NSView (Private)
- (NSInteger)contentStyle; - (void)setContentStyle:(NSInteger)v; - (NSInteger)effectiveContentStyle;
- (NSInteger)_glassMaterialContext; - (void)set_glassMaterialContext:(NSInteger)v; - (NSInteger)_effectiveGlassMaterialContext;
- (NSInteger)_semanticContext; - (void)_setSemanticContext:(NSInteger)v; - (NSInteger)_effectiveSemanticContext;
- (NSInteger)_vibrantBlendingStyleForSubtree; - (void)_setVibrantBlendingStyleForSubtree:(NSInteger)v;
- (BOOL)_userInterfaceLayoutDirectionPropagatesToDescendants; - (void)_setUserInterfaceLayoutDirectionPropagatesToDescendants:(BOOL)v;
- (BOOL)_wantsToHostAutolayoutEngine; - (void)_setWantsToHostAutolayoutEngine:(BOOL)v;
- (BOOL)_wantsConstraintBasedLayout; - (BOOL)_hasSolariumAppearance;
- (NSInteger)_focusGroupIdentifier; - (void)set_focusGroupIdentifier:(NSInteger)v; - (NSInteger)_focusGroupPriority; - (void)set_focusGroupPriority:(NSInteger)v;
- (void)_primitiveSetNextKeyView:(NSView *)v; - (void)_recursiveSetDefaultKeyViewLoop;
- (Offsets)_baselineOffsetsAtSize:(NSSize)size;
- (NSSize)_layoutSizeThatFits:(NSSize)size fixedAxes:(NSInteger)axes;
- (BOOL)_getIntrinsicArtworkSize:(NSSize *)a alignmentRectInsets:(NSEdgeInsets *)b idealContentInsets:(NSEdgeInsets *)c maxContentInsets:(NSEdgeInsets *)d;
@end

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSView *parent = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
        NSView *child = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
        [parent addSubview:child];
        CHECK(child.contentStyle == 0 && child.effectiveContentStyle == 0 && child._glassMaterialContext == 0 && child._vibrantBlendingStyleForSubtree == 0);
        CHECK(!child._userInterfaceLayoutDirectionPropagatesToDescendants && !child._wantsToHostAutolayoutEngine && !child._hasSolariumAppearance);
        parent.contentStyle = 3;
        [parent set_glassMaterialContext:2]; [parent _setSemanticContext:8];
        CHECK(child.contentStyle == 0 && child.effectiveContentStyle == 3 && parent.effectiveContentStyle == 3);
        CHECK([child _glassMaterialContext] == 0 && [child _effectiveGlassMaterialContext] == 2);
        CHECK([child _semanticContext] == 0 && [child _effectiveSemanticContext] == 8);
        child.contentStyle = 5;
        CHECK(child.effectiveContentStyle == 5 && parent.effectiveContentStyle == 3);
        [child _setVibrantBlendingStyleForSubtree:4]; [child _setUserInterfaceLayoutDirectionPropagatesToDescendants:YES]; [child _setWantsToHostAutolayoutEngine:YES];
        CHECK([child _vibrantBlendingStyleForSubtree] == 4 && [parent _vibrantBlendingStyleForSubtree] == 0);
        CHECK([child _userInterfaceLayoutDirectionPropagatesToDescendants] && [child _wantsToHostAutolayoutEngine]);
        [child set_focusGroupIdentifier:9]; [child set_focusGroupPriority:2];
        CHECK([child _focusGroupIdentifier] == 9 && [child _focusGroupPriority] == 2);
        CHECK([child _wantsConstraintBasedLayout] == [NSView requiresConstraintBasedLayout]);
        NSView *other = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        [parent _primitiveSetNextKeyView:other];
        CHECK([parent nextKeyView] == other);
        [child _recursiveSetDefaultKeyViewLoop];   // no window: nothing to recompute
        Offsets o = [child _baselineOffsetsAtSize:NSMakeSize(10, 10)];
        CHECK(o.first == child.firstBaselineOffsetFromTop && o.last == child.lastBaselineOffsetFromBottom);
        NSSize fit = [child fittingSize], both = [child _layoutSizeThatFits:NSMakeSize(30, 40) fixedAxes:3];
        CHECK(both.width == 30 && both.height == 40);
        NSSize horizontal = [child _layoutSizeThatFits:NSMakeSize(30, 40) fixedAxes:1], none = [child _layoutSizeThatFits:NSMakeSize(30, 40) fixedAxes:0];
        CHECK(horizontal.width == 30 && horizontal.height == fit.height && none.width == fit.width && none.height == fit.height);
        NSSize artwork = NSMakeSize(1, 1); NSEdgeInsets i1 = {1, 1, 1, 1};
        CHECK([child _getIntrinsicArtworkSize:&artwork alignmentRectInsets:&i1 idealContentInsets:NULL maxContentInsets:NULL]);
        CHECK(artwork.width == 0 && artwork.height == 0 && i1.top == 0 && i1.left == 0);
    }
    if (failures == 0) printf("PASS: NSView private SwiftUI state\n");
    return failures ? 1 : 0;
}
