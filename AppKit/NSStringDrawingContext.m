#import <AppKit/NSStringDrawing.h>

// Properties as upstream darling-cocotron declares them in a class extension (AppKit/NSStringDrawing.m): the line limit
// and the wrapping of truncating modes that drawing reads, and what it reports back. This base's drawing does not read
// or set them yet; they only keep what the caller stored (found missing when an application launched under Darling
// sent the setters).
@interface NSStringDrawingContext ()
@property NSInteger maximumNumberOfLines;
@property BOOL wrapsForTruncationMode;
@property NSInteger numberOfLineFragments;
@property BOOL hasTruncatedRanges;
@end

@implementation NSStringDrawingContext

@synthesize maximumNumberOfLines = _maximumNumberOfLines;
@synthesize wrapsForTruncationMode = _wrapsForTruncationMode;
@synthesize numberOfLineFragments = _numberOfLineFragments;
@synthesize hasTruncatedRanges = _hasTruncatedRanges;

@synthesize minimumScaleFactor = _minimumScaleFactor;
@synthesize minimumTrackingAdjustment = _minimumTrackingAdjustment;
@synthesize actualScaleFactor = _actualScaleFactor;
@synthesize actualTrackingAdjustment = _actualTrackingAdjustment;
@synthesize totalBounds = _totalBounds;

// Initial values: no minimum scale factor and no minimum tracking adjustment (both 0, no limit), an actual
// scale factor of 1.0 (the "no scaling" value of a scale factor, documented), and no tracking adjustment
// and empty total bounds until something is drawn. GUESS: the documentation states no initial values for
// the zero fields.
- (instancetype) init {
    if ((self = [super init]) != nil) {
        _actualScaleFactor = 1.0;
    }
    return self;
}

- (void) _setTotalBounds: (NSRect) bounds {
    _totalBounds = bounds;
}

@end
