/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
                 2009-2010 Markus Hitter <mah@jump-ing.de>
                 2020 Lubos Dolezel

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

#import <AppKit/NSApplication.h>
#import <AppKit/NSBitmapImageRep.h>
#import <AppKit/NSClipView.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSCursor.h>
#import <AppKit/NSCursorRect.h>
#import <AppKit/NSDragging.h>
#import <AppKit/NSDraggingManager.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSGraphicsContextFunctions.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSObject+BindingSupport.h>
#import <AppKit/NSPasteboard.h>
#import <AppKit/NSPrintInfo.h>
#import <AppKit/NSPrintOperation.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSScrollView.h>
#import <AppKit/NSTrackingArea.h>
#import <AppKit/NSView.h>
#import <AppKit/NSViewBackingLayer.h>
#import <AppKit/NSWindow-Private.h>
#import <AppKit/NSDocument.h>
#import <AppKit/NSWindowController.h>
#import <CoreGraphics/CGWindowPrivate.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Onyx2D/O2Context.h>
#import <Onyx2D/O2Context_builtin_FT.h>
#import <Onyx2D/O2Surface.h>
#import <QuartzCore/CALayerContext.h>
#import <QuartzCore/CATransaction.h>
#import <QuartzCore/CADisplayLink.h>
#import <Foundation/NSHashTable.h>
#import <objc/message.h>
#import <AppKit/NSLayoutConstraint.h>
#import <AppKit/NSLayoutGuide.h>
#import "NSGestureRecognizer-Private.h"
#import <objc/runtime.h>
#import <QuartzCore/CALayer.h>
#include <math.h>
#import "DarlingLayout.h"
#import "NSCoder+AppKit.h"
#import "NSClipViewGPUHost.h"

static char installedViewConstraintsKey;
static char archivedViewConstraintsKey;

@class IBMetricsTable;

NSString *const NSViewFrameDidChangeNotification =
        @"NSViewFrameDidChangeNotification";
NSString *const NSViewBoundsDidChangeNotification =
        @"NSViewBoundsDidChangeNotification";
NSString *const NSViewFocusDidChangeNotification =
        @"NSViewFocusDidChangeNotification";
const NSNotificationName NSViewGlobalFrameDidChangeNotification =
        @"NSViewGlobalFrameDidChangeNotification";

const NSViewFullScreenModeOptionKey NSFullScreenModeApplicationPresentationOptions =
        @"NSFullScreenModeApplicationPresentationOptions";

@interface NSView (NSView_forward)
- (CGAffineTransform) transformFromWindow;
- (CGAffineTransform) transformToWindow;
- (CGAffineTransform) transformToLayer;
- (void) _trackingAreasChanged;
- (void) _addLayerToSuperlayer;
- (void) _updateLayerVisibility;
- (void) _removeLayerFromSuperlayer;
@end

@interface _NSViewDisplayLinkTarget : NSObject {
    NSHashTable *_view;
    id _target;
    SEL _selector;
}
- (instancetype)initWithView:(NSView *)view target:(id)target selector:(SEL)selector;
- (void)frame:(CADisplayLink *)link;
@end

@implementation _NSViewDisplayLinkTarget
- (instancetype)initWithView:(NSView *)view target:(id)target selector:(SEL)selector {
    if (!(self = [super init])) return nil;
    if (!target || !selector || ![target respondsToSelector:selector]) {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"A display link requires a target and selector"];
        return nil;
    }
    _view = [[NSHashTable weakObjectsHashTable] retain];
    [_view addObject:view];
    _target = [target retain];
    _selector = selector;
    return self;
}
- (void)frame:(CADisplayLink *)link {
    NSView *view = [_view anyObject];
    NSWindow *window = [view window];
    if (view && ![view isHiddenOrHasHiddenAncestor] && [window isVisible] &&
        ![window isMiniaturized] && [window screen])
        ((void (*)(id, SEL, id))objc_msgSend)(_target, _selector, link);
}
- (void)dealloc {
    [_view release];
    [_target release];
    [super dealloc];
}
@end

// A bitmap context whose device transform carries the scale, as the window's does: NSView replaces the user transform whenever it locks
// focus, so a scale put there is lost and a view drawn into a plain bitmap context comes out at one pixel per point.
@interface NSViewScaledBitmapContext : O2Context_builtin_FT
- (id) initWithSurface: (O2Surface *) surface scale: (CGFloat) scale;
@end

@implementation NSViewScaledBitmapContext
- (id) initWithSurface: (O2Surface *) surface scale: (CGFloat) scale {
    if ((self = [super initWithSurface: surface flipped: NO]) != nil) {
        _userToDeviceTransform = O2AffineTransformMake(scale, 0, 0, -scale, 0, O2SurfaceGetHeight(surface));
        O2ContextSetCTM(self, O2AffineTransformIdentity);
    }
    return self;
}
@end

// The bitmap is drawn through a context that has the window's scale; it shares the memory of the plain context's surface.
static NSGraphicsContext *scaledOffscreenContext(NSBitmapImageRep *rep, CGFloat scale) {
    NSGraphicsContext *plain = rep != nil ? [NSGraphicsContext graphicsContextWithBitmapImageRep: rep] : nil;
    if (plain == nil)
        return nil;
    NSViewScaledBitmapContext *scaled =
            [[[NSViewScaledBitmapContext alloc] initWithSurface: [(O2Context *) [plain graphicsPort] surface] scale: scale] autorelease];
    return [NSGraphicsContext graphicsContextWithGraphicsPort: (CGContextRef) scaled flipped: NO];
}

@interface NSViewCellBitmapCache : NSObject {
@public
    NSImage *image;
    NSSize size;
    NSUInteger signature;
    int cleanDraws;
}
@end

@implementation NSViewCellBitmapCache
- (void) dealloc {
    [image release];
    [super dealloc];
}
@end

static const char NSViewCellBitmapCacheKey;

static BOOL subtreeNeedsDisplay(NSView *view) {
    if ([view needsDisplay])
        return YES;
    for (NSView *child in [view subviews])
        if (subtreeNeedsDisplay(child))
            return YES;
    return NO;
}

// Ported from upstream darling-cocotron (AppKit/NSView.m, 74826b6be), which this base predates, with the hook that posts
// _NSViewMovedInWindowNotification left out (this base has none): the observer here runs for frame, bounds and window
// resize changes only. LOCAL: kept with the SwiftUI experiments. Test: tests/appkit-view-geometry-observer-ported.m
// What -[NSView _observerForChangesInGeometryInWindow:] returns: while it is alive, the block runs (with the view) once at the start
// and then after the frame or bounds of the view or of one of its ancestors changed, after the view or one of its ancestors was
// added to or removed from a superview, and after the window was resized. Moving the window alone does not run it.
// (Here the observer keeps the view alive: see _view.)
// QUIRK: the block also runs once, at once, inside the call that makes the observer, and a move of the window that does not resize it
// does not run it. Not documented (a private method). Evidence: black-box observation on macOS 26.7.3 (tier 2): the call count of
// the block after creating the observer, after a frame, bounds, ancestor frame, sibling frame, window move and window resize
// change, after removing the view from its superview and after moving it to another one. macOS 10.14.4 has no such method.
// Test: appkit-view-geometry-observer.
static NSString *const NSViewMovedInWindowNotification = @"_NSViewMovedInWindowNotification";
static int gGeometryObserverCount;

@interface _NSViewGeometryObserver : NSObject {
    NSArray *_view; // retains the view here: this base's weak hash table did not keep the entry (adaptation)
    void (^_block)(NSView *);
}
- (instancetype) initWithView: (NSView *) view block: (void (^)(NSView *)) block;
@end

@implementation _NSViewGeometryObserver
- (instancetype) initWithView: (NSView *) view block: (void (^)(NSView *)) block {
    if ((self = [super init]) == nil)
        return nil;
    _view = [[NSArray alloc] initWithObjects: view, nil];
    _block = [block copy];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    for (NSString *name in @[NSViewFrameDidChangeNotification, NSViewBoundsDidChangeNotification, NSViewMovedInWindowNotification,
                             NSWindowDidResizeNotification])
        [center addObserver: self selector: @selector(_changed:) name: name object: nil];
    __atomic_fetch_add(&gGeometryObserverCount, 1, __ATOMIC_RELAXED);
    // The call at the start (QUIRK above).
    _block(view);
    return self;
}
- (void) _changed: (NSNotification *) note {
    NSView *view = [_view lastObject];
    id source = [note object];

    if (view == nil)
        return;
    if ([source isKindOfClass: [NSView class]] ? ![view isDescendantOf: source] : [view window] != source)
        return;
    _block(view);
}
- (void) dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    __atomic_fetch_sub(&gGeometryObserverCount, 1, __ATOMIC_RELAXED);
    [_view release];
    [_block release];
    [super dealloc];
}
@end

// LOCAL EXPERIMENT, never for upstream. QUIRK: CALayer answers -contentsSwizzle (an NSString, "RGBA" until set) and
// -setContentsSwizzle: from AppKit, because this base's QuartzCore lacks them and upstream's has them (it has the
// constants too). Only stored; nothing draws with it. Evidence: inference (weakest tier), SwiftUI's ImageLayer was
// sent the setter while Xcode launched under Darling. Test: tests/appkit-calayer-contents-swizzle.m
@interface CALayer (DarlingLocalContentsSwizzle)
@end

static char contentsSwizzleKey, contentsMultiplyColorKey, contentsEDRKey, contentsCDRKey, wantsEDRKey, contentsScalingKey;

@implementation CALayer (DarlingLocalContentsSwizzle)
- (NSString *) contentsSwizzle {
    NSString *value = objc_getAssociatedObject(self, &contentsSwizzleKey);
    return value != nil ? value : @"RGBA";
}
- (void) setContentsSwizzle: (NSString *) value {
    objc_setAssociatedObject(self, &contentsSwizzleKey, value, OBJC_ASSOCIATION_COPY_NONATOMIC);
}
// Also stored only: -contentsMultiplyColor (a CGColorRef, NULL until set) and its setter, the next property SwiftUI's
// ImageLayer was sent (run sc9). Same QUIRK and test.
- (CGFloat) contentsEDRStrength { return [objc_getAssociatedObject(self, &contentsEDRKey) doubleValue]; }
- (void) setContentsEDRStrength: (CGFloat) value { objc_setAssociatedObject(self, &contentsEDRKey, [NSNumber numberWithDouble: value], OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
- (CGFloat) contentsCDRStrength { return [objc_getAssociatedObject(self, &contentsCDRKey) doubleValue]; }
- (void) setContentsCDRStrength: (CGFloat) value { objc_setAssociatedObject(self, &contentsCDRKey, [NSNumber numberWithDouble: value], OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
- (BOOL) wantsExtendedDynamicRangeContent { return [objc_getAssociatedObject(self, &wantsEDRKey) boolValue]; }
- (void) setWantsExtendedDynamicRangeContent: (BOOL) flag { objc_setAssociatedObject(self, &wantsEDRKey, [NSNumber numberWithBool: flag], OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
- (NSString *) contentsScaling { NSString *v = objc_getAssociatedObject(self, &contentsScalingKey); return v != nil ? v : @"stretch"; }
- (void) setContentsScaling: (NSString *) value { objc_setAssociatedObject(self, &contentsScalingKey, value, OBJC_ASSOCIATION_COPY_NONATOMIC); }
- (CGColorRef) contentsMultiplyColor {
    return (CGColorRef) objc_getAssociatedObject(self, &contentsMultiplyColorKey);
}
- (void) setContentsMultiplyColor: (CGColorRef) color {
    objc_setAssociatedObject(self, &contentsMultiplyColorKey, (id) color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@end

@implementation NSView

@synthesize identifier = _identifier;
@synthesize translatesAutoresizingMaskIntoConstraints = _translatesAutoresizingMaskIntoConstraints;
@synthesize appearance = _appearance;
@synthesize wantsBestResolutionOpenGLSurface = _wantsBestResolutionOpenGLSurface;

static BOOL NSViewLayersEnabled = YES;
static BOOL NSShowAllViews = NO;

// Views that do not override -drawRect: (containers, stack views, the cell view of a table) draw nothing: locking focus for them,
// with its graphics state, clip and transform, cost about as much as drawing a small view, for each of the hundreds of views of a window.
static BOOL viewDrawsNothing(NSView *view) {
    if ([view layer] != nil || NSShowAllViews || [NSGraphicsContext inQuartzDebugMode])
        return NO;
    static NSMutableDictionary *cache;
    static IMP baseDrawRect;
    if (baseDrawRect == NULL) {
        baseDrawRect = [NSView instanceMethodForSelector: @selector(drawRect:)];
        cache = [NSMutableDictionary new];
    }
    Class cls = [view class];
    NSValue *key = [NSValue valueWithPointer: cls];
    NSNumber *known = [cache objectForKey: key];
    if (known == nil) {
        known = [NSNumber numberWithBool: [cls instanceMethodForSelector: @selector(drawRect:)] == baseDrawRect];
        [cache setObject: known forKey: key];
    }
    return [known boolValue];
}


+ (void) initialize {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    //NSViewLayersEnabled = [defaults boolForKey: @"NSViewLayersEnabled"];
    NSShowAllViews = [defaults boolForKey: @"NSShowAllViews"];
}

+ (BOOL) requiresConstraintBasedLayout {
    return NO;
}

- (NSColor *) _borderColorForNSShowAllViews {
    return [NSColor orangeColor];
}

+ (NSView *) focusView {
    return [NSCurrentFocusStack() lastObject];
}

+ (NSMenu *) defaultMenu {
    return nil;
}

// QUIRK: a class method +clipsToBounds exists besides the instance property and answers NO.
// Not documented. Evidence: inference (weakest tier), a class_getClassMethod() lookup of this selector
// by an application launched under Darling returned NULL and the application then aborted; the value NO
// is a choice, not observed on macOS. Test: appkit-view-menuitem-private-class-methods.m
+ (BOOL) clipsToBounds {
    return NO;
}

+ (NSFocusRingType) defaultFocusRingType {
    NSUnimplementedMethod();
    return 0;
}

typedef struct __VFlags {
#ifdef __BIG_ENDIAN__
    unsigned int rotatedFromBase : 1;
    unsigned int rotatedOrScaledFromBase : 1;
    unsigned int autosizing : 6;
    unsigned int autoresizeSubviews : 1;
    unsigned int wantsGState : 1;
    unsigned int needsDisplay : 1;
    unsigned int validGState : 1;
    unsigned int newGState : 1;
    unsigned int noVerticalAutosizing : 1;
    unsigned int frameChangeNotesSuspended : 1;
    unsigned int needsFrameChangeNote : 1;
    unsigned int focusChangeNotesSuspended : 1;
    unsigned int boundsChangeNotesSuspended : 1;
    unsigned int needsBoundsChangeNote : 1;
    unsigned int removingWithoutInvalidation : 1;
    unsigned int interfaceStyle0 : 1;
    unsigned int needsDisplayForBounds : 1;
    unsigned int specialArchiving : 1;
    unsigned int interfaceStyle1 : 1;
    unsigned int retainCount : 6;
    unsigned int retainCountOverMax : 1;
    unsigned int aboutToResize : 1;
#else
    unsigned int aboutToResize : 1;
    unsigned int retainCountOverMax : 1;
    unsigned int retainCount : 6;
    unsigned int interfaceStyle1 : 1;
    unsigned int specialArchiving : 1;
    unsigned int needsDisplayForBounds : 1;
    unsigned int interfaceStyle0 : 1;
    unsigned int removingWithoutInvalidation : 1;
    unsigned int needsBoundsChangeNote : 1;
    unsigned int boundsChangeNotesSuspended : 1;
    unsigned int focusChangeNotesSuspended : 1;
    unsigned int needsFrameChangeNote : 1;
    unsigned int frameChangeNotesSuspended : 1;
    unsigned int noVerticalAutosizing : 1;
    unsigned int newGState : 1;
    unsigned int validGState : 1;
    unsigned int needsDisplay : 1;
    unsigned int wantsGState : 1;
    unsigned int autoresizeSubviews : 1;
    unsigned int autosizing : 6;
    unsigned int rotatedOrScaledFromBase : 1;
    unsigned int rotatedFromBase : 1;
#endif
} _VFlags;

- (void) encodeWithCoder: (NSCoder *) coder {
    [super encodeWithCoder: coder];

    if (coder.allowsKeyedCoding) {
        unsigned vFlags = 0;
        vFlags |= _autoresizingMask & 0x3f;
        vFlags |= _autoresizesSubviews ? 0x100 : 0;
        vFlags |= _isHidden ? 0x80000000 : 0;
        // TODO: there are almost certainly more vFlags

        [coder encodeInt: vFlags forKey: @"NSvFlags"];
        [coder encodeRect: _frame forKey: @"NSFrame"];
        [coder encodeRect: _bounds forKey: @"NSBounds"];
        [coder encodeInt: _tag forKey: @"NSTag"];
        // TODO: do we need to order the subviews here in back-to-front order ourselves?
        [coder encodeObject: _subviews forKey: @"NSSubviews"];
        [coder encodeObject: _window forKey: @"NSWindow"];
        [coder encodeObject: _superview forKey: @"NSSuperview"];
        [coder encodeObject: _nextKeyView forKey: @"NSNextKeyView"];
        [coder encodeObject: _shadow forKey: @"NSViewShadow"];
        [coder encodeObject: _compositingFilter
                     forKey: @"NSViewCompositeFilter"];
        //[coder encodeObject: _backgroundFilters
        //             forKey: @"NSViewBackgroundFilters"];
        [coder encodeObject: _animations forKey: @"NSViewAnimations"];
        [coder encodeBool: _canDrawConcurrently
                   forKey: @"NSViewCanDrawConcurrently"];
        [coder encodeBool: _wantsLayer forKey: @"NSViewIsLayerTreeHost"];
        [coder encodeInteger: _layerContentsRedrawPolicy
                      forKey: @"NSViewLayerContentsRedrawPolicy"];
        [coder encodeObject: _contentFilters forKey: @"NSViewContentFilters"];
        [coder encodeBool: _wantsBestResolutionOpenGLSurface
                   forKey: @"NSViewWantsBestResolutionOpenGLSurface"];
    } else {
        [NSException raise: NSInvalidArchiveOperationException
                    format: @"TODO: support unkeyed encoding in NSView"];
    }
}

// A component that is not a priority (zero for a missing one, negative, above 1000) comes back as zero.
- (NSSize) _layoutPriorityPairForKey: (NSString *) key decodedBy: (NSKeyedUnarchiver *) keyed {
    if (![keyed containsValueForKey: key])
        return NSZeroSize;
    id value = [keyed decodeObjectForKey: key];
    if (![value isKindOfClass: [NSString class]])
        return NSZeroSize;
    NSSize pair = NSSizeFromString(value);
    if (!(pair.width > 0 && pair.width <= 1000))
        pair.width = 0;
    if (!(pair.height > 0 && pair.height <= 1000))
        pair.height = 0;
    return pair;
}

- initWithCoder: (NSCoder *) coder {
    [super initWithCoder: coder];

    // TODO: decode this
    _translatesAutoresizingMaskIntoConstraints = YES;
    [self _setDefaultLayoutPriorities];
    _alphaValue = 1.0;

    if ([coder allowsKeyedCoding]) {
        NSKeyedUnarchiver *keyed = (NSKeyedUnarchiver *) coder;
        unsigned vFlags = [keyed decodeIntForKey: @"NSvFlags"];

        _frame = NSZeroRect;
        if ([keyed containsValueForKey: @"NSFrame"])
            _frame = [keyed decodeRectForKey: @"NSFrame"];
        else if ([keyed containsValueForKey: @"NSFrameSize"])
            _frame.size = [keyed decodeSizeForKey: @"NSFrameSize"];

        if ([keyed containsValueForKey: @"NSBounds"]) {
            _bounds = [keyed decodeRectForKey: @"NSBounds"];
        } else {
            _bounds.origin = NSMakePoint(0, 0);
            _bounds.size = _frame.size;
        }
        _window = nil;
        _superview = nil;
        _subviews = [NSMutableArray new];
        _postsNotificationOnFrameChange = YES;
        _postsNotificationOnBoundsChange = YES;
        _autoresizingMask = vFlags & 0x3F;
        if ([keyed containsValueForKey: @"NSvFlags"])
            _autoresizesSubviews = (vFlags & 0x100) ? YES : NO;
        // Despite the fact it appears _autoresizesSubviews is encoded in the
        // flags, it should always be ON
        // *** Do not turn off or base on the flags unless you have an
        // alternative for enabling it when it should be.
        _autoresizesSubviews = YES;
        _isHidden = (vFlags & 0x80000000) ? YES : NO;
        _wantsBestResolutionOpenGLSurface = [keyed
                decodeBoolForKey: @"NSViewWantsBestResolutionOpenGLSurface"];
        // Layout priorities of the nib archive: a string "{horizontal, vertical}" under each key. The key names were seen in the archive
        // of an application's nib at run time (rung 4); that the first number is the horizontal one is GUESS (rung 6). A component
        // outside (0, 1000] is ignored, and a view whose archive has no key keeps the defaults, which is GUESS too.
        NSSize hugging = [self _layoutPriorityPairForKey: @"NSHuggingPriority" decodedBy: keyed];
        if (hugging.width > 0)
            _horizontalContentHuggingPriority = hugging.width;
        if (hugging.height > 0)
            _verticalContentHuggingPriority = hugging.height;
        NSSize compression = [self _layoutPriorityPairForKey: @"NSAntiCompressionPriority" decodedBy: keyed];
        if (compression.width > 0)
            _horizontalContentCompressionResistancePriority = compression.width;
        if (compression.height > 0)
            _verticalContentCompressionResistancePriority = compression.height;
        _tag = 0; // IB assigns a default tag id of 0 - which is different from
                  // the default in the docs.
        if ([keyed containsValueForKey: @"NSTag"])
            _tag = [keyed decodeIntForKey: @"NSTag"];

        // Subviews come in from the nib in back to front order
        [_subviews
                addObjectsFromArray: [keyed decodeObjectForKey: @"NSSubviews"]];
        [_subviews
                makeObjectsPerformSelector: @selector(viewWillMoveToSuperview:)
                                withObject: self];
        [_subviews makeObjectsPerformSelector: @selector(_setSuperview:)
                                   withObject: self];
        [_subviews
                makeObjectsPerformSelector: @selector(viewDidMoveToSuperview)];

        _window = [keyed decodeObjectForKey: @"NSWindow"];
        _superview = [keyed decodeObjectForKey: @"NSSuperview"];
        [self setNextKeyView: [keyed decodeObjectForKey: @"NSNextKeyView"]];

        if ([keyed containsValueForKey: @"NSViewShadow"])
            [self setShadow: [keyed decodeObjectForKey: @"NSViewShadow"]];

        if ([keyed containsValueForKey: @"NSViewCompositeFilter"])
            [self setCompositingFilter:
                            [keyed decodeObjectForKey:
                                            @"NSViewCompositeFilter"]];

        if ([keyed containsValueForKey: @"NSViewBackgroundFilters"])
            [self setBackgroundFilters:
                            [keyed decodeObjectForKey:
                                            @"NSViewBackgroundFilters"]];

        if ([keyed containsValueForKey: @"NSViewAnimations"])
            [self setAnimations:
                            [keyed decodeObjectForKey: @"NSViewAnimations"]];

        if ([keyed containsValueForKey: @"NSUserInterfaceItemIdentifier"]) {
            _identifier = [[keyed decodeObjectForKey: @"NSUserInterfaceItemIdentifier"] copy];
        } else if ([keyed containsValueForKey: @"NSReuseIdentifierKey"]) {
            _identifier = [[keyed decodeObjectForKey: @"NSReuseIdentifierKey"] copy];
        } else if ([keyed containsValueForKey: @"NSIdentifier"]) {
            _identifier = [[keyed decodeObjectForKey: @"NSIdentifier"] copy];
        }

        [self setCanDrawConcurrently:
                        [keyed decodeBoolForKey: @"NSViewCanDrawConcurrently"]];

        // The constraints Interface Builder archives under a view are the ones
        // whose common ancestor it is; the view owns them. They are not
        // installed (not in -constraints), but outlets of the nib's objects
        // point at them, so they must live as long as the view.
        if ([keyed containsValueForKey: @"NSViewConstraints"])
            objc_setAssociatedObject(self, &archivedViewConstraintsKey,
                                     [keyed decodeObjectForKey: @"NSViewConstraints"],
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        // The layout guides a nib archives under a view belong to it; the nib's constraints name them. GUESS: the key name is the
        // one the TODO this replaces recorded, not checked against an archive.
        if ([keyed containsValueForKey: @"NSViewLayoutGuides"]) {
            for (NSLayoutGuide *guide in [keyed decodeObjectForKey: @"NSViewLayoutGuides"])
                [self addLayoutGuide: guide];
        }

        // TODO: further archived view state

        _needsDisplay = YES;
        _invalidRectCount = 0;
        _invalidRects = NULL;
        _trackingAreas = [[NSMutableArray alloc] init];
        [self setWantsLayer:
                        [keyed decodeBoolForKey: @"NSViewIsLayerTreeHost"]];

        _layerContentsRedrawPolicy =
                [keyed decodeIntegerForKey: @"NSViewLayerContentsRedrawPolicy"];

        _contentFilters =
                [[keyed decodeObjectForKey: @"NSViewContentFilters"] retain];
    } else {
        NSInteger version = [coder versionForClassName: @"NSView"];
        if (version == 0)
            [NSException raise: NSInvalidArgumentException
                        format: @"%@ can not initWithCoder:%@", [self class],
                                [coder class]];

        NSLog(@"NSView version is %ld\n", (long) version);

        union {
            _VFlags vf;
            uint32_t value;
        } vflags;

        vflags.value = 0;
        NSLog(@"NSView version is %ld\n", (long) version);

        if (version <= 16) {
            float dummy;
            [coder decodeValuesOfObjCTypes: "f", &dummy];

            _frame = [coder decodeRect];
            _bounds = [coder decodeRect];
            _superview = [coder decodeObject];
            _window = [coder decodeObject];

            unsigned short flags1, flags2;
            id obj;

            [coder decodeValuesOfObjCTypes: "@ss@", &_subviews, &flags1,
                                            &flags2, &obj];

            vflags.vf.rotatedFromBase = (flags1 & 0x400) != 0;
            vflags.vf.rotatedOrScaledFromBase = vflags.vf.validGState =
                    (flags1 & 0x200) != 0;
            vflags.vf.autosizing = (flags2 & 0xFC00) >> 10;
            vflags.vf.autoresizeSubviews = (flags2 & 0x200) != 0;
            vflags.vf.wantsGState = (flags2 & 0x10) != 0;
        } else if (version <= 40) {
            NSUnarchiver *una = (NSUnarchiver *) coder;
            _frame = [coder decodeRect];
            _bounds = [coder decodeRect];

            _superview = [coder decodeObject];
            _window = [coder decodeObject];

            id dummy, frameMatrix;
            [coder decodeValuesOfObjCTypes: "@@@@", &_subviews, &dummy,
                                            &frameMatrix, &_draggedTypes];

            uint8_t flags1, flags2;
            flags1 = NSAppKitDecodeByte(una);
            flags2 = NSAppKitDecodeByte(una);

            union {
                _VFlags vf;
                uint32_t value;
            } vflags;

            vflags.value = 0;
            vflags.vf.rotatedFromBase = flags1 & 1;
            vflags.vf.rotatedOrScaledFromBase = flags2 & 1;

            uint8_t flags3, flags4, flags5;
            flags3 = NSAppKitDecodeByte(una);
            flags4 = NSAppKitDecodeByte(una);
            flags5 = NSAppKitDecodeByte(una);
            NSAppKitDecodeByte(una);

            vflags.vf.autosizing = flags3 & 0x3F;
            vflags.vf.autoresizeSubviews = flags4 & 1;
            vflags.vf.wantsGState = flags5 & 1;

            if (version >= 25) {
                [self setNextKeyView: [coder decodeObject]];
                NSAppKitDecodeByte(una);
            }
        } else {
            int flags;
            [coder decodeValuesOfObjCTypes: "i", &flags];

            vflags.value = flags & 0xFFC00000;

            id drawMatrix, frameMatrix;

            float fx, fy, fw, fh;
            float bx, by, bw, bh;
            [coder decodeValuesOfObjCTypes: "@@@@ffffffff", &_subviews,
                                            &drawMatrix, &frameMatrix, &_draggedTypes,
                                            &fx, &fy, &fw, &fh, &bx, &by, &bw,
                                            &bh];

            // Discard for now
            [drawMatrix release];
            [frameMatrix release];

            _frame = NSMakeRect(fx, fy, fw, fh);
            _bounds = NSMakeRect(bx, by, bw, bh);

            _superview = [coder decodeObject];
            _window = [coder decodeObject];
            [self setNextKeyView: [coder decodeObject]];
            id dummy = [coder decodeObject];
        }

        _autoresizingMask = vflags.vf.autosizing;
        _autoresizesSubviews = vflags.vf.autoresizeSubviews;
    }

    return self;
}

- init {
    return [self initWithFrame: NSMakeRect(0, 0, 1, 1)];
}

- initWithFrame: (NSRect) frame {
    _frame = frame;
    _bounds.origin = NSMakePoint(0, 0);
    _bounds.size = frame.size;
    _window = nil;
    _menu = nil;
    _superview = nil;
    _subviews = [NSMutableArray new];
    _postsNotificationOnFrameChange = YES;
    _postsNotificationOnBoundsChange = YES;
    _autoresizesSubviews = YES;
    _autoresizingMask = NSViewNotSizable;
    _tag = -1; // according to the docs - loading from a nib gets a default of
               // 0.
    _needsDisplay = YES;
    _invalidRectCount = 0;
    _invalidRects = NULL;
    _trackingAreas = [[NSMutableArray alloc] init];

    _validTransforms = NO;
    _transformFromWindow = CGAffineTransformIdentity;
    _transformToWindow = CGAffineTransformIdentity;
    _transformToLayer = CGAffineTransformIdentity;

    // according to some Apple sample code ("Creating a Custom Metal View"),
    // it's valid for a subclass of NSView to set `wantsLayer` before invoking the superclass `initWithFrame:`.
    // thus, we might have a layer context already but with an incorrect frame.
    [_layerContext setFrame: _frame];

    _translatesAutoresizingMaskIntoConstraints = YES;
    [self _setDefaultLayoutPriorities];
    _alphaValue = 1.0;

    return self;
}

- (void) dealloc {
    [NSLayoutConstraint deactivateConstraints:[self constraints]];

    // Do this first?
    [self _unbindAllBindings];

    _window = nil;
    [_menu release];
    [_accessibilityTitle release];

    _superview = nil;
    [_subviews makeObjectsPerformSelector: @selector(_setSuperview:)
                               withObject: nil];

    [_subviews release];
    [_draggedTypes release];
    [_trackingAreas release];
    [_contentFilters release];

    if (_invalidRects != NULL)
        NSZoneFree(NULL, _invalidRects);

    if (_rectsBeingRedrawn != NULL) {
        NSZoneFree(NULL, _rectsBeingRedrawn);
    }
    [_layer release];

    [_layerContext invalidate];
    [_layerContext release];

    [_identifier release];
    for (NSGestureRecognizer *recognizer in _gestureRecognizers)
        [recognizer _setView: nil];
    [_gestureRecognizers release];

    [super dealloc];
}

static void invalidateTransform(NSView *self) {
    self->_validTransforms = NO;
    self->_validTrackingAreas = NO;

    for (NSView *check in self->_subviews)
        invalidateTransform(check);
}

static CGAffineTransform concatViewTransform(CGAffineTransform result,
                                             NSView *view, NSView *superview,
                                             BOOL doFrame, BOOL flip)
{
    NSRect bounds = [view bounds];
    NSRect frame = [view frame];

    if (doFrame)
        result = CGAffineTransformTranslate(result, frame.origin.x,
                                            frame.origin.y);

    // Apply bounds scaling to fit in the frame
    // Empty bounds have no defined scale on that axis. Preserve translation
    // and the other axis rather than introducing 0/0 into the view hierarchy.
    CGFloat scaleX = NSWidth(bounds) == 0 ? 1 : NSWidth(frame) / NSWidth(bounds);
    CGFloat scaleY = NSHeight(bounds) == 0 ? 1 : NSHeight(frame) / NSHeight(bounds);
    CGAffineTransform scale =
            CGAffineTransformMakeScale(scaleX, scaleY);
    result = CGAffineTransformConcat(scale, result);

    if (flip) {
        CGAffineTransform flip =
                CGAffineTransformMake(1, 0, 0, -1, 0, bounds.size.height);

        result = CGAffineTransformConcat(flip, result);
    }
    result = CGAffineTransformTranslate(result, -bounds.origin.x,
                                        -bounds.origin.y);

    return result;
}

- (CGAffineTransform) createTransformToWindow {
    CGAffineTransform result;
    NSView *superview = [self superview];
    BOOL doFrame = YES;
    BOOL flip;

    if (superview == nil) {
        result = CGAffineTransformIdentity;
        flip = [self isFlipped];
    } else {
        result = [superview transformToWindow];
        flip = ([self isFlipped] != [superview isFlipped]);
    }

    result = concatViewTransform(result, self, superview, doFrame, flip);

    return result;
}

- (CGAffineTransform) createTransformToLayer {
    CGAffineTransform result = CGAffineTransformIdentity;
    NSRect bounds = [self bounds];

    if ([self isFlipped]) {
        CGAffineTransform flip =
                CGAffineTransformMake(1, 0, 0, -1, 0, bounds.size.height);

        result = CGAffineTransformConcat(flip, result);
    }
    result = CGAffineTransformTranslate(result, -bounds.origin.x,
                                        -bounds.origin.y);

    return result;
}

- (NSRect) calculateVisibleRect {
    if ([self isHiddenOrHasHiddenAncestor])
        return NSZeroRect;

    if ([self superview] == nil)
        return [self bounds];
    else {
        NSRect result = [[self superview] visibleRect];

        result = [self convertRect: result fromView: [self superview]];

        result = NSIntersectionRect(result, [self bounds]);

        return result;
    }
}

static inline void configureLayerGeometry(NSView *self) {
    CALayer *layer = self->_layer;

    if (layer == nil)
        return;

    [CATransaction begin];
    [CATransaction setDisableActions: YES];

    [layer setAnchorPoint: CGPointMake(0, 0)];

    if ([layer superlayer] == nil)
        [layer setPosition: CGPointMake(0, 0)];
    else
        [layer setPosition: self->_frame.origin];

    [layer setBounds: self->_bounds];
    [CATransaction commit];
}

static inline void buildTransformsIfNeeded(NSView *self) {
    if (!self->_validTransforms) {
        self->_transformToWindow = [self createTransformToWindow];
        self->_transformFromWindow =
                CGAffineTransformInvert(self->_transformToWindow);
        self->_transformToLayer = [self createTransformToLayer];
        self->_validTransforms = YES;

        self->_visibleRect = [self calculateVisibleRect];
        configureLayerGeometry(self);
    }
}

- (CGAffineTransform) transformFromWindow {
    buildTransformsIfNeeded(self);

    return _transformFromWindow;
}

- (CGAffineTransform) transformToWindow {
    buildTransformsIfNeeded(self);

    return _transformToWindow;
}

- (CGAffineTransform) transformToLayer {
    buildTransformsIfNeeded(self);

    return _transformToLayer;
}

- (NSRect) frame {
    return _frame;
}

- (CGFloat) frameRotation {
    return _frameRotation;
}

- (CGFloat) frameCenterRotation {
    NSUnimplementedMethod();
    return 0.;
}

- (NSRect) bounds {
    return _bounds;
}

- (CGFloat) boundsRotation {
    return _boundsRotation;
}

- (BOOL) isRotatedFromBase {
    NSUnimplementedMethod();
    return NO;
}

- (BOOL) isRotatedOrScaledFromBase {
    NSUnimplementedMethod();
    return NO;
}

- (void) translateOriginToPoint: (NSPoint) point {
    NSUnimplementedMethod();
}

- (void) rotateByAngle: (CGFloat) angle {
    [self setBoundsRotation: [self boundsRotation] + angle];
}

- (BOOL) postsFrameChangedNotifications {
    return _postsNotificationOnFrameChange;
}

- (BOOL) postsBoundsChangedNotifications {
    return _postsNotificationOnBoundsChange;
}

- (void) scaleUnitSquareToSize: (NSSize) size {
    if (!isfinite(size.width) || !isfinite(size.height) ||
            size.width <= 0 || size.height <= 0)
        [NSException raise: NSInvalidArgumentException
                    format: @"scaleUnitSquareToSize: requires positive, finite dimensions"];

    if (size.width == 1.0 && size.height == 1.0)
        return;

    NSRect bounds = [self bounds];
    bounds.origin.x /= size.width;
    bounds.origin.y /= size.height;
    bounds.size.width /= size.width;
    bounds.size.height /= size.height;
    if (!isfinite(bounds.origin.x) || !isfinite(bounds.origin.y) ||
            !isfinite(bounds.size.width) || !isfinite(bounds.size.height))
        [NSException raise: NSInvalidArgumentException
                    format: @"scaleUnitSquareToSize: produces non-finite bounds"];
    [self setBounds: bounds];
}

- (NSWindow *) window {
    return _window;
}

- (NSView *) superview {
    return _superview;
}

- (BOOL) isDescendantOf: (NSView *) other {
    NSView *check = self;

    do {
        if (check == other)
            return YES;

        check = [check superview];
    } while (check != nil);

    return NO;
}

- (NSView *) ancestorSharedWithView: (NSView *) view {
    NSUnimplementedMethod();
    return nil;
}

- (NSScrollView *) enclosingScrollView {
    id result = [self superview];

    for (; result != nil; result = [result superview])
        if ([result isKindOfClass: [NSScrollView class]])
            return result;

    return nil;
}

- (NSRect) adjustScroll: (NSRect) toRect {
    NSUnimplementedMethod();
    return NSZeroRect;
}

- (NSArray *) subviews {
    return _subviews;
}

- (BOOL) autoresizesSubviews {
    return _autoresizesSubviews;
}

- (NSAutoresizingMaskOptions) autoresizingMask {
    return _autoresizingMask;
}

- (NSFocusRingType) focusRingType {
    return _focusRingType;
}

- (NSInteger) tag {
    return _tag;
}

- (BOOL) isFlipped {
    return NO;
}

- (NSUserInterfaceLayoutDirection) userInterfaceLayoutDirection {
    if (_hasUserInterfaceLayoutDirection)
        return _userInterfaceLayoutDirection;
    return NSApp ? [NSApp userInterfaceLayoutDirection]
                 : NSUserInterfaceLayoutDirectionLeftToRight;
}

- (void) setUserInterfaceLayoutDirection: (NSUserInterfaceLayoutDirection) direction {
    _hasUserInterfaceLayoutDirection = YES;
    _userInterfaceLayoutDirection = direction;
    [self setNeedsLayout: YES];
    [self setNeedsDisplay: YES];
}

- (BOOL) isOpaque {
    return NO;
}

- (BOOL) isDrawingFindIndicator {
    // A find indicator is active only while AppKit paints its transient
    // search highlight. Cocotron has no such painting pass yet.
    return NO;
}

- (CGFloat) alphaValue {
    return _alphaValue;
}

// Applied through the backing layer; views drawn without one ignore it.
- (void) setAlphaValue: (CGFloat) alpha {
    _alphaValue = alpha;
    [_layer setOpacity: alpha];
}

- (int) gState {
    return 0;
}

- (NSRect) visibleRect {
    buildTransformsIfNeeded(self);

    return _visibleRect;
}

- (BOOL) wantsDefaultClipping {
    NSUnimplementedMethod();
    return NO;
}

- (NSBitmapImageRep *) bitmapImageRepForCachingDisplayInRect: (NSRect) rect {
    NSInteger w = MAX(1, (NSInteger) ceil(rect.size.width));
    NSInteger h = MAX(1, (NSInteger) ceil(rect.size.height));
    return [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL
                                                    pixelsWide: w
                                                    pixelsHigh: h
                                                 bitsPerSample: 8
                                               samplesPerPixel: 4
                                                      hasAlpha: YES
                                                      isPlanar: NO
                                                colorSpaceName: NSCalibratedRGBColorSpace
                                                   bytesPerRow: 0
                                                  bitsPerPixel: 0] autorelease];
}

- (void) cacheDisplayInRect: (NSRect) rect
           toBitmapImageRep: (NSBitmapImageRep *) imageRep
{
    if (imageRep == nil || NSIsEmptyRect(rect))
        return;
    NSGraphicsContext *ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep: imageRep];
    if (ctx == nil)
        return;
    [self displayRectIgnoringOpacity: rect inContext: ctx];
}

- (BOOL) isHidden {
    return _isHidden;
}

- (BOOL) isHiddenOrHasHiddenAncestor {
    return _isHidden || [_superview isHiddenOrHasHiddenAncestor];
}

- (void) setHidden: (BOOL) flag {
    flag = flag ? YES : NO;

    if (_isHidden != flag) {
        viewHierarchyGeneration++;
        invalidateTransform(self);
        if ((_isHidden = flag)) {
            id view = [_window firstResponder];

            if ([view isKindOfClass: [NSView class]])
                for (; view; view = [view superview]) {
                    if (self == view) {
                        [_window makeFirstResponder: [self nextValidKeyView]];
                        break;
                    }
                }
        }

        [self _updateLayerVisibility];
        [[self superview] setNeedsDisplay: YES];

        if (_isHidden)
            [self viewDidHide];
        else
            [self viewDidUnhide];
    }
}

- (void) viewDidHide {
    // do nothing?
}

- (void) viewDidUnhide {
    // do nothing?
}

- (BOOL) canBecomeKeyView {
    return [self acceptsFirstResponder] && ![self isHiddenOrHasHiddenAncestor];
}

// Cocoa does that for views, despite the "The default implementation returns
// NO" from the documentation
- (BOOL) needsPanelToBecomeKey {
    return [self acceptsFirstResponder];
}

- (NSView *) nextKeyView {
    [_window _flushKeyViewLoop];
    return _nextKeyView;
}

- (NSView *) nextValidKeyView {
    NSView *result = [self nextKeyView];

    while (result != nil && ![result canBecomeKeyView]) {
        // prevent an infinite loop
        if (result == self)
            return nil;

        result = [result nextKeyView];
    }

    return result;
}

- (NSView *) previousKeyView {
    [_window _flushKeyViewLoop];
    return _previousKeyView;
}

- (NSView *) previousValidKeyView {
    NSView *result = [self previousKeyView];

    while (result != nil && ![result canBecomeKeyView]) {
        // prevent an infinite loop
        if (result == self)
            return nil;
        result = [result previousKeyView];
    }

    return result;
}

- (NSMenu *) menu {
    return _menu;
}

- (NSMenu *) menuForEvent: (NSEvent *) event {
    NSMenu *result = [self menu];

    if (result == nil) {
        result = [[self class] defaultMenu];

        if (result) {
            NSArray *itemArray = [result itemArray];
            int i, count = [itemArray count];
            for (i = 0; i < count; i++) {
                NSMenuItem *item = [itemArray objectAtIndex: i];
                [item setTarget: self];
            }
        }
    }

    return result;
}

- (NSMenuItem *) enclosingMenuItem {
    NSUnimplementedMethod();
    return nil;
}

- (NSString *) toolTip {
    NSUInteger i, count = [_trackingAreas count];
    NSString *toolTip = nil;

    // In case there's more than one ToolTip the behavior
    // is undocumented. Return the first one.
    for (i = 0; i < count; i++) {
        NSTrackingArea *area = [_trackingAreas objectAtIndex: i];

        if ([area _isToolTip] == YES) {
            toolTip = [area owner];
            break;
        }
    }

    return toolTip;
}

- viewWithTag: (NSInteger) tag {
    int i, count = [_subviews count];

    if (_tag == tag)
        return self;

    for (i = 0; i < count; i++) {
        NSView *view = [[_subviews objectAtIndex: i] viewWithTag: tag];

        if (view != nil)
            return view;
    }

    return nil;
}

- (NSView *) hitTest: (NSPoint) point {
    if (_isHidden) {
        return nil;
    }

    point = [self convertPoint: point fromView: [self superview]];

    if (NSMouseInRect(point, [self visibleRect], [self isFlipped]) == NO) {
        return nil;
    } else {
        // Subviews are ordered back to front so we need to go
        // front to back in order to hit test correctly.
        NSArray *subviews = [self subviews];
        int count = [subviews count];

        while (--count >= 0) {
            NSView *check = [subviews objectAtIndex: count];
            NSView *hit = [check hitTest: point];

            if (hit != nil) {
                return hit;
            }
        }
    }
    return self;
}

- (NSPoint) convertPoint: (NSPoint) point fromView: (NSView *) viewOrNil {
    NSView *fromView =
            (viewOrNil != nil) ? viewOrNil : [[self window] _backgroundView];
    CGAffineTransform toWindow = [fromView transformToWindow];
    CGAffineTransform fromWindow = [self transformFromWindow];

    return CGPointApplyAffineTransform(
            CGPointApplyAffineTransform(point, toWindow), fromWindow);
}

- (NSPoint) convertPoint: (NSPoint) point toView: (NSView *) viewOrNil {
    NSView *toView =
            (viewOrNil != nil) ? viewOrNil : [[self window] _backgroundView];
    CGAffineTransform toWindow = [self transformToWindow];
    CGAffineTransform fromWindow = [toView transformFromWindow];

    return CGPointApplyAffineTransform(
            CGPointApplyAffineTransform(point, toWindow), fromWindow);
}

- (NSSize) convertSize: (NSSize) size fromView: (NSView *) viewOrNil {
    NSView *fromView =
            (viewOrNil != nil) ? viewOrNil : [[self window] _backgroundView];
    CGAffineTransform toWindow = [fromView transformToWindow];
    CGAffineTransform fromWindow = [self transformFromWindow];

    return CGSizeApplyAffineTransform(
            CGSizeApplyAffineTransform(size, toWindow), fromWindow);
}

- (NSSize) convertSize: (NSSize) size toView: (NSView *) viewOrNil {
    NSView *toView =
            (viewOrNil != nil) ? viewOrNil : [[self window] _backgroundView];
    CGAffineTransform toWindow = [self transformToWindow];
    CGAffineTransform fromWindow = [toView transformFromWindow];

    return CGSizeApplyAffineTransform(
            CGSizeApplyAffineTransform(size, toWindow), fromWindow);
}

- (NSRect) convertRect: (NSRect) rect fromView: (NSView *) viewOrNil {
    NSView *fromView =
            (viewOrNil != nil) ? viewOrNil : [[self window] _backgroundView];
    CGAffineTransform toWindow = [fromView transformToWindow];
    CGAffineTransform fromWindow = [self transformFromWindow];
    NSPoint point1 = rect.origin;
    NSPoint point2 = NSMakePoint(NSMaxX(rect), NSMaxY(rect));

    point1 = CGPointApplyAffineTransform(
            CGPointApplyAffineTransform(point1, toWindow), fromWindow);
    point2 = CGPointApplyAffineTransform(
            CGPointApplyAffineTransform(point2, toWindow), fromWindow);
    if (point2.y < point1.y) {
        CGFloat temp = point2.y;
        point2.y = point1.y;
        point1.y = temp;
    }

    return NSMakeRect(point1.x, point1.y, point2.x - point1.x,
                      point2.y - point1.y);
}

- (NSRect) convertRect: (NSRect) rect toView: (NSView *) viewOrNil {
    NSView *toView =
            (viewOrNil != nil) ? viewOrNil : [[self window] _backgroundView];
    CGAffineTransform toWindow = [self transformToWindow];
    CGAffineTransform fromWindow = [toView transformFromWindow];
    NSPoint point1 = rect.origin;
    NSPoint point2 = NSMakePoint(NSMaxX(rect), NSMaxY(rect));

    point1 = CGPointApplyAffineTransform(
            CGPointApplyAffineTransform(point1, toWindow), fromWindow);
    point2 = CGPointApplyAffineTransform(
            CGPointApplyAffineTransform(point2, toWindow), fromWindow);
    if (point2.y < point1.y) {
        CGFloat temp = point2.y;
        point2.y = point1.y;
        point1.y = temp;
    }

    return NSMakeRect(point1.x, point1.y, point2.x - point1.x,
                      point2.y - point1.y);
}

- (NSRect) centerScanRect: (NSRect) rect {
    CGFloat minx = floor(NSMinX(rect) + 0.5);
    CGFloat miny = floor(NSMinY(rect) + 0.5);
    CGFloat maxx = floor(NSMaxX(rect) + 0.5);
    CGFloat maxy = floor(NSMaxY(rect) + 0.5);

    return NSMakeRect(minx, miny, maxx - minx, maxy - miny);
}

// inwardBit is the axis option's NSAlign...Inward bit; Outward and Nearest are 8 and 16 bits higher.
static CGFloat alignValue(CGFloat value, NSAlignmentOptions options,
                          NSAlignmentOptions inwardBit, BOOL isMinEdge)
{
    if (options & (inwardBit << 16))
        return round(value);
    if (options & inwardBit)
        return isMinEdge ? ceil(value) : floor(value);
    if (options & (inwardBit << 8))
        return isMinEdge ? floor(value) : ceil(value);
    return value;
}

static void alignAxis(CGFloat *origin, CGFloat *length, NSAlignmentOptions options,
                      NSAlignmentOptions minBit, NSAlignmentOptions maxBit,
                      NSAlignmentOptions sizeBit)
{
    const NSAlignmentOptions anyForm = 1 | (1 << 8) | (1 << 16);
    CGFloat min = alignValue(*origin, options, minBit, YES);
    CGFloat max = alignValue(*origin + *length, options, maxBit, NO);
    if (options & (sizeBit * anyForm)) {
        CGFloat size = alignValue(*length, options, sizeBit, NO);
        if ((options & (maxBit * anyForm)) && !(options & (minBit * anyForm)))
            min = max - size;
        else
            max = min + size;
    }
    *origin = min;
    *length = max - min;
}

// Cocotron's backing store has one pixel per point in window coordinates. Without a window
// there is no backing store, so align in view coordinates.
- (NSRect) backingAlignedRect: (NSRect) rect options: (NSAlignmentOptions) options {
    BOOL inWindow = ([self window] != nil);
    NSRect base = inWindow ? [self convertRect: rect toView: nil] : rect;
    // A flipped view's min-Y edge is the max-Y edge in window coordinates.
    BOOL swapY = inWindow && [self isFlipped];
    alignAxis(&base.origin.x, &base.size.width, options, NSAlignMinXInward,
              NSAlignMaxXInward, NSAlignWidthInward);
    alignAxis(&base.origin.y, &base.size.height, options,
              swapY ? NSAlignMaxYInward : NSAlignMinYInward,
              swapY ? NSAlignMinYInward : NSAlignMaxYInward, NSAlignHeightInward);
    return inWindow ? [self convertRect: base fromView: nil] : base;
}

- (NSString *) accessibilityTitle {
    return _accessibilityTitle;
}

- (void) setAccessibilityTitle: (NSString *) title {
    title = [title copy];
    [_accessibilityTitle release];
    _accessibilityTitle = title;
}

- (void) setFrame: (NSRect) frame {
    // Cocoa does not post the notification if the frames are equal
    // Possible that resizeSubviewsWithOldSize is not called if the sizes are
    // equal
    if (NSEqualRects(_frame, frame))
        return;
    viewHierarchyGeneration++;

    NSSize oldSize = _bounds.size;

    if (_bounds.size.width == 0 || _bounds.size.height == 0) {
        // No valid current bounds value - just update it to use the frame size
        _bounds.size = frame.size;
    } else {
        // Get the bounds->frame transform
        CGAffineTransform transform = concatViewTransform(
                CGAffineTransformIdentity, self, nil, YES, NO);
        // ... and invert it so we can get the new bounds size from the new
        // frame size
        transform = CGAffineTransformInvert(transform);

        _bounds.size = CGSizeApplyAffineTransform(frame.size, transform);
    }
    _frame = frame;
    [self _markNeedsLayout];

    [_window invalidateCursorRectsForView: self]; // this also invalidates
                                                  // tracking areas

    if (_autoresizesSubviews) {
        [self resizeSubviewsWithOldSize: oldSize];
    }

    NSRect layerFrame = _frame;

    if (_superview != nil)
        layerFrame = [_superview convertRect: layerFrame toView: nil];

    [_layerContext setFrame: layerFrame];
    configureLayerGeometry(self);

    invalidateTransform(self);

    if (_postsNotificationOnFrameChange)
        [[NSNotificationCenter defaultCenter]
                postNotificationName: NSViewFrameDidChangeNotification
                              object: self];
}

- (void) setFrameSize: (NSSize) size {
    NSRect frame = _frame;

    frame.size = size;
    [self setFrame: frame];
}

- (void) setFrameOrigin: (NSPoint) origin {
    NSRect frame = [self frame];

    frame.origin = origin;
    [self setFrame: frame];
}

- (void) setFrameRotation: (CGFloat) angle {
    NSUnimplementedMethod();
}

- (void) setFrameCenterRotation: (CGFloat) angle {
    NSUnimplementedMethod();
}

- (void) setBounds: (NSRect) bounds {
    if (!NSEqualRects(bounds, _bounds)) {
        _bounds = bounds;
        invalidateTransform(self);

        [_window invalidateCursorRectsForView: self]; // this also invalidates
                                                      // tracking areas

        if (_postsNotificationOnBoundsChange)
            [[NSNotificationCenter defaultCenter]
                    postNotificationName: NSViewBoundsDidChangeNotification
                                  object: self];
    }
}

- (void) setBoundsSize: (NSSize) size {
    NSRect bounds = [self bounds];

    bounds.size = size;

    [self setBounds: bounds];
}

- (void) setBoundsOrigin: (NSPoint) origin {
    NSRect bounds = [self bounds];

    bounds.origin = origin;

    [self setBounds: bounds];
}

- (void) setBoundsRotation: (CGFloat) angle {
    NSUnimplementedMethod();
}

- (void) setPostsFrameChangedNotifications: (BOOL) flag {
    _postsNotificationOnFrameChange = flag;
}

- (void) setPostsBoundsChangedNotifications: (BOOL) flag {
    _postsNotificationOnBoundsChange = flag;
}

static const char NSViewViewControllerKey;

- (void) _setWindow: (NSWindow *) window {
    if (_window != window) {
        NSWindow *oldWindow = _window;
        id viewController = objc_getAssociatedObject(self, &NSViewViewControllerKey);
        BOOL windowRecalulatesKeyViewLoop =
                [window autorecalculatesKeyViewLoop];
        if (windowRecalulatesKeyViewLoop)
            [self setNextKeyView: nil];

        if (oldWindow == nil && window != nil && [viewController respondsToSelector: @selector(viewWillAppear)])
            [viewController viewWillAppear];
        else if (oldWindow != nil && window == nil && [viewController respondsToSelector: @selector(viewWillDisappear)])
            [viewController viewWillDisappear];

        [self viewWillMoveToWindow: window];

        _window = window;

        if (_layerContext && _window == nil) {
            [self _removeLayerFromSuperlayer];
        } else if (_layerContext) {
            [_layerContext setSubwindow: [_window _createSubWindowWithFrame: [self frame]]];
            [self _updateLayerVisibility];
        } else if (_layer != nil && _window != nil) {
            [self _addLayerToSuperlayer];
        }

        [_subviews makeObjectsPerformSelector: _cmd withObject: window];
        _validTrackingAreas = NO;
        [_window invalidateCursorRectsForView: self]; // this also invalidates
                                                      // tracking areas

        if (windowRecalulatesKeyViewLoop)
            [_window _scheduleKeyViewLoopRecalculation];

        [self viewDidMoveToWindow];

        viewController = objc_getAssociatedObject(self, &NSViewViewControllerKey);
        if (oldWindow == nil && window != nil && [viewController respondsToSelector: @selector(viewDidAppear)])
            [viewController viewDidAppear];
        else if (oldWindow != nil && window == nil && [viewController respondsToSelector: @selector(viewDidDisappear)])
            [viewController viewDidDisappear];
    }
}

- (void) _setSuperview: superview {
    if (_superview == superview)
        return;
    viewHierarchyGeneration++;
    if (_layer != nil)
        [self _removeLayerFromSuperlayer];
    _superview = superview;
    // A view whose constraints changed while it had no superview (a nib's view) brings that to the hierarchy it joins.
    if (_superview != nil && (_needsLayout || _needsUpdateConstraints))
        [self _markNeedsLayout];
    [self _updateLayerVisibility];
    if (_layer != nil && _superview != nil)
        [self _addLayerToSuperlayer];

    [_window invalidateCursorRectsForView: self]; // this also invalidates
                                                  // tracking areas

    [self _darlingUpdateNextResponder];
}

// A view controller sits in the responder chain between its view and the view's superview (documented since OS X 10.10), so an
// action an app defines on a view controller reaches it from the controller's views. The controller is not retained here.
- (void) _darlingUpdateNextResponder {
    NSResponder *controller = objc_getAssociatedObject(self, &NSViewViewControllerKey);
    if (controller == nil) {
        [self setNextResponder: _superview];
        return;
    }
    [controller setNextResponder: _superview];
    [self setNextResponder: controller];
}

- (void) _darlingSetViewController: (NSResponder *) controller {
    objc_setAssociatedObject(self, &NSViewViewControllerKey, controller, OBJC_ASSOCIATION_ASSIGN);
    [self _darlingUpdateNextResponder];
}

- (void) _darlingClearViewController: (NSResponder *) controller {
    if (objc_getAssociatedObject(self, &NSViewViewControllerKey) == controller)
        [self _darlingSetViewController: nil];
}

- (void) _insertSubview: (NSView *) view atIndex: (NSInteger) index {

    [view retain];
    if ([view superview] == self)
        [_subviews removeObjectIdenticalTo: view];
    else {
        [view removeFromSuperview];

        [view _setWindow: _window];

        [view viewWillMoveToSuperview: self];
        [view _setSuperview: self];
    }

    if (index == NSNotFound)
        [_subviews addObject: view];
    else
        [_subviews insertObject: view atIndex: index];
    [view release];

    invalidateTransform(view);

    [self setNeedsDisplayInRect: [view frame]];

    [view viewDidMoveToSuperview];

    if (_wantsLayer)
        [view setWantsLayer: YES];
}

- (void) addSubview: (NSView *) view {
    if (view == nil) // yes, this is silently ignored
        return;

    [self _insertSubview: view atIndex: NSNotFound];
}

- (void) addSubview: (NSView *) view
         positioned: (NSWindowOrderingMode) ordering
         relativeTo: (NSView *) relativeTo
{
    NSUInteger index = [_subviews indexOfObjectIdenticalTo: relativeTo];

    if (index == NSNotFound)
        index = (ordering == NSWindowBelow) ? 0 : NSNotFound;
    else
        index = (ordering == NSWindowBelow)
                        ? index
                        : ((index + 1 == [_subviews count]) ? NSNotFound
                                                            : index + 1);

    [self _insertSubview: view atIndex: index];
}

- (void) replaceSubview: (NSView *) oldView with: (NSView *) newView {
    NSUInteger index = [_subviews indexOfObjectIdenticalTo: oldView];

    [oldView retain];
    [oldView removeFromSuperview];
    [self _insertSubview: newView atIndex: index];
    [oldView release];
}

- (void) setSubviews: (NSArray *) array {
    // This method marks as needing display per doc.s

    while ([_subviews count])
        [[_subviews lastObject] removeFromSuperview];

    for (NSView *view in array) {
        [self addSubview: view];
        [view setNeedsDisplay: YES];
    }
}

- (void) sortSubviewsUsingFunction:
                 (NSComparisonResult (*)(id, id, void *)) compareFunction
                           context: (void *) context
{
    NSUnimplementedMethod();
}

- (void) didAddSubview: (NSView *) subview {
    NSUnimplementedMethod();
}

- (void) willRemoveSubview: (NSView *) subview {
    NSUnimplementedMethod();
}

- (void) setAutoresizesSubviews: (BOOL) flag {
    _autoresizesSubviews = flag;
}

- (void) setAutoresizingMask: (NSAutoresizingMaskOptions) mask {
    _autoresizingMask = mask;
}

- (void) setFocusRingType: (NSFocusRingType) value {
    _focusRingType = value;
    [self setNeedsDisplay: YES];
}

- (void) setTag: (NSInteger) tag {
    _tag = tag;
}

- (void) _setPreviousKeyView: (NSView *) previous {
    _previousKeyView = previous;
}

- (void) setNextKeyView: (NSView *) next {
    if (next)
        [next _setPreviousKeyView: self];
    else
        [_nextKeyView _setPreviousKeyView: nil];

    _nextKeyView = next;
}

- (BOOL) acceptsFirstMouse: (NSEvent *) event {
    NSUnimplementedMethod();
    return NO;
}

- (BOOL) acceptsTouchEvents {
    NSUnimplementedMethod();
    return NO;
}

- (void) setAcceptsTouchEvents: (BOOL) accepts {
    NSUnimplementedMethod();
}

- (BOOL) wantsRestingTouches {
    NSUnimplementedMethod();
    return NO;
}

- (void) setWantsRestingTouches: (BOOL) wants {
    NSUnimplementedMethod();
}

- (void) setToolTip: (NSString *) string {
    [self removeAllToolTips];
    if (string != nil && ![string isEqualToString: @""])
        [self addToolTipRect: [self bounds] owner: string userData: NULL];
}

- (NSToolTipTag) addToolTipRect: (NSRect) rect
                          owner: object
                       userData: (void *) userData
{
    NSTrackingArea *area = nil;

    area = [[NSTrackingArea alloc] _initWithRect: rect
                                         options: 0
                                           owner: object
                                        userData: userData
                                  retainUserData: NO
                                       isToolTip: YES
                                        isLegacy: NO];
    [_trackingAreas addObject: area];
    [area release];

    [self _trackingAreasChanged];

    return area;
}

- (void) removeToolTip: (NSToolTipTag) tag {
    [self removeTrackingArea: tag];
}

- (void) removeAllToolTips {
    NSInteger count = [_trackingAreas count];

    while (--count >= 0) {
        if ([[_trackingAreas objectAtIndex: count] _isToolTip] == YES)
            [_trackingAreas removeObjectAtIndex: count];
    }

    [self _trackingAreasChanged];
}

- (BOOL) displaysTooltips {
    return YES;
}

- (void) setDisplaysTooltips: (BOOL) flag {
}

- (void) addCursorRect: (NSRect) rect cursor: (NSCursor *) cursor {
    NSCursorRect *cursorRect = [[NSCursorRect alloc] initWithCursor: cursor];
    NSTrackingArea *area = nil;

    area = [[NSTrackingArea alloc]
             _initWithRect: rect
                   options: NSTrackingCursorUpdate | NSTrackingActiveInKeyWindow
                     owner: cursorRect
                  userData: NULL
            retainUserData: NO
                 isToolTip: NO
                  isLegacy: YES];
    [_trackingAreas addObject: area];
    [area release];
    [cursorRect release];

    [self _trackingAreasChanged];
}

- (void) removeCursorRect: (NSRect) rect cursor: (NSCursor *) cursor {
    NSInteger count = [_trackingAreas count];

    while (--count >= 0) {
        NSTrackingArea *area = [_trackingAreas objectAtIndex: count];
        NSObject *candidate = [area owner];

        if ([area _isLegacy] == YES &&
            [candidate isKindOfClass: [NSCursorRect class]] == YES &&
            [(NSCursorRect *) candidate cursor] == cursor) {
            [_trackingAreas removeObjectAtIndex: count];
            break;
        }
    }

    [self _trackingAreasChanged];
}

- (void) discardCursorRects {
    NSInteger count = [_trackingAreas count];

    while (--count >= 0) {
        NSTrackingArea *area = [_trackingAreas objectAtIndex: count];

        if ([area _isLegacy] == YES &&
            ([area options] & NSTrackingCursorUpdate)) {
            [_trackingAreas removeObjectAtIndex: count];
        }
    }

    [[self subviews] makeObjectsPerformSelector: _cmd];

    [self _trackingAreasChanged];
}

- (void) resetCursorRects {
    // do nothing
}

- (void) _collectTrackingAreasForWindowInto: (NSMutableArray *) collector {
    if (_isHidden == NO) {
        NSUInteger i, count;

        if (!_validTrackingAreas) {
            /* We don't clear the tracking areas, they are managed by the view
             * with add/remove
             */
            [self updateTrackingAreas];
            _validTrackingAreas = YES;
        }

        count = [_trackingAreas count];
        for (i = 0; i < count; i++) {
            NSTrackingArea *area = [_trackingAreas objectAtIndex: i];
            NSRect rectOfInterest;

            rectOfInterest = NSIntersectionRect([area rect], [self bounds]);

            if (rectOfInterest.size.width > 0. &&
                rectOfInterest.size.height > 0.) {
                [area _setView: self];

                [area _setRectInWindow: [self convertRect: rectOfInterest
                                                   toView: nil]];

                [collector addObject: [_trackingAreas objectAtIndex: i]];
            }
        }

        NSArray *subviews = [self subviews];
        // Collect subviews' areas _after_ collecting our own.
        count = [subviews count];
        for (i = 0; i < count; i++)
            [(NSView *) [subviews objectAtIndex: i]
                    _collectTrackingAreasForWindowInto: collector];
    }
}

- (NSArray *) trackingAreas {
    return _trackingAreas;
}

- (void) _trackingAreasChanged {
    [[self window] _invalidateTrackingAreas];
}

- (void) addTrackingArea: (NSTrackingArea *) trackingArea {
    [_trackingAreas addObject: trackingArea];
    [self _trackingAreasChanged];
}

- (void) removeTrackingArea: (NSTrackingArea *) trackingArea {
    [_trackingAreas removeObjectIdenticalTo: trackingArea];
    [self _trackingAreasChanged];
}

- (void) updateTrackingAreas {
    [self _trackingAreasChanged];
}

- (NSTrackingRectTag) addTrackingRect: (NSRect) rect
                                owner: owner
                             userData: (void *) userData
                         assumeInside: (BOOL) assumeInside
{
    NSTrackingAreaOptions options =
            NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways;
    NSTrackingArea *area = nil;

    if (assumeInside == YES)
        options |= NSTrackingAssumeInside;

    area = [[NSTrackingArea alloc] _initWithRect: rect
                                         options: options
                                           owner: owner
                                        userData: NULL
                                  retainUserData: NO
                                       isToolTip: NO
                                        isLegacy: NO];
    [_trackingAreas addObject: area];
    [area release];

    [self _trackingAreasChanged];

    return area;
}

- (void) removeTrackingRect: (NSTrackingRectTag) tag {
    [self removeTrackingArea: tag];
}

- (NSTextInputContext *) inputContext {
    return [[[NSTextInputContext alloc] initWithClient: (id)self] autorelease];
}

- (void) registerForDraggedTypes: (NSArray *) types {
    types = [types copy];
    [_draggedTypes release];
    _draggedTypes = types;
}

- (void) unregisterDraggedTypes {
    [_draggedTypes release];
    _draggedTypes = nil;
}

- (NSArray *) registeredDraggedTypes {
    return _draggedTypes;
}

- (void) _deepResignFirstResponder {
    if ([_window firstResponder] == self)
        [_window makeFirstResponder: nil];

    [[self subviews] makeObjectsPerformSelector: _cmd];
}

- (void) removeFromSuperview {
    [[self retain] autorelease];
    [_superview setNeedsDisplayInRect: [self frame]];
    [self removeFromSuperviewWithoutNeedingDisplay];
}

- (void) _removeViewWithoutDisplay: (NSView *) view {
    [_subviews removeObjectIdenticalTo: view];
}

- (void) removeFromSuperviewWithoutNeedingDisplay {
    [[self retain] autorelease];
    NSView *removeFrom = [_superview retain];
    NSWindow *window = [[self window] retain];

    for (NSView *ancestor = _superview; ancestor != nil; ancestor = [ancestor superview]) {
        NSArray *constraints = [[ancestor constraints] copy];
        for (NSLayoutConstraint *constraint in constraints) {
            id first = [constraint firstItem], second = [constraint secondItem];
            if (([first isKindOfClass:[NSView class]] && [first isDescendantOf:self]) ||
                ([second isKindOfClass:[NSView class]] && [second isDescendantOf:self]))
                [constraint setActive:NO];
        }
        [constraints release];
    }

    [self _deepResignFirstResponder];
    [self _setSuperview: nil];
    [self _setWindow: nil];

    [removeFrom _removeViewWithoutDisplay: self];
    [window _invalidateTrackingAreas];
    [window release];
    [removeFrom release];
}

- (void) viewWillMoveToSuperview: (NSView *) view {
    // Intentionally empty.
}

- (void) viewDidMoveToSuperview {
    // Intentionally empty.
}

- (void) viewDidChangeBackingProperties {
}

- (void) viewDidChangeEffectiveAppearance {
}

- (void) viewWillMoveToWindow: (NSWindow *) window {
    // Intentionally empty.
}

- (void) viewDidMoveToWindow {
    // Default implementation does nothing
}

- (BOOL) shouldDelayWindowOrderingForEvent: (NSEvent *) event {
    NSUnimplementedMethod();
    return NO;
}

- (void) resizeSubviewsWithOldSize: (NSSize) oldSize {
    int i, count = [_subviews count];

    for (i = 0; i < count; i++)
        [[_subviews objectAtIndex: i] resizeWithOldSuperviewSize: oldSize];
}

static BOOL resizeAxis(CGFloat *origin, CGFloat *size, CGFloat oldSuperSize,
                       CGFloat newSuperSize, BOOL minFlex, BOOL sizeFlex,
                       BOOL maxFlex)
{
    CGFloat delta = newSuperSize - oldSuperSize;
    if (delta == 0 || (!minFlex && !sizeFlex && !maxFlex))
        return NO;

    CGFloat minMargin = fmax(0.0, *origin);
    CGFloat extent = fmax(0.0, *size);
    CGFloat maxMargin = fmax(0.0, oldSuperSize - (*origin + *size));
    CGFloat flex = (minFlex ? minMargin : 0.0) +
                   (sizeFlex ? extent : 0.0) +
                   (maxFlex ? maxMargin : 0.0);

    if (flex > 0.0) {
        if (minFlex)
            *origin += delta * (minMargin / flex);
        if (sizeFlex)
            *size = fmax(0.0, *size + delta * (extent / flex));
        return minFlex || sizeFlex;
    }

    if (sizeFlex && !minFlex) {
        *size = fmax(0.0, *size + delta);
        return YES;
    }

    int count = (minFlex ? 1 : 0) + (sizeFlex ? 1 : 0) + (maxFlex ? 1 : 0);
    CGFloat share = delta / count;
    if (minFlex)
        *origin += share;
    if (sizeFlex)
        *size = fmax(0.0, *size + share);
    return minFlex || sizeFlex;
}

- (void) resizeWithOldSuperviewSize: (NSSize) oldSize {
    NSRect superFrame = [_superview frame];
    NSRect frame = [self frame];
    BOOL xChanged = resizeAxis(
            &frame.origin.x, &frame.size.width, oldSize.width,
            superFrame.size.width,
            (_autoresizingMask & NSViewMinXMargin) != 0,
            (_autoresizingMask & NSViewWidthSizable) != 0,
            (_autoresizingMask & NSViewMaxXMargin) != 0);
    BOOL yChanged = resizeAxis(
            &frame.origin.y, &frame.size.height, oldSize.height,
            superFrame.size.height,
            (_autoresizingMask & NSViewMinYMargin) != 0,
            (_autoresizingMask & NSViewHeightSizable) != 0,
            (_autoresizingMask & NSViewMaxYMargin) != 0);

    if (xChanged || yChanged)
        [self setFrame: frame];
}

- (BOOL) inLiveResize {
    return _inLiveResize;
}

- (BOOL) preservesContentDuringLiveResize {
    NSUnimplementedMethod();
    return NO;
}

- (NSRect) rectPreservedDuringLiveResize {
    NSUnimplementedMethod();
    return NSZeroRect;
}

- (void) viewWillStartLiveResize {
    _inLiveResize = YES;
    [_subviews makeObjectsPerformSelector: _cmd];
}

- (void) viewDidEndLiveResize {
    _inLiveResize = NO;
    [_subviews makeObjectsPerformSelector: _cmd];
}

- (void) _startLiveResizeAsTopLevel {
    [self viewWillStartLiveResize];
}

- (void) _endLiveResizeAsTopLevel {
    [self viewDidEndLiveResize];
}

- (BOOL) enterFullScreenMode: (NSScreen *) screen
                 withOptions: (NSDictionary *) options
{
    NSUnimplementedMethod();
    return NO;
}

- (BOOL) isInFullScreenMode {
    // dont issue warning
    return NO;
}

- (void) exitFullScreenModeWithOptions: (NSDictionary *) options {
    NSUnimplementedMethod();
}

- (NSClipView *) _enclosingClipView {
    id result = [self superview];

    for (; result != nil; result = [result superview])
        if ([result isKindOfClass: [NSClipView class]])
            return result;

    return nil;
}

- (void) scrollPoint: (NSPoint) point {
    NSClipView *clipView = [self _enclosingClipView];

    if (clipView != nil) {
        NSPoint origin = [self convertPoint: point toView: clipView];

        [clipView scrollToPoint: origin];
    }
}

- (BOOL) scrollRectToVisible: (NSRect) rect {
    NSClipView *clipView = [self _enclosingClipView];
    NSView *documentView = [clipView documentView];
    // Current the document view visible rect in document view space
    NSRect vRect = [clipView documentVisibleRect];
    // Convert what we want in the document view space
    rect = [documentView convertRect: rect fromView: self];

    // Do the minimal amount of scrolling to show the rect

    // Missing amount on the four directions
    CGFloat missingLeft = NSMinX(vRect) - NSMinX(rect);
    CGFloat missingRight = NSMaxX(rect) - NSMaxX(vRect);

    CGFloat missingTop = NSMinY(vRect) - NSMinY(rect);
    CGFloat missingBottom = NSMaxY(rect) - NSMaxY(vRect);

    CGFloat dx = 0.;
    CGFloat dy = 0.;

    if (missingLeft * missingRight < 0) {
        // We need to scroll in one direction - no need to scroll if we're
        // missing bits both ways or if everything is visible

        // Let's do the minimal amount of scrolling
        if (fabs(missingLeft) < fabs(missingRight)) {
            dx = -missingLeft;
        } else {
            dx = missingRight;
        }
    }

    if (missingTop * missingBottom < 0) {
        // We need to scroll in one direction - no need to scroll if we're
        // missing bits both ways or if everything is visible

        // Let's do the minimal amount of scrolling
        if (fabs(missingTop) < fabs(missingBottom)) {
            dy = -missingTop;
        } else {
            dy = missingBottom;
        }
    }
    if (dx != 0 || dy != 0) {
        NSPoint pt = vRect.origin;
        pt.x += dx;
        pt.y += dy;
        pt = [documentView convertPoint: pt toView: clipView];
        [clipView scrollToPoint: pt];
        return YES;
    }
    return NO;
}

- (void) scrollClipView: (NSClipView *) clipView toPoint: (NSPoint) newOrigin {
    NSUnimplementedMethod();
}

- (BOOL) mouse: (NSPoint) point inRect: (NSRect) rect {
    return NSMouseInRect(point, rect, [self isFlipped]);
}

- (void) reflectScrolledClipView: (NSClipView *) view {
    NSUnimplementedMethod();
}

- (void) allocateGState {
    // unimplemented
}

- (void) releaseGState {
    // unimplemented
}

- (void) setUpGState {
    // do nothing
}

- (void) renewGState {
    // do nothing
}

- (BOOL) wantsLayer {
    return _wantsLayer;
}

- (CALayer *) layer {
    return _layer;
}

+ (Class) layerClass {
    return [NSViewBackingLayer class];
}

- (CALayer *) makeBackingLayer {
    CALayer *layer = [[[[[self class] layerClass] alloc] init] autorelease];
    // LOCAL EXPERIMENT, never for upstream. QUIRK: the backing layer's delegate is its view, as it is on macOS for a
    // layer-backed view (documented for NSView's backing layer: the view is the delegate). SwiftUI reads it back.
    // Evidence: inference (weakest tier); nothing observed. Test: tests/appkit-view-backing-layer-delegate.m
    if ([layer delegate] == nil)
        [layer setDelegate: (id) self];
    return layer;
}

- (void) _removeLayerFromSuperlayer {
    [_layer removeFromSuperlayer];
    [_layerContext invalidate];
    [_layerContext release];
    _layerContext = nil;
}

// Native root-layer windows must follow the view tree as well as CALayer.
- (void) _updateLayerVisibility {
    BOOL hidden = [self isHiddenOrHasHiddenAncestor];
    [_layer setHidden: hidden];
    [_layerContext setHidden: hidden];
    for (NSView *child in _subviews)
        [child _updateLayerVisibility];
}

- (void) _createLayerContextIfNeeded {
    if (_layerContext == nil && [_superview layer] == nil && _window != nil) {
        _layerContext = [[CALayerContext alloc] initWithFrame: [self frame]];
        [_layerContext setLayer: _layer];
        if (_window) {
            [_layerContext setSubwindow: [_window _createSubWindowWithFrame: [self frame]]];
            [self _updateLayerVisibility];
        }
    }
}

- (void) _addLayerToSuperlayer {
    if (_layer == nil) {
        return;
    }
    CALayer *superlayer = [_superview layer];
    if (superlayer != nil) {
        if ([_layer superlayer] != superlayer || _layerContext != nil) {
            [self _removeLayerFromSuperlayer];
            [superlayer addSublayer: _layer];
        }
    } else {
        [self _createLayerContextIfNeeded];
    }
}

/*
  When turning off layering, we only turn off layers below us which did not want
  a layer Layers which did want a layer are not touched, nor are their children.
 */
- (void) _removeLayerBackedViewsFromTree {
    if (_wantsLayer) {
        [_layer removeFromSuperlayer];
        [self _createLayerContextIfNeeded];
    } else {
        [self _removeLayerFromSuperlayer];

        // A backing layer is removed regardless of whether it was set
        // implicitly or explicitly The distinction appears to be based on the
        // layers class, not how it was set (host vs. backing)
        if ([_layer isKindOfClass: [NSViewBackingLayer class]]) {
            [_layer release];
            _layer = nil;
        }

        [_subviews makeObjectsPerformSelector: _cmd];
    }
}

- (void) _createLayersInTreeIfNeeded {
    if (!NSViewLayersEnabled)
        return;

    if (_layer == nil) {
        _layer = [[self makeBackingLayer] retain];
        [_layer setOpacity: _alphaValue];
        configureLayerGeometry(self);
    }

    [self _addLayerToSuperlayer];
    [self _updateLayerVisibility];

    [_subviews makeObjectsPerformSelector: _cmd];
}

- (void) setWantsLayer: (BOOL) value {
    viewHierarchyGeneration++;
    if (!value) {
        if (_wantsLayer) {
            _wantsLayer = NO;
            [self _removeLayerBackedViewsFromTree];
        }
    } else {
        if (!_wantsLayer) {
            _wantsLayer = YES;
            [self _createLayersInTreeIfNeeded];
        }
    }
}

- (void) setLayer: (CALayer *) value {
    if (!NSViewLayersEnabled)
        return;

    if (value != _layer) {
        [_subviews makeObjectsPerformSelector: @selector
                   (_removeLayerFromSuperlayer)];

        value = [value retain];

        if (_layer == nil) {
            if (value != nil) {
                _layer = value;
                [self _addLayerToSuperlayer];
            }
        } else if (value == nil) {
            [self _removeLayerFromSuperlayer];
            [_layer release];
            _layer = nil;
        } else {
            [[_superview layer] replaceSublayer: _layer with: value];
            [_layer release];
            _layer = value;

            // The CALayerContext is created on the wantsLayer path
            // (-_addLayerToSuperlayer), so replacing the layer here left the new
            // layer without one. A CAMetalLayer with no context cannot vend
            // drawables: -[CAMetalLayer recreateDrawables] returns early without
            // _context, so -nextDrawable times out to nil and the layer never
            // renders anything. Re-point an existing context at the new layer, or
            // create one if this is the first.
            if (_layerContext != nil)
                [_layerContext setLayer: _layer];
            else
                [self _createLayerContextIfNeeded];
        }

        [_subviews
                makeObjectsPerformSelector: @selector(_addLayerToSuperlayer)];
        [self _updateLayerVisibility];
    }
}

- (NSViewLayerContentsPlacement) layerContentsPlacement {
    return _layerContentsPlacement;
}

- (void) setLayerContentsPlacement: (NSViewLayerContentsPlacement) value {
    _layerContentsPlacement = value;
}

- (NSViewLayerContentsRedrawPolicy) layerContentsRedrawPolicy {
    return _layerContentsRedrawPolicy;
}

- (void) setLayerContentsRedrawPolicy: (NSViewLayerContentsRedrawPolicy) value {
    _layerContentsRedrawPolicy = value;
}

- (NSArray *) backgroundFilters {
    NSUnimplementedMethod();
    return nil;
}

- (void) setBackgroundFilters: (NSArray *) filters {
    // FIXME: implement but dont warn
    //   NSUnimplementedMethod();
}

- (NSArray *) contentFilters {
    return _contentFilters;
}

- (void) setContentFilters: (NSArray *) filters {
    filters = [filters copy];
    [_contentFilters release];
    _contentFilters = filters;
}

- (CIFilter *) compositingFilter {
    return _compositingFilter;
}

- (void) setCompositingFilter: (CIFilter *) filter {
    filter = [filter copy];
    [_compositingFilter release];
    _compositingFilter = filter;
}

- (NSShadow *) shadow {
    return _shadow;
}

- (void) setShadow: (NSShadow *) shadow {
    shadow = [shadow copy];
    [_shadow release];
    _shadow = shadow;
}

- (BOOL) needsDisplay {
    return _needsDisplay;
}

/*
   If _needsDisplay is YES and there are no _invalidRects, invalid rect is
   bounds If _needsDisplay is YES and there are _invalidRects, invalid rect is
   union You can't just keep a running invalid rect because setting YES then
   changing the bounds should redraw the new bounds, but changing the bounds
   should not alter the invalidated rects.
 */

static NSRect unionOfInvalidRects(NSView *self) {
    NSRect result;

    if (self->_invalidRectCount == 0)
        result = [self visibleRect];
    else {
        int i;

        result = self->_invalidRects[0];

        for (i = 1; i < self->_invalidRectCount; i++)
            result = NSUnionRect(result, self->_invalidRects[i]);
    }

    return result;
}

static void removeRectFromInvalidInVisibleRect(NSView *self, NSRect rect,
                                               NSRect visibleRect)
{
    int count = self->_invalidRectCount;

    while (--count >= 0) {
        self->_invalidRects[count] =
                NSIntersectionRect(self->_invalidRects[count], visibleRect);

        if (NSContainsRect(rect, self->_invalidRects[count])) {
            int i;

            self->_invalidRectCount--;
            for (i = count; i < self->_invalidRectCount; i++)
                self->_invalidRects[i] = self->_invalidRects[i + 1];
        }
    }
    if (self->_invalidRectCount == 0) {
        if (self->_invalidRects != NULL) {
            NSZoneFree(NULL, self->_invalidRects);
            self->_invalidRects = NULL;
            // We killed the last invalidRect - we're clean now
            self->_needsDisplay = NO;
        } else if (NSContainsRect(rect, visibleRect)) {
            // We had no invalidRect, which means the full visibleRect was dirty
            // We're now clean
            self->_needsDisplay = NO;
        }
    }
}

static void clearRectsBeingRedrawn(NSView *self) {
    if (self->_rectsBeingRedrawn) {
        NSZoneFree(NULL, self->_rectsBeingRedrawn);
        self->_rectsBeingRedrawn = NULL;
        self->_rectsBeingRedrawnCount = 0;
    }
}

static void clearInvalidRects(NSView *self) {
    if (self->_invalidRects != NULL)
        NSZoneFree(NULL, self->_invalidRects);
    self->_invalidRects = NULL;
    self->_invalidRectCount = 0;
    clearRectsBeingRedrawn(self);
}

static void clearNeedsDisplay(NSView *self) {
    if ([NSGraphicsContext inQuartzDebugMode]) {
        return;
    }
    clearInvalidRects(self);
    self->_needsDisplay = NO;
}

- (CADisplayLink *)displayLinkWithTarget:(id)target selector:(SEL)selector {
    _NSViewDisplayLinkTarget *proxy = [[_NSViewDisplayLinkTarget alloc]
        initWithView:self target:target selector:selector];
    CADisplayLink *link = [CADisplayLink displayLinkWithTarget:proxy selector:@selector(frame:)];
    [proxy release];
    return link;
}

- (void) setNeedsDisplay: (BOOL) flag {
    if (flag && NSClipViewGPUHostCount() != 0 && [self _gpuSwallowInvalidation: NSZeroRect whole: YES])
        return;
    _needsDisplay = flag;

    // We removed them for YES to indicate entire view, and NO for obvious
    // reasons
    clearInvalidRects(self);

    if (_needsDisplay) {
        [[self window] setViewsNeedDisplay: YES];
    }
}

- (void) setNeedsDisplayInRect: (NSRect) rect {
    if (NSClipViewGPUHostCount() != 0 && [self _gpuSwallowInvalidation: rect whole: NO])
        return;
    // We only add rects if its not the entire view
    if (!_needsDisplay || _invalidRects != NULL) {
        NSRect visibleRect = [self visibleRect];
        rect = NSIntersectionRect(visibleRect, rect);
        if (NSContainsRect(rect, visibleRect)) {
            clearInvalidRects(self); // Everything is dirty
        } else {
            // All of our clipping done by the context is rounded - so we need
            // to do the same here else we might get some artifact on clipping
            // borders
            rect = [self convertRect: rect toView: nil];
            rect = NSIntegralRect(rect);
            rect = [self convertRect: rect fromView: nil];
            _invalidRectCount++;
            _invalidRects = NSZoneRealloc(NULL, _invalidRects,
                                          sizeof(NSRect) * _invalidRectCount);
            _invalidRects[_invalidRectCount - 1] = rect;
        }
        clearRectsBeingRedrawn(self);

        // We also needs to be sure all of our superviews will properly redraw
        // this area, even if they are smart about what to redraw (using
        // needsDisplayInRect:)
        NSView *opaqueAncestor = [self opaqueAncestor];
        if (opaqueAncestor != self) {
            NSRect dirtyRect = [self convertRect: rect toView: opaqueAncestor];
            [opaqueAncestor setNeedsDisplayInRect: dirtyRect];
        }
    }

    _needsDisplay = YES;
    [[self window] setViewsNeedDisplay: YES];
}

- (void) setKeyboardFocusRingNeedsDisplayInRect: (NSRect) rect {
    NSUnimplementedMethod();
}

// No mask by default; subclasses that draw one also report its bounds.
- (NSRect) focusRingMaskBounds {
    return NSZeroRect;
}

- (void) drawFocusRingMask {
}

- (void) translateRectsNeedingDisplayInRect: (NSRect) rect by: (NSSize) delta {
    NSUnimplementedMethod();
}

static NSView *viewBeingPrinted = nil;
static NSView *viewBeingDisplayed = nil;
static NSRect viewDisplayedRect = {{0, 0}, {0, 0}};
static BOOL viewDrawsHostBitmap = NO;

// Counts what can change whether a view may be hosted by the GPU scroll host: who is whose subview, what is hidden, framed or layered.
static NSUInteger viewHierarchyGeneration;

NSUInteger NSViewHierarchyGeneration(void) {
    return viewHierarchyGeneration;
}

- (BOOL) canDraw {
    return (viewBeingPrinted != nil &&
            [self isDescendantOf: viewBeingPrinted]) ||
           (_window != nil && ![self isHiddenOrHasHiddenAncestor]);
}

// Cocotron always draws views serially on the main thread, so this is only a
// hint that is stored (and archived) for callers that read it back.
- (BOOL) canDrawConcurrently {
    return _canDrawConcurrently;
}

- (void) viewWillDraw {
    [_subviews makeObjectsPerformSelector: _cmd];
}

- (void) setCanDrawConcurrently: (BOOL) canDraw {
    _canDrawConcurrently = canDraw;
}

- (void) _lockFocusInContext: (NSGraphicsContext *) context {
    NSGraphicsContext *windowContext = [_window graphicsContext];

    if (NSClipViewGPUHostCount() != 0) {
        // Drawing straight into the window is not seen under a host's sub window; the host draws the view's visible part again.
        BOOL hosted = context == nil && viewBeingPrinted == nil && [self _gpuSwallowInvalidation: [self visibleRect] whole: NO];
        if (!hosted && (context == nil || context == windowContext))
            [_window _noteCPUDraw];
    }

    if (context == nil) {
        if (viewBeingPrinted != nil) {
            context = [[NSPrintOperation currentOperation] context];
        } else {
            context = windowContext;
        }
    }
    CGContextRef graphicsPort = [context graphicsPort];

    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext: context];

    [[context focusStack] addObject: self];

    CGContextSaveGState(graphicsPort);
    CGContextResetClip(graphicsPort);

    if (context == windowContext) {
        CGContextSetCTM(graphicsPort, [self transformToWindow]);
        CGContextClipToRect(graphicsPort, [self visibleRect]);
    } else {
        NSView *rootView = viewBeingPrinted ?: viewBeingDisplayed;
        CGAffineTransform transform = CGAffineTransformIdentity;
        if (rootView != nil) {
            transform = CGAffineTransformConcat(
                    [self transformToWindow],
                    [rootView transformFromWindow]);
        }
        NSView *targetView = rootView == nil ? self : rootView;
        transform = CGAffineTransformConcat(transform,
                                            [targetView transformToLayer]);
        if (viewBeingDisplayed != nil && (viewDrawsHostBitmap ? !NSIsEmptyRect(viewDisplayedRect) : !NSEqualPoints(viewDisplayedRect.origin, NSZeroPoint))) {
            // A host's band starts anywhere in the document: the layer origin, not the view origin, says how far to move the picture.
            CGRect rLayer = CGRectStandardize(CGRectApplyAffineTransform(viewDisplayedRect, [targetView transformToLayer]));
            transform = CGAffineTransformConcat(
                    transform,
                    CGAffineTransformMakeTranslation(-rLayer.origin.x, -rLayer.origin.y));
        }
        CGContextSetCTM(graphicsPort, transform);
    }

    [self setUpGState];
}

- (void) lockFocus {
    [self _lockFocusInContext: nil];
}

- (BOOL) lockFocusIfCanDraw {
    if ([self canDraw]) {
        [self lockFocus];
        return YES;
    }
    return NO;
}

- (BOOL) lockFocusIfCanDrawInContext: (NSGraphicsContext *) context {
    if (context != nil) {
        [self _lockFocusInContext: context];
        return YES;
    }
    return NO;
}

- (void) unlockFocus {
    NSGraphicsContext *graphicsContext = [NSGraphicsContext currentContext];
    CGContextRef context = [graphicsContext graphicsPort];

    CGContextRestoreGState(context);

    [[graphicsContext focusStack] removeLastObject];
    [NSGraphicsContext restoreGraphicsState];

    // Through the window's flush, which a display pass holds back until it is done: flushing the platform window here showed the
    // picture after the first view had drawn, the background of a table or a scroll view cleared and its subviews not yet drawn.
    if (_window != nil) {
        [_window flushWindow];
    }
}

- (BOOL) needsToDrawRect: (NSRect) rect {
    BOOL needsToDrawRect = NO;

    if (NSIntersectsRect(rect, _visibleRect)) {
        const NSRect *rects;
        NSInteger count;
        [self getRectsBeingDrawn: &rects count: &count];
        if (count) {
            for (int i = 0; i < count && needsToDrawRect == NO; i++) {
                needsToDrawRect = NSIntersectsRect(rect, rects[i]);
            }
        }
    }
    return needsToDrawRect;
}

- (void) getRectsBeingDrawn: (const NSRect **) rects
                      count: (NSInteger *) count
{
    // This method returns all the rects being drawn concerning the view
    // That's all of the dirty rects from the view, but also all the ones
    // from the superview that might have caused the redraw.
    // Since invalidating a rect also invalidates the first opaque superview,
    // only the opaque views need to be checked
    *rects = _rectsBeingRedrawn;
    *count = _rectsBeingRedrawnCount;

    if (_rectsBeingRedrawn == NULL) {
        NSView *opaqueAncestor = [self opaqueAncestor];
        if (opaqueAncestor != self) {
            // Ask our opaque ancestor what to draw. opaqueAncestor is nil when
            // nothing up the chain is opaque; a message to nil fills in nothing.
            const NSRect *ancestorRects = NULL;
            NSInteger ancestorRectsCount = 0;
            [opaqueAncestor getRectsBeingDrawn: &ancestorRects
                                         count: &ancestorRectsCount];
            _rectsBeingRedrawnCount = ancestorRects ? ancestorRectsCount : 0;
            if (_rectsBeingRedrawnCount) {
                _rectsBeingRedrawn = NSZoneCalloc(NULL, _rectsBeingRedrawnCount,
                                                  sizeof(NSRect));
                int rectsCount = 0;
                for (int i = 0; i < _rectsBeingRedrawnCount; ++i) {
                    NSRect r = [opaqueAncestor convertRect: ancestorRects[i]
                                                    toView: self];
                    // No need for the rects that are outside of the visibleRect
                    if (NSIntersectsRect(r, _visibleRect)) {
                        _rectsBeingRedrawn[rectsCount++] = r;
                    }
                }
                *rects = _rectsBeingRedrawn;
                *count = rectsCount;
            }
        } else {
            // We're opaque - concatenate our invalid rect with the one from the
            // previous opaque view
            NSView *view = [self superview];
            if (view) {
                NSView *opaqueAncestor = [view opaqueAncestor];
                // Stay empty when no ancestor is opaque (opaqueAncestor is nil).
                const NSRect *ancestorRects = NULL;
                NSInteger ancestorRectsCount = 0;
                [opaqueAncestor getRectsBeingDrawn: &ancestorRects
                                             count: &ancestorRectsCount];
                if (ancestorRects == NULL)
                    ancestorRectsCount = 0;
                if (ancestorRectsCount || _invalidRectCount) {
                    _rectsBeingRedrawn = NSZoneCalloc(
                            NULL, _invalidRectCount + ancestorRectsCount,
                            sizeof(NSRect));
                    NSInteger rectsCount = 0;
                    for (int i = 0; i < ancestorRectsCount; ++i) {
                        NSRect r = [opaqueAncestor convertRect: ancestorRects[i]
                                                        toView: self];
                        // No need for the rects that are outside of the
                        // visibleRect
                        if (NSIntersectsRect(r, _visibleRect)) {
                            _rectsBeingRedrawn[rectsCount++] = r;
                        }
                    }
                    for (int i = 0; i < _invalidRectCount; ++i) {
                        _rectsBeingRedrawn[rectsCount++] = _invalidRects[i];
                    }
                    _rectsBeingRedrawnCount = rectsCount;
                    *rects = _rectsBeingRedrawn;
                    *count = _rectsBeingRedrawnCount;
                }
            }
        }
    }
    // We had no info and no opaque ancestor gave us any useful rect - just use
    // our invalid rects
    if (*rects == NULL) {
        if (_invalidRects == NULL) {
            if (_needsDisplay) {
                *rects = &_visibleRect;
                *count = 1;
            }
        } else {
            *rects = _invalidRects;
            *count = _invalidRectCount;
        }
    }
}

- (void) getRectsExposedDuringLiveResize: (NSRect) rects
                                   count: (NSInteger *) count
{
    NSUnimplementedMethod();
}

- (BOOL) shouldDrawColor {
    NSUnimplementedMethod();
    return YES;
}

- (BOOL) _hasOverlappingLaterSiblingInTree {
    for (NSView *v = self; v != nil; v = [v superview]) {
        NSView *parent = [v superview];
        if (parent == nil)
            return NO;
        NSArray *siblings = [parent subviews];
        NSUInteger idx = [siblings indexOfObjectIdenticalTo: v];
        if (idx != NSNotFound && idx + 1 < [siblings count]) {
            NSRect vFrame = [v frame];
            for (NSUInteger i = idx + 1; i < [siblings count]; i++) {
                NSView *sib = [siblings objectAtIndex: i];
                if (![sib isHidden] && NSIntersectsRect(vFrame, [sib frame]))
                    return YES;
            }
        }
    }
    return NO;
}

- (NSView *) opaqueAncestor {
    if ([self isOpaque] && ![self _hasOverlappingLaterSiblingInTree])
        return self;

    // Compatibility quirk: GrandPerspective's DirectoryView hardcodes -isOpaque returning NO
    // (with an author note citing a workaround for a 2008 Mac OS X 10.5 Leopard zoom artifact bug).
    // In Darling/Cocotron, non-opaque views invalidate ancestors on every frame, causing
    // NSThemeFrame to clear behind the view 10 times/sec and producing rapid flicker.
    // Treating it as its own opaque ancestor eliminates the flicker while preserving correct
    // background clearing for all other views.
    const char *className = object_getClassName(self);
    if (className != NULL && strcmp(className, "DirectoryView") == 0) {
        return self;
    }

    return [[self superview] opaqueAncestor];
}

- (void) display {
    [self displayRect: [self visibleRect]];
}

- (NSEnumerator *) _subviewsInDisplayOrderEnumerator {
    // Snapshot subviews so mutating _subviews during display passes is safe
    return [[[_subviews copy] autorelease] objectEnumerator];
}

- (void) _displayIfNeededWithoutViewWillDraw {
    if ([self needsDisplay]) {
        [self displayRect: unionOfInvalidRects(self)];
        clearNeedsDisplay(self);
    }

    NSEnumerator *viewEnumerator = [self _subviewsInDisplayOrderEnumerator];

    NSView *subView = nil;
    while ((subView = [viewEnumerator nextObject])) {
        [subView _displayIfNeededWithoutViewWillDraw];
    }
}

- (void) displayIfNeeded {
    [self viewWillDraw];
    [self _displayIfNeededWithoutViewWillDraw];
}

- (void) displayIfNeededInRect: (NSRect) rect {

    rect = NSIntersectionRect(unionOfInvalidRects(self), rect);

    if ([self needsDisplay])
        [self displayRect: rect];

    NSEnumerator *viewEnumerator = [self _subviewsInDisplayOrderEnumerator];

    NSView *child = nil;
    while ((child = [viewEnumerator nextObject])) {
        NSRect converted = NSIntersectionRect(
                [self convertRect: rect toView: child], [child bounds]);
        if (!NSIsEmptyRect(converted)) {
            [child displayIfNeededInRect: converted];
        }
    }
}

- (void) displayIfNeededInRectIgnoringOpacity: (NSRect) rect {

    rect = NSIntersectionRect(unionOfInvalidRects(self), rect);

    if ([self needsDisplay])
        [self displayRectIgnoringOpacity: rect];

    NSEnumerator *viewEnumerator = [self _subviewsInDisplayOrderEnumerator];

    NSView *child = nil;
    while ((child = [viewEnumerator nextObject])) {
        NSRect converted = NSIntersectionRect(
                [self convertRect: rect toView: child], [child bounds]);

        if (!NSIsEmptyRect(converted)) {
            [child displayIfNeededInRectIgnoringOpacity: converted];
        }
    }
}

- (void) displayIfNeededIgnoringOpacity {

    if ([self needsDisplay])
        [self displayRectIgnoringOpacity: unionOfInvalidRects(self)];

    NSEnumerator *viewEnumerator = [self _subviewsInDisplayOrderEnumerator];

    NSView *child = nil;
    while ((child = [viewEnumerator nextObject])) {
        [child displayIfNeededIgnoringOpacity];
    }
}

- (void) displayRect: (NSRect) rect {
    NSWindow *window = [self window];
    BOOL isRootFlush = NO;
    if (window != nil && [window isFlushWindowDisabled] == NO) {
        [window disableFlushWindow];
        isRootFlush = YES;
    }

    @try {
        NSView *opaque = [self opaqueAncestor];

        if (opaque != self)
            rect = [self convertRect: rect toView: opaque];
        [opaque displayRectIgnoringOpacity: rect];
    } @finally {
        if (isRootFlush) {
            [window enableFlushWindow];
            [window flushWindow];
        }
    }
}

// A cell view of a view-based table is drawn again at every scroll step although nothing in it changed: the table moves it, and its
// text and images are painted afresh each time. A cell view that was drawn twice with nothing in it dirty keeps a bitmap of its subtree
// and later passes copy that bitmap. A cell that changes at every step (a fast scroll that shows new rows each time) never gets that far,
// so it is drawn as before.
- (BOOL) _drawFromCellBitmapCacheInRect: (NSRect) rect {
    static Class tableViewClass;
    if (tableViewClass == Nil)
        tableViewClass = NSClassFromString(@"NSTableView");
    if (_window == nil || _layer != nil || [_subviews count] == 0 || ![_superview isKindOfClass: tableViewClass] || ![self canDraw])
        return NO;

    NSViewCellBitmapCache *cache = objc_getAssociatedObject(self, &NSViewCellBitmapCacheKey);
    if (cache == nil) {
        cache = [[[NSViewCellBitmapCache alloc] init] autorelease];
        objc_setAssociatedObject(self, &NSViewCellBitmapCacheKey, cache, OBJC_ASSOCIATION_RETAIN);
    }

    CGFloat scale = [_window backingScaleFactor];
    NSSize size = [self bounds].size;
    // What the bitmap shows depends on more than the subtree's own dirty state: the window's activation, the appearance, the scale.
    NSUInteger signature = ([_window isKeyWindow] ? 1 : 0) | ([_window isMainWindow] ? 2 : 0) |
            ((NSUInteger) (scale * 8) << 4) | ((NSUInteger) [[self effectiveAppearance] hash] << 12) |
            ((NSUInteger) (_isHidden ? 1 : 0) << 60);
    if (subtreeNeedsDisplay(self) || signature != cache->signature || !NSEqualSizes(size, cache->size)) {
        [cache->image release];
        cache->image = nil;
        cache->signature = signature;
        cache->size = size;
        cache->cleanDraws = 0;
        return NO;
    }
    if (cache->image == nil) {
        if (cache->cleanDraws < 1) {
            cache->cleanDraws++;
            return NO;
        }
        NSInteger pixelsWide = MAX(1, (NSInteger) ceil(size.width * scale));
        NSInteger pixelsHigh = MAX(1, (NSInteger) ceil(size.height * scale));
        NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL
                                                                         pixelsWide: pixelsWide
                                                                         pixelsHigh: pixelsHigh
                                                                      bitsPerSample: 8
                                                                    samplesPerPixel: 4
                                                                           hasAlpha: YES
                                                                           isPlanar: NO
                                                                     colorSpaceName: NSDeviceRGBColorSpace
                                                                        bytesPerRow: 0
                                                                       bitsPerPixel: 0] autorelease];
        NSGraphicsContext *offscreen = scaledOffscreenContext(rep, scale);
        if (offscreen == nil)
            return NO;
        [rep setSize: size];
        [self displayRectIgnoringOpacity: [self bounds] inContext: offscreen];
        NSImage *image = [[NSImage alloc] initWithSize: size];
        [image addRepresentation: rep];
        cache->image = image;
    }

    [self _lockFocusInContext: nil];
    @try {
        CGContextRef port = [[NSGraphicsContext currentContext] graphicsPort];
        CGContextClipToRect(port, rect);
        // The bitmap was drawn through the layer transform, which counts y downwards: its rows are in the other order.
        NSRect bounds = [self bounds];
        CGContextTranslateCTM(port, 0, NSMinY(bounds) * 2 + NSHeight(bounds));
        CGContextScaleCTM(port, 1, -1);
        [cache->image drawInRect: bounds
                        fromRect: NSZeroRect
                       operation: NSCompositeSourceOver
                        fraction: 1.0
                  respectFlipped: YES
                           hints: nil];
    } @finally {
        [self unlockFocus];
    }
    return YES;
}

- (void) displayRectIgnoringOpacity: (NSRect) rect {
    [self displayRectIgnoringOpacity: rect inContext: nil];
}

// The host draws this view at its next frame; the clip view is what the window's display pass reaches.
- (void) _gpuMarkNeedsPresent {
    _needsDisplay = YES;
    [[self window] setViewsNeedDisplay: YES];
}

// A host draws the whole document: what was waiting to be drawn on the CPU is no longer needed.
- (void) _gpuClearPendingDisplay {
    clearNeedsDisplay(self);
    for (NSView *child in _subviews)
        [child _gpuClearPendingDisplay];
}

// The picture of a rect of this view and its subviews, one pixel per 1/scale point, top row first. The rect must lie on whole pixels.
- (NSBitmapImageRep *) _bitmapOfRect: (NSRect) rect scale: (CGFloat) scale {
    NSInteger pixelsWide = MAX(1, (NSInteger) ceil(rect.size.width * scale));
    NSInteger pixelsHigh = MAX(1, (NSInteger) ceil(rect.size.height * scale));
    NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL
                                                                     pixelsWide: pixelsWide
                                                                     pixelsHigh: pixelsHigh
                                                                  bitsPerSample: 8
                                                                samplesPerPixel: 4
                                                                       hasAlpha: YES
                                                                       isPlanar: NO
                                                                 colorSpaceName: NSDeviceRGBColorSpace
                                                                    bytesPerRow: 0
                                                                   bitsPerPixel: 0] autorelease];
    NSGraphicsContext *offscreen = scaledOffscreenContext(rep, scale);
    if (offscreen == nil)
        return nil;
    memset([rep bitmapData], 0, [rep bytesPerRow] * pixelsHigh);
    BOOL outerDrawsHostBitmap = viewDrawsHostBitmap;
    viewDrawsHostBitmap = YES;
    @try {
        [self displayRectIgnoringOpacity: rect inContext: offscreen];
    } @finally {
        viewDrawsHostBitmap = outerDrawsHostBitmap;
    }
    return rep;
}

- (void) displayRectIgnoringOpacity: (NSRect) rect
                          inContext: (NSGraphicsContext *) context
{
    // A view under a host is drawn by the host: asked to display it, the host does so with the next frame.
    if (context == nil && NSClipViewGPUHostCount() != 0 && [self _gpuSwallowInvalidation: rect whole: NO])
        return;

    NSRect visibleRect = context != nil ? [self bounds] : [self visibleRect];

    rect = NSIntersectionRect(rect, visibleRect);

    if (NSIsEmptyRect(rect))
        return;

    if (context == nil && [self _drawFromCellBitmapCacheInRect: rect])
        return;

    NSWindow *window = context != nil ? nil : [self window];
    BOOL isRootFlush = NO;
    if (window != nil && [window isFlushWindowDisabled] == NO) {
        [window disableFlushWindow];
        isRootFlush = YES;
    }

    BOOL isRootDisplay = (context != nil && viewBeingDisplayed == nil);
    if (isRootDisplay) {
        viewBeingDisplayed = self;
        viewDisplayedRect = rect;
    }

    @try {
        if (context != nil ? ![self isHiddenOrHasHiddenAncestor] : [self canDraw]) {
            // A container that draws nothing of its own needs no graphics state: its subviews lock their own.
            if (!viewDrawsNothing(self)) {
                // This view must be locked/unlocked prior to drawing subviews otherwise
                // gState changes may affect subviews.
                [self _lockFocusInContext: context];

                NSGraphicsContext *current = [NSGraphicsContext currentContext];
                CGContextRef graphicsPort = [current graphicsPort];

                CGContextClipToRect(graphicsPort, rect);

                const NSRect *rects;
                NSInteger rectsCount;
                [self getRectsBeingDrawn: &rects count: &rectsCount];
                // If there is only one rect, it's the visible rect - it's already
                // clipped
                if (rectsCount > 1)
                    CGContextClipToRects(graphicsPort, rects, rectsCount);

                // [_window dirtyRect:[self convertRect:rect toView:nil]];
                if ([NSGraphicsContext inQuartzDebugMode]) {
                    [[NSColor yellowColor] set];
                    NSRectFill(rect);
                } else {
                    void (^drawBlock)(void) = ^{
                        if (_layer != nil && [self wantsUpdateLayer]) {
                            [self updateLayer];
                            // A custom backing layer may implement -display (e.g. a Metal
                            // blit layer). View invalidation must also invalidate that layer.
                            [_layer setNeedsDisplay];
                        }
                        if (_layer != nil && ![_layer isHidden]) {
                            CGColorRef bg = [_layer backgroundColor];
                            if (bg != NULL && CGColorGetAlpha(bg) > 0) {
                                CGContextSaveGState(graphicsPort);
                                CGContextSetFillColorWithColor(graphicsPort, bg);
                                CGContextFillRect(graphicsPort, rect);
                                CGContextRestoreGState(graphicsPort);
                            }
                        }
                        if (_layer == nil || ![self wantsUpdateLayer])
                            [self drawRect: rect];
                    };
                    NSAppearance *appearance = [self effectiveAppearance];
                    if (appearance == nil)
                        appearance = [NSAppearance currentDrawingAppearance];
                    if (appearance != nil)
                        [appearance performAsCurrentDrawingAppearance: drawBlock];
                    else
                        drawBlock();
                    if (_layer != nil && ![_layer isHidden]) {
                        for (CALayer *sublayer in [_layer sublayers]) {
                            if ([sublayer isHidden])
                                continue;
                            BOOL ownedBySubview = NO;
                            for (NSView *child in _subviews) {
                                if ([child layer] == sublayer) {
                                    ownedBySubview = YES;
                                    break;
                                }
                            }
                            if (ownedBySubview)
                                continue;
                            CGRect sf = [sublayer frame];
                            CGRect sb = [sublayer bounds];
                            CGRect hit = CGRectIntersection(rect, sf);
                            if (CGRectIsEmpty(hit))
                                continue;
                            CGContextSaveGState(graphicsPort);
                            CGContextSetAlpha(graphicsPort, [sublayer opacity]);
                            CGContextTranslateCTM(graphicsPort, sf.origin.x - sb.origin.x, sf.origin.y - sb.origin.y);
                            CGContextClipToRect(graphicsPort, sb);
                            CGColorRef sbg = [sublayer backgroundColor];
                            if (sbg != NULL && CGColorGetAlpha(sbg) > 0) {
                                CGContextSetFillColorWithColor(graphicsPort, sbg);
                                CGContextFillRect(graphicsPort, sb);
                            }
                            CGContextSaveGState(graphicsPort);
                            [sublayer drawInContext: graphicsPort];
                            CGContextRestoreGState(graphicsPort);
                            CGFloat sbw = [sublayer borderWidth];
                            CGColorRef sbc = [sublayer borderColor];
                            if (sbw > 0 && sbc != NULL && CGColorGetAlpha(sbc) > 0) {
                                CGContextSetStrokeColorWithColor(graphicsPort, sbc);
                                CGContextStrokeRectWithWidth(graphicsPort, CGRectInset(sb, sbw * 0.5, sbw * 0.5), sbw);
                            }
                            CGContextRestoreGState(graphicsPort);
                        }
                        CGFloat bw = [_layer borderWidth];
                        CGColorRef bc = [_layer borderColor];
                        if (bw > 0 && bc != NULL && CGColorGetAlpha(bc) > 0) {
                            CGContextSaveGState(graphicsPort);
                            CGContextSetStrokeColorWithColor(graphicsPort, bc);
                            CGContextStrokeRectWithWidth(graphicsPort, CGRectInset([self bounds], bw * 0.5, bw * 0.5), bw);
                            CGContextRestoreGState(graphicsPort);
                        }
                    }
                    if (NSShowAllViews) {
                        [[self _borderColorForNSShowAllViews] set];
                        NSFrameRect(rect);
                    }
                }

                [self unlockFocus];
            }

            NSEnumerator *viewEnumerator = [self _subviewsInDisplayOrderEnumerator];

            NSView *child = nil;
            while ((child = [viewEnumerator nextObject])) {
                NSRect check = [self convertRect: rect toView: child];

                check = NSIntersectionRect(check, [child bounds]);

                if (!NSIsEmptyRect(check))
                    [child displayRectIgnoringOpacity: check inContext: context];
            }
        }

        if (context == nil) {
            [_layerContext render];

            // Don't do anything to interfere with what will be drawn in non-debug mode
            if ([NSGraphicsContext inQuartzDebugMode] == NO) {
                removeRectFromInvalidInVisibleRect(self, rect, visibleRect);

                // Rects being drawn are only valid while we redraw
                clearRectsBeingRedrawn(self);
            }

            [_layerContext flush];
        }
    } @finally {
        if (isRootDisplay) {
            viewBeingDisplayed = nil;
            viewDisplayedRect = NSZeroRect;
        }
        if (isRootFlush) {
            [window enableFlushWindow];
            [window flushWindow];
        }
    }
}

- (BOOL) wantsUpdateLayer {
    return NO;
}

- (void) updateLayer {
}

- (void) prepareForReuse {
    [self setAlphaValue: 1.0];
    [self setHidden: NO];
}

- (NSEdgeInsets) alignmentRectInsets {
    return NSEdgeInsetsMake(0, 0, 0, 0);
}

// The insets are measured in the view's own coordinates, so which of top and
// bottom touches the frame's origin depends on whether the view is flipped.
- (NSRect) frameForAlignmentRect: (NSRect) alignmentRect {
    NSEdgeInsets insets = [self alignmentRectInsets];
    CGFloat originInset = [self isFlipped] ? insets.top : insets.bottom;
    return NSMakeRect(alignmentRect.origin.x - insets.left, alignmentRect.origin.y - originInset,
                      alignmentRect.size.width + insets.left + insets.right,
                      alignmentRect.size.height + insets.top + insets.bottom);
}

- (NSRect) alignmentRectForFrame: (NSRect) frame {
    NSEdgeInsets insets = [self alignmentRectInsets];
    CGFloat originInset = [self isFlipped] ? insets.top : insets.bottom;
    return NSMakeRect(frame.origin.x + insets.left, frame.origin.y + originInset,
                      frame.size.width - insets.left - insets.right,
                      frame.size.height - insets.top - insets.bottom);
}

- (void) drawRect: (NSRect) rect {
    // do nothing
}

- (BOOL) autoscroll: (NSEvent *) event {
    return [[self superview] autoscroll: event];
}

- (void) scrollRect: (NSRect) rect by: (NSSize) delta {
    NSPoint point = rect.origin;

    point.x += delta.width;
    point.y += delta.height;

    if ([self lockFocusIfCanDraw]) {
        NSCopyBits([self gState], rect, point);
        [self unlockFocus];
    }
}

- (BOOL) mouseDownCanMoveWindow {
    NSUnimplementedMethod();
    return NO;
}

- (void) print: sender {
    [[NSPrintOperation printOperationWithView: self] runOperation];
}

- (void) beginDocument {
    viewBeingPrinted = self;
}

- (void) endDocument {
    viewBeingPrinted = nil;
}

- (void) beginPageInRect: (NSRect) rect atPlacement: (NSPoint) placement {
    CGContextRef graphicsPort = NSCurrentGraphicsPort();
    CGRect mediaBox = NSMakeRect(0, 0, rect.size.width, rect.size.height);
    NSPrintInfo *printInfo = [[NSPrintOperation currentOperation] printInfo];
    NSRect imageableRect = [printInfo imageablePageBounds];
    CGAffineTransform transform = CGAffineTransformIdentity;

    [NSCurrentFocusStack() addObject: self];

    CGContextBeginPage(graphicsPort, &mediaBox);
    CGContextSaveGState(graphicsPort);

    transform = CGAffineTransformIdentity;
    if ([self isFlipped]) {
        transform = CGAffineTransformMake(1, 0, 0, -1, 0,
                                          [printInfo paperSize].height);
    }

    transform = CGAffineTransformTranslate(transform, -rect.origin.x,
                                           -rect.origin.y);

    CGContextConcatCTM(graphicsPort, transform);

    [self setUpGState];
}

- (void) endPage {
    CGContextRef graphicsPort = NSCurrentGraphicsPort();

    CGContextRestoreGState(graphicsPort);
    CGContextEndPage(graphicsPort);
    [NSCurrentFocusStack() removeLastObject];
}

- (NSAttributedString *) pageHeader {
    NSUnimplementedMethod();
    return nil;
}

- (NSAttributedString *) pageFooter {
    NSUnimplementedMethod();
    return nil;
}

// The window's document's display name, else the window's title.
- (NSString *) printJobTitle {
    NSWindow *window = [self window];
    NSDocument *document = [[window windowController] document];
    if (document != nil)
        return [document displayName];
    NSString *title = [window title];
    return [title length] > 0 ? title : nil;
}

- (void) drawSheetBorderWithSize: (NSSize) size {
    NSUnimplementedMethod();
}

- (void) drawPageBorderWithSize: (NSSize) size {
    NSUnimplementedMethod();
}

- (CGFloat) widthAdjustLimit {
    return 0.5;
}

- (CGFloat) heightAdjustLimit {
    return 0.5;
}

- (void) adjustPageWidthNew: (CGFloat *) adjusted
                       left: (CGFloat) left
                      right: (CGFloat) right
                      limit: (CGFloat) limit
{
    // FIX, give subviews a chance
}

- (void) adjustPageHeightNew: (CGFloat *) adjust
                         top: (CGFloat) top
                      bottom: (CGFloat) bottom
                       limit: (CGFloat) limit
{
    // FIX, give subviews a chance
}

- (BOOL) knowsPageRange: (NSRange *) range {
    return NO;
}

- (NSPoint) locationOfPrintRect: (NSRect) rect {
    return NSZeroPoint;
}

- (NSRect) rectForPage: (int) page {
    return NSZeroRect;
}

- (NSData *) dataWithEPSInsideRect: (NSRect) rect {
    NSMutableData *result = [NSMutableData data];
    NSPrintOperation *operation =
            [NSPrintOperation EPSOperationWithView: self
                                        insideRect: rect
                                            toData: result];

    [operation runOperation];

    return result;
}

- (NSData *) dataWithPDFInsideRect: (NSRect) rect {
    NSMutableData *result = [NSMutableData data];
    NSPrintOperation *operation =
            [NSPrintOperation PDFOperationWithView: self
                                        insideRect: rect
                                            toData: result];

    [operation runOperation];

    return result;
}

- (void) writeEPSInsideRect: (NSRect) rect
               toPasteboard: (NSPasteboard *) pasteboard
{
    NSData *data = [self dataWithEPSInsideRect: rect];

    [pasteboard declareTypes: [NSArray arrayWithObject: NSPostScriptPboardType]
                       owner: nil];
    [pasteboard setData: data forType: NSPostScriptPboardType];
}

- (void) writePDFInsideRect: (NSRect) rect
               toPasteboard: (NSPasteboard *) pasteboard
{
    NSData *data = [self dataWithPDFInsideRect: rect];

    [pasteboard declareTypes: [NSArray arrayWithObject: NSPDFPboardType]
                       owner: nil];
    [pasteboard setData: data forType: NSPDFPboardType];
}

- (void) dragImage: (NSImage *) image
                at: (NSPoint) location
            offset: (NSSize) offset
             event: (NSEvent *) event
        pasteboard: (NSPasteboard *) pasteboard
            source: source
         slideBack: (BOOL) slideBack
{
    location = [self convertPoint: location toView: nil];
    [[NSDraggingManager draggingManager] dragImage: image
                                                at: location
                                            offset: offset
                                             event: event
                                        pasteboard: pasteboard
                                            source: source
                                         slideBack: slideBack];
}

- (BOOL) dragFile: (NSString *) path
         fromRect: (NSRect) rect
        slideBack: (BOOL) slideBack
            event: (NSEvent *) event
{
    NSUnimplementedMethod();
    return NO;
}

- (BOOL) acceptsFirstResponder {
    return NO;
}

- (void) scrollWheel: (NSEvent *) event {
    NSScrollView *scrollView = [self enclosingScrollView];

    if (scrollView == nil || scrollView == self) {
        [super scrollWheel: event];
    } else {
        [scrollView scrollWheel: event];
    }
}

- (BOOL) performKeyEquivalent: (NSEvent *) event {
    int i, count = [_subviews count];

    for (i = 0; i < count; i++) {
        NSView *check = [_subviews objectAtIndex: i];

        if ([check performKeyEquivalent: event])
            return YES;
    }
    return NO;
}

- (BOOL) performMnemonic: (NSString *) string {
    NSUnimplementedMethod();
    return NO;
}

- (void) setMenu: (NSMenu *) menu {
    menu = [menu retain];
    [_menu release];
    _menu = menu;
}

- (void) rightMouseDown: (NSEvent *) event {
    [NSMenu popUpContextMenu: [self menuForEvent: event]
                   withEvent: event
                     forView: self];
}

// default NSDraggingDestination
- (NSDragOperation) draggingEntered: (id<NSDraggingInfo>) sender {
    return NSDragOperationNone;
}

- (NSDragOperation) draggingUpdated: (id<NSDraggingInfo>) sender {
    return [sender draggingSourceOperationMask];
}

- (void) draggingExited: (id<NSDraggingInfo>) sender {
    // do nothing
}

- (BOOL) prepareForDragOperation: (id<NSDraggingInfo>) sender {
    // Apple documents prepareForDragOperation: as optional; an absent implementation
    // is treated as accepting (prepared to receive data). Return YES by default so
    // views implementing draggingEntered: and performDragOperation: accept drops.
    return YES;
}

- (BOOL) performDragOperation: (id<NSDraggingInfo>) sender {
    return NO;
}

- (void) concludeDragOperation: (id<NSDraggingInfo>) sender {
    // do nothing
}

- (NSArray *) _draggedTypes {
    return _draggedTypes;
}

- (BOOL) dragPromisedFilesOfTypes: (NSArray *) types
                         fromRect: (NSRect) rect
                           source: (id) source
                        slideBack: (BOOL) slideBack
                            event: (NSEvent *) event
{
    NSUnimplementedMethod();
    return NO;
}

- (NSPoint) convertPointFromBase: (NSPoint) aPoint; {
    return aPoint;
}

- (NSPoint) convertPointToBase: (NSPoint) aPoint; {
    return aPoint;
}

- (NSSize) convertSizeFromBase: (NSSize) aSize {
    return aSize;
}

- (NSSize) convertSizeToBase: (NSSize) aSize {
    return aSize;
}

- (NSRect) convertRectFromBase: (NSRect) aRect {
    return aRect;
}

- (NSRect) convertRectToBase: (NSRect) aRect {
    return aRect;
}

static NSRect scaleRect(NSRect rect, CGFloat scale) {
    return NSMakeRect(rect.origin.x * scale, rect.origin.y * scale,
                      rect.size.width * scale, rect.size.height * scale);
}

static CGFloat backingScaleFactor(NSView *view) {
    NSWindow *window = [view window];
    return window != nil ? [window backingScaleFactor] : 1.0;
}

- (NSRect) convertRectToBacking: (NSRect) rect {
    return scaleRect(rect, backingScaleFactor(self));
}

- (NSRect) convertRectFromBacking: (NSRect) rect {
    return scaleRect(rect, 1.0 / backingScaleFactor(self));
}

- (NSPoint) convertPointToBacking: (NSPoint) point {
    return [self convertRectToBacking: (NSRect){point, NSZeroSize}].origin;
}

- (NSPoint) convertPointFromBacking: (NSPoint) point {
    return [self convertRectFromBacking: (NSRect){point, NSZeroSize}].origin;
}

- (NSSize) convertSizeToBacking: (NSSize) size {
    return [self convertRectToBacking: (NSRect){NSZeroPoint, size}].size;
}

- (NSSize) convertSizeFromBacking: (NSSize) size {
    return [self convertRectFromBacking: (NSRect){NSZeroPoint, size}].size;
}

- (void) showDefinitionForAttributedString: (NSAttributedString *) string
                                   atPoint: (NSPoint) origin
{
    NSUnimplementedMethod();
}

+ defaultAnimationForKey: (NSString *) key {
    NSUnimplementedMethod();
    return nil;
}

- animator {
    NSUnimplementedMethod();
    // should return animating proxy. returning self does not animate.
    return self;
}

- (NSDictionary *) animations {
    return _animations;
}

- animationForKey: (NSString *) key {
    return [_animations objectForKey: key];
}

- (void) setAnimations: (NSDictionary *) dictionary {
    dictionary = [dictionary copy];
    [_animations release];
    _animations = dictionary;
}

#ifdef __BLOCKS__
- (void) showDefinitionForAttributedString: (NSAttributedString *) string
                                     range: (NSRange) range
                                   options: (NSDictionary *) options
                    baselineOriginProvider:
                            (NSPoint (^)(NSRange adjustedRange)) originProvider
{
    NSUnimplementedMethod();
}
#endif

- (NSString *) description {
    return [NSString stringWithFormat: @"<%@[%p] frame: %@>", [self class],
                                       self, NSStringFromRect(_frame)];
}

// XXX: this probably shouldn't be here, but it's a convenient way for CALayers to request a re-render
- (void)displayLayer: (CALayer*)layer
{
    [self display];
}

+ (IBMetricsTable *) ibLayoutMetrics {
    NSUnimplementedMethod();
    return nil;
}

- (void) _nsib_setUsesPointIntegralizationForLayout: (BOOL) usesPointIntegralizationForLayout {
    NSUnimplementedMethod();
}

- (void) _setDefaultLayoutPriorities {
    _horizontalContentHuggingPriority = NSLayoutPriorityDefaultLow;
    _verticalContentHuggingPriority = NSLayoutPriorityDefaultLow;
    _horizontalContentCompressionResistancePriority = NSLayoutPriorityDefaultHigh;
    _verticalContentCompressionResistancePriority = NSLayoutPriorityDefaultHigh;
}

- (NSLayoutPriority) contentHuggingPriorityForOrientation: (NSLayoutConstraintOrientation) orientation {
    if (orientation == NSLayoutConstraintOrientationHorizontal) {
        return _horizontalContentHuggingPriority;
    } else {
        return _verticalContentHuggingPriority;
    }
}

- (void) setContentHuggingPriority: (NSLayoutPriority) contentHuggingPriority forOrientation: (NSLayoutConstraintOrientation) orientation {
    if (orientation == NSLayoutConstraintOrientationHorizontal) {
        _horizontalContentHuggingPriority = contentHuggingPriority;
    } else {
        _verticalContentHuggingPriority = contentHuggingPriority;
    }
}

- (NSLayoutPriority) contentCompressionResistancePriorityForOrientation: (NSLayoutConstraintOrientation) orientation {
    if (orientation == NSLayoutConstraintOrientationHorizontal) {
        return _horizontalContentCompressionResistancePriority;
    } else {
        return _verticalContentCompressionResistancePriority;
    }
}

- (void) setContentCompressionResistancePriority: (NSLayoutPriority) contentCompressionResistancePriority forOrientation: (NSLayoutConstraintOrientation) orientation {
    if (orientation == NSLayoutConstraintOrientationHorizontal) {
        _horizontalContentCompressionResistancePriority = contentCompressionResistancePriority;
    } else {
        _verticalContentCompressionResistancePriority = contentCompressionResistancePriority;
    }
}

@end

// Provided by Foundation's NSLayoutAnchor (not imported by Foundation.h).
@interface NSObject (NSViewAnchorCreation)
- (instancetype) initWithItem: (id) item attribute: (NSInteger) attribute;
@end

@implementation NSView (NSViewLayoutState)

// Native CoreAutoLayout uses the view tree to find the common owning item.
- (id) nsli_superitem {
    return [self superview];
}

// Cocotron's layout pass does not own a native constraint solver. Native
// activation code queries this even for already-recorded constraints.
- (id) nsli_layoutEngine {
    return nil;
}

// Native constraint activation asks every constraint item whether it may take
// part in a constraint. A view always may; without this answer the native code
// rejects the constraint with "Constraint items must each be a view or layout
// guide" (Automator's AMWorkflowView raises it from -awakeFromNib).
- (BOOL) nsli_isLegalConstraintItem {
    return YES;
}

// Name observed as an unrecognized selector in a guest application's layout diagnostics (rung 4); the NSString return, the
// format and the meaning of the pointer flag below are GUESS (rung 6).
- (NSString *) nsli_description {
    return [NSString stringWithFormat: @"<%@:%p>", [self className], self];
}

- (BOOL) nsli_descriptionIncludesPointer {
    return YES;
}




- (NSUserInterfaceLayoutDirection) userInterfaceLayoutDirection {
    return _hasUserInterfaceLayoutDirection
                   ? _userInterfaceLayoutDirection
                   : [NSApp userInterfaceLayoutDirection];
}

- (void) setUserInterfaceLayoutDirection:
        (NSUserInterfaceLayoutDirection) direction
{
    if (direction != NSUserInterfaceLayoutDirectionLeftToRight &&
        direction != NSUserInterfaceLayoutDirectionRightToLeft)
        [NSException raise: NSInvalidArgumentException
                    format: @"Invalid user interface layout direction: %ld",
                            (long) direction];
    _hasUserInterfaceLayoutDirection = YES;
    if (_userInterfaceLayoutDirection == direction)
        return;
    _userInterfaceLayoutDirection = direction;
    [self setNeedsLayout: YES];
    [self setNeedsDisplay: YES];
}

- (BOOL) needsLayout {
    return _needsLayout;
}

// Name observed as an unrecognized selector sent to a view by a guest application's text view during a layout pass (rung 4);
// behaviour is GUESS (rung 6): the same as -setNeedsLayout: YES.
- (void) _setNeedsLayout {
    [self setNeedsLayout: YES];
}

// A layout pass starts at a view that needs layout (the window's root view), so the views above one that needs it must be marked.
// Cocotron's frame and constraint paths mark through this method, not through -setNeedsLayout:, which a subclass may override. The walk does not
// stop at a view that is already marked: a view's flag may outlive its parent's (a -layout that does not call super).
// The frames the solver of a layout pass sets mark only the view they belong to; the pass owns the views above it. Main thread only,
// as AppKit is.
static NSInteger layoutPassDepth;

- (void) _markNeedsLayout {
    _needsLayout = YES;
    if (layoutPassDepth > 0)
        return;
    for (NSView *ancestor = _superview; ancestor != nil; ancestor = ancestor->_superview)
        ancestor->_needsLayout = YES;
}

- (void) setNeedsLayout: (BOOL) flag {
    if (flag)
        [self _markNeedsLayout];
    else
        _needsLayout = NO;
}

- (BOOL) needsUpdateConstraints {
    return _needsUpdateConstraints;
}

- (void) setNeedsUpdateConstraints: (BOOL) flag {
    _needsUpdateConstraints = flag;
    if (flag) {
        [self _markNeedsLayout];
        [[self window] setViewsNeedDisplay: YES];
    }
}

// LOCAL EXPERIMENT, never for upstream. QUIRK: private state that SwiftUI sets and reads on the views of its hosting
// view is kept as stored values (a setter stores, the getter returns it, 0 or NO until set), instead of constant answers,
// because a constant 0 for a value SwiftUI had set made it use a bad object. Not documented. Evidence: inference
// (weakest tier), the selectors were sent to SwiftUI's views while Xcode launched under Darling (local selector
// collector); what each means on macOS is not observed, and the "effective" values here are simply the stored ones.
// Ported from upstream darling-cocotron (74826b6be, which this base predates), adapted to associated objects:
// -_semanticContext/-_setSemanticContext:, -ignoreHitTest/-setIgnoreHitTest: (stored only; hit testing here does not
// honour it) and -measureMin:max:ideal:. Test: tests/appkit-nsview-swiftui-stored-state.m
static NSInteger storedInteger(id object, const void *key) {
    return [objc_getAssociatedObject(object, key) integerValue];
}

static void storeInteger(id object, const void *key, NSInteger value) {
    objc_setAssociatedObject(object, key, [NSNumber numberWithInteger: value], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static char flippedStoredKey, focusGroupIdentifierKey, focusGroupPriorityKey, opaqueKey, semanticContextKey, glassContextKey, vibrantKey, propagatesKey, autolayoutKey, contentStyleKey, ignoreHitTestKey;

// LOCAL EXPERIMENT, never for upstream. QUIRK: more private and SwiftUI-facing view methods with their real C types
// (the collector's NSInteger 0 is wrong for a struct or an out parameter). Evidence: inference (weakest tier), names and
// argument shapes seen in the selector collector while Xcode launched under Darling; nothing here is observed on macOS.
// -_baselineOffsetsAtSize: answers two CGFloat baseline offsets (zero here); the artwork-size method writes zero sizes
// and insets through its out parameters and answers YES (BOOL assumed); the rest store or do nothing.
// Test: tests/appkit-nsview-typed-spi.m
typedef struct { CGFloat first; CGFloat last; } DarlingBaselineOffsets;

- (DarlingBaselineOffsets) _baselineOffsetsAtSize: (NSSize) size {
    DarlingBaselineOffsets offsets = { 0, 0 };
    return offsets;
}

- (BOOL) _getIntrinsicArtworkSize: (NSSize *) artwork alignmentRectInsets: (NSEdgeInsets *) alignment
               idealContentInsets: (NSEdgeInsets *) ideal maxContentInsets: (NSEdgeInsets *) maximum
{
    if (artwork != NULL)
        *artwork = NSZeroSize;
    if (alignment != NULL)
        *alignment = NSEdgeInsetsMake(0, 0, 0, 0);
    if (ideal != NULL)
        *ideal = NSEdgeInsetsMake(0, 0, 0, 0);
    if (maximum != NULL)
        *maximum = NSEdgeInsetsMake(0, 0, 0, 0);
    return YES;
}

- (void) _primitiveSetNextKeyView: (NSView *) view { [self setNextKeyView: view]; }
- (void) _recursiveSetDefaultKeyViewLoop {}
- (void) noteFocusRingMaskChanged {}
- (NSInteger) _focusGroupIdentifier { return storedInteger(self, &focusGroupIdentifierKey); }
- (void) set_focusGroupIdentifier: (NSInteger) value { storeInteger(self, &focusGroupIdentifierKey, value); }
- (NSInteger) _focusGroupPriority { return storedInteger(self, &focusGroupPriorityKey); }
- (void) set_focusGroupPriority: (NSInteger) value { storeInteger(self, &focusGroupPriorityKey, value); }
- (BOOL) isOpaqueStored { return storedInteger(self, &opaqueKey) != 0; }
- (void) setOpaque: (BOOL) flag { storeInteger(self, &opaqueKey, flag); }


- (NSInteger) _semanticContext { return storedInteger(self, &semanticContextKey); }
- (void) _setSemanticContext: (NSInteger) context { storeInteger(self, &semanticContextKey, context); }
- (NSInteger) _effectiveSemanticContext { return storedInteger(self, &semanticContextKey); }

- (NSInteger) _glassMaterialContext { return storedInteger(self, &glassContextKey); }
- (void) set_glassMaterialContext: (NSInteger) context { storeInteger(self, &glassContextKey, context); }
- (NSInteger) _effectiveGlassMaterialContext { return storedInteger(self, &glassContextKey); }

- (NSInteger) _vibrantBlendingStyleForSubtree { return storedInteger(self, &vibrantKey); }
- (void) _setVibrantBlendingStyleForSubtree: (NSInteger) style { storeInteger(self, &vibrantKey, style); }

- (BOOL) _userInterfaceLayoutDirectionPropagatesToDescendants { return storedInteger(self, &propagatesKey) != 0; }
- (void) _setUserInterfaceLayoutDirectionPropagatesToDescendants: (BOOL) flag { storeInteger(self, &propagatesKey, flag); }

- (void) setFlipped: (BOOL) flag { storeInteger(self, &flippedStoredKey, flag); }

- (BOOL) _wantsToHostAutolayoutEngine { return storedInteger(self, &autolayoutKey) != 0; }
- (void) _setWantsToHostAutolayoutEngine: (BOOL) flag { storeInteger(self, &autolayoutKey, flag); }

- (NSInteger) contentStyle { return storedInteger(self, &contentStyleKey); }
- (void) setContentStyle: (NSInteger) style { storeInteger(self, &contentStyleKey, style); }
- (NSInteger) effectiveContentStyle { return storedInteger(self, &contentStyleKey); }

- (BOOL) ignoreHitTest { return storedInteger(self, &ignoreHitTestKey) != 0; }
- (void) setIgnoreHitTest: (BOOL) ignore { storeInteger(self, &ignoreHitTestKey, ignore); }

- (void) measureMin: (NSSize *) min max: (NSSize *) max ideal: (NSSize *) ideal {
    NSSize fitting = [self fittingSize];
    NSSize intrinsic = [self intrinsicContentSize];
    NSSize base = NSMakeSize(intrinsic.width != NSViewNoIntrinsicMetric ? intrinsic.width : fitting.width,
                             intrinsic.height != NSViewNoIntrinsicMetric ? intrinsic.height : fitting.height);
    NSSize compression = NSMakeSize([self contentCompressionResistancePriorityForOrientation: NSLayoutConstraintOrientationHorizontal],
                                    [self contentCompressionResistancePriorityForOrientation: NSLayoutConstraintOrientationVertical]);
    NSSize hugging = NSMakeSize([self contentHuggingPriorityForOrientation: NSLayoutConstraintOrientationHorizontal],
                                [self contentHuggingPriorityForOrientation: NSLayoutConstraintOrientationVertical]);
    if (ideal != NULL)
        *ideal = base;
    if (min != NULL)
        *min = NSMakeSize(compression.width >= NSLayoutPriorityDefaultHigh ? base.width : 0,
                          compression.height >= NSLayoutPriorityDefaultHigh ? base.height : 0);
    if (max != NULL)
        *max = NSMakeSize(hugging.width >= NSLayoutPriorityDefaultHigh ? base.width : CGFLOAT_MAX,
                          hugging.height >= NSLayoutPriorityDefaultHigh ? base.height : CGFLOAT_MAX);
}

- (void) measureMin: (NSSize *) min max: (NSSize *) max ideal: (NSSize *) ideal stretchingPriority: (NSLayoutPriority) priority {
    [self measureMin: min max: max ideal: ideal];
}

// A method that is not in the public headers (SwiftUI's hosting view registers one to learn when its geometry in the window changed).
// The token is retained by the caller; releasing it stops the callbacks. Ported from upstream, see _NSViewGeometryObserver.
- (id) _observerForChangesInGeometryInWindow: (void (^)(NSView *)) block {
    return [[[_NSViewGeometryObserver alloc] initWithView: self block: block] autorelease];
}

- (BOOL) clipsToBounds {
    return _clipsToBounds;
}

- (void) setClipsToBounds: (BOOL) flag {
    _clipsToBounds = flag;
}

- (NSRect) preparedContentRect {
    return _hasPreparedContentRect ? _preparedContentRect : [self visibleRect];
}

- (void) setPreparedContentRect: (NSRect) rect {
    _preparedContentRect = rect;
    _hasPreparedContentRect = YES;
}

// A new anchor of the named Foundation class, or of NSLayoutAnchor when that
// subclass is missing; nil when Foundation can't create anchors.
static id anchorForView(NSView *view, NSString *className,
                        NSLayoutAttribute attribute)
{
    Class cls = NSClassFromString(className);
    if (cls == Nil)
        cls = NSClassFromString(@"NSLayoutAnchor");
    if (cls == Nil ||
        ![cls instancesRespondToSelector: @selector(initWithItem:attribute:)])
        return nil;
    return [[[cls alloc] initWithItem: view attribute: attribute] autorelease];
}

- (NSLayoutDimension *) widthAnchor {
    return anchorForView(self, @"NSLayoutDimension", NSLayoutAttributeWidth);
}

- (NSLayoutDimension *) heightAnchor {
    return anchorForView(self, @"NSLayoutDimension", NSLayoutAttributeHeight);
}

- (NSLayoutXAxisAnchor *) leadingAnchor {
    return anchorForView(self, @"NSLayoutXAxisAnchor", NSLayoutAttributeLeading);
}

- (NSLayoutXAxisAnchor *) trailingAnchor {
    return anchorForView(self, @"NSLayoutXAxisAnchor", NSLayoutAttributeTrailing);
}

- (NSLayoutXAxisAnchor *) leftAnchor {
    return anchorForView(self, @"NSLayoutXAxisAnchor", NSLayoutAttributeLeft);
}

- (NSLayoutXAxisAnchor *) rightAnchor {
    return anchorForView(self, @"NSLayoutXAxisAnchor", NSLayoutAttributeRight);
}

- (NSLayoutXAxisAnchor *) centerXAnchor {
    return anchorForView(self, @"NSLayoutXAxisAnchor", NSLayoutAttributeCenterX);
}

- (NSLayoutYAxisAnchor *) topAnchor {
    return anchorForView(self, @"NSLayoutYAxisAnchor", NSLayoutAttributeTop);
}

- (NSLayoutYAxisAnchor *) bottomAnchor {
    return anchorForView(self, @"NSLayoutYAxisAnchor", NSLayoutAttributeBottom);
}

- (NSLayoutYAxisAnchor *) centerYAnchor {
    return anchorForView(self, @"NSLayoutYAxisAnchor", NSLayoutAttributeCenterY);
}

- (NSLayoutYAxisAnchor *) firstBaselineAnchor {
    return anchorForView(self, @"NSLayoutYAxisAnchor", NSLayoutAttributeFirstBaseline);
}

- (CGFloat) firstBaselineOffsetFromTop {
    return 0;
}

- (CGFloat) lastBaselineOffsetFromBottom {
    return 0;
}

- (NSLayoutYAxisAnchor *) lastBaselineAnchor {
    return anchorForView(self, @"NSLayoutYAxisAnchor", NSLayoutAttributeLastBaseline);
}

- (NSSize) intrinsicContentSize {
    return NSMakeSize(NSViewNoIntrinsicMetric, NSViewNoIntrinsicMetric);
}

- (NSSize) fittingSize {
    NSSize intrinsic = [self intrinsicContentSize];
    if (intrinsic.width != NSViewNoIntrinsicMetric && intrinsic.height != NSViewNoIntrinsicMetric) {
        return intrinsic;
    }
    return [self bounds].size;
}

- (void) invalidateIntrinsicContentSize {
    [self _markNeedsLayout];
}

static char installedViewLayoutGuidesKey;

static NSMutableArray *installedViewLayoutGuides(NSView *view, BOOL create) {
    NSMutableArray *guides = objc_getAssociatedObject(view, &installedViewLayoutGuidesKey);
    if (guides == nil && create) {
        guides = [NSMutableArray array];
        objc_setAssociatedObject(view, &installedViewLayoutGuidesKey, guides,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return guides;
}

- (NSArray *) layoutGuides {
    NSArray *guides = installedViewLayoutGuides(self, NO);
    return guides ? [[guides copy] autorelease] : [NSArray array];
}

- (void) addLayoutGuide: (NSLayoutGuide *) guide {
    if (guide == nil) return;
    NSView *oldOwner = [guide owningView];
    if (oldOwner != nil && oldOwner != self) {
        [oldOwner removeLayoutGuide: guide];
    }
    NSMutableArray *guides = installedViewLayoutGuides(self, YES);
    if (![guides containsObject: guide]) {
        [guides addObject: guide];
        [guide setOwningView: self];
    }
}

// Also reached when addLayoutGuide: moves a guide to another view, which deactivates the constraints that name it.
- (void) removeLayoutGuide: (NSLayoutGuide *) guide {
    if (guide == nil) return;
    NSMutableArray *guides = installedViewLayoutGuides(self, NO);
    if ([guides containsObject: guide]) {
        // Constraints do not retain their items, so those that name the guide must not outlive it; they are installed on the
        // owner or on a view above it.
        for (NSView *view = self; view != nil; view = [view superview]) {
            NSMutableArray *stale = [NSMutableArray array];
            for (NSLayoutConstraint *constraint in [view constraints])
                if ([constraint firstItem] == guide || [constraint secondItem] == guide) [stale addObject: constraint];
            [NSLayoutConstraint deactivateConstraints: stale];
        }
        [guides removeObject: guide];
        if ([guide owningView] == self)
            [guide setOwningView: nil];
    }
}

static NSMutableArray *installedViewConstraints(NSView *view, BOOL create) {
    NSMutableArray *constraints = objc_getAssociatedObject(view, &installedViewConstraintsKey);
    if (constraints == nil && create) {
        constraints = [NSMutableArray array];
        objc_setAssociatedObject(view, &installedViewConstraintsKey, constraints,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return constraints;
}

- (NSArray *) constraints {
    NSArray *constraints = installedViewConstraints(self, NO);
    return constraints ? [[constraints copy] autorelease] : [NSArray array];
}

// Called by CoreAutoLayout after it has found the common owning view.
// Do not reactivate here: this callback is already inside -setActive:.
- (void) nsli_addConstraint: (NSLayoutConstraint *) constraint {
    NSMutableArray *constraints = installedViewConstraints(self, YES);
    if ([constraints indexOfObjectIdenticalTo: constraint] == NSNotFound) {
        [constraints addObject: constraint];
        [self setNeedsLayout: YES];
    }
}

// Called when the constant or priority of a constraint installed here changes: the next layout pass solves with the new value.
- (void) nsli_constraintDidChange: (NSLayoutConstraint *) constraint {
    [self _markNeedsLayout];
}

- (void) nsli_removeConstraint: (NSLayoutConstraint *) constraint {
    NSMutableArray *constraints = installedViewConstraints(self, NO);
    if (constraints != nil && [constraints indexOfObjectIdenticalTo: constraint] != NSNotFound) {
        [constraints removeObjectIdenticalTo: constraint];
        [self setNeedsLayout: YES];
    }
}

- (NSArray *) nsli_installedConstraints {
    return [self constraints];
}

- (void) addConstraint: (NSLayoutConstraint *) constraint {
    if (constraint != nil) {
        [self addConstraints: [NSArray arrayWithObject: constraint]];
    }
}

- (void) addConstraints: (NSArray *) constraints {
    [NSLayoutConstraint activateConstraints: constraints];
}

- (void) removeConstraint: (NSLayoutConstraint *) constraint {
    if (constraint != nil) {
        [self removeConstraints: [NSArray arrayWithObject: constraint]];
    }
}

- (void) removeConstraints: (NSArray *) constraints {
    [NSLayoutConstraint deactivateConstraints: constraints];
}

- (void) updateConstraints {
    _needsUpdateConstraints = NO;
}

- (void) updateConstraintsForSubtreeIfNeeded {
    // Constraint updates run from descendants toward their containing view.
    NSArray *children = [_subviews copy];
    @try {
        for (NSView *child in children) {
            if ([child superview] == self)
                [child updateConstraintsForSubtreeIfNeeded];
        }
    } @finally {
        [children release];
    }
    if (_needsUpdateConstraints) {
        _needsUpdateConstraints = NO;
        [self updateConstraints];
    }
}

- (void) layout {
    _needsLayout = NO;
}

- (void) _layoutSubtreeAfterUpdatingConstraints {
    // Cleared here, not left to -layout: an override that does not call super would keep the flag.
    if (_needsLayout) {
        _needsLayout = NO;
        [self layout];
    }
    NSArray *children = [_subviews copy];
    @try {
        for (NSView *child in children) {
            if ([child superview] == self)
                [child _layoutSubtreeAfterUpdatingConstraints];
        }
    } @finally {
        [children release];
    }
}

- (void) layoutSubtreeIfNeeded {
    if (!_needsLayout && !_needsUpdateConstraints) {
        return;
    }
    // Finish the update phase for the whole subtree before laying out any view.
    [self updateConstraintsForSubtreeIfNeeded];
    layoutPassDepth++;
    @try {
        DarlingLayoutSubtree(self);
    } @finally {
        layoutPassDepth--;
    }
    // Each view clears its own flag before its -layout, so a relayout requested from a -layout stays marked for the next pass.
    [self _layoutSubtreeAfterUpdatingConstraints];
}

@end

@implementation NSView (NSViewGestureRecognizers)

- (NSArray *) gestureRecognizers {
    return _gestureRecognizers != nil ? [[_gestureRecognizers copy] autorelease]
                                      : [NSArray array];
}

- (void) setGestureRecognizers: (NSArray *) recognizers {
    for (NSGestureRecognizer *recognizer in [self gestureRecognizers])
        [self removeGestureRecognizer: recognizer];
    for (NSGestureRecognizer *recognizer in recognizers)
        [self addGestureRecognizer: recognizer];
}

// A recognizer belongs to one view; adding it here takes it from any other.
- (void) addGestureRecognizer: (NSGestureRecognizer *) recognizer {
    if ([recognizer view] == self)
        return;
    [[recognizer view] removeGestureRecognizer: recognizer];
    if (_gestureRecognizers == nil)
        _gestureRecognizers = [[NSMutableArray alloc] init];
    [_gestureRecognizers addObject: recognizer];
    [recognizer _setView: self];
}

- (void) removeGestureRecognizer: (NSGestureRecognizer *) recognizer {
    if ([recognizer view] != self)
        return;
    [recognizer _setView: nil];
    [_gestureRecognizers removeObjectIdenticalTo: recognizer];
}

- (void) setAllowedTouchTypes: (NSUInteger) mask {
}

- (NSUInteger) allowedTouchTypes {
    return 0;
}

@end

@implementation NSView (NSViewEffectiveAppearance)

- (NSAppearance *) effectiveAppearance {
    if (_appearance != nil)
        return _appearance;
    if (_superview != nil)
        return [_superview effectiveAppearance];
    if (_window != nil)
        return [_window effectiveAppearance];
    return [NSAppearance currentAppearance];
}

@end

@implementation NSFlippableView

- init {
    self = [super init];
    if (self) {
        _isFlipped = YES;
    }
    return self;
}

- initWithFrame: (NSRect) frame {
    self = [super initWithFrame: frame];
    if (self) {
        _isFlipped = YES;
    }
    return self;
}

- (BOOL) isFlipped {
    return _isFlipped;
}

- (void) setFlipped: (BOOL) flipped {
    _isFlipped = flipped;
}

@end
