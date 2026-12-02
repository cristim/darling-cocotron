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

#pragma mark - Drawing

- (NSClipViewGPUTile *) tileForBand: (NSInteger) band {
    NSNumber *key = [NSNumber numberWithInteger: band];
    NSClipViewGPUTile *tile = [_tiles objectForKey: key];
    if (tile == nil) {
        tile = [[[NSClipViewGPUTile alloc] init] autorelease];
        tile->band = band;
        NSRect rect = [self documentRectOfBand: band rows: &tile->rows];
        tile->textureWidth = (GLsizei) ceil(rect.size.width * _scale);
        tile->textureHeight = (GLsizei) ceil(tile->rows * _scale);
        glGenTextures(1, &tile->texture);
        glBindTexture(GL_TEXTURE_2D, tile->texture);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, tile->textureWidth, tile->textureHeight, 0, GL_RGBA, GL_UNSIGNED_BYTE, NULL);
        if (glGetError() != GL_NO_ERROR) {
            glDeleteTextures(1, &tile->texture);
            return nil;
        }
        [_tiles setObject: tile forKey: key];
    }
    tile->lastUsed = ++_tick;
    return tile;
}

// Draws a rect of a band (band coordinates, whole points) and replaces those pixels of the texture.
- (void) renderRect: (NSRect) rect ofTile: (NSClipViewGPUTile *) tile {
    NSRect band = [self documentRectOfBand: tile->band rows: NULL];
    CGFloat width = ceil(band.size.width);
    CGFloat x0 = MAX(0, floor(rect.origin.x)), x1 = MIN(width, ceil(NSMaxX(rect)));
    CGFloat y0 = MAX(0, floor(rect.origin.y)), y1 = MIN(tile->rows, ceil(NSMaxY(rect)));
    if (x1 <= x0 || y1 <= y0)
        return;
    NSRect snapped = NSMakeRect(x0, y0, x1 - x0, y1 - y0);
    NSBitmapImageRep *rep = [[_clip documentView] _bitmapOfRect: [self documentRect: snapped ofBand: band] scale: _scale];
    if (rep == nil)
        return;
    _renderedPixels += [rep pixelsWide] * (double) [rep pixelsHigh];
    glBindTexture(GL_TEXTURE_2D, tile->texture);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
    glPixelStorei(GL_UNPACK_ROW_LENGTH, (GLint) ([rep bytesPerRow] / 4));
    glTexSubImage2D(GL_TEXTURE_2D, 0, (GLint) (x0 * _scale), (GLint) (y0 * _scale), (GLsizei) ([rep pixelsWide]), (GLsizei) ([rep pixelsHigh]),
                    GL_RGBA, GL_UNSIGNED_BYTE, [rep bitmapData]);
    glPixelStorei(GL_UNPACK_ROW_LENGTH, 0);
}

// Brings the rows visible[0]..visible[1] of the band up to date, drawing as little as it can.
- (void) updateTile: (NSClipViewGPUTile *) tile visibleRows: (CGFloat) lo to: (CGFloat) hi {
    NSRect band = [self documentRectOfBand: tile->band rows: NULL];
    if (tile->hasDirty) {
        NSRect dirty = tile->dirty;
        tile->hasDirty = NO;
        if (tile->hasSpan) {
            // What is off screen is not worth drawing now, but the rows around it can no longer be trusted.
            if (dirty.origin.y < lo || NSMaxY(dirty) > hi) {
                tile->spanLo = MAX(tile->spanLo, lo);
                tile->spanHi = MIN(tile->spanHi, hi);
                tile->hasSpan = tile->spanLo < tile->spanHi;
            }
            if (tile->hasSpan) {
                NSRect current = NSMakeRect(0, tile->spanLo, band.size.width, tile->spanHi - tile->spanLo);
                NSRect part = NSIntersectionRect(dirty, current);
                if (!NSIsEmptyRect(part))
                    [self renderRect: part ofTile: tile];
            }
        }
    }
    CGFloat width = band.size.width;
    if (!tile->hasSpan || hi < tile->spanLo || lo > tile->spanHi) {
        [self renderRect: NSMakeRect(0, lo, width, hi - lo) ofTile: tile];
        tile->spanLo = lo;
        tile->spanHi = hi;
        tile->hasSpan = YES;
        return;
    }
    if (lo < tile->spanLo) {
        [self renderRect: NSMakeRect(0, lo, width, tile->spanLo - lo) ofTile: tile];
        tile->spanLo = lo;
    }
    if (hi > tile->spanHi) {
        [self renderRect: NSMakeRect(0, tile->spanHi, width, hi - tile->spanHi) ofTile: tile];
        tile->spanHi = hi;
    }
}

- (BOOL) stillEligible {
    NSWindow *window = [_clip window];
    NSView *doc = [_clip documentView];
    if (window == nil || doc == nil || [_clip isHiddenOrHasHiddenAncestor])
        return logOnce(@"clip view left the window");
    NSRect bounds = [doc bounds];
    if (!nearlyInteger([window backingScaleFactor]) || [window backingScaleFactor] < 1)
        return logOnce(@"render scale is not an integer");
    if ([_clip _hasOverlappingLaterSiblingInTree])
        return logOnce(@"a later sibling view overlaps the scroll view");
    if (bounds.size.width > MaxDocumentWidth || bounds.size.width > [_clip bounds].size.width + 0.5 ||
        !nearlyInteger(bounds.origin.x) || !nearlyInteger(bounds.origin.y) || bounds.size.height < 1 ||
        [doc isFlipped] != _flipped)
        return logOnce(@"document bounds are not supported");
    NSRect frame = [_clip convertRect: [_clip bounds] toView: nil];
    if (!nearlyInteger(frame.origin.x) || !nearlyInteger(frame.origin.y) || !nearlyInteger(frame.size.width) ||
        !nearlyInteger(frame.size.height) || frame.size.width < 1 || frame.size.height < 1)
        return logOnce(@"clip view does not lie on whole points");
    return YES;
}

- (void) deleteAllTiles {
    for (NSClipViewGPUTile *tile in [_tiles allValues])
        glDeleteTextures(1, &tile->texture);
    [_tiles removeAllObjects];
}

- (void) clearColor: (CGFloat *) rgb {
    void (^resolve)(void) = ^{
        NSColor *color = [[_clip backgroundColor] colorUsingColorSpaceName: NSDeviceRGBColorSpace];
        CGFloat alpha;
        [color getRed: &rgb[0] green: &rgb[1] blue: &rgb[2] alpha: &alpha];
    };
    NSAppearance *appearance = [_clip effectiveAppearance];
    if (appearance != nil)
        [appearance performAsCurrentDrawingAppearance: resolve];
    else
        resolve();
}

static BOOL frameLogEnabled(void) {
    static int enabled = -1;
    if (enabled < 0)
        enabled = getenv("DARLING_APPKIT_FRAME_LOG") != NULL ? 1 : 0;
    return enabled == 1;
}

- (BOOL) present {
    if (_tornDown || _clip == nil || ![NSThread isMainThread])
        return NO;
    CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
    if (![self stillEligible]) {
        [self tearDown];
        return NO;
    }
    NSWindow *window = [_clip window];
    NSView *doc = [_clip documentView];
    CGFloat scale = [window backingScaleFactor];
    NSRect frame = [_clip convertRect: [_clip bounds] toView: nil];
    NSRect bounds = [doc bounds];

    // What a band shows depends on more than the views' own dirty state: the window's activation, the appearance, the scale.
    NSUInteger signature = ([window isKeyWindow] ? 1 : 0) | ([window isMainWindow] ? 2 : 0) | ((NSUInteger) (scale * 8) << 4) |
                           ((NSUInteger) [[_clip effectiveAppearance] hash] << 12);
    BOOL changedSize = !NSEqualSizes(bounds.size, _documentSize) || scale != _scale;
    if (changedSize)
        _scale = scale;

    NSRect visible = [_clip documentVisibleRect];
    // Asked to draw again with nothing new, as every redraw of a view above the clip view does: the sub window still shows the frame.
    if (!_needsFrame && !changedSize && signature == _signature && NSEqualRects(frame, _lastFrame) && NSEqualRects(visible, _lastVisible) &&
        (![_sub respondsToSelector: @selector(presentedSurface)] || [_sub performSelector: @selector(presentedSurface)] != NULL))
        return YES;
    // Cleared before drawing: what changes during the draw asks for the next frame.
    _needsFrame = NO;

    CGLContextObj previous = CGLGetCurrentContext();
    if (CGLContextMakeCurrentAndAttachToWindow(_context, _drawable) != kCGLNoError) {
        logOnce(@"EGL context could not be made current");
        [self tearDown];
        return NO;
    }
    if (changedSize) {
        // The bands' number, height and pixels all change with the document's size or the scale.
        [self deleteAllTiles];
        _documentSize = bounds.size;
    }
    if (signature != _signature) {
        _signature = signature;
        [self invalidateAll];
    }
    if (!NSEqualRects(frame, _lastFrame)) {
        [_sub setFrame: frame];
        _lastFrame = frame;
    }
    CGSize pixels = [_sub drawablePixelSize];
    if (fabs(pixels.width - frame.size.width * scale) > 0.5 || fabs(pixels.height - frame.size.height * scale) > 0.5) {
        logOnce(@"drawable size differs from the clip view");
        CGLSetCurrentContext(previous);
        [self tearDown];
        return NO;
    }

    glViewport(0, 0, (GLsizei) pixels.width, (GLsizei) pixels.height);
    glMatrixMode(GL_PROJECTION);
    glLoadIdentity();
    glOrtho(0, pixels.width, pixels.height, 0, -1, 1);
    glMatrixMode(GL_MODELVIEW);
    glLoadIdentity();
    CGFloat rgb[3] = {1, 1, 1};
    [self clearColor: rgb];
    glClearColor(rgb[0], rgb[1], rgb[2], 1);
    glClear(GL_COLOR_BUFFER_BIT);
    glEnable(GL_TEXTURE_2D);
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    glTexEnvi(GL_TEXTURE_ENV, GL_TEXTURE_ENV_MODE, GL_MODULATE);
    glColor4f(1, 1, 1, 1);

    NSInteger first = (NSInteger) floor((MAX(visible.origin.y, bounds.origin.y) - bounds.origin.y) / BandRows);
    NSInteger last = (NSInteger) ceil((MIN(NSMaxY(visible), NSMaxY(bounds)) - bounds.origin.y) / BandRows) - 1;
    BOOL failed = NO;
    CFAbsoluteTime bandTime = 0;
    for (NSInteger band = first; band <= last && !failed; band++) {
        NSClipViewGPUTile *tile = [self tileForBand: band];
        if (tile == nil) {
            failed = YES;
            break;
        }
        NSRect rect = [self documentRectOfBand: band rows: NULL];
        // The visible rows of the band, from its top as it appears on screen.
        CGFloat lo, hi;
        if (_flipped) {
            lo = visible.origin.y - rect.origin.y;
            hi = NSMaxY(visible) - rect.origin.y;
        } else {
            lo = NSMaxY(rect) - NSMaxY(visible);
            hi = NSMaxY(rect) - visible.origin.y;
        }
        CGFloat exactLo = MAX(0, lo), exactHi = MIN(tile->rows, hi);
        if (exactHi <= exactLo)
            continue;
        CFAbsoluteTime bandStart = CFAbsoluteTimeGetCurrent();
        [self updateTile: tile visibleRows: floor(exactLo) to: ceil(exactHi)];
        bandTime += CFAbsoluteTimeGetCurrent() - bandStart;
        // Where the rows are on screen, in device pixels.
        CGFloat top = (_flipped ? rect.origin.y + exactLo - visible.origin.y : NSMaxY(visible) - (NSMaxY(rect) - exactLo)) * scale;
        CGFloat bottom = top + (exactHi - exactLo) * scale;
        CGFloat left = (rect.origin.x - visible.origin.x) * scale;
        CGFloat t0 = exactLo * scale / tile->textureHeight, t1 = exactHi * scale / tile->textureHeight;
        glBindTexture(GL_TEXTURE_2D, tile->texture);
        glBegin(GL_QUADS);
        glTexCoord2f(0, t0);
        glVertex2f(left, top);
        glTexCoord2f(1, t0);
        glVertex2f(left + tile->textureWidth, top);
        glTexCoord2f(1, t1);
        glVertex2f(left + tile->textureWidth, bottom);
        glTexCoord2f(0, t1);
        glVertex2f(left, bottom);
        glEnd();
    }
    if (failed || glGetError() != GL_NO_ERROR) {
        logOnce(@"GL error while drawing bands");
        CGLSetCurrentContext(previous);
        [self tearDown];
        return NO;
    }
    [self evictBandsOutside: first to: last];
    _lastVisible = visible;

    CGLSetDrawableRefreshRate(_context, [_sub refreshMillihertz]);
    if (CGLFlushDrawable(_context) == kCGLNoError)
        [_sub flush];
    CGLSetCurrentContext(previous);

    if (frameLogEnabled()) {
        CFAbsoluteTime end = CFAbsoluteTimeGetCurrent();
        // bands is the part of draw spent drawing the document into bitmaps and uploading them.
        NSLog(@"frame-log gpu interval %.1f ms draw %.1f ms bands %.1f ms (%.0f px)", _lastPresent > 0 ? (start - _lastPresent) * 1000.0 : 0.0,
              (end - start) * 1000.0, bandTime * 1000.0, _renderedPixels);
        _renderedPixels = 0;
        _lastPresent = start;
    }
    return YES;
}

- (void) evictBandsOutside: (NSInteger) first to: (NSInteger) last {
    NSUInteger keep = MAX(MaxBands, (NSUInteger) (last - first + 1) + 2);
    while ([_tiles count] > keep) {
        NSClipViewGPUTile *oldest = nil;
        for (NSClipViewGPUTile *tile in [_tiles allValues])
            if ((tile->band < first || tile->band > last) && (oldest == nil || tile->lastUsed < oldest->lastUsed))
                oldest = tile;
        if (oldest == nil)
            return;
        glDeleteTextures(1, &oldest->texture);
        [_tiles removeObjectForKey: [NSNumber numberWithInteger: oldest->band]];
    }
}

@end
