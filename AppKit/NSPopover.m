/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Developers

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#import <AppKit/NSEvent.h>
#import <AppKit/NSPanel.h>
#import <AppKit/NSPopover.h>
#import <AppKit/NSScreen.h>
#import <AppKit/NSToolbarItem.h>
#import <AppKit/NSView.h>
#import <AppKit/NSViewController.h>

@interface NSToolbarItem (PopoverInternal)
- (NSView *) _enclosingView;
@end

NSNotificationName const NSPopoverDidCloseNotification = @"NSPopoverDidCloseNotification";
NSNotificationName const NSPopoverWillCloseNotification = @"NSPopoverWillCloseNotification";
NSNotificationName const NSPopoverWillShowNotification = @"NSPopoverWillShowNotification";
NSNotificationName const NSPopoverDidShowNotification = @"NSPopoverDidShowNotification";

@implementation NSPopover

@synthesize behavior = _behavior;
@synthesize animates = _animates;
@synthesize contentSize = _contentSize;
@synthesize contentViewController = _contentViewController;
@synthesize delegate = _delegate;
@synthesize positioningRect = _positioningRect;

- (instancetype) init {
    if ((self = [super init]))
        _animates = YES;
    return self;
}

// Keyed-archive names as GNUstep's NSPopover (LGPL, libs-gui) reads them.
- (instancetype) initWithCoder: (NSCoder *) coder {
    if (![coder allowsKeyedCoding])
        [NSException raise: NSInvalidArgumentException
                    format: @"%@ only decodes keyed archives", [self class]];
    if ((self = [super initWithCoder: coder])) {
        _behavior = [coder decodeIntegerForKey: @"NSBehavior"];
        _animates = [coder decodeBoolForKey: @"NSAnimates"];
        _contentSize = NSMakeSize([coder decodeDoubleForKey: @"NSContentWidth"],
                                  [coder decodeDoubleForKey: @"NSContentHeight"]);
        _contentViewController = [[coder decodeObjectForKey: @"NSContentViewController"] retain];
    }
    return self;
}

- (NSPanel *) _panel {
    return _panel;
}

- (void) _stopTransientMonitor {
    if (_localEventMonitor != nil) {
        [NSEvent removeMonitor: _localEventMonitor];
        [_localEventMonitor release];
        _localEventMonitor = nil;
    }
}

- (void) dealloc {
    [self _stopTransientMonitor];
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    [_panel orderOut: nil];
    [_panel release];
    [_contentViewController release];
    [_appearance release];
    [super dealloc];
}

- (NSAppearance *) appearance {
    return [[_appearance retain] autorelease];
}

- (void) setAppearance: (NSAppearance *) appearance {
    if (_appearance != appearance) {
        [_appearance release];
        _appearance = [appearance retain];
    }
    [_panel setAppearance: [self effectiveAppearance]];
}

- (NSAppearance *) effectiveAppearance {
    if (_appearance != nil)
        return _appearance;
    NSWindow *parent = [_panel parentWindow];
    if (parent != nil)
        return [parent effectiveAppearance];
    return [NSAppearance currentDrawingAppearance];
}

- (BOOL) isShown {
    return [_panel isVisible];
}

- (void) _notify: (NSNotificationName) name delegateSelector: (SEL) selector {
    NSNotification *note = [NSNotification notificationWithName: name object: self];
    if ([_delegate respondsToSelector: selector])
        [_delegate performSelector: selector withObject: note];
    [[NSNotificationCenter defaultCenter] postNotification: note];
}

- (void) showRelativeToRect: (NSRect) positioningRect
                     ofView: (NSView *) positioningView
              preferredEdge: (NSRectEdge) preferredEdge
{
    NSWindow *window = [positioningView window];
    if (window == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"NSPopover positioning view %@ is not in a window", positioningView];
    if (_contentViewController == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"NSPopover %@ has no content view controller", self];

    NSView *content = [_contentViewController view];
    NSSize size = _contentSize;
    if (size.width <= 0 || size.height <= 0) {
        [content layoutSubtreeIfNeeded];
        NSSize frameSize = [content frame].size;
        NSSize intrinsic = [content intrinsicContentSize];
        NSSize fitSize = [content fittingSize];
        if (size.width <= 0) {
            if (intrinsic.width > 0)
                size.width = intrinsic.width;
            else if (fitSize.width > 0)
                size.width = fitSize.width;
            else
                size.width = frameSize.width > 0 ? frameSize.width : 1.0;
        }
        if (size.height <= 0) {
            if (intrinsic.height > 0)
                size.height = intrinsic.height;
            else if (fitSize.height > 0)
                size.height = fitSize.height;
            else
                size.height = frameSize.height > 0 ? frameSize.height : 1.0;
        }
    }
    if (NSIsEmptyRect(positioningRect))
        positioningRect = [positioningView bounds];
    _positioningRect = positioningRect;

    // The edge is given in the positioning view's coordinates; screen coordinates are never flipped.
    if ([positioningView isFlipped] && (preferredEdge == NSMinYEdge || preferredEdge == NSMaxYEdge))
        preferredEdge = preferredEdge == NSMinYEdge ? NSMaxYEdge : NSMinYEdge;
    NSRect anchor = [window convertRectToScreen: [positioningView convertRect: positioningRect toView: nil]];
    NSPoint origin;
    switch (preferredEdge) {
    case NSMinXEdge:
        origin = NSMakePoint(NSMinX(anchor) - size.width, NSMidY(anchor) - size.height / 2);
        break;
    case NSMaxXEdge:
        origin = NSMakePoint(NSMaxX(anchor), NSMidY(anchor) - size.height / 2);
        break;
    case NSMinYEdge:
        origin = NSMakePoint(NSMidX(anchor) - size.width / 2, NSMinY(anchor) - size.height);
        break;
    default:
        origin = NSMakePoint(NSMidX(anchor) - size.width / 2, NSMaxY(anchor));
        break;
    }

    NSScreen *screen = [window screen] ?: [NSScreen mainScreen];
    if (screen != nil) {
        NSRect bounds = [screen visibleFrame];
        if (bounds.size.width > 0 && bounds.size.height > 0) {
            if (preferredEdge == NSMinYEdge || preferredEdge == NSMaxYEdge) {
                if (origin.y + size.height > NSMaxY(bounds) && NSMinY(anchor) - size.height >= NSMinY(bounds))
                    origin.y = NSMinY(anchor) - size.height;
                else if (origin.y < NSMinY(bounds) && NSMaxY(anchor) + size.height <= NSMaxY(bounds))
                    origin.y = NSMaxY(anchor);
            } else {
                if (origin.x + size.width > NSMaxX(bounds) && NSMinX(anchor) - size.width >= NSMinX(bounds))
                    origin.x = NSMinX(anchor) - size.width;
                else if (origin.x < NSMinX(bounds) && NSMaxX(anchor) + size.width <= NSMaxX(bounds))
                    origin.x = NSMaxX(anchor);
            }
            origin.x = MAX(NSMinX(bounds), MIN(origin.x, NSMaxX(bounds) - size.width));
            origin.y = MAX(NSMinY(bounds), MIN(origin.y, NSMaxY(bounds) - size.height));
        }
    }

    if (_panel == nil) {
        _panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, size.width, size.height)
                                            styleMask: NSWindowStyleMaskBorderless
                                              backing: NSBackingStoreBuffered
                                                defer: NO];
        [_panel setReleasedWhenClosed: NO];
        [_panel setLevel: NSPopUpMenuWindowLevel];
        [_panel setDelegate: (id<NSWindowDelegate>) self];
        [[NSNotificationCenter defaultCenter] addObserver: self
                                                 selector: @selector(_panelWillClose:)
                                                     name: NSWindowWillCloseNotification
                                                   object: _panel];
    }
    [_panel setContentView: content];
    [_panel setParentWindow: window];
    [_panel setAppearance: [self effectiveAppearance]];
    [_panel setFrame: NSMakeRect(origin.x, origin.y, size.width, size.height) display: NO];

    [self _notify: NSPopoverWillShowNotification delegateSelector: @selector(popoverWillShow:)];
    [_panel orderFront: nil];
    [self _stopTransientMonitor];
    if (_behavior == NSPopoverBehaviorTransient || _behavior == NSPopoverBehaviorSemitransient) {
        __block NSPopover *weakSelf = self;
        _localEventMonitor = [[NSEvent addLocalMonitorForEventsMatchingMask:
                (NSLeftMouseDownMask | NSRightMouseDownMask | NSKeyDownMask)
                handler: ^NSEvent *(NSEvent *event) {
            if (![weakSelf isShown])
                return event;
            NSPopoverBehavior behavior = [weakSelf behavior];
            if (behavior == NSPopoverBehaviorApplicationDefined)
                return event;
            if ([event type] == NSKeyDown && [event keyCode] == 53) {
                [weakSelf performClose: nil];
                return nil;
            }
            NSPanel *panel = [weakSelf _panel];
            if (([event type] == NSLeftMouseDown || [event type] == NSRightMouseDown) &&
                [event window] != panel &&
                (behavior == NSPopoverBehaviorTransient || [event window] == [panel parentWindow])) {
                [weakSelf performClose: nil];
            }
            return event;
        }] retain];
    }
    [self _notify: NSPopoverDidShowNotification delegateSelector: @selector(popoverDidShow:)];
}

- (void) showRelativeToToolbarItem: (NSToolbarItem *) toolbarItem {
    if (toolbarItem == nil)
        [NSException raise: NSInvalidArgumentException
                    format: @"NSPopover %@ toolbarItem must not be nil", self];
    NSView *view = [toolbarItem view] != nil ? [toolbarItem view] : [toolbarItem _enclosingView];
    [self showRelativeToRect: view != nil ? [view bounds] : NSZeroRect
                      ofView: view
               preferredEdge: [view isFlipped] ? NSRectEdgeMaxY : NSRectEdgeMinY];
}

- (void) performClose: (id) sender {
    if ([_delegate respondsToSelector: @selector(popoverShouldClose:)] &&
        ![_delegate popoverShouldClose: self])
        return;
    [self close];
}

- (void) _popoverDismissFromHost {
    [self close];
}

- (void) _panelWillClose: (NSNotification *) note {
    [self _stopTransientMonitor];
    [self _notify: NSPopoverWillCloseNotification delegateSelector: @selector(popoverWillClose:)];
    [self _notify: NSPopoverDidCloseNotification delegateSelector: @selector(popoverDidClose:)];
}

- (void) close {
    if (![self isShown])
        return;
    [self _stopTransientMonitor];
    [self _notify: NSPopoverWillCloseNotification delegateSelector: @selector(popoverWillClose:)];
    [_panel orderOut: nil];
    [self _notify: NSPopoverDidCloseNotification delegateSelector: @selector(popoverDidClose:)];
}

@end

@interface NSPopoverFrame : NSView {
    BOOL _usesLayerMasking;
    NSEdgeInsets _contentInset;
    NSRectEdge _anchorEdge;
}
@property BOOL usesLayerMasking;
// GUESS: the argument types of -setContentInset: and -setAnchorEdge: are not documented; NSEdgeInsets and NSRectEdge are the usual types.
@property NSEdgeInsets contentInset;
@property NSRectEdge anchorEdge;
@end

@implementation NSPopoverFrame
@synthesize usesLayerMasking = _usesLayerMasking;
@synthesize contentInset = _contentInset;
@synthesize anchorEdge = _anchorEdge;
@end
