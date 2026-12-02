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

#import <AppKit/NSClipView.h>
#import <objc/message.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSCursor.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSScrollView.h>
#import <Foundation/NSKeyedArchiver.h>

extern int O2ContextBuiltinCopyBitsCount;

@implementation NSClipView

- (void) encodeWithCoder: (NSCoder *) coder {
    NSUnimplementedMethod();
}

- initWithCoder: (NSCoder *) coder {
    [super initWithCoder: coder];

    if ([coder allowsKeyedCoding]) {
        NSKeyedUnarchiver *keyed = (NSKeyedUnarchiver *) coder;
        unsigned flags = [keyed decodeIntForKey: @"NScvFlags"];

        _drawsBackground = (flags & 0x04) ? YES : NO;
        // The archive does not say; AppKit's default, which an app changes with -setCopiesOnScroll:, is on.
        _copiesOnScroll = YES;
        _backgroundColor = [[keyed decodeObjectForKey: @"NSBGColor"] retain];
        _docView = [[keyed decodeObjectForKey: @"NSDocView"] retain];
        _automaticallyAdjustsContentInsets =
                [keyed containsValueForKey: @"NSAutomaticallyAdjustsContentInsets"]
                        ? [keyed decodeBoolForKey: @"NSAutomaticallyAdjustsContentInsets"]
                        : YES;

        if (_docView != nil)
            [[NSNotificationCenter defaultCenter]
                    addObserver: self
                       selector: @selector(viewFrameChanged:)
                           name: NSViewFrameDidChangeNotification
                         object: _docView];
        [[NSNotificationCenter defaultCenter]
                addObserver: self
                   selector: @selector(viewBoundsChanged:)
                       name: NSViewBoundsDidChangeNotification
                     object: _docView];
    } else {
        NSInteger version = [coder versionForClassName: @"NSClipView"];
        NSLog(@"[NSClipView initWithCoder] unkeyed version=%ld", (long)version);
        [self setAutoresizesSubviews: YES];

        _backgroundColor = [[coder decodeObject] retain];

        id docCursor = nil;
        id docView = nil;
        uint8_t copyOnScroll = 0, drawsBg = 0, flag3 = 0;

        [coder decodeValuesOfObjCTypes: "@@ccc", &docCursor, &docView,
                                        &copyOnScroll, &drawsBg, &flag3];

        if ([docCursor isKindOfClass: [NSColor class]]) {
            _backgroundColor = [docCursor retain];
        } else if ([docCursor isKindOfClass: [NSCursor class]]) {
            _documentCursor = [docCursor retain];
        }

        if ([docView isKindOfClass: [NSView class]]) {
            [self setDocumentView: docView];
        } else if ([[self subviews] count] > 0) {
            NSView *document = [[self subviews] objectAtIndex: 0];
            if ([document isKindOfClass: [NSView class]]) {
                [document retain];
                [document removeFromSuperview];
                [self setDocumentView: document];
                [document release];
            }
        }
        _copiesOnScroll = copyOnScroll ? YES : NO;
        _drawsBackground = drawsBg ? YES : NO;
    }
    return self;
}

- initWithFrame: (NSRect) frame {
    [super initWithFrame: frame];
    _backgroundColor = [[NSColor controlBackgroundColor] retain];
    _drawsBackground = YES;
    _copiesOnScroll = YES; // AppKit's default
    _automaticallyAdjustsContentInsets = YES;
    return self;
}

- (void) dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    [_backgroundColor release];
    [_docView release];
    [super dealloc];
}

- (BOOL) drawsBackground {
    return _drawsBackground;
}

// Stored only: document view layout doesn't apply content insets yet.
- (BOOL) automaticallyAdjustsContentInsets {
    return _automaticallyAdjustsContentInsets;
}

- (void) setAutomaticallyAdjustsContentInsets: (BOOL) value {
    _automaticallyAdjustsContentInsets = value;
}

- (NSEdgeInsets) contentInsets {
    return _contentInsets;
}

- (void) setContentInsets: (NSEdgeInsets) insets {
    _contentInsets = insets;
}

- (BOOL) copiesOnScroll {
    return _copiesOnScroll;
}

- (NSColor *) backgroundColor {
    return _backgroundColor;
}

- (NSCursor *) documentCursor {
    return _documentCursor;
}

- (id) documentView {
    return _docView;
}

- (void) setDrawsBackground: (BOOL) value {
    _drawsBackground = value;
    [self setNeedsDisplay: YES];
}

- (void) setCopiesOnScroll: (BOOL) value {
    _copiesOnScroll = value;
}

- (void) setBackgroundColor: (NSColor *) color {
    color = [color copy];
    [_backgroundColor release];
    _backgroundColor = color;
}

- (void) setDocumentCursor: (NSCursor *) value {
    value = [value retain];
    [_documentCursor release];
    _documentCursor = value;
    NSUnimplementedMethod();
}

- (void) setDocumentView: (NSView *) view {
    if (_docView != nil) {
        [[NSNotificationCenter defaultCenter]
                removeObserver: self
                          name: NSViewFrameDidChangeNotification
                        object: _docView];
        [[NSNotificationCenter defaultCenter]
                removeObserver: self
                          name: NSViewBoundsDidChangeNotification
                        object: _docView];
    }

    [_docView removeFromSuperview];

    view = [view retain];
    [_docView release];
    _docView = view;

    [self addSubview: view];

    if (_docView != nil) {
        [[NSNotificationCenter defaultCenter]
                addObserver: self
                   selector: @selector(viewFrameChanged:)
                       name: NSViewFrameDidChangeNotification
                     object: _docView];
        [[NSNotificationCenter defaultCenter]
                addObserver: self
                   selector: @selector(viewBoundsChanged:)
                       name: NSViewBoundsDidChangeNotification
                     object: _docView];
    }
}

- (NSRect) documentRect {
    NSUnimplementedMethod();
    return NSMakeRect(0, 0, 0, 0);
}

- (NSRect) documentVisibleRect {
    return [self convertRect: [self bounds] toView: _docView];
}

- (NSPoint) constrainScrollPoint: (NSPoint) point {
    NSRect bounds = [self bounds];
    NSRect docFrame = [[self documentView] frame];

    if (point.y < docFrame.origin.y)
        point.y = docFrame.origin.y;

    if (point.x < docFrame.origin.x)
        point.x = docFrame.origin.x;

    if (docFrame.size.height < bounds.size.height)
        point.y = docFrame.origin.y;
    else if (point.y + bounds.size.height > NSMaxY(docFrame))
        point.y = NSMaxY(docFrame) - bounds.size.height;

    if (docFrame.size.width < bounds.size.width)
        point.x = docFrame.origin.x;
    else if (point.x + bounds.size.width > NSMaxX(docFrame))
        point.x = NSMaxX(docFrame) - bounds.size.width;

    return point;
}

- (NSPoint) _scrollPoint {
    return [self bounds].origin;
}

- (void) viewBoundsChanged: (NSNotification *) note {
    [self scrollToPoint: [self _scrollPoint]];

    // Be sure our scrollbars are in sync with the new docview bounds
    if ([[self superview] isKindOfClass: [NSScrollView class]]) {
        NSScrollView *sv = (NSScrollView *) [self superview];
        [sv tile]; // tiling might be needed if autohide scrollers is enabled
        [sv reflectScrolledClipView: self];
    }
}

- (void) viewFrameChanged: (NSNotification *) note {
    [self scrollToPoint: [self _scrollPoint]];

    // Be sure our scrollbars are in sync with the new docview frame
    if ([[self superview] isKindOfClass: [NSScrollView class]]) {
        NSScrollView *sv = (NSScrollView *) [self superview];
        [sv tile]; // tiling might be needed if autohide scrollers is enabled
        [sv reflectScrolledClipView: self];
    }

    // if the docview doesn't completely fill the clip view, we need a redraw
    // because some of our content has been revealed
    NSRect visibleRect = [self visibleRect];
    NSRect frame = [_docView frame];
    if (NSContainsRect(frame, visibleRect) == NO) {
        [self setNeedsDisplay: YES];
    }
}

- (BOOL) isOpaque {
    return _drawsBackground && [_backgroundColor alphaComponent] >= 1.;
}

- (BOOL) isFlipped {
    return [_docView isFlipped];
}

- (void) drawRect: (NSRect) rect {
    if ([_docView isOpaque]) {
        NSRect frame = [_docView frame];

        // if the docview completely fills the drawing rect, don't draw the
        // background
        if (NSContainsRect(frame, rect))
            return;
    }

    if ([self drawsBackground]) {
        [_backgroundColor setFill];
        NSRectFill(rect);
    }
}

- (BOOL) autoscroll: (NSEvent *) event {
    NSRect bounds = [self bounds];
    NSPoint point = [self convertPoint: [event locationInWindow] fromView: nil];
    int deltax = 0, deltay = 0;
    NSView *superview = [self superview];

    if (NSMouseInRect(point, bounds, [self isFlipped]))
        return NO;

    if (![superview isKindOfClass: [NSScrollView class]] ||
        [(NSScrollView *) [self superview] hasVerticalScroller]) {
        if (point.y < NSMinY(bounds))
            deltay = NSMinY(bounds) - point.y;
        else if (point.y > NSMaxY(bounds))
            deltay = NSMaxY(bounds) - point.y;
        if (deltay < -bounds.size.height)
            deltay = -bounds.size.height;
        if (deltay > bounds.size.height)
            deltay = bounds.size.height;
    }
    if (![superview isKindOfClass: [NSScrollView class]] ||
        [(NSScrollView *) [self superview] hasHorizontalScroller]) {
        if (point.x < NSMinX(bounds))
            deltax = NSMinX(bounds) - point.x;
        else if (point.x > NSMaxX(bounds))
            deltax = NSMaxX(bounds) - point.x;
        if (deltax < -bounds.size.width)
            deltax = -bounds.size.width;
        if (deltax > bounds.size.width)
            deltax = bounds.size.width;
    }

    // "Returns YES if any scrolling is performed; otherwise returns NO." -
    // AppKit documentation
    if (deltax != 0.f || deltay != 0.f) {
        bounds.origin.y -= deltay;
        bounds.origin.x -= deltax;
        [self scrollToPoint: bounds.origin];
        // Return YES only if some scrolling really happened
        return NSEqualPoints(bounds.origin, _bounds.origin) == NO;
    } else {
        return NO;
    }
}

// Scrolls by moving the pixels the window already shows and drawing only what the move uncovers, as -copiesOnScroll promises. NO
// means nothing was moved and the whole view has to be drawn again: the move is not onto whole device pixels, the view cannot draw
// now, or nothing of what is shown stays in view. The bounds are not changed here.
// The part of rect (in this view's coordinates) that is made of whole rows of a table-like document view, or the empty rect.
- (NSRect) _keptRect: (NSRect) rect alignedToRowsOfDocumentView: (NSView *) document {
    if (document == nil || ![document respondsToSelector: @selector(rowsInRect:)] ||
        ![document respondsToSelector: @selector(rectOfRow:)])
        return rect;

    NSRect inDocument = [document convertRect: rect fromView: self];
    NSRange rows = ((NSRange (*) (id, SEL, NSRect)) objc_msgSend)(document, @selector(rowsInRect:), inDocument);
    if (rows.length == 0)
        return NSZeroRect;

    NSInteger first = (NSInteger) rows.location, last = (NSInteger) NSMaxRange(rows) - 1;
    NSRect (*rectOfRow) (id, SEL, NSInteger) = (NSRect (*) (id, SEL, NSInteger)) objc_msgSend;
    NSRect firstRect = rectOfRow(document, @selector(rectOfRow:), first);
    NSRect lastRect = rectOfRow(document, @selector(rectOfRow:), last);

    if (NSMinY(firstRect) < NSMinY(inDocument) - 0.01) {
        first++;
        firstRect = rectOfRow(document, @selector(rectOfRow:), first);
    }
    if (NSMaxY(lastRect) > NSMaxY(inDocument) + 0.01) {
        last--;
        lastRect = rectOfRow(document, @selector(rectOfRow:), last);
    }
    if (last < first)
        return NSZeroRect;

    CGFloat top = MIN(MIN(NSMinY(firstRect), NSMinY(lastRect)), MIN(NSMaxY(firstRect), NSMaxY(lastRect)));
    CGFloat bottom = MAX(MAX(NSMinY(firstRect), NSMinY(lastRect)), MAX(NSMaxY(firstRect), NSMaxY(lastRect)));
    NSRect whole = NSMakeRect(NSMinX(inDocument), top, NSWidth(inDocument), bottom - top);
    return [self convertRect: NSIntersectionRect(whole, inDocument) fromView: document];
}

- (BOOL) _moveShownPixelsForScrollTo: (NSPoint) point exposed: (NSRect *) exposedStrips count: (NSUInteger *) count {
    NSWindow *window = [self window];
    NSRect oldBounds = [self bounds];
    NSRect newBounds = NSOffsetRect(oldBounds, point.x - oldBounds.origin.x, point.y - oldBounds.origin.y);
    NSRect kept = NSIntersectionRect(oldBounds, newBounds);

    *count = 0;
    // Off: in this backend the views draw through layer contexts and the window has no bitmap context to move pixels in outside a
    // display pass (NSCurrentGraphicsPort() is not a usable context there; a run at render scale 2 showed it, with the copy never
    // happening and stale rows left in the list). A scroll draws the whole view again, as before. -copiesOnScroll stays as stored.
    return NO;
    // A row that straddles the edge of the moved picture would be drawn in two parts, each with its own rounding of the text to
    // device pixels, and look split. The moved part is cut along row edges when the document view has rows.
    kept = [self _keptRect: kept alignedToRowsOfDocumentView: [self documentView]];
    static unsigned diagCalls, diagNoFlag, diagNoWindow, diagNoOverlap, diagScale, diagFraction, diagMoved;
    diagCalls++;
    if (diagCalls <= 40)
        NSLog(@"DIAG-COS calls %u moved %u noFlag %u noWindow %u noOverlap %u scale %u fraction %u", diagCalls, diagMoved, diagNoFlag,
              diagNoWindow, diagNoOverlap, diagScale, diagFraction);
    if (!_copiesOnScroll) { diagNoFlag++; return NO; }
    if (window == nil || ![window isVisible]) { diagNoWindow++; return NO; }
    if (NSIsEmptyRect(kept)) { diagNoOverlap++; return NO; }

    // Whole device pixels only (the scroll point is snapped to them in -scrollToPoint:, as AppKit does).
    NSSize shift = [self convertSize: NSMakeSize(point.x - oldBounds.origin.x, point.y - oldBounds.origin.y) toView: nil];
    CGFloat scale = [window backingScaleFactor];
    CGFloat deviceX = shift.width * scale, deviceY = shift.height * scale;
    if (fabs(deviceX - round(deviceX)) > 0.001 || fabs(deviceY - round(deviceY)) > 0.001) { diagFraction++; return NO; }
    diagMoved++;

    // What the previous step uncovered is not on the window yet when it is still to be drawn, and its place is in the old picture's
    // coordinates: the whole view is drawn again then, instead of forcing a draw for every scroll event.
    if ([self needsDisplay])
        return NO;

    // The kept part of the old picture moves to where it belongs after the scroll: the origin moves by delta, the content by -delta.
    // Outside a display pass the window may have no drawing context to move pixels in (drawing goes through layer contexts); then
    // nothing moved, and the whole view has to be drawn again.
    if (![self lockFocusIfCanDraw])
        return NO;
    if (NSCurrentGraphicsPort() == NULL) {
        [self unlockFocus];
        return NO;
    }
    int copiesBefore = O2ContextBuiltinCopyBitsCount;
    NSCopyBits([self gState], kept,
               NSMakePoint(NSMinX(kept) + (oldBounds.origin.x - point.x), NSMinY(kept) + (oldBounds.origin.y - point.y)));
    {
        static BOOL logged;
        if (!logged) {
            logged = YES;
            id port = (id) NSCurrentGraphicsPort();
            NSLog(@"DIAG-PORT class %@ copies %d -> %d", [port class], copiesBefore, O2ContextBuiltinCopyBitsCount);
        }
    }
    [self unlockFocus];
    if (O2ContextBuiltinCopyBitsCount == copiesBefore)
        return NO; // this kind of context did not move anything

    // What the new bounds show beyond the kept part: full-width bands above and below it, and bands at its sides.
    NSUInteger n = 0;
    if (NSMinY(kept) > NSMinY(newBounds))
        exposedStrips[n++] = NSMakeRect(NSMinX(newBounds), NSMinY(newBounds), NSWidth(newBounds), NSMinY(kept) - NSMinY(newBounds));
    if (NSMaxY(kept) < NSMaxY(newBounds))
        exposedStrips[n++] = NSMakeRect(NSMinX(newBounds), NSMaxY(kept), NSWidth(newBounds), NSMaxY(newBounds) - NSMaxY(kept));
    if (NSMinX(kept) > NSMinX(newBounds))
        exposedStrips[n++] = NSMakeRect(NSMinX(newBounds), NSMinY(kept), NSMinX(kept) - NSMinX(newBounds), NSHeight(kept));
    if (NSMaxX(kept) < NSMaxX(newBounds))
        exposedStrips[n++] = NSMakeRect(NSMaxX(kept), NSMinY(kept), NSMaxX(newBounds) - NSMaxX(kept), NSHeight(kept));
    *count = n;
    {
        static unsigned diagStrips;
        if (diagStrips++ < 12) {
            NSMutableString *list = [NSMutableString string];
            for (NSUInteger i = 0; i < n; i++)
                [list appendFormat: @" %@", NSStringFromRect(exposedStrips[i])];
            NSLog(@"DIAG-STRIPS old %@ new %@ kept %@ strips:%@", NSStringFromRect(oldBounds), NSStringFromRect(newBounds), NSStringFromRect(kept), list);
        }
    }
    return YES;
}

- (void) scrollToPoint: (NSPoint) point {
    point = [self constrainScrollPoint: point];
    if (_copiesOnScroll && [self window] != nil) {
        CGFloat scale = [[self window] backingScaleFactor];
        if (scale > 0) {
            point.x = round(point.x * scale) / scale;
            point.y = round(point.y * scale) / scale;
        }
    }
    // Not need for more work and a full redislay if we don't really scroll
    if (!NSEqualPoints(point, _bounds.origin)) {
        NSRect strips[4];
        NSUInteger stripCount = 0;
        BOOL moved = [self _moveShownPixelsForScrollTo: point exposed: strips count: &stripCount];

        [self setBoundsOrigin: point];
        if (moved) {
            // The moved picture is only whole once the uncovered strips are drawn into it, and the window can be presented before
            // the next display pass: the strips are drawn now (the views of the rows that come into view first are put in place, as
            // -viewWillDraw is for), so that no half-finished frame is ever shown.
            [self viewWillDraw];
            // Rows are drawn without a background of their own, over whatever the view showed before. A full redraw paints the
            // background first; the strips would otherwise show the old pixels under the new rows (rows seen twice on top of each
            // other), so they are cleared to the background of the document view, or of this view, first.
            NSColor *background = nil;
            NSView *document = [self documentView];
            if ([document respondsToSelector: @selector(backgroundColor)])
                background = [(id) document backgroundColor];
            if (background == nil && _drawsBackground)
                background = _backgroundColor;
            if (background != nil && [background alphaComponent] > 0.0 && [self lockFocusIfCanDraw]) {
                [background setFill];
                for (NSUInteger i = 0; i < stripCount; i++)
                    NSRectFill(strips[i]);
                [self unlockFocus];
            }
            for (NSUInteger i = 0; i < stripCount; i++)
                [self displayRect: strips[i]];
        } else
            [self setNeedsDisplay: YES];

        if ([[self superview] isKindOfClass: [NSScrollView class]])
            [[self superview] reflectScrolledClipView: self];
    }
}

@end
