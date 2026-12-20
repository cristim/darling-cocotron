#import <AppKit/NSTextFinder.h>
#import <Foundation/NSValue.h>
#import <objc/runtime.h>

static char findBarViewKey, findBarVisibleKey, findBarPositionKey;

@implementation NSScrollView (NSTextFinderBarContainer)

- (NSView *) findBarView {
    return objc_getAssociatedObject(self, &findBarViewKey);
}

- (void) setFindBarView: (NSView *) view {
    objc_setAssociatedObject(self, &findBarViewKey, view, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (BOOL) isFindBarVisible {
    return [objc_getAssociatedObject(self, &findBarVisibleKey) boolValue];
}

- (void) setFindBarVisible: (BOOL) flag {
    // Observers are notified by the setter itself (KVO overrides it), so there is no willChange/didChange here.
    objc_setAssociatedObject(self, &findBarVisibleKey, [NSNumber numberWithBool: flag], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSScrollViewFindBarPosition) findBarPosition {
    return [objc_getAssociatedObject(self, &findBarPositionKey) integerValue];
}

- (void) setFindBarPosition: (NSScrollViewFindBarPosition) position {
    objc_setAssociatedObject(self, &findBarPositionKey, [NSNumber numberWithInteger: position], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void) findBarViewDidChangeHeight {
}

@end
