#import <AppKit/NSScrollView.h>
#import <Foundation/NSObject.h>

typedef NS_ENUM(NSInteger, NSTextFinderAction) {
    NSTextFinderActionShowFindInterface = 1,
    NSTextFinderActionNextMatch = 2,
    NSTextFinderActionPreviousMatch = 3,
    NSTextFinderActionReplaceAll = 4,
    NSTextFinderActionReplace = 5,
    NSTextFinderActionReplaceAndFind = 6,
    NSTextFinderActionSetSearchString = 7,
    NSTextFinderActionReplaceAllInSelection = 8,
    NSTextFinderActionSelectAll = 9,
    NSTextFinderActionSelectAllInSelection = 10,
    NSTextFinderActionHideFindInterface = 11,
    NSTextFinderActionShowReplaceInterface = 12,
    NSTextFinderActionHideReplaceInterface = 13,
};

typedef NS_ENUM(NSInteger, NSScrollViewFindBarPosition) {
    NSScrollViewFindBarPositionAboveHorizontalRuler = 0,
    NSScrollViewFindBarPositionAboveContent = 1,
    NSScrollViewFindBarPositionBelowContent = 2,
};

@protocol NSTextFinderBarContainer <NSObject>

@property(retain) NSView *findBarView;
@property(getter=isFindBarVisible) BOOL findBarVisible;
- (void)findBarViewDidChangeHeight;

@optional
- (NSView *)contentView;

@end

@protocol NSTextFinderClient <NSObject>

@end

// The client and the find bar container are not retained, so they must outlive the finder.
@interface NSTextFinder : NSObject {
    id<NSTextFinderClient> _client;
    id<NSTextFinderBarContainer> _findBarContainer;
    BOOL _incrementalSearchingEnabled;
    BOOL _incrementalSearchingShouldDimContentView;
    BOOL _findIndicatorNeedsUpdate;
}

@property(assign) id<NSTextFinderClient> client;
@property(assign) id<NSTextFinderBarContainer> findBarContainer;
@property(getter=isIncrementalSearchingEnabled) BOOL incrementalSearchingEnabled;
@property BOOL incrementalSearchingShouldDimContentView;
@property BOOL findIndicatorNeedsUpdate;
@property(readonly, copy) NSArray *incrementalMatchRanges;

- (BOOL)validateAction:(NSTextFinderAction)op;
- (void)performAction:(NSTextFinderAction)op;
- (void)cancelFindIndicator;
- (void)noteClientStringWillChange;
+ (void)drawIncrementalMatchHighlightInRect:(NSRect)rect;

@end

@interface NSScrollView (NSTextFinderBarContainer) <NSTextFinderBarContainer>

@property NSScrollViewFindBarPosition findBarPosition;

@end
