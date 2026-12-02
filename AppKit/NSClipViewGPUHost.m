#import "NSClipViewGPUHost.h"
#import <AppKit/NSAppearance.h>
#import <AppKit/NSBitmapImageRep.h>
#import <AppKit/NSClipView.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSScrollView.h>
#import <AppKit/NSWindow-Private.h>
#import <CoreGraphics/CGSubWindow.h>
#import <OpenGL/CGLInternal.h>
#import <OpenGL/OpenGL.h>
#include <math.h>
#include <string.h>

// The document is cut into bands of this many logical rows: a scroll step uploads at most the rows that came into view.
static const CGFloat BandRows = 512;
static const CGFloat MaxDocumentWidth = 2048;
static const NSUInteger MaxBands = 8;

static NSUInteger hostCount;
static BOOL glUnusable;

@interface NSWindow (NSClipViewGPUHostPrivate)
- (CGSubWindow *) _createSubWindowWithFrame: (CGRect) frame;
@end

NSUInteger NSClipViewGPUHostCount(void) {
    return hostCount;
}
static NSMutableDictionary *hostsPerWindow;

static BOOL logOnce(NSString *reason) {
    static NSMutableSet *seen;
    if (seen == nil)
        seen = [NSMutableSet new];
    if (![seen containsObject: reason]) {
        [seen addObject: reason];
        NSLog(@"gpu-scroll: %@", reason);
    }
    return NO;
}

// One band of the document. Rows are counted from the top of the band as it appears on screen, whatever the document's flip.
@interface NSClipViewGPUTile : NSObject {
@public
    NSInteger band;
    GLuint texture;
    CGFloat rows;
    GLsizei textureWidth, textureHeight;
    // The rows whose pixels in the texture are current. Only what was visible when it was drawn is drawn: a view-based table has
    // cell views for the visible rows alone.
    BOOL hasSpan;
    CGFloat spanLo, spanHi;
    BOOL hasDirty;
    NSRect dirty; // x from the left edge of the document, y in rows from the top of the band
    uint64_t lastUsed;
}
@end

@implementation NSClipViewGPUTile
@end

@implementation NSClipViewGPUHost {
    NSClipView *_clip; // the clip view owns the host
    NSWindow *_window; // the window the host counts itself in, unretained
    CGSubWindow *_sub;
    CGLContextObj _context;
    CGLWindowRef _drawable;
    NSMutableDictionary *_tiles;
    CGFloat _scale;
    NSSize _documentSize;
    NSRect _lastFrame, _lastVisible;
    BOOL _needsFrame; // something changed that the last frame does not show
    NSUInteger _signature;
    uint64_t _tick;
    double _renderedPixels; // since the last frame was logged
    BOOL _flipped;
    BOOL _tornDown;
    CFAbsoluteTime _lastPresent;
}

// 1 turns the host on; 2 also lets it use a software rasterizer, which only a test rig without a GPU needs.
static char modeValue(void) {
    static char mode = 0;
    if (mode == 0) {
        const char *value = getenv("DARLING_APPKIT_GPU_SCROLL");
        mode = value != NULL && (value[0] == '1' || value[0] == '2') ? value[0] : 'n';
    }
    return mode;
}

+ (BOOL) enabled {
    return modeValue() != 'n' && !glUnusable;
}

+ (BOOL) windowHasHost: (NSWindow *) window {
    return [[hostsPerWindow objectForKey: [NSValue valueWithPointer: window]] unsignedIntegerValue] > 0;
}

static void noteWindowHost(NSWindow *window, NSInteger delta) {
    if (hostsPerWindow == nil)
        hostsPerWindow = [NSMutableDictionary new];
    NSValue *key = [NSValue valueWithPointer: window];
    NSInteger count = [[hostsPerWindow objectForKey: key] integerValue] + delta;
    if (count > 0)
        [hostsPerWindow setObject: [NSNumber numberWithInteger: count] forKey: key];
    else
        [hostsPerWindow removeObjectForKey: key];
}

static NSString *unsupportedViewIn(NSView *view, NSUInteger *budget) {
    if ((*budget)-- == 0)
        return @"document has more than 5000 views";
    // A view with a layer of its own gets a native sub window, and a nested scroll view one more: both are drawn by something other
    // than the band, or on top of it. A layer under a layered superview is drawn with the superview.
    if ([view layer] != nil && [[view superview] layer] == nil)
        return [NSString stringWithFormat: @"document has a view with a native layer window: %@", [view className]];
    if ([view isKindOfClass: [NSScrollView class]])
        return @"document has a nested scroll view";
    for (NSView *child in [view subviews]) {
        NSString *reason = unsupportedViewIn(child, budget);
        if (reason != nil)
            return reason;
    }
    return nil;
}

static BOOL nearlyInteger(CGFloat value) {
    return fabs(value - round(value)) < 0.001;
}

+ (NSClipViewGPUHost *) hostForClipView: (NSClipView *) clip {
    if (![self enabled])
        return nil;
    NSWindow *window = [clip window];
    NSView *doc = [clip documentView];
    if (![NSThread isMainThread] || window == nil || doc == nil || ![window isVisible] || [clip isHiddenOrHasHiddenAncestor])
        return nil;
    NSClipViewGPUHost *host = [[[NSClipViewGPUHost alloc] init] autorelease];
    return [host attachToClipView: clip] ? host : nil;
}

- (BOOL) attachToClipView: (NSClipView *) clip {
    NSWindow *window = [clip window];
    NSView *doc = [clip documentView];
    NSRect bounds = [doc bounds];
    CGFloat scale = [window backingScaleFactor];

    if (![[window platformWindow] respondsToSelector: @selector(createSubWindowWithFrame:)])
        return logOnce(@"window has no native sub windows");
    if (scale < 1 || !nearlyInteger(scale))
        return logOnce(@"render scale is not an integer");
    for (NSView *up = [clip superview]; up != nil; up = [up superview])
        if ([up isKindOfClass: [NSClipView class]])
            return logOnce(@"nested scroll view");
    NSUInteger budget = 5000;
    NSString *unsupported = unsupportedViewIn(doc, &budget);
    if (unsupported != nil)
        return logOnce(unsupported);
    if ([clip _hasOverlappingLaterSiblingInTree])
        return logOnce(@"a later sibling view overlaps the scroll view");
    if (![clip drawsBackground] || ![clip isOpaque])
        return logOnce(@"clip view background is not opaque");
    if (bounds.size.width > MaxDocumentWidth || bounds.size.width > [clip bounds].size.width + 0.5 ||
        !nearlyInteger(bounds.origin.x) || !nearlyInteger(bounds.origin.y) || bounds.size.height < 1)
        return logOnce(@"document bounds are not supported");
    NSRect frame = [clip convertRect: [clip bounds] toView: nil];
    if (!nearlyInteger(frame.origin.x) || !nearlyInteger(frame.origin.y) || !nearlyInteger(frame.size.width) ||
        !nearlyInteger(frame.size.height) || frame.size.width < 1 || frame.size.height < 1)
        return logOnce(@"clip view does not lie on whole points");

    _sub = [[window _createSubWindowWithFrame: frame] retain];
    if (_sub == nil || ![_sub isKindOfClass: NSClassFromString(@"WaylandSubWindow")])
        return logOnce(@"no Wayland sub window");
    if (CGLCreateContext(NULL, NULL, &_context) != kCGLNoError || _context == NULL)
        return logOnce(@"CGL context creation failed");
    _drawable = CGLGetWindowForContext(_context, [_sub nativeWindow]);
    if (_drawable == NULL)
        return logOnce(@"EGL drawable creation failed");

    CGLContextObj previous = CGLGetCurrentContext();
    BOOL software = NO;
    BOOL current = CGLContextMakeCurrentAndAttachToWindow(_context, _drawable) == kCGLNoError;
    if (current) {
        const char *renderer = (const char *) glGetString(GL_RENDERER);
        software = renderer == NULL || strstr(renderer, "llvmpipe") != NULL || strstr(renderer, "softpipe") != NULL;
        if (software && modeValue() == '2') {
            NSLog(@"gpu-scroll: software renderer %s accepted", renderer != NULL ? renderer : "?");
            software = NO;
        }
        CGLSetCurrentContext(previous);
    }
    if (!current)
        return logOnce(@"EGL context could not be made current");
    if (software) {
        // The same machine will not do better for the next scroll view.
        glUnusable = YES;
        return logOnce(@"GL renderer is a software rasterizer");
    }

    _clip = clip;
    _tiles = [NSMutableDictionary new];
    _scale = scale;
    _lastFrame = frame;
    _documentSize = bounds.size;
    _flipped = [doc isFlipped];
    _needsFrame = YES;
    hostCount++;
    _window = window;
    noteWindowHost(window, 1);
    // What the views asked to be drawn so far is drawn by the bands.
    [doc _gpuClearPendingDisplay];
    NSLog(@"gpu-scroll: hosting a clip view of %.0fx%.0f points at scale %.0f", frame.size.width, frame.size.height, scale);
    return YES;
}

- (void) dealloc {
    [self tearDown];
    [super dealloc];
}

- (void) tearDown {
    if (_tornDown) {
        // attach failed before anything was counted
        [self releaseNativeObjects];
        return;
    }
    _tornDown = YES;
    CGLContextObj previous = CGLGetCurrentContext();
    if (_tiles != nil && _context != NULL && _drawable != NULL &&
        CGLContextMakeCurrentAndAttachToWindow(_context, _drawable) == kCGLNoError) {
        for (NSClipViewGPUTile *tile in [_tiles allValues])
            if (tile->texture != 0)
                glDeleteTextures(1, &tile->texture);
        CGLSetCurrentContext(previous);
    }
    [_tiles release];
    _tiles = nil;
    [self releaseNativeObjects];
    if (_clip != nil) {
        hostCount--;
        noteWindowHost(_window, -1);
        _clip = nil;
    }
}

- (void) releaseNativeObjects {
    if (CGLGetCurrentContext() == _context && _context != NULL)
        CGLSetCurrentContext(NULL);
    // EGL defers destroying a surface that is current: unbind before the native window goes.
    if (_drawable != NULL)
        CGLDestroyWindow(_drawable);
    _drawable = NULL;
    [_sub hide];
    [_sub release];
    _sub = nil;
    if (_context != NULL)
        CGLReleaseContext(_context);
    _context = NULL;
}

- (void) setHidden: (BOOL) hidden {
    if (_sub == nil)
        return;
    if (hidden)
        [_sub hide];
    else {
        [_sub show];
        _needsFrame = YES;
        [_clip _gpuMarkNeedsPresent];
    }
}

#pragma mark - Geometry

// Band coordinates and document coordinates of one band.
- (NSRect) documentRectOfBand: (NSInteger) band rows: (CGFloat *) rows {
    NSRect bounds = [[_clip documentView] bounds];
    CGFloat minY = bounds.origin.y + band * BandRows;
    CGFloat height = MIN(BandRows, NSMaxY(bounds) - minY);
    if (rows != NULL)
        *rows = height;
    return NSMakeRect(bounds.origin.x, minY, bounds.size.width, height);
}

// The part of a band in a rect of the band's own coordinates, in document coordinates.
- (NSRect) documentRect: (NSRect) rect ofBand: (NSRect) band {
    CGFloat y = _flipped ? band.origin.y + rect.origin.y : NSMaxY(band) - NSMaxY(rect);
    return NSMakeRect(band.origin.x + rect.origin.x, y, rect.size.width, rect.size.height);
}

- (NSRect) bandRect: (NSRect) documentRect ofBand: (NSRect) band {
    CGFloat y = _flipped ? documentRect.origin.y - band.origin.y : NSMaxY(band) - NSMaxY(documentRect);
    return NSMakeRect(documentRect.origin.x - band.origin.x, y, documentRect.size.width, documentRect.size.height);
}

#pragma mark - Invalidation

- (void) invalidateAll {
    _needsFrame = YES;
    for (NSClipViewGPUTile *tile in [_tiles allValues]) {
        tile->hasSpan = NO;
        tile->hasDirty = NO;
    }
}

- (void) invalidateDocumentRect: (NSRect) rect {
    for (NSClipViewGPUTile *tile in [_tiles allValues]) {
        if (!tile->hasSpan)
            continue;
        NSRect band = [self documentRectOfBand: tile->band rows: NULL];
        NSRect part = NSIntersectionRect(rect, band);
        if (NSIsEmptyRect(part))
            continue;
        part = [self bandRect: part ofBand: band];
        // Rows that are not current are drawn from scratch when they come into view.
        CGFloat lo = MAX(part.origin.y, tile->spanLo), hi = MIN(NSMaxY(part), tile->spanHi);
        if (lo >= hi)
            continue;
        part.origin.y = lo;
        part.size.height = hi - lo;
        tile->dirty = tile->hasDirty ? NSUnionRect(tile->dirty, part) : part;
        tile->hasDirty = YES;
        _needsFrame = YES;
    }
}

@end
