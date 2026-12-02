/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <objc/runtime.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSClipView.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSCursor.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSRulerView.h>
#import <AppKit/NSScrollView.h>
#import <AppKit/NSScroller.h>
#import <AppKit/NSTableCornerView.h>
#import <AppKit/NSTextFinder.h>
#import <AppKit/NSWindow.h>

@interface NSScrollView (NSTextFinderBarContainerInternal)
- (NSRect) _findBarFrame;
@end
#import <Foundation/NSKeyedArchiver.h>

NSString *const NSScrollViewDidEndLiveScrollNotification =
        @"NSScrollViewDidEndLiveScrollNotification";
NSString *const NSScrollViewWillStartLiveScrollNotification =
        @"NSScrollViewWillStartLiveScrollNotification";
NSString *const NSScrollViewDidLiveScrollNotification =
        @"NSScrollViewDidLiveScrollNotification";
NSString *const NSScrollViewWillStartLiveMagnifyNotification =
        @"NSScrollViewWillStartLiveMagnifyNotification";
NSString *const NSScrollViewDidEndLiveMagnifyNotification =
        @"NSScrollViewDidEndLiveMagnifyNotification";

NSString *const NSPreferredScrollerStyleDidChangeNotification =
        @"NSPreferredScrollerStyleDidChangeNotification";

@class NSScrollViewMotion;
@interface NSScrollView (NSScrollViewMotionInternal)
- (void) _motionTick: (NSScrollViewMotion *) motion;
@end

static const char scrollMotionKey;

// The constants of smooth scrolling can be changed with environment variables, so that they can be tuned by hand: a touchpad point of
// movement scrolls GAIN points, more the faster the fingers move (ACCEL), a wheel step scrolls WHEEL_GAIN times what it did, more
// for steps that follow each other (WHEEL_ACCEL), a wheel step eases with WHEEL_TAU_MS and a flick coasts with MOMENTUM_TAU_MS.
static double scrollTune(const char *name, double fallback) {
    const char *value = getenv(name);
    return value != NULL ? atof(value) : fallback;
}

// The state of the smooth scrolling of one scroll view: the exact origin it is at (the clip view snaps to device pixels, so the origin is
// kept here), where a wheel animates to, the speed a touchpad flick coasts at, and the timer that moves it.
@interface NSScrollViewMotion : NSObject {
@public
    NSScrollView *scrollView; // not retained: the scroll view stops and releases this in -dealloc
    NSTimer *timer;
    NSTimeInterval lastTick;
    NSPoint position;
    NSPoint target;
    NSPoint velocity; // points per second
    NSTimeInterval lastPreciseTime;
    NSTimeInterval lastWheelTime;
    int wheelStreak;
    int mode;         // 0 still, 1 a wheel step animating to target, 2 coasting after a touchpad flick
    NSTimeInterval sampleTime[8];
    NSPoint sampleDelta[8];
    int sampleCount;
}
- (void) stop;
@end

@implementation NSScrollViewMotion
- (void) stop {
    [timer invalidate];
    timer = nil;
    mode = 0;
    velocity = NSZeroPoint;
}
- (void) dealloc {
    [self stop];
    [super dealloc];
}
- (void) tick: (NSTimer *) aTimer {
    [scrollView _motionTick: self];
}
@end

@implementation NSScrollView

@synthesize horizontalScrollElasticity = _horizontalScrollElasticity;
@synthesize verticalScrollElasticity = _verticalScrollElasticity;

static Class _rulerViewClass = nil;

+ (void) initialize {
    if (self == [NSScrollView class]) {
        _rulerViewClass = [NSRulerView class];
    }
}

+ (NSSize) frameSizeForContentSize: (NSSize) contentSize
             hasHorizontalScroller: (BOOL) hasHorizontalScroller
               hasVerticalScroller: (BOOL) hasVerticalScroller
                        borderType: (NSBorderType) borderType
{

    if (hasHorizontalScroller)
        contentSize.height += [NSScroller scrollerWidth];
    if (hasVerticalScroller)
        contentSize.width += [NSScroller scrollerWidth];

    switch (borderType) {
    case NSNoBorder:
        break;

    case NSLineBorder:
        contentSize.height += 1;
        contentSize.width += 1;
        break;

    case NSBezelBorder:
        contentSize.height += 2;
        contentSize.width += 2;
        break;

    case NSGrooveBorder:
        contentSize.height += 2;
        contentSize.width += 2;
        break;
    }

    return contentSize;
}

+ (NSSize) frameSizeForContentSize: (NSSize) cSize
           horizontalScrollerClass: (Class) horizontalScrollerClass
             verticalScrollerClass: (Class) verticalScrollerClass
                        borderType: (NSBorderType) type
                       controlSize: (NSControlSize) controlSize
                     scrollerStyle: (NSScrollerStyle) scrollerStyle
{
    // Only legacy scrollers take up space; the control size isn't used.
    BOOL legacy = scrollerStyle == NSScrollerStyleLegacy;
    return [self frameSizeForContentSize: cSize
                   hasHorizontalScroller: legacy && horizontalScrollerClass != Nil
                     hasVerticalScroller: legacy && verticalScrollerClass != Nil
                              borderType: type];
}

+ (NSSize) contentSizeForFrameSize: (NSSize) frameSize
             hasHorizontalScroller: (BOOL) hasHorizontalScroller
               hasVerticalScroller: (BOOL) hasVerticalScroller
                        borderType: (NSBorderType) borderType
{

    if (hasHorizontalScroller)
        frameSize.height -= [NSScroller scrollerWidth];
    if (hasVerticalScroller)
        frameSize.width -= [NSScroller scrollerWidth];

    switch (borderType) {
    case NSNoBorder:
        break;

    case NSLineBorder:
        frameSize.height -= 1;
        frameSize.width -= 1;
        break;

    case NSBezelBorder:
        frameSize.height -= 2;
        frameSize.width -= 2;
        break;

    case NSGrooveBorder:
        frameSize.height -= 2;
        frameSize.width -= 2;
        break;
    }

    return frameSize;
}

+ (NSSize) contentSizeForFrameSize: (NSSize) fSize
           horizontalScrollerClass: (Class) horizontalScrollerClass
             verticalScrollerClass: (Class) verticalScrollerClass
                        borderType: (NSBorderType) type
                       controlSize: (NSControlSize) controlSize
                     scrollerStyle: (NSScrollerStyle) scrollerStyle
{
    BOOL legacy = scrollerStyle == NSScrollerStyleLegacy;
    return [self contentSizeForFrameSize: fSize
                   hasHorizontalScroller: legacy && horizontalScrollerClass != Nil
                     hasVerticalScroller: legacy && verticalScrollerClass != Nil
                              borderType: type];
}

+ (void) setRulerViewClass: (Class) class {
    _rulerViewClass = class;
}

+ (Class) rulerViewClass {
    return _rulerViewClass;
}

- (void) encodeWithCoder: (NSCoder *) coder {
    NSUnimplementedMethod();
}

- initWithCoder: (NSCoder *) coder {
    [super initWithCoder: coder];

    if ([coder allowsKeyedCoding]) {
        NSKeyedUnarchiver *keyed = (NSKeyedUnarchiver *) coder;
        unsigned flags = [keyed decodeIntForKey: @"NSsFlags"];

        _hasVerticalScroller = (flags & 0x10) ? YES : NO;
        _hasHorizontalScroller = (flags & 0x20) ? YES : NO;
        _autohidesScrollers = (flags & 0x200) ? YES : NO;
        _borderType = flags & 0x03;
        _clipView = [[keyed decodeObjectForKey: @"NSContentView"] retain];
        _verticalScroller = [[keyed decodeObjectForKey: @"NSVScroller"] retain];
        _horizontalScroller =
                [[keyed decodeObjectForKey: @"NSHScroller"] retain];
        [_verticalScroller setTarget: self];
        [_verticalScroller setAction: @selector(_verticalScroll:)];
        [_horizontalScroller setTarget: self];
        [_horizontalScroller setAction: @selector(_horizontalScroll:)];
        _headerClipView =
                [[keyed decodeObjectForKey: @"NSHeaderClipView"] retain];
        _cornerView = [[keyed decodeObjectForKey: @"NSCornerView"] retain];
        _backgroundColor = [[NSColor controlBackgroundColor] copy];

        BOOL copyOnScroll = (flags & 0x80) ? YES : NO;
        if (copyOnScroll) {
            _drawsBackground = YES;
            [_clipView setDrawsBackground: YES];
            [_clipView setCopiesOnScroll: YES];
        } else {
            _drawsBackground = [_clipView drawsBackground];
        }

        _verticalLineScroll = 10.0; // the default value in IB is 10
        _verticalPageScroll = 10.0;
        _horizontalLineScroll = 10.0;
        _verticalLineScroll = 10.0;
        id scrollAmts = [keyed decodeObjectForKey: @"NSScrollAmts"];
        if ([scrollAmts isKindOfClass: [NSData class]] &&
            [scrollAmts length] == 4 * sizeof(NSSwappedFloat)) {
            NSSwappedFloat *amts = (NSSwappedFloat *) [scrollAmts bytes];
            _horizontalPageScroll = NSSwapBigFloatToHost(amts[0]);
            _verticalPageScroll = NSSwapBigFloatToHost(amts[1]);
            _horizontalLineScroll = NSSwapBigFloatToHost(amts[2]);
            _verticalLineScroll = NSSwapBigFloatToHost(amts[3]);
        }
    } else {
        // GUESS (rung 6): macOS NeXT-derived NSScrollView unkeyed typedstream encoding format (version >= 20)
        NSInteger version = [coder versionForClassName: @"NSScrollView"];
        if (version >= 20) {
            id objs[5];
            for (int i = 0; i < 5; i++) {
                objs[i] = [coder decodeObject];
            }
            float hLine = 10, hPage = 10, vLine = 10, vPage = 10;
            int flags = 0;
            @try {
                [coder decodeValuesOfObjCTypes: "ffffi", &hLine, &hPage, &vLine, &vPage, &flags];
            } @catch (id ex) {
                // Ignore decoding mismatch
            }
            for (int i = 0; i < 5; i++) {
                if ([objs[i] isKindOfClass: [NSClipView class]]) {
                    if (_clipView == nil) {
                        _clipView = [objs[i] retain];
                    } else if (_headerClipView == nil) {
                        _headerClipView = [objs[i] retain];
                    }
                } else if ([objs[i] isKindOfClass: [NSScroller class]]) {
                    NSScroller *scroller = objs[i];
                    BOOL isHorizontal = ![scroller isVertical];
                    if (_verticalScroller != nil && !isHorizontal) {
                        isHorizontal = YES;
                    } else if (_horizontalScroller != nil && isHorizontal) {
                        isHorizontal = NO;
                    }
                    if (isHorizontal) {
                        _horizontalScroller = [scroller retain];
                        [_horizontalScroller setTarget: self];
                        [_horizontalScroller setAction: @selector(_horizontalScroll:)];
                        _hasHorizontalScroller = YES;
                    } else {
                        _verticalScroller = [scroller retain];
                        [_verticalScroller setTarget: self];
                        [_verticalScroller setAction: @selector(_verticalScroll:)];
                        _hasVerticalScroller = YES;
                    }
                } else if ([objs[i] isKindOfClass: [NSTableCornerView class]]) {
                    _cornerView = [objs[i] retain];
                }
                if ([objs[i] isKindOfClass: [NSView class]] && [objs[i] superview] == nil) {
                    [self addSubview: objs[i]];
                }
            }
            _horizontalLineScroll = hLine;
            _horizontalPageScroll = hPage;
            _verticalLineScroll = vLine;
            _verticalPageScroll = vPage;
            _borderType = (flags >> 26) & 0x03;
        } else {
            _clipView = [[coder decodeObject] retain];
            [coder decodeValueOfObjCType: @encode(NSInteger) at: &_borderType];
            BOOL scrollsDynamically = NO, rulersVisible = NO;
            [coder decodeValueOfObjCType: @encode(BOOL) at: &scrollsDynamically];
            [coder decodeValueOfObjCType: @encode(BOOL) at: &rulersVisible];
            float hLine = 10, hPage = 10, vLine = 10, vPage = 10;
            [coder decodeValueOfObjCType: @encode(float) at: &hLine];
            [coder decodeValueOfObjCType: @encode(float) at: &hPage];
            [coder decodeValueOfObjCType: @encode(float) at: &vLine];
            [coder decodeValueOfObjCType: @encode(float) at: &vPage];
            _horizontalLineScroll = hLine;
            _horizontalPageScroll = hPage;
            _verticalLineScroll = vLine;
            _verticalPageScroll = vPage;

            [coder decodeValueOfObjCType: @encode(BOOL) at: &_hasHorizontalScroller];
            if (_hasHorizontalScroller) {
                [coder decodeValueOfObjCType: @encode(id) at: &_horizontalScroller];
                [_horizontalScroller retain];
                [_horizontalScroller setTarget: self];
                [_horizontalScroller setAction: @selector(_horizontalScroll:)];
            }

            [coder decodeValueOfObjCType: @encode(BOOL) at: &_hasVerticalScroller];
            if (_hasVerticalScroller) {
                [coder decodeValueOfObjCType: @encode(id) at: &_verticalScroller];
                [_verticalScroller retain];
                [_verticalScroller setTarget: self];
                [_verticalScroller setAction: @selector(_verticalScroll:)];
            }

            BOOL hasHorizRuler = NO, hasVertRuler = NO;
            id horizRuler = nil, vertRuler = nil;
            [coder decodeValueOfObjCType: @encode(BOOL) at: &hasHorizRuler];
            if (hasHorizRuler) {
                [coder decodeValueOfObjCType: @encode(id) at: &horizRuler];
            }

            [coder decodeValueOfObjCType: @encode(BOOL) at: &hasVertRuler];
            if (hasVertRuler) {
                [coder decodeValueOfObjCType: @encode(id) at: &vertRuler];
            }

            if (version >= 2) {
                BOOL hasHeaderView = NO, hasCornerView = NO;
                [coder decodeValueOfObjCType: @encode(BOOL) at: &hasHeaderView];
                if (hasHeaderView) {
                    _headerClipView = [[coder decodeObject] retain];
                }
                [coder decodeValueOfObjCType: @encode(BOOL) at: &hasCornerView];
                if (hasCornerView) {
                    _cornerView = [[coder decodeObject] retain];
                }
            }
        }
        _backgroundColor = [[NSColor controlBackgroundColor] copy];
        _drawsBackground = [_clipView drawsBackground];
        [self tile];
    }

    return self;
}

- (void) postAwakeFromNib {
    if (!_hasVerticalScroller)
        [_verticalScroller removeFromSuperview];
    if (!_hasHorizontalScroller)
        [_horizontalScroller removeFromSuperview];
}

- (NSRect) insetBounds {
    NSRect bounds = [self bounds];

    switch (_borderType) {
    case NSNoBorder:
        break;

    case NSLineBorder:
        bounds = NSInsetRect(bounds, 1, 1);
        break;

    case NSBezelBorder:
        bounds = NSInsetRect(bounds, 1, 1);
        break;

    case NSGrooveBorder:
        bounds = NSInsetRect(bounds, 2, 2);
        break;
    }

    return bounds;
}

// Private AppKit: how far the border insets the content on each side.
- (NSEdgeInsets) _boundsInsetForBorder {
    NSRect bounds = [self bounds];
    NSRect inset = [self insetBounds];
    return NSEdgeInsetsMake(NSMinY(inset) - NSMinY(bounds),
                            NSMinX(inset) - NSMinX(bounds),
                            NSMaxY(bounds) - NSMaxY(inset),
                            NSMaxX(bounds) - NSMaxX(inset));
}

- (NSView *) _headerView {
    NSView *document = [self documentView];

    if ([document respondsToSelector: @selector(headerView)])
        return [document performSelector: @selector(headerView)];

    return nil;
}

- (NSView *) _cornerView {
    id document = [self documentView];

    if ([document respondsToSelector: @selector(cornerView)])
        return [document performSelector: @selector(cornerView)];

    return nil;
}

- (CGFloat) _topFindBarHeight {
    CGFloat barHeight = [self _findBarFrame].size.height;
    if (barHeight <= 0.0)
        return 0.0;
    return [self findBarPosition] == NSScrollViewFindBarPositionBelowContent ? 0.0 : barHeight;
}

- (CGFloat) _bottomFindBarHeight {
    CGFloat barHeight = [self _findBarFrame].size.height;
    if (barHeight <= 0.0)
        return 0.0;
    return [self findBarPosition] == NSScrollViewFindBarPositionBelowContent ? barHeight : 0.0;
}

- (NSRect) headerClipViewFrame {
    NSView *headerView = [self _headerView];

    if (headerView == nil)
        return NSZeroRect;

    NSRect result = [self insetBounds];
    result.origin.y += [self _topFindBarHeight];
    result.size.height = [headerView bounds].size.height;
    result.size.width -= [NSScroller scrollerWidth];

    return result;
}

- (NSRect) cornerViewFrame {
    NSView *headerView = [self _headerView];

    if (headerView == nil)
        return NSZeroRect;

    NSRect bounds = [self insetBounds];
    NSRect frame;
    frame.origin.x =
            bounds.origin.x + bounds.size.width - [NSScroller scrollerWidth];
    frame.origin.y = bounds.origin.y + [self _topFindBarHeight];
    frame.size.width = [NSScroller scrollerWidth];
    frame.size.height = [headerView bounds].size.height;

    return frame;
}

- (NSRect) horizontalRulerFrame {
    NSRect result = [self insetBounds];

    if ([self findBarPosition] == NSScrollViewFindBarPositionAboveHorizontalRuler)
        result.origin.y += [self _topFindBarHeight];
    result.size.height = [_horizontalRuler requiredThickness];

    // The horizontal ruler spans the entire width of the scrollview

    return result;
}

- (NSRect) verticalRulerFrame {
    NSRect result = [self insetBounds];
    CGFloat topBar = [self _topFindBarHeight];
    CGFloat bottomBar = [self _bottomFindBarHeight];

    result.origin.y += topBar;
    result.size.height = MAX(0.0, result.size.height - topBar - bottomBar);
    result.size.width = [_verticalRuler requiredThickness];
    if ([self rulersVisible] && [self hasHorizontalRuler]) {
        // The vertical ruler is positioned below the horizontal ruler
        result.origin.y += [_horizontalRuler requiredThickness];
        result.size.height = MAX(0.0, result.size.height - [_horizontalRuler requiredThickness]);
    }

    return result;
}

- (NSRect) clipViewFrame {
    NSRect bounds = [self insetBounds];
    NSRect result;
    CGFloat topBar = [self _topFindBarHeight];
    CGFloat bottomBar = [self _bottomFindBarHeight];

    result.origin.x = bounds.origin.x;
    result.origin.y = bounds.origin.y + topBar;

    result.size.width = bounds.size.width;
    if ([self hasVerticalScroller] && ![_verticalScroller isHidden])
        result.size.width -= [NSScroller scrollerWidth];
    if ([self rulersVisible] && [self hasVerticalRuler]) {
        result.origin.x += [self verticalRulerFrame].size.width;
        result.size.width -= [self verticalRulerFrame].size.width;
    }

    result.size.height = MAX(0.0, bounds.size.height - topBar - bottomBar);
    if ([self hasHorizontalScroller] && ![_horizontalScroller isHidden]) {
        result.size.height = MAX(0.0, result.size.height - [NSScroller scrollerWidth]);
    }
    if ([self rulersVisible] && [self hasHorizontalRuler]) {
        result.origin.y += [self horizontalRulerFrame].size.height;
        result.size.height = MAX(0.0, result.size.height - [self horizontalRulerFrame].size.height);
    }

    if ([self _headerView] != nil) {
        result.origin.y += [self headerClipViewFrame].size.height;
        result.size.height = MAX(0.0, result.size.height - [self headerClipViewFrame].size.height);
    }

    return result;
}

- (NSRect) verticalScrollerFrame {
    NSRect bounds = [self insetBounds];
    NSRect result;
    CGFloat topBar = [self _topFindBarHeight];
    CGFloat bottomBar = [self _bottomFindBarHeight];

    result.origin.x =
            bounds.origin.x + bounds.size.width - [NSScroller scrollerWidth];
    result.origin.y = bounds.origin.y + topBar;
    result.size.width = [NSScroller scrollerWidth];
    result.size.height = MAX(0.0, bounds.size.height - topBar - bottomBar);
    if ([self hasHorizontalScroller] && ![_horizontalScroller isHidden])
        result.size.height = MAX(0.0, result.size.height - [NSScroller scrollerWidth]);

    if ([self _headerView] != nil) {
        result.origin.y += [self headerClipViewFrame].size.height;
        result.size.height = MAX(0.0, result.size.height - [self headerClipViewFrame].size.height);
    }
    if ([self rulersVisible] && [self hasHorizontalRuler]) {
        result.origin.y += [_horizontalRuler requiredThickness];
        result.size.height = MAX(0.0, result.size.height - [_horizontalRuler requiredThickness]);
    }

    return result;
}

- (NSRect) horizontalScrollerFrame {
    NSRect bounds = [self insetBounds];
    NSRect result;

    result.origin.x = bounds.origin.x;
    result.origin.y =
            (bounds.origin.y + bounds.size.height) - [NSScroller scrollerWidth] - [self _bottomFindBarHeight];
    result.size.width = bounds.size.width;
    if ([self hasVerticalScroller] && ![_verticalScroller isHidden])
        result.size.width -= [NSScroller scrollerWidth];

    result.size.height = [NSScroller scrollerWidth];

    if ([self rulersVisible] && [self hasVerticalRuler]) {
        result.origin.x += [_verticalRuler requiredThickness];
        result.size.width -= [_verticalRuler requiredThickness];
    }

    return result;
}

- (void) createVerticalScrollerIfNeeded {
    if (_verticalScroller == nil) {
        _verticalScroller = [[NSScroller alloc]
                initWithFrame: [self verticalScrollerFrame]];
        [_verticalScroller
                setAutoresizingMask: NSViewMinXMargin | NSViewHeightSizable];
        [_verticalScroller setTarget: self];
        [_verticalScroller setAction: @selector(_verticalScroll:)];
    }
}

- (void) createHorizontalScrollerIfNeeded {
    if (_horizontalScroller == nil) {
        _horizontalScroller = [[NSScroller alloc]
                initWithFrame: [self horizontalScrollerFrame]];
        [_horizontalScroller
                setAutoresizingMask: NSViewMaxYMargin | NSViewWidthSizable];
        [_horizontalScroller setTarget: self];
        [_horizontalScroller setAction: @selector(_horizontalScroll:)];
    }
}

- initWithFrame: (NSRect) frame {
    [super initWithFrame: frame];

    _clipView = [[NSClipView alloc] initWithFrame: [self clipViewFrame]];
    [_clipView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    _hasVerticalScroller = NO;
    _hasHorizontalScroller = NO;
    _drawsBackground = YES;
    _borderType = NSNoBorder;
    _backgroundColor = [[NSColor controlBackgroundColor] copy];

    [self setLineScroll: 1.0];
    [self setPageScroll: 10.0]; // entirely arbitrary
    [self setAutoresizesSubviews: YES];

    [self addSubview: _clipView];

    return self;
}

- (void) setAllowedPocketEdges: (NSInteger) allowedPocketEdges {
    _allowedPocketEdges = allowedPocketEdges;
}

- (NSInteger) allowedPocketEdges {
    return _allowedPocketEdges;
}

- (void) setHasBottomShadow: (BOOL) flag {
    _hasBottomShadow = flag;
}

- (BOOL) hasBottomShadow {
    return _hasBottomShadow;
}

- (void) dealloc {
    NSScrollViewMotion *motion = objc_getAssociatedObject(self, &scrollMotionKey);
    [motion stop];
    if (motion != nil)
        motion->scrollView = nil;
    [_clipView release];
    [_verticalScroller release];
    [_horizontalScroller release];
    [_headerClipView release];
    [_cornerView release];
    [_horizontalRuler release];
    [_verticalRuler release];
    [_backgroundColor release];
    [super dealloc];
}

- (BOOL) isOpaque {
    return _drawsBackground;
}

- (BOOL) isFlipped {
    return YES;
}

- (NSSize) contentSize {
    return [_clipView frame].size;
}

- (void) createHeaderAndCornerViewsIfNeeded {

    if ([self _headerView] == nil) {
        [_headerClipView removeFromSuperview];
        [_headerClipView autorelease];
        _headerClipView = nil;
    } else if ([self _headerView] != nil && _headerClipView == nil) {
        _headerClipView =
                [[NSClipView alloc] initWithFrame: [self headerClipViewFrame]];
        [_headerClipView setDocumentView: [self _headerView]];

        [self addSubview: _headerClipView];
        [_headerClipView
                setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        [_headerClipView setAutoresizesSubviews: YES];
    }

    if ([self _cornerView] == nil) {
        [_cornerView removeFromSuperview];
        [_cornerView release];
        _cornerView = nil;
    } else if ([self _cornerView] != nil && _cornerView == nil) {
        // Use the document corner view - and it's a retained property
        _cornerView = [[self _cornerView] retain];
        [self addSubview: _cornerView];
    }
}

- (void) createRulerViewsIfNeeded {
    if (_rulersVisible) {
        if (_hasHorizontalRuler) {
            if (_horizontalRuler == nil)
                _horizontalRuler = [[[[self class] rulerViewClass] alloc]
                        initWithScrollView: self
                               orientation: NSHorizontalRuler];

            if ([_horizontalRuler superview] == nil)
                [self addSubview: _horizontalRuler];
        } else if ([_horizontalRuler superview] != nil) {
            [_horizontalRuler removeFromSuperview];
        }
        if (_hasVerticalRuler) {
            if (_verticalRuler == nil)
                _verticalRuler = [[[[self class] rulerViewClass] alloc]
                        initWithScrollView: self
                               orientation: NSVerticalRuler];

            if ([_verticalRuler superview] == nil)
                [self addSubview: _verticalRuler];
        } else if ([_verticalRuler superview] != nil) {
            [_verticalRuler removeFromSuperview];
        }
    } else {
        if ([_horizontalRuler superview] != nil)
            [_horizontalRuler removeFromSuperview];
        if ([_verticalRuler superview] != nil)
            [_verticalRuler removeFromSuperview];
    }
}

- documentView {
    return [_clipView documentView];
}

- (NSClipView *) contentView {
    return _clipView;
}

- (NSRect) documentVisibleRect {
    return [_clipView documentVisibleRect];
}

- (BOOL) drawsBackground {
    return [_clipView drawsBackground];
}

- (NSColor *) backgroundColor {
    return [_clipView backgroundColor];
}

- (NSBorderType) borderType {
    return _borderType;
}

- (NSScroller *) verticalScroller {
    return _verticalScroller;
}

- (NSScroller *) horizontalScroller {
    return _horizontalScroller;
}

- (NSRulerView *) verticalRulerView {
    return _verticalRuler;
}

- (void) setVerticalRulerView: (NSRulerView *) ruler {
    ruler = [ruler retain];
    if (_verticalRuler) {
        [_verticalRuler removeFromSuperview];
        [_verticalRuler release];
    }
    _verticalRuler = ruler;
    if (_verticalRuler) {
        [_verticalRuler setScrollView: self];
        [_verticalRuler setOrientation: NSVerticalRuler];
        [self addSubview: _verticalRuler];
    }
    _hasVerticalRuler = _verticalRuler != nil;
    [self tile];
}

- (void) setHorizontalRulerView: (NSRulerView *) ruler {
    ruler = [ruler retain];
    if (_horizontalRuler) {
        [_horizontalRuler removeFromSuperview];
        [_horizontalRuler release];
    }
    _horizontalRuler = ruler;
    if (_horizontalRuler) {
        [_horizontalRuler setScrollView: self];
        [_horizontalRuler setOrientation: NSHorizontalRuler];
        [self addSubview: _horizontalRuler];
    }
    _hasHorizontalRuler = _horizontalRuler != nil;
    [self tile];
}

- (NSRulerView *) horizontalRulerView {
    return _horizontalRuler;
}

- (BOOL) hasVerticalScroller {
    return _hasVerticalScroller;
}

- (BOOL) hasHorizontalScroller {
    return _hasHorizontalScroller;
}

- (BOOL) hasVerticalRuler {
    return _hasVerticalRuler;
}

- (BOOL) hasHorizontalRuler {
    return _hasHorizontalRuler;
}

- (BOOL) rulersVisible {
    return _rulersVisible;
}

- (CGFloat) verticalLineScroll {
    return _verticalLineScroll;
}

- (CGFloat) horizontalLineScroll {
    return _horizontalLineScroll;
}

- (CGFloat) verticalPageScroll {
    return _verticalPageScroll;
}

- (CGFloat) horizontalPageScroll {
    return _horizontalPageScroll;
}

- (CGFloat) lineScroll {
    return [self verticalLineScroll];
}

- (CGFloat) pageScroll {
    return [self verticalPageScroll];
}

- (BOOL) scrollsDynamically {
    return _scrollsDynamically;
}

- (BOOL) autohidesScrollers {
    return _autohidesScrollers;
}

- (NSCursor *) documentCursor {
    return _documentCursor;
}

- (CGFloat) magnification {
    return _magnification;
}

- (CGFloat) minMagnification {
    return _minMagnification;
}

- (CGFloat) maxMagnification {
    return _maxMagnification;
}

- (BOOL) allowsMagnification {
    return _allowsMagnification;
}

- (void) setDocumentView: (NSView *) view {
    [_clipView setDocumentView: view];
    [self reflectScrolledClipView: _clipView];
}

- (void) setContentView: (NSClipView *) clipView {
    [_clipView removeFromSuperview];
    [_clipView autorelease];

    _clipView = [clipView retain];
    [self addSubview: _clipView];
    [_clipView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    [_clipView setAutoresizesSubviews: YES];
    [_clipView setDrawsBackground: _drawsBackground];
    [self tile];
}

- (void) setDrawsBackground: (BOOL) value {
    _drawsBackground = value;
    [_clipView setDrawsBackground: value];
    if (!_drawsBackground)
        [_clipView setCopiesOnScroll: NO];
}

- (void) setBackgroundColor: (NSColor *) color {
    [_clipView setBackgroundColor: color];
}

- (void) setBorderType: (NSBorderType) borderType {
    if (_borderType != borderType) {
        _borderType = borderType;
        [self tile];
    }
}

- (void) setVerticalScroller: (NSScroller *) scroller {
    scroller = [scroller retain];
    [_verticalScroller removeFromSuperview];
    [_verticalScroller release];
    _verticalScroller = scroller;
    [_verticalScroller setTarget: self];
    [_verticalScroller setAction: @selector(_verticalScroll:)];

    if (_hasVerticalScroller)
        [self addSubview: _verticalScroller];

    [self tile];
}

- (NSScrollerStyle) scrollerStyle {
    return _scrollerStyle;
}

- (void) setScrollerStyle: (NSScrollerStyle) newScrollerStyle {
    _scrollerStyle = newScrollerStyle;
    [_verticalScroller setScrollerStyle: newScrollerStyle];
    [_horizontalScroller setScrollerStyle: newScrollerStyle];
    [self tile];
}

- (NSScrollerKnobStyle) scrollerKnobStyle {
    return _scrollerKnobStyle;
}

- (void) setScrollerKnobStyle: (NSScrollerKnobStyle) knobStyle {
    _scrollerKnobStyle = knobStyle;
    [_verticalScroller setKnobStyle: knobStyle];
    [_horizontalScroller setKnobStyle: knobStyle];
}

- (void) setHorizontalScroller: (NSScroller *) scroller {
    scroller = [scroller retain];
    [_horizontalScroller removeFromSuperview];
    [_horizontalScroller release];
    _horizontalScroller = scroller;
    [_horizontalScroller setTarget: self];
    [_horizontalScroller setAction: @selector(_horizontalScroll:)];

    if (_hasHorizontalScroller)
        [self addSubview: _horizontalScroller];

    [self tile];
}

- (void) setHasVerticalScroller: (BOOL) flag {
    if (flag) {
        if (!_hasVerticalScroller) {
            _hasVerticalScroller = flag;
            [self createVerticalScrollerIfNeeded];
            [self addSubview: _verticalScroller];
            [self tile];
        }
    } else {
        if (_hasVerticalScroller) {
            _hasVerticalScroller = flag;
            [_verticalScroller removeFromSuperview];
            [self tile];
        }
    }
}

- (void) setHasHorizontalScroller: (BOOL) flag {
    if (flag) {
        if (!_hasHorizontalScroller) {
            _hasHorizontalScroller = flag;
            [self createHorizontalScrollerIfNeeded];
            [self addSubview: _horizontalScroller];
            [self tile];
        }
    } else {
        if (_hasHorizontalScroller) {
            _hasHorizontalScroller = flag;
            [_horizontalScroller removeFromSuperview];
            [self tile];
        }
    }
}

- (void) setHasVerticalRuler: (BOOL) flag {
    if (_hasVerticalRuler != flag) {
        _hasVerticalRuler = flag;
        [self tile];
        [_verticalRuler setNeedsDisplay: flag];
    }
}

- (void) setHasHorizontalRuler: (BOOL) flag {
    if (_hasHorizontalRuler != flag) {
        _hasHorizontalRuler = flag;
        [self tile];
        [_horizontalRuler setNeedsDisplay: flag];
    }
}

- (void) setRulersVisible: (BOOL) flag {
    if (_rulersVisible != flag) {
        _rulersVisible = flag;
        [self tile];
    }
}

- (void) setVerticalLineScroll: (CGFloat) value {
    if (value > 0.0)
        _verticalLineScroll = value;
}

- (void) setHorizontalLineScroll: (CGFloat) value {
    if (value > 0.0)
        _horizontalLineScroll = value;
}

- (void) setVerticalPageScroll: (CGFloat) value {
    if (value > 0.0)
        _verticalPageScroll = value;
}

- (void) setHorizontalPageScroll: (CGFloat) value {
    if (value > 0.0)
        _horizontalPageScroll = value;
}

- (void) setLineScroll: (CGFloat) value {
    [self setHorizontalLineScroll: value];
    [self setVerticalLineScroll: value];
}

- (void) setPageScroll: (CGFloat) value {
    [self setHorizontalPageScroll: value];
    [self setVerticalPageScroll: value];
}

- (void) setScrollsDynamically: (BOOL) flag {
    _scrollsDynamically = flag;
}

- (void) setDocumentCursor: (NSCursor *) cursor {
    [_clipView discardCursorRects];
    [_documentCursor release];
    _documentCursor = [cursor retain];
    if (_documentCursor != nil)
        [_clipView addCursorRect: [_clipView bounds] cursor: _documentCursor];
}

- (void) setAutohidesScrollers: (BOOL) value {
    if (_autohidesScrollers != value) {
        _autohidesScrollers = value;
        [self tile];
    }
}

- (void) setMagnification: (CGFloat) value {
    if (value == _magnification)
        return;

    _magnification = value;

    if (_magnification < _minMagnification)
        _magnification = _minMagnification;
    if (_magnification < _maxMagnification)
        _magnification = _maxMagnification;

    // TODO: calculate new bounds and call setBounds
}

- (void) setMinMagnification: (CGFloat) value {
    _minMagnification = value;

    if (_minMagnification > _magnification)
        [self setMagnification: value];
}

- (void) setMaxMagnification: (CGFloat) value {
    _maxMagnification = value;

    if (_maxMagnification < _magnification)
        [self setMagnification: value];
}

// The content insets live on the clip view, where nibs archive them.
- (BOOL) automaticallyAdjustsContentInsets {
    return [_clipView automaticallyAdjustsContentInsets];
}

- (void) setAutomaticallyAdjustsContentInsets: (BOOL) value {
    [_clipView setAutomaticallyAdjustsContentInsets: value];
}

- (NSEdgeInsets) contentInsets {
    return [_clipView contentInsets];
}

- (void) setContentInsets: (NSEdgeInsets) insets {
    [_clipView setContentInsets: insets];
}

- (void) setAllowsMagnification: (BOOL) value {
    _allowsMagnification = value;
}

- (void) tile {
    NSRect frame;

    [self createHeaderAndCornerViewsIfNeeded];
    [self createRulerViewsIfNeeded];

    frame = [self headerClipViewFrame];
    [_headerClipView setFrame: frame];

    frame = [self cornerViewFrame];
    [_cornerView setFrame: frame];

    frame = [self verticalScrollerFrame];
    [_verticalScroller setFrame: frame];

    frame = [self horizontalScrollerFrame];
    [_horizontalScroller setFrame: frame];

    frame = [self clipViewFrame];
    [_clipView setFrame: frame];

    frame = [self horizontalRulerFrame];
    [_horizontalRuler setFrame: frame];

    frame = [self verticalRulerFrame];
    [_verticalRuler setFrame: frame];

    if ([self isFindBarVisible]) {
        NSView *findBar = [self findBarView];
        if (findBar != nil) {
            if ([findBar superview] != self)
                [self addSubview: findBar];
            [findBar setFrame: [self _findBarFrame]];
        }
    }

    frame = [_clipView bounds];
    if (![self hasVerticalScroller])
        frame.origin.y = 0;
    if (![self hasHorizontalScroller])
        frame.origin.x = 0;
    [_clipView setBoundsOrigin: frame.origin];

    BOOL vHiddenBefore = [_verticalScroller isHidden];
    BOOL hHiddenBefore = [_horizontalScroller isHidden];
    [self reflectScrolledClipView: _clipView];
    if (vHiddenBefore != [_verticalScroller isHidden] ||
        hHiddenBefore != [_horizontalScroller isHidden]) {
        [_verticalScroller setFrame: [self verticalScrollerFrame]];
        [_horizontalScroller setFrame: [self horizontalScrollerFrame]];
        [_clipView setFrame: [self clipViewFrame]];
        [self reflectScrolledClipView: _clipView];
    }
    [_clipView discardCursorRects];
    if (_documentCursor != nil)
        [_clipView addCursorRect: [_clipView bounds] cursor: _documentCursor];
}

- (void) reflectScrolledClipView: (NSClipView *) clipView {

    if (_clipView == clipView) {
        NSView *docView = [self documentView];
        NSRect headerClipRect = [_headerClipView frame];

        if (docView == nil) {
            [_verticalScroller setEnabled: NO];
            [_verticalScroller setHidden: _autohidesScrollers];
            [_horizontalScroller setEnabled: NO];
            [_horizontalScroller setHidden: _autohidesScrollers];
        } else {
            NSRect docRect = [docView frame];
            NSRect clipRect = [_clipView bounds];
            CGFloat heightDiff = docRect.size.height - clipRect.size.height;
            CGFloat widthDiff = docRect.size.width - clipRect.size.width;

            if (heightDiff <= 0) {
                [_verticalScroller setEnabled: NO];
                [_verticalScroller setHidden: _autohidesScrollers];
            } else {
                CGFloat value =
                        (heightDiff <= 0)
                                ? 0
                                : (clipRect.origin.y - docRect.origin.y) /
                                          heightDiff;

                if (![docView isFlipped])
                    value = 1.0 - value;

                [_verticalScroller setEnabled: YES];
                [_verticalScroller setHidden: NO];
                [_verticalScroller setFloatValue: value
                                  knobProportion: clipRect.size.height /
                                                  docRect.size.height];
            }

            if (widthDiff <= 0) {
                [_horizontalScroller setEnabled: NO];
                [_horizontalScroller setHidden: _autohidesScrollers];
            } else {
                CGFloat value =
                        (widthDiff <= 0)
                                ? 0
                                : (clipRect.origin.x - docRect.origin.x) /
                                          widthDiff;

                [_horizontalScroller setEnabled: YES];
                [_horizontalScroller setHidden: NO];
                [_horizontalScroller setFloatValue: value
                                    knobProportion: clipRect.size.width /
                                                    docRect.size.width];
            }
        }

        // Can't do sublayout in here because it messes with the tile method

        [_horizontalRuler invalidateHashMarks];
        [_verticalRuler invalidateHashMarks];

        // keep the header in line with the document
        // using scrollToPoint: ran into some ordering issues, since
        // scrollToPoint calls constrainScrollPoint *and* this method.
        headerClipRect.origin.x = [_clipView frame].origin.x;
        headerClipRect.size.width = [_clipView frame].size.width;
        [_headerClipView setFrame: headerClipRect];
        [_headerClipView setNeedsDisplay: YES];
    }
}

- (void) drawRect: (NSRect) rect {

    if (_drawsBackground) {
        [[self backgroundColor] setFill];
        NSRectFill(rect);
    }

    switch (_borderType) {
    case NSNoBorder:
        break;

    case NSLineBorder:
        [[NSColor blackColor] set];
        NSFrameRect(_bounds);
        break;

    case NSBezelBorder:
        NSDrawGrayBezel(_bounds, rect);
        break;

    case NSGrooveBorder:
        NSDrawGroove(_bounds, rect);
        break;
    }
}

- (void) _legacyScrollWheel: (NSEvent *) event {
    NSView *documentView = [self documentView];
    if (documentView == nil) {
        [super scrollWheel: event];
        return;
    }

    NSRect bounds = [documentView bounds];
    NSRect visible = [documentView visibleRect];
    CGFloat direction = [documentView isFlipped] ? -1 : 1;

    // The clip view scrolls to whole device pixels, so a step of less than a pixel would be lost if the next one started from where the
    // clip view is. The position asked for last is kept and the next step starts from it while the clip view is still where that put it.
    static const char exactOriginKey;
    CGFloat scale = [self window] != nil ? [[self window] backingScaleFactor] : 1.0;
    NSValue *exact = objc_getAssociatedObject(self, &exactOriginKey);
    if (exact != nil && scale > 0) {
        NSPoint last = [exact pointValue];
        if (fabs(round(last.x * scale) / scale - visible.origin.x) < 0.5 / scale &&
            fabs(round(last.y * scale) / scale - visible.origin.y) < 0.5 / scale)
            visible.origin = last;
    }

    visible.origin.x += [event deltaX] * [self horizontalLineScroll] * 3;
    visible.origin.y +=
            [event deltaY] * direction * [self verticalLineScroll] * 3;

    if (visible.origin.y < bounds.origin.y)
        visible.origin.y = bounds.origin.y;
    if (visible.origin.x < bounds.origin.x)
        visible.origin.x = bounds.origin.x;
    if (NSMaxY(visible) > NSMaxY(bounds))
        visible.origin.y = NSMaxY(bounds) - visible.size.height;
    if (NSMaxX(visible) > NSMaxX(bounds))
        visible.origin.x = NSMaxX(bounds) - visible.size.width;

    objc_setAssociatedObject(self, &exactOriginKey, [NSValue valueWithPoint: visible.origin], OBJC_ASSOCIATION_RETAIN);
    [documentView scrollRectToVisible: visible];
}

static NSScrollViewMotion *scrollMotion(NSScrollView *view) {
    NSScrollViewMotion *motion = objc_getAssociatedObject(view, &scrollMotionKey);
    if (motion == nil) {
        motion = [[[NSScrollViewMotion alloc] init] autorelease];
        motion->scrollView = view;
        objc_setAssociatedObject(view, &scrollMotionKey, motion, OBJC_ASSOCIATION_RETAIN);
    }
    return motion;
}

static NSPoint clampedOrigin(NSPoint origin, NSRect visible, NSRect bounds) {
    origin.x = MAX(NSMinX(bounds), MIN(origin.x, NSMaxX(bounds) - visible.size.width));
    origin.y = MAX(NSMinY(bounds), MIN(origin.y, NSMaxY(bounds) - visible.size.height));
    return origin;
}

// Moves the document so that the origin of what is visible is origin, as near as the clip view can go.
- (void) _motionMoveTo: (NSPoint) origin {
    NSView *documentView = [self documentView];
    if (documentView == nil)
        return;
    NSRect visible = [documentView visibleRect];
    visible.origin = clampedOrigin(origin, visible, [documentView bounds]);
    [documentView scrollRectToVisible: visible];
}

// The exact origin the motion is at, if the clip view is still where the motion last put it; else where the clip view is.
- (NSPoint) _motionOrigin: (NSScrollViewMotion *) motion {
    NSRect visible = [[self documentView] visibleRect];
    CGFloat scale = [self window] != nil ? [[self window] backingScaleFactor] : 1.0;
    if (scale <= 0)
        scale = 1;
    if (motion->mode != 0 || motion->sampleCount > 0) {
        if (fabs(round(motion->position.x * scale) / scale - visible.origin.x) < 1.0 / scale + 0.01 &&
            fabs(round(motion->position.y * scale) / scale - visible.origin.y) < 1.0 / scale + 0.01)
            return motion->position;
    }
    return visible.origin;
}

- (void) _motionStartTimer: (NSScrollViewMotion *) motion {
    if (motion->timer != nil)
        return;
    motion->lastTick = [NSDate timeIntervalSinceReferenceDate];
    motion->timer = [NSTimer timerWithTimeInterval: 1.0 / 120.0 target: motion selector: @selector(tick:) userInfo: nil repeats: YES];
    [[NSRunLoop currentRunLoop] addTimer: motion->timer forMode: NSRunLoopCommonModes];
}

- (void) _motionTick: (NSScrollViewMotion *) motion {
    NSView *documentView = [self documentView];
    if (documentView == nil || [self window] == nil || motion->mode == 0) {
        [motion stop];
        return;
    }
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    CGFloat dt = MIN(now - motion->lastTick, 0.05);
    motion->lastTick = now;
    NSRect visible = [documentView visibleRect];
    NSRect bounds = [documentView bounds];
    NSPoint start = motion->position;

    if (motion->mode == 1) {
        // A wheel step eases to where it was asked to go: the distance left shrinks by e every 75 ms.
        static double wheelTau = -1;
        if (wheelTau < 0)
            wheelTau = scrollTune("DARLING_APPKIT_SCROLL_WHEEL_TAU_MS", 55) / 1000.0;
        CGFloat fraction = 1 - exp(-dt / MAX(wheelTau, 0.005));
        motion->position.x += (motion->target.x - motion->position.x) * fraction;
        motion->position.y += (motion->target.y - motion->position.y) * fraction;
        if (fabs(motion->target.x - motion->position.x) < 0.35 && fabs(motion->target.y - motion->position.y) < 0.35) {
            motion->position = motion->target;
            motion->mode = 0;
        }
    } else {
        // A flick coasts: the speed shrinks by e every 350 ms.
        static double momentumTau = -1;
        if (momentumTau < 0)
            momentumTau = scrollTune("DARLING_APPKIT_SCROLL_MOMENTUM_TAU_MS", 450) / 1000.0;
        CGFloat keep = exp(-dt / MAX(momentumTau, 0.01));
        motion->velocity.x *= keep;
        motion->velocity.y *= keep;
        motion->position.x += motion->velocity.x * dt;
        motion->position.y += motion->velocity.y * dt;
        if (hypot(motion->velocity.x, motion->velocity.y) < 15)
            motion->mode = 0;
    }

    NSPoint clamped = clampedOrigin(motion->position, visible, bounds);
    if (motion->mode == 2) {
        // The end of the document stops the coasting along that axis.
        if (clamped.x != motion->position.x)
            motion->velocity.x = 0;
        if (clamped.y != motion->position.y)
            motion->velocity.y = 0;
    }
    motion->position = clamped;
    if (!NSEqualPoints(start, clamped))
        [self _motionMoveTo: clamped];
    else if (motion->mode == 2 && motion->velocity.x == 0 && motion->velocity.y == 0)
        motion->mode = 0;
    if (motion->mode == 0)
        [motion stop];
}

- (void) scrollWheel: (NSEvent *) event {
    NSView *documentView = [self documentView];
    if (documentView == nil) {
        [super scrollWheel: event];
        return;
    }
    static int smooth = -1;
    if (smooth < 0) {
        const char *setting = getenv("DARLING_APPKIT_SMOOTH_SCROLL");
        smooth = (setting != NULL && atoi(setting) == 0) ? 0 : 1;
    }
    if (!smooth) {
        [self _legacyScrollWheel: event];
        return;
    }

    NSScrollViewMotion *motion = scrollMotion(self);
    CGFloat direction = [documentView isFlipped] ? -1 : 1;
    NSPoint origin = [self _motionOrigin: motion];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];

    if ([event hasPreciseScrollingDeltas]) {
        if ([event phase] == NSEventPhaseEnded) {
            // The fingers left the touchpad. The speed of the last 100 ms of the gesture is the speed it coasts at.
            NSPoint sum = NSZeroPoint;
            NSTimeInterval first = now;
            for (int i = 0; i < motion->sampleCount; i++) {
                if (now - motion->sampleTime[i] > 0.1)
                    continue;
                sum.x += motion->sampleDelta[i].x;
                sum.y += motion->sampleDelta[i].y;
                first = MIN(first, motion->sampleTime[i]);
            }
            NSTimeInterval span = MAX(now - first, 0.03);
            NSPoint speed = NSMakePoint(sum.x / span, sum.y / span);
            motion->sampleCount = 0;
            if (hypot(speed.x, speed.y) > 60) {
                motion->velocity = speed;
                motion->position = origin;
                motion->mode = 2;
                [self _motionStartTimer: motion];
            }
            return;
        }
        // A touchpad moves the document with the fingers: the deltas count tens of units, a unit scrolls GAIN points, and the faster the
        // fingers move the more each unit scrolls (up to 1 + ACCEL times as much at 1500 units a second).
        [motion stop];
        static double gain = -1, accel = 0;
        if (gain < 0) {
            gain = scrollTune("DARLING_APPKIT_SCROLL_TOUCHPAD_GAIN", 3.75);
            accel = scrollTune("DARLING_APPKIT_SCROLL_TOUCHPAD_ACCEL", 1.0);
        }
        CGFloat units = hypot([event deltaX], [event deltaY]) * 10;
        CGFloat speed = units / MAX(now - motion->lastPreciseTime, 0.008);
        motion->lastPreciseTime = now;
        CGFloat factor = gain * (1 + accel * MIN(speed / 1500.0, 1.0));
        NSPoint step = NSMakePoint([event deltaX] * 10 * factor, [event deltaY] * 10 * direction * factor);
        motion->position = clampedOrigin(NSMakePoint(origin.x + step.x, origin.y + step.y), [documentView visibleRect], [documentView bounds]);
        if (motion->sampleCount == 8) {
            for (int i = 1; i < 8; i++) {
                motion->sampleTime[i - 1] = motion->sampleTime[i];
                motion->sampleDelta[i - 1] = motion->sampleDelta[i];
            }
            motion->sampleCount = 7;
        }
        motion->sampleTime[motion->sampleCount] = now;
        motion->sampleDelta[motion->sampleCount] = step;
        motion->sampleCount++;
        [self _motionMoveTo: motion->position];
        return;
    }

    // A wheel moves in steps; each step eases to its place instead of jumping there.
    if (motion->mode != 1)
        motion->target = origin;
    motion->position = origin;
    motion->sampleCount = 0;
    motion->velocity = NSZeroPoint;
    static double wheelGain = -1, wheelAccel = 0;
    if (wheelGain < 0) {
        wheelGain = scrollTune("DARLING_APPKIT_SCROLL_WHEEL_GAIN", 1.5);
        wheelAccel = scrollTune("DARLING_APPKIT_SCROLL_WHEEL_ACCEL", 1.0);
    }
    // Steps that follow each other within 150 ms scroll further and further, up to 1 + 2 * ACCEL times as far.
    motion->wheelStreak = (now - motion->lastWheelTime < 0.15) ? MIN(motion->wheelStreak + 1, 5) : 0;
    motion->lastWheelTime = now;
    CGFloat wheelFactor = wheelGain * (1 + wheelAccel * 0.4 * motion->wheelStreak);
    motion->target.x += [event deltaX] * [self horizontalLineScroll] * 3 * wheelFactor;
    motion->target.y += [event deltaY] * direction * [self verticalLineScroll] * 3 * wheelFactor;
    motion->target = clampedOrigin(motion->target, [documentView visibleRect], [documentView bounds]);
    motion->mode = 1;
    [self _motionStartTimer: motion];
}

- (void) _verticalScroll: (NSScroller *) scroller {
    CGFloat value = [scroller floatValue];
    NSView *docView = [self documentView];
    NSRect docRect = [docView frame];
    NSRect clipRect = [_clipView bounds];
    CGFloat lineScroll = _verticalLineScroll;
    CGFloat pageScroll = _verticalPageScroll;

    if (![docView isFlipped]) {
        lineScroll = 0.0 - lineScroll;
        pageScroll = 0.0 - pageScroll;
    }

    switch ([scroller hitPart]) {
    case NSScrollerIncrementLine:
        clipRect.origin.y += lineScroll;
        break;

    case NSScrollerDecrementLine:
        clipRect.origin.y -= lineScroll;
        break;

    case NSScrollerIncrementPage:
        clipRect.origin.y += pageScroll;
        break;

    case NSScrollerDecrementPage:
        clipRect.origin.y -= pageScroll;
        break;

    case NSScrollerKnobSlot:
    case NSScrollerKnob:
    default:
        if (![docView isFlipped])
            value = 1.0 - value;

        value *= (docRect.size.height - clipRect.size.height);
        clipRect.origin.y = docRect.origin.y + floor(value);
        break;
    }

    [_clipView scrollToPoint: clipRect.origin];
}

- (void) _horizontalScroll: (NSScroller *) scroller {
    CGFloat value = [scroller doubleValue];
    NSView *docView = [self documentView];
    NSRect docRect = [docView frame];
    NSRect clipRect = [_clipView bounds];
    NSRect headerClipRect = [_headerClipView bounds];

    switch ([scroller hitPart]) {
    case NSScrollerIncrementLine:
        clipRect.origin.x += _horizontalLineScroll;
        break;

    case NSScrollerDecrementLine:
        clipRect.origin.x -= _horizontalLineScroll;
        break;

    case NSScrollerIncrementPage:
        clipRect.origin.x += _horizontalPageScroll;
        break;

    case NSScrollerDecrementPage:
        clipRect.origin.x -= _horizontalPageScroll;
        break;

    case NSScrollerKnobSlot:
    case NSScrollerKnob:
    default:
        value *= (docRect.size.width - clipRect.size.width);
        clipRect.origin.x = docRect.origin.x + floor(value);
        break;
    }

    headerClipRect.origin.x = clipRect.origin.x;
    [_clipView scrollToPoint: clipRect.origin];
    [_headerClipView scrollToPoint: headerClipRect.origin];
}

- (void) resizeSubviewsWithOldSize: (NSSize) oldSize {
    [self tile];

    if ([self hasVerticalScroller])
        [self _verticalScroll: _verticalScroller];
    if ([self hasHorizontalScroller])
        [self _horizontalScroll: _horizontalScroller];
}

@end
