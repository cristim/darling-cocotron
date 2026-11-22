#import <AppKit/NSTextFinder.h>

@implementation NSTextFinder {
    id<NSTextFinderClient> _client;
    id<NSTextFinderBarContainer> _findBarContainer;
    BOOL _incrementalSearchingEnabled;
    BOOL _incrementalSearchingShouldDimContentView;
    BOOL _findIndicatorNeedsUpdate;
}

- (id<NSTextFinderClient>) client {
    return _client;
}

- (void) setClient: (id<NSTextFinderClient>) client {
    _client = client;
}

- (id<NSTextFinderBarContainer>) findBarContainer {
    return _findBarContainer;
}

- (void) setFindBarContainer: (id<NSTextFinderBarContainer>) container {
    _findBarContainer = container;
}

- (BOOL) isIncrementalSearchingEnabled {
    return _incrementalSearchingEnabled;
}

- (void) setIncrementalSearchingEnabled: (BOOL) flag {
    _incrementalSearchingEnabled = flag;
}

- (BOOL) incrementalSearchingShouldDimContentView {
    return _incrementalSearchingShouldDimContentView;
}

- (void) setIncrementalSearchingShouldDimContentView: (BOOL) flag {
    _incrementalSearchingShouldDimContentView = flag;
}

- (BOOL) findIndicatorNeedsUpdate {
    return _findIndicatorNeedsUpdate;
}

- (void) setFindIndicatorNeedsUpdate: (BOOL) flag {
    _findIndicatorNeedsUpdate = flag;
}

- (NSArray *) incrementalMatchRanges {
    return [NSArray array];
}

- (BOOL) validateAction: (NSTextFinderAction) op {
    return NO;
}

- (void) performAction: (NSTextFinderAction) op {
}

- (void) cancelFindIndicator {
}

- (void) noteClientStringWillChange {
}

+ (void) drawIncrementalMatchHighlightInRect: (NSRect) rect {
}

@end
