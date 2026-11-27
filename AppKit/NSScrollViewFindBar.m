#import <AppKit/NSScrollView.h>
#import <AppKit/NSTextFinder.h>
#import <AppKit/NSRulerView.h>
#import <Foundation/NSValue.h>
#import <objc/runtime.h>

static char findBarViewKey, findBarVisibleKey, findBarPositionKey;

@interface NSScrollView (NSScrollViewFindBarPrivate)
- (NSRect) insetBounds;
@end

@implementation NSScrollView (NSTextFinderBarContainer)

- (NSView *) findBarView {
    return objc_getAssociatedObject(self, &findBarViewKey);
}

- (void) setFindBarView: (NSView *) view {
    NSView *oldView = objc_getAssociatedObject(self, &findBarViewKey);
    if (oldView == view)
        return;
    [oldView removeFromSuperview];
    objc_setAssociatedObject(self, &findBarViewKey, view, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (view != nil && [self isFindBarVisible])
        [self addSubview: view];
    [self tile];
}

- (BOOL) isFindBarVisible {
    return [objc_getAssociatedObject(self, &findBarVisibleKey) boolValue];
}

- (void) setFindBarVisible: (BOOL) flag {
    // Observers are notified by the setter itself (KVO overrides it), so there is no willChange/didChange here.
    BOOL wasVisible = [self isFindBarVisible];
    objc_setAssociatedObject(self, &findBarVisibleKey, [NSNumber numberWithBool: flag], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (wasVisible == flag)
        return;
    NSView *view = [self findBarView];
    if (view != nil) {
        if (flag)
            [self addSubview: view];
        else
            [view removeFromSuperview];
    }
    [self tile];
}

- (NSScrollViewFindBarPosition) findBarPosition {
    return [objc_getAssociatedObject(self, &findBarPositionKey) integerValue];
}

- (void) setFindBarPosition: (NSScrollViewFindBarPosition) position {
    if ([self findBarPosition] == position)
        return;
    objc_setAssociatedObject(self, &findBarPositionKey, [NSNumber numberWithInteger: position], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self tile];
}

- (void) findBarViewDidChangeHeight {
    if ([self isFindBarVisible])
        [self tile];
}

- (NSRect) _findBarFrame {
    NSView *view = [self findBarView];
    if (![self isFindBarVisible] || view == nil)
        return NSZeroRect;
    NSRect bounds = [self insetBounds];
    CGFloat barHeight = [view frame].size.height;
    if (barHeight <= 0.0)
        return NSMakeRect(bounds.origin.x, bounds.origin.y, bounds.size.width, 0.0);

    NSScrollViewFindBarPosition pos = [self findBarPosition];
    NSRect result = bounds;
    CGFloat available = MAX(0.0, bounds.size.height);
    if (pos == NSScrollViewFindBarPositionAboveContent &&
        [self rulersVisible] && [self hasHorizontalRuler]) {
        CGFloat rulerH = [[self horizontalRulerView] requiredThickness];
        result.origin.y += rulerH;
        available = MAX(0.0, available - rulerH);
    }
    if (barHeight > available)
        barHeight = available;
    result.size.height = barHeight;
    if (pos == NSScrollViewFindBarPositionBelowContent)
        result.origin.y = NSMaxY(bounds) - barHeight;
    return result;
}

@end
