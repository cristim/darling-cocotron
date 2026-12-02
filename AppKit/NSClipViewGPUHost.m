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
    BOOL _tornDown, _glReleased, _presenting, _glFailed, _refusedStructurally;
    NSUInteger _generation; // of the view hierarchy when it was last checked
    CFAbsoluteTime _lastPresent;
}

// 1 turns the host on; 2 also lets it use a software rasterizer, which only a test rig without a GPU needs.
static char modeValue(void) {
    static char mode = 0;
    if (mode == 0) {
        const char *value = getenv("DARLING_APPKIT_GPU_SCROLL");
        mode = value != NULL && (strcmp(value, "1") == 0 || strcmp(value, "2") == 0) ? value[0] : 'n';
    }
    return mode;
}

+ (BOOL) enabled {
    return modeValue() != 'n' && !glUnusable;
}

// A view that something other than the bands would draw, or that draws while tracking the mouse. NSTableView floatsGroupRows is only
// stored in this tree: nothing draws a group row from the visible rect, and the drag indicator is redrawn by invalidation.
static NSString *unsupportedViewIn(NSView *view, NSUInteger *budget) {
    if ((*budget)-- == 0)
        return @"more than 5000 views under the clip view";
    // A view with a layer of its own gets a native sub window, and a nested scroll view or a GL view one more: all are drawn by
    // something other than the band, or on top of it. A layer under a layered superview is drawn with the superview.
    if ([view layer] != nil && [[view superview] layer] == nil)
        return [NSString stringWithFormat: @"a view with a native layer window: %@", [view className]];
    if ([view isKindOfClass: [NSScrollView class]])
        return @"a nested scroll view";
    static Class openGLView, matrix, stepper, button, comboBox;
    if (openGLView == Nil) {
        openGLView = NSClassFromString(@"NSOpenGLView");
        matrix = NSClassFromString(@"NSMatrix");
        stepper = NSClassFromString(@"NSStepper");
        button = NSClassFromString(@"NSButton");
        comboBox = NSClassFromString(@"NSComboBox");
    }
    if ([view isKindOfClass: openGLView])
        return @"an NSOpenGLView";
    // These track the mouse in a loop of their own and draw the highlight straight into the window: nothing would show until the
    // mouse is released. Buttons include check boxes and pop up buttons.
    if ([view isKindOfClass: matrix] || [view isKindOfClass: stepper] || [view isKindOfClass: button] || [view isKindOfClass: comboBox])
        return [NSString stringWithFormat: @"a %@, which draws while tracking the mouse", [view className]];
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

static BOOL rectsNearlyEqual(NSRect a, NSRect b) {
    return fabs(a.origin.x - b.origin.x) < 0.001 && fabs(a.origin.y - b.origin.y) < 0.001 && fabs(a.size.width - b.size.width) < 0.001 &&
           fabs(a.size.height - b.size.height) < 0.001;
}

// The clip view's color as device RGB, resolved under its appearance; NO when it has none.
static BOOL resolveBackground(NSClipView *clip, CGFloat *rgb) {
    __block BOOL resolved = NO;
    void (^resolve)(void) = ^{
        NSColor *color = [[clip backgroundColor] colorUsingColorSpaceName: NSDeviceRGBColorSpace];
        CGFloat alpha = 0;
        if (color != nil) {
            [color getRed: &rgb[0] green: &rgb[1] blue: &rgb[2] alpha: &alpha];
            resolved = alpha >= 1;
        }
    };
    NSAppearance *appearance = [clip effectiveAppearance];
    if (appearance != nil)
        [appearance performAsCurrentDrawingAppearance: resolve];
    else
        resolve();
    return resolved;
}

// Why a clip view cannot be hosted, nil when it can. The same checks run before every frame: views come and go. structural says the
// reason will not go away by itself (a nested scroll view, a native layer, a scaled document, a view that draws while tracking the
// mouse); the others (an overlay above, a translucent ancestor, a size in between) are asked about again.
+ (NSString *) refusalForClipView: (NSClipView *) clip structural: (BOOL *) structural {
    *structural = NO;
    NSWindow *window = [clip window];
    NSView *doc = [clip documentView];
    if (window == nil || doc == nil || [clip isHiddenOrHasHiddenAncestor])
        return @"the clip view is not in a visible window";
    CGFloat scale = [window backingScaleFactor];
    if (scale < 1 || !nearlyInteger(scale)) {
        *structural = YES;
        return @"the render scale is not an integer";
    }
    for (NSView *up = [clip superview]; up != nil; up = [up superview]) {
        if ([up isKindOfClass: [NSClipView class]]) {
            *structural = YES;
            return @"a nested scroll view";
        }
    }
    // Nothing places an opacity on a sub window: not an ancestor's, not the clip view's own.
    for (NSView *up = clip; up != nil; up = [up superview]) {
        if ([up alphaValue] < 1)
            return @"the clip view or an ancestor view is translucent";
    }
    NSUInteger budget = 5000;
    NSString *unsupported = unsupportedViewIn(clip, &budget);
    if (unsupported != nil) {
        *structural = YES;
        return unsupported;
    }
    if ([clip _hasOverlappingLaterSiblingInTree])
        return @"a later sibling view overlaps the scroll view";
    CGFloat rgb[3];
    if (![clip drawsBackground] || ![clip isOpaque] || !resolveBackground(clip, rgb))
        return @"the clip view background is not an opaque color";
    NSRect bounds = [doc bounds];
    if (bounds.size.width > MaxDocumentWidth || bounds.size.width > [clip bounds].size.width + 0.5 || !nearlyInteger(bounds.origin.x) ||
        !nearlyInteger(bounds.origin.y) || bounds.size.height < 1)
        return @"the document bounds are not supported";
    // A bounds size other than the frame size scales the drawing, and bands are laid out unscaled.
    if (fabs([doc frame].size.width - bounds.size.width) > 0.001 || fabs([doc frame].size.height - bounds.size.height) > 0.001 ||
        fabs([clip frame].size.width - [clip bounds].size.width) > 0.001 || fabs([clip frame].size.height - [clip bounds].size.height) > 0.001) {
        *structural = YES;
        return @"the document or the clip view is scaled";
    }
    // Bands of an unflipped document start at its bottom edge, which must lie on a pixel.
    if (![doc isFlipped] && !nearlyInteger(bounds.size.height))
        return @"an unflipped document has a fractional height";
    NSRect frame = [clip convertRect: [clip bounds] toView: nil];
    if (!nearlyInteger(frame.origin.x) || !nearlyInteger(frame.origin.y) || !nearlyInteger(frame.size.width) ||
        !nearlyInteger(frame.size.height) || frame.size.width < 1 || frame.size.height < 1)
        return @"the clip view does not lie on whole points";
    // The sub window shows its whole frame: a clip view cut off by an ancestor or the window would show what is cut off.
    if (!rectsNearlyEqual([clip visibleRect], [clip bounds]))
        return @"the clip view is cut off by an ancestor or the window";
    return nil;
}

// nil when the clip view is not eligible. permanent says whether to ask again only after the document, window or scale changed.
+ (NSClipViewGPUHost *) hostForClipView: (NSClipView *) clip permanentRefusal: (BOOL *) permanent {
    *permanent = NO;
    if (![self enabled] || ![NSThread isMainThread] || [clip window] == nil || ![[clip window] isVisible])
        return nil;
    BOOL structural;
    NSString *reason = [self refusalForClipView: clip structural: &structural];
    if (reason == nil && ![[[clip window] platformWindow] respondsToSelector: @selector(createSubWindowWithFrame:)]) {
        reason = @"the window has no native sub windows";
        structural = YES;
    }
    if (reason == nil) {
        NSClipViewGPUHost *host = [[[NSClipViewGPUHost alloc] init] autorelease];
        reason = [host attachToClipView: clip];
        if (reason == nil)
            return host;
        // No Wayland sub window, no EGL, no GL, a software renderer: this window will not do better.
        structural = YES;
    }
    NSLog(@"gpu-scroll: not used: %@", reason);
    *permanent = structural;
    return nil;
}

// nil when attached, else why not. What it set up is released with the host.
- (NSString *) attachToClipView: (NSClipView *) clip {
    NSWindow *window = [clip window];
    NSView *doc = [clip documentView];
    NSRect frame = [clip convertRect: [clip bounds] toView: nil];

    _sub = [[window _createSubWindowWithFrame: frame] retain];
    if (_sub == nil || ![_sub isKindOfClass: NSClassFromString(@"WaylandSubWindow")])
        return @"no Wayland sub window";
    if (CGLCreateContext(NULL, NULL, &_context) != kCGLNoError || _context == NULL)
        return @"CGL context creation failed";
    _drawable = CGLGetWindowForContext(_context, [_sub nativeWindow]);
    if (_drawable == NULL)
        return @"EGL drawable creation failed";

    CGLContextObj previous = CGLGetCurrentContext();
    if (CGLContextMakeCurrentAndAttachToWindow(_context, _drawable) != kCGLNoError)
        return @"EGL context could not be made current";
    const char *renderer = (const char *) glGetString(GL_RENDERER);
    BOOL software = renderer != NULL && (strstr(renderer, "llvmpipe") != NULL || strstr(renderer, "softpipe") != NULL);
    CGLSetCurrentContext(previous);
    if (renderer == NULL)
        return @"GL has no renderer string";
    if (software && modeValue() != '2') {
        // The same machine will not do better for the next scroll view.
        glUnusable = YES;
        return @"the GL renderer is a software rasterizer";
    }
    if (software)
        NSLog(@"gpu-scroll: software renderer %s accepted", renderer);

    _clip = clip;
    _tiles = [NSMutableDictionary new];
    _scale = [window backingScaleFactor];
    _lastFrame = frame;
    _documentSize = [doc bounds].size;
    _flipped = [doc isFlipped];
    _needsFrame = YES;
    hostCount++;
    _window = window;
    [window _noteGPUHost: 1];
    // What the views asked to be drawn so far is drawn by the bands.
    [doc _gpuClearPendingDisplay];
    NSLog(@"gpu-scroll: hosting a clip view of %.0fx%.0f points at scale %.0f", frame.size.width, frame.size.height, _scale);
    return nil;
}

- (void) dealloc {
    [self tearDown];
    [super dealloc];
}

- (void) tearDown {
    if (_tornDown)
        return;
    _tornDown = YES;
    // What is counted is let go at once, on any thread; GL and the sub window belong to the main thread.
    if (_clip != nil) {
        hostCount--;
        [_window _noteGPUHost: -1];
        _clip = nil;
        _window = nil;
    }
    // A frame being drawn runs app code, which may drop the clip view from its window: the frame ends first, then GL goes.
    if (_presenting)
        return;
    if ([NSThread isMainThread])
        [self releaseGL];
    else
        [self performSelectorOnMainThread: @selector(releaseGL) withObject: nil waitUntilDone: NO];
}

- (void) releaseGL {
    if (_glReleased)
        return;
    _glReleased = YES;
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
    if (glGetError() != GL_NO_ERROR)
        _glFailed = YES;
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

- (void) deleteAllTiles {
    for (NSClipViewGPUTile *tile in [_tiles allValues])
        glDeleteTextures(1, &tile->texture);
    [_tiles removeAllObjects];
}

static BOOL frameLogEnabled(void) {
    static int enabled = -1;
    if (enabled < 0)
        enabled = getenv("DARLING_APPKIT_FRAME_LOG") != NULL ? 1 : 0;
    return enabled == 1;
}

- (BOOL) needsFrame {
    return _needsFrame;
}

- (void) invalidateFrame {
    _needsFrame = YES;
}

- (BOOL) refusedStructurally {
    return _refusedStructurally;
}

// Stops hosting. The caller draws on the CPU from now on.
- (NSClipViewGPUResult) giveUp: (NSString *) reason restoring: (CGLContextObj) previous {
    NSLog(@"gpu-scroll: stopped: %@", reason);
    if (CGLGetCurrentContext() == _context)
        CGLSetCurrentContext(previous);
    [self tearDown];
    return NSClipViewGPUStopped;
}

- (NSClipViewGPUResult) present {
    if (_tornDown || _clip == nil)
        return NSClipViewGPUStopped;
    // GL, the sub window and the bands belong to the main thread, and a drawRect: that displays must not draw a frame inside a frame.
    if (![NSThread isMainThread] || _presenting)
        return NSClipViewGPUSkipped;
    // App code runs while a frame is drawn (the bands are the document's own drawing) and may release the host through the clip view.
    [self retain];
    _presenting = YES;
    NSClipViewGPUResult result = [self presentFrame];
    _presenting = NO;
    if (_tornDown) {
        [self releaseGL];
        result = NSClipViewGPUStopped;
    }
    [self release];
    return result;
}

// Whether app code dropped the clip view from its window, and the host with it, while a frame was drawn.
- (BOOL) endedDuringFrame: (CGLContextObj) previous {
    if (!_tornDown)
        return NO;
    NSLog(@"gpu-scroll: stopped: the clip view was released while a frame was drawn");
    if (CGLGetCurrentContext() == _context)
        CGLSetCurrentContext(previous);
    return YES;
}

- (NSClipViewGPUResult) presentFrame {
    CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
    CGLContextObj previous = CGLGetCurrentContext();
    NSWindow *window = [_clip window];
    NSView *doc = [_clip documentView];
    BOOL structural = NO;
    NSString *reason = nil;
    if (window == nil || doc == nil)
        reason = [NSClipViewGPUHost refusalForClipView: _clip structural: &structural];
    if (reason != nil)
        return [self giveUp: reason restoring: previous];
    CGFloat scale = [window backingScaleFactor];
    NSRect frame = [_clip convertRect: [_clip bounds] toView: nil];
    NSRect bounds = [doc bounds];
    NSRect visible = [_clip documentVisibleRect];

    // What a band shows depends on more than the views' own dirty state: the window's activation, the appearance, the scale.
    NSUInteger signature = ([window isKeyWindow] ? 1 : 0) | ([window isMainWindow] ? 2 : 0) | ((NSUInteger) (scale * 8) << 4) |
                           ((NSUInteger) [[_clip effectiveAppearance] hash] << 12);
    BOOL changedSize = !NSEqualSizes(bounds.size, _documentSize) || scale != _scale;

    // Asked to draw again with nothing new, as every redraw of a view above the clip view does: the sub window still shows the frame.
    if (!_needsFrame && !changedSize && signature == _signature && NSEqualRects(frame, _lastFrame) && NSEqualRects(visible, _lastVisible) &&
        _generation == NSViewHierarchyGeneration() &&
        (![_sub respondsToSelector: @selector(presentedSurface)] || [_sub performSelector: @selector(presentedSurface)] != NULL))
        return NSClipViewGPUPresented;

    reason = [NSClipViewGPUHost refusalForClipView: _clip structural: &structural];
    if (reason == nil && [doc isFlipped] != _flipped) {
        reason = @"the document changed its flip";
        structural = YES;
    }
    if ([self endedDuringFrame: previous])
        return NSClipViewGPUStopped;
    if (reason != nil) {
        _refusedStructurally = structural;
        return [self giveUp: reason restoring: previous];
    }
    _generation = NSViewHierarchyGeneration();
    // GL_NEAREST drops or doubles rows when the scroll offset lies between two pixels.
    if (!nearlyInteger(visible.origin.x * scale) || !nearlyInteger(visible.origin.y * scale))
        return [self giveUp: @"the scroll offset is not on a pixel" restoring: previous];
    CGFloat rgb[3];
    if (!resolveBackground(_clip, rgb))
        return [self giveUp: @"the clip view background is not an opaque color" restoring: previous];
    if (changedSize)
        _scale = scale;
    // Cleared before drawing: what changes during the draw asks for the next frame.
    _needsFrame = NO;

    if (CGLContextMakeCurrentAndAttachToWindow(_context, _drawable) != kCGLNoError)
        return [self giveUp: @"EGL context could not be made current" restoring: previous];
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
    if (fabs(pixels.width - frame.size.width * scale) > 0.5 || fabs(pixels.height - frame.size.height * scale) > 0.5)
        return [self giveUp: @"the drawable size differs from the clip view" restoring: previous];

    glViewport(0, 0, (GLsizei) pixels.width, (GLsizei) pixels.height);
    glMatrixMode(GL_PROJECTION);
    glLoadIdentity();
    glOrtho(0, pixels.width, pixels.height, 0, -1, 1);
    glMatrixMode(GL_MODELVIEW);
    glLoadIdentity();
    glClearColor(rgb[0], rgb[1], rgb[2], 1);
    glClear(GL_COLOR_BUFFER_BIT);
    glEnable(GL_TEXTURE_2D);
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    glTexEnvi(GL_TEXTURE_ENV, GL_TEXTURE_ENV_MODE, GL_MODULATE);
    glColor4f(1, 1, 1, 1);

    NSInteger first = (NSInteger) floor((MAX(visible.origin.y, bounds.origin.y) - bounds.origin.y) / BandRows);
    NSInteger last = (NSInteger) ceil((MIN(NSMaxY(visible), NSMaxY(bounds)) - bounds.origin.y) / BandRows) - 1;
    CFAbsoluteTime bandTime = 0;
    for (NSInteger band = first; band <= last; band++) {
        NSClipViewGPUTile *tile = [self tileForBand: band];
        if (tile == nil)
            return [self giveUp: @"a band texture could not be allocated" restoring: previous];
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
        if ([self endedDuringFrame: previous])
            return NSClipViewGPUStopped;
        if (_glFailed)
            return [self giveUp: @"a band could not be uploaded" restoring: previous];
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
    if (glGetError() != GL_NO_ERROR)
        return [self giveUp: @"GL reported an error while drawing the bands" restoring: previous];
    [self evictBandsOutside: first to: last];
    _lastVisible = visible;

    {
        static int faultEvery = -1, faultCount;
        if (faultEvery < 0)
            faultEvery = getenv("DARLING_APPKIT_GPU_FAULT_EVERY") != NULL ? atoi(getenv("DARLING_APPKIT_GPU_FAULT_EVERY")) : 0;
        if (faultEvery > 0 && ++faultCount % faultEvery == 0)
            return [self giveUp: @"DIAG-injected swap failure" restoring: previous];
    }
    CFAbsoluteTime swapStart = CFAbsoluteTimeGetCurrent();
    CGLSetDrawableRefreshRate(_context, [_sub refreshMillihertz]);
    if (CGLFlushDrawable(_context) != kCGLNoError)
        return [self giveUp: @"the swap failed" restoring: previous];
    [_sub flush];
    CFAbsoluteTime end = CFAbsoluteTimeGetCurrent();
    CGLSetCurrentContext(previous);

    if (frameLogEnabled()) {
        // bands is the part of draw spent drawing the document into bitmaps and uploading them, swap what glFinish, the swap and the
        // commit of the parent took.
        NSLog(@"frame-log gpu interval %.1f ms draw %.1f ms bands %.1f ms swap %.1f ms (%.0f px)",
              _lastPresent > 0 ? (start - _lastPresent) * 1000.0 : 0.0, (end - start) * 1000.0, bandTime * 1000.0, (end - swapStart) * 1000.0,
              _renderedPixels);
        _renderedPixels = 0;
        _lastPresent = start;
    }
    return NSClipViewGPUPresented;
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

#include <dlfcn.h>
#include <signal.h>
#include <stdio.h>
#include <unistd.h>
#include <sys/ucontext.h>

static void diagLine(const char *what, void *addr) {
    Dl_info info;
    char line[512];
    if (addr != NULL && dladdr(addr, &info) != 0 && info.dli_fname != NULL)
        snprintf(line, sizeof line, "DIAG-BT %s %p %s +0x%lx %s\n", what, addr, info.dli_fname, (unsigned long) ((char *) addr - (char *) info.dli_fbase),
                 info.dli_sname != NULL ? info.dli_sname : "");
    else
        snprintf(line, sizeof line, "DIAG-BT %s %p\n", what, addr);
    write(2, line, strlen(line));
}

static void diagCrash(int sig, siginfo_t *si, void *uc) {
    ucontext_t *context = uc;
    char line[256];
    snprintf(line, sizeof line, "DIAG-BT signal %d fault address %p\n", sig, si->si_addr);
    write(2, line, strlen(line));
    diagLine("pc", (void *) context->uc_mcontext->__ss.__pc);
    diagLine("lr", (void *) context->uc_mcontext->__ss.__lr);
    snprintf(line, sizeof line, "DIAG-BT x0 %p x1 %p x2 %p x19 %p x20 %p\n", (void *) context->uc_mcontext->__ss.__x[0],
             (void *) context->uc_mcontext->__ss.__x[1], (void *) context->uc_mcontext->__ss.__x[2], (void *) context->uc_mcontext->__ss.__x[19],
             (void *) context->uc_mcontext->__ss.__x[20]);
    write(2, line, strlen(line));
    void **frame = (void **) context->uc_mcontext->__ss.__fp;
    for (int i = 0; i < 40 && frame != NULL && ((uintptr_t) frame & 7) == 0 && (uintptr_t) frame > 0x10000; i++) {
        diagLine("frame", frame[1]);
        frame = (void **) frame[0];
    }
    _exit(139);
}

__attribute__((constructor)) static void diagInstallCrashHandler(void) {
    if (getenv("DARLING_APPKIT_CRASH_BT") == NULL)
        return;
    struct sigaction action;
    memset(&action, 0, sizeof action);
    action.sa_sigaction = diagCrash;
    action.sa_flags = SA_SIGINFO;
    sigaction(SIGSEGV, &action, NULL);
    sigaction(SIGBUS, &action, NULL);
    sigaction(SIGABRT, &action, NULL);
}
