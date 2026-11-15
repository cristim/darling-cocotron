/*
 This file is part of Darling.

 Copyright (C) 2026 Darling developers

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

// From Apple's documentation: the default style is split; a split button shows a menu control that someone must click to
// show the menu; a unified button hides that control and shows its menu in response to a long press; clicking the title or
// image performs the default action; the button does not use a cell and takes no contextual menu.
// GUESS (not in the public documentation, not observed on a Mac), all of it:
//  - the raw values of NSComboButtonStyle (split 0, unified 1);
//  - the other defaults: imageScaling NSImageScaleProportionallyDown, title @"", enabled;
//  - the menu control of a split button is the trailing 20 pt; a long press is a mouse-down held for 0.5 s without a
//    mouse-up (the duration is not documented), after which the menu pops up and no action is sent;
//  - a nil menu is replaced by an empty one (the documentation declares the menu non-optional);
//  - -performClick: sends the action when one is set and does nothing otherwise (as NSControl's does: a menu cannot
//    be popped up without an event); a disabled button ignores clicks (the enabled state is kept here because the
//    button has no cell, which is where NSControl keeps it).
// Drawing is a plain rounded bezel with the image and the title, plus a chevron and divider in split style; it is not
// Apple's artwork.

#import <AppKit/NSAttributedString.h>
#import <AppKit/NSBezierPath.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSComboButton.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSStringDrawing.h>

static const CGFloat kIndicatorWidth = 20;
static const NSTimeInterval kLongPressSeconds = 0.5;

@implementation NSComboButton {
    NSString *_title;
    NSImage *_image;
    NSImageScaling _imageScaling;
    NSComboButtonStyle _style;
    BOOL _enabled;
}

+ (Class) cellClass {
    return Nil;
}

- (instancetype) initWithFrame: (NSRect) frame {
    if ((self = [super initWithFrame: frame])) {
        _title = @"";
        _imageScaling = NSImageScaleProportionallyDown;
        _style = NSComboButtonStyleSplit;
        _enabled = YES;
        [super setMenu: [[[NSMenu alloc] initWithTitle: @""] autorelease]];
    }
    return self;
}

+ (instancetype) comboButtonWithTitle: (NSString *) title
                                image: (NSImage *) image
                                 menu: (NSMenu *) menu
                               target: (id) target
                               action: (SEL) action {
    NSComboButton *button = [[[self alloc] initWithFrame: NSMakeRect(0, 0, 80, 24)] autorelease];
    [button setTitle: title];
    [button setImage: image];
    [button setMenu: menu];
    [button setTarget: target];
    [button setAction: action];
    return button;
}

+ (instancetype) comboButtonWithTitle: (NSString *) title menu: (NSMenu *) menu target: (id) target action: (SEL) action {
    return [self comboButtonWithTitle: title image: nil menu: menu target: target action: action];
}

+ (instancetype) comboButtonWithImage: (NSImage *) image menu: (NSMenu *) menu target: (id) target action: (SEL) action {
    return [self comboButtonWithTitle: @"" image: image menu: menu target: target action: action];
}

- (void) dealloc {
    [_title release];
    [_image release];
    [super dealloc];
}

- (NSString *) title {
    return _title;
}

- (void) setTitle: (NSString *) title {
    title = [(title ? title : @"") copy];
    [_title release];
    _title = title;
    [self setNeedsDisplay: YES];
}

- (NSImage *) image {
    return _image;
}

- (void) setImage: (NSImage *) image {
    image = [image retain];
    [_image release];
    _image = image;
    [self setNeedsDisplay: YES];
}

- (NSImageScaling) imageScaling {
    return _imageScaling;
}

- (void) setImageScaling: (NSImageScaling) scaling {
    _imageScaling = scaling;
    [self setNeedsDisplay: YES];
}

- (NSComboButtonStyle) style {
    return _style;
}

- (void) setStyle: (NSComboButtonStyle) style {
    _style = style;
    [self setNeedsDisplay: YES];
}

- (BOOL) isEnabled {
    return _enabled;
}

- (void) setEnabled: (BOOL) flag {
    _enabled = flag;
    [self setNeedsDisplay: YES];
}

- (void) setMenu: (NSMenu *) menu {
    [super setMenu: menu ? menu : [[[NSMenu alloc] initWithTitle: @""] autorelease]];
}

- (BOOL) isFlipped {
    return YES;
}

- (void) performClick: (id) sender {
    if (_enabled && [self action] != NULL) {
        [self sendAction: [self action] to: [self target]];
    }
}

- (void) mouseDown: (NSEvent *) event {
    if (!_enabled) {
        return;
    }
    [self clickAtPoint: [self convertPoint: [event locationInWindow] fromView: nil] event: event];
}

// Routes one click at a point in the button's coordinates; the test drives it with and without a window.
- (void) clickAtPoint: (NSPoint) point event: (NSEvent *) event {
    if (_style == NSComboButtonStyleSplit && point.x >= NSMaxX([self bounds]) - kIndicatorWidth) {
        [NSMenu popUpContextMenu: [self menu] withEvent: event forView: self];
        return;
    }
    if (_style == NSComboButtonStyleUnified) {
        NSEvent *up = [NSApp nextEventMatchingMask: NSLeftMouseUpMask
                                         untilDate: [NSDate dateWithTimeIntervalSinceNow: kLongPressSeconds]
                                            inMode: NSEventTrackingRunLoopMode
                                           dequeue: YES];
        if (up == nil) {
            [NSMenu popUpContextMenu: [self menu] withEvent: event forView: self];
            return;
        }
    }
    [self performClick: self];
}

- (void) drawRect: (NSRect) rect {
    NSRect bounds = NSInsetRect([self bounds], 0.5, 0.5);
    NSBezierPath *bezel = [NSBezierPath bezierPathWithRoundedRect: bounds xRadius: 5 yRadius: 5];
    [[NSColor controlColor] setFill];
    [bezel fill];
    [[NSColor separatorColor] setStroke];
    [bezel stroke];

    NSRect content = NSInsetRect(bounds, 6, 2);
    if (_style == NSComboButtonStyleSplit) {
        content.size.width -= kIndicatorWidth;
    }
    if (_image) {
        NSSize size = [_image size];
        NSRect imageRect = NSMakeRect(content.origin.x, NSMidY(content) - size.height / 2, size.width, size.height);
        [_image drawInRect: imageRect
                  fromRect: NSZeroRect
                 operation: NSCompositeSourceOver
                  fraction: 1
            respectFlipped: YES
                     hints: nil];
        content.origin.x += size.width + 4;
        content.size.width -= size.width + 4;
    }
    NSColor *textColor = [self isEnabled] ? [NSColor controlTextColor] : [NSColor disabledControlTextColor];
    NSDictionary *attributes = @{ NSFontAttributeName : [NSFont systemFontOfSize: 13], NSForegroundColorAttributeName : textColor };
    NSSize textSize = [_title sizeWithAttributes: attributes];
    [_title drawInRect: NSMakeRect(content.origin.x, NSMidY(content) - textSize.height / 2, content.size.width, textSize.height)
        withAttributes: attributes];

    if (_style == NSComboButtonStyleSplit) {
        NSRect indicator = NSMakeRect(NSMaxX(bounds) - kIndicatorWidth, bounds.origin.y, kIndicatorWidth, bounds.size.height);
        NSBezierPath *chevron = [NSBezierPath bezierPath];
        [chevron moveToPoint: NSMakePoint(NSMidX(indicator) - 3, NSMidY(indicator) - 1.5)];
        [chevron lineToPoint: NSMakePoint(NSMidX(indicator), NSMidY(indicator) + 1.5)];
        [chevron lineToPoint: NSMakePoint(NSMidX(indicator) + 3, NSMidY(indicator) - 1.5)];
        [textColor setStroke];
        [chevron stroke];
        [[NSColor separatorColor] setStroke];
        [NSBezierPath strokeLineFromPoint: NSMakePoint(indicator.origin.x, indicator.origin.y + 3)
                                  toPoint: NSMakePoint(indicator.origin.x, NSMaxY(indicator) - 3)];
    }
}

@end
