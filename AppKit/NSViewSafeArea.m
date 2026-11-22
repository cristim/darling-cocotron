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

// NSView safe area (public API since macOS 11): additionalSafeAreaInsets, safeAreaInsets, safeAreaRect.
// Documented: safeAreaInsets "reflects the superview's safe area plus any additional insets you specify in the
// additionalSafeAreaInsets property. If the view is not currently installed in a view hierarchy, or is not yet visible
// onscreen, the insets in this property are 0"; safeAreaRect is the rectangle in the view's coordinate system that
// contains the unobscured portion of the view.
// Known gap (documented behaviour not implemented): window furniture. The documentation says the safe area excludes
// what "the window's title bar" covers; here only the additional insets of the view and its ancestors count, so a
// window with a full-size content view gets a top inset of 0.
// GUESS (not in the public documentation): the superview's insets are inherited unchanged, which reads "the superview's
// safe area" as an inset set and is the less conservative reading (the safe area of a subview may instead be clipped to
// the part of it that the ancestors cover); "visible onscreen" is approximated by "has a window"; in a flipped view top is
// the minimum y; a safeAreaRect whose insets exceed the bounds has a negative size.

#import <AppKit/NSView.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSLayoutConstraint.h>
#import <AppKit/NSLayoutGuide.h>
#import <Foundation/NSLayoutAnchor.h>
#import <Foundation/NSValue.h>
#import <objc/runtime.h>

static const char kAdditionalSafeAreaInsetsKey;
static const char kSafeAreaLayoutGuideKey;

@implementation NSView (NSViewSafeArea)

- (NSEdgeInsets) additionalSafeAreaInsets {
    NSValue *value = objc_getAssociatedObject(self, &kAdditionalSafeAreaInsetsKey);
    NSEdgeInsets insets = {0, 0, 0, 0};
    if (value != nil)
        [value getValue: &insets];
    return insets;
}

- (void) setAdditionalSafeAreaInsets: (NSEdgeInsets) insets {
    NSValue *value = [NSValue valueWithBytes: &insets objCType: @encode(NSEdgeInsets)];
    objc_setAssociatedObject(self, &kAdditionalSafeAreaInsetsKey, value, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSEdgeInsets) safeAreaInsets {
    NSEdgeInsets insets = {0, 0, 0, 0};
    if ([self window] == nil)
        return insets;

    if ([self superview] != nil)
        insets = [[self superview] safeAreaInsets];
    NSEdgeInsets own = [self additionalSafeAreaInsets];
    insets.top += own.top;
    insets.left += own.left;
    insets.bottom += own.bottom;
    insets.right += own.right;
    return insets;
}

- (NSRect) safeAreaRect {
    NSEdgeInsets insets = [self safeAreaInsets];
    NSRect bounds = [self bounds];
    // top and bottom follow the view's own orientation: in a flipped view top is the minimum y
    CGFloat minY = [self isFlipped] ? insets.top : insets.bottom;
    CGFloat maxY = [self isFlipped] ? insets.bottom : insets.top;
    return NSMakeRect(NSMinX(bounds) + insets.left, NSMinY(bounds) + minY,
                      NSWidth(bounds) - insets.left - insets.right,
                      NSHeight(bounds) - minY - maxY);
}

// GUESS (the documentation only says the guide covers the safe area): the guide is pinned to the view's edges with the
// insets at the time of the first call, so it does not follow later changes of the insets.
- (NSLayoutGuide *) safeAreaLayoutGuide {
    NSLayoutGuide *guide = objc_getAssociatedObject(self, &kSafeAreaLayoutGuideKey);
    if (guide == nil) {
        guide = [[[NSLayoutGuide alloc] init] autorelease];
        objc_setAssociatedObject(self, &kSafeAreaLayoutGuideKey, guide, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self addLayoutGuide: guide];
        NSEdgeInsets insets = [self safeAreaInsets];
        [NSLayoutConstraint activateConstraints: [NSArray arrayWithObjects:
            [[guide leftAnchor] constraintEqualToAnchor: [self leftAnchor] constant: insets.left],
            [[guide rightAnchor] constraintEqualToAnchor: [self rightAnchor] constant: -insets.right],
            [[guide topAnchor] constraintEqualToAnchor: [self topAnchor] constant: insets.top],
            [[guide bottomAnchor] constraintEqualToAnchor: [self bottomAnchor] constant: -insets.bottom],
            nil]];
    }
    return guide;
}

@end
