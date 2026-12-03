/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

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

#import <AppKit/NSApplication.h>
#import <AppKit/NSButton.h>
#import <AppKit/NSTextField.h>
#import <AppKit/NSView.h>
#import <AppKit/NSWindow.h>
#import "NSConstraintBasedLayoutHostingView.h"
#import <objc/runtime.h>

// Private AppKit methods that SwiftUI sends to views, windows and buttons (names and argument shapes from the selector
// collector of a run of Xcode under Darling; none is documented). QUIRK, evidence tier inference: each state is kept
// as set (0, NO or nil until then, a getter returns what its setter stored) and nothing here draws or lays out with it,
// except where a method is derived from public state below. The state is kept as associated objects so that the
// layout of the classes (which mirrors macOS) does not change. Tests: tests/appkit-view-swiftui-private-state.m,
// tests/appkit-window-private-appearance-state.m, tests/appkit-button-target-action-state.m,
// tests/appkit-view-geometry-observer-ported.m

static NSInteger storedInteger(id object, const void *key) {
    return [objc_getAssociatedObject(object, key) integerValue];
}

static void storeInteger(id object, const void *key, NSInteger value) {
    objc_setAssociatedObject(object, key, [NSNumber numberWithInteger: value], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static char contentStyleKey, glassContextKey, vibrantKey, propagatesKey, autolayoutKey, focusGroupIdentifierKey, focusGroupPriorityKey;

@interface NSView (DarlingSwiftUISupport)
@end

@implementation NSView (DarlingSwiftUISupport)

// The content style, the glass material context and the semantic context: the "effective" value is the view's own
// when it is not 0 and its superview's effective value otherwise (inference: the name).
- (NSInteger) contentStyle { return storedInteger(self, &contentStyleKey); }
- (void) setContentStyle: (NSInteger) style { storeInteger(self, &contentStyleKey, style); }
- (NSInteger) effectiveContentStyle {
    NSInteger own = storedInteger(self, &contentStyleKey);

    return own != 0 || [self superview] == nil ? own : [[self superview] effectiveContentStyle];
}

- (NSInteger) _glassMaterialContext { return storedInteger(self, &glassContextKey); }
- (void) set_glassMaterialContext: (NSInteger) context { storeInteger(self, &glassContextKey, context); }
- (NSInteger) _effectiveGlassMaterialContext {
    NSInteger own = storedInteger(self, &glassContextKey);

    return own != 0 || [self superview] == nil ? own : [[self superview] _effectiveGlassMaterialContext];
}

- (NSInteger) _effectiveSemanticContext {
    NSInteger own = [self _semanticContext];

    return own != 0 || [self superview] == nil ? own : [[self superview] _effectiveSemanticContext];
}

- (NSInteger) _vibrantBlendingStyleForSubtree { return storedInteger(self, &vibrantKey); }
- (void) _setVibrantBlendingStyleForSubtree: (NSInteger) style { storeInteger(self, &vibrantKey, style); }

- (BOOL) _userInterfaceLayoutDirectionPropagatesToDescendants { return storedInteger(self, &propagatesKey) != 0; }
- (void) _setUserInterfaceLayoutDirectionPropagatesToDescendants: (BOOL) flag { storeInteger(self, &propagatesKey, flag); }

- (BOOL) _wantsToHostAutolayoutEngine { return storedInteger(self, &autolayoutKey) != 0; }
- (void) _setWantsToHostAutolayoutEngine: (BOOL) flag { storeInteger(self, &autolayoutKey, flag); }

// Derived from public state: whether the view's class needs constraint based layout.
- (BOOL) _wantsConstraintBasedLayout { return [[self class] requiresConstraintBasedLayout]; }

// No glass ("Solarium") drawing exists here.
- (BOOL) _hasSolariumAppearance { return NO; }

// The size the view would take when laid out in the proposed size: the proposed dimension on a fixed axis, the view's
// fitting size on the others (the axes are a mask of 1 << NSLayoutConstraintOrientation: 1 horizontal, 2 vertical).
// Returns an NSSize (typed). Evidence tier: inference (name and the NSSize shape the collector run suggests).
- (NSSize) _layoutSizeThatFits: (NSSize) size fixedAxes: (NSInteger) axes {
    NSSize fitting = [self fittingSize];

    return NSMakeSize((axes & 1) ? size.width : fitting.width, (axes & 2) ? size.height : fitting.height);
}

- (NSInteger) _focusGroupIdentifier { return storedInteger(self, &focusGroupIdentifierKey); }
- (void) set_focusGroupIdentifier: (NSInteger) value { storeInteger(self, &focusGroupIdentifierKey, value); }
- (NSInteger) _focusGroupPriority { return storedInteger(self, &focusGroupPriorityKey); }
- (void) set_focusGroupPriority: (NSInteger) value { storeInteger(self, &focusGroupPriorityKey, value); }

// Sets the next key view as the public setter does (the "primitive" form skips recomputing the loop, which -setNextKeyView:
// here never does), and recomputes the window's loop for the recursive form.
- (void) _primitiveSetNextKeyView: (NSView *) view { [self setNextKeyView: view]; }
- (void) _recursiveSetDefaultKeyViewLoop { [[self window] recalculateKeyViewLoop]; }

// The first and last text baseline offsets, from the public baseline properties (typed as the hosting view's method).
- (_NSBaselineOffset) _baselineOffsetsAtSize: (NSSize) size {
    _NSBaselineOffset offsets = { [self firstBaselineOffsetFromTop], [self lastBaselineOffsetFromBottom] };

    return offsets;
}

// Out parameters, zero sizes and insets (no artwork); the BOOL answer is assumed. NULL out parameters are skipped.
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

@end

// What -[NSView _observerForChangesInGeometryInWindow:] returns: while it is alive, the block runs (with the view) once
// at the start and then after the frame or bounds of the view or of one of its ancestors changed (the notifications of
// those views) and after the window was resized. The call at the start and the lack of a callback for a window move are
// the behaviour the upstream Darling observer has (it was observed on macOS 26.7.3 there, tier 2); this version has no
// notification for a view moved in its window, so changes of the position of an ancestor in the window are reported
// through the frame changes only. The observer keeps the view alive.
// Test: tests/appkit-view-geometry-observer-ported.m
@interface _NSViewGeometryObserver : NSObject {
    NSView *_view;
    void (^_block)(NSView *);
}
- (instancetype) initWithView: (NSView *) view block: (void (^)(NSView *)) block;
@end

@implementation _NSViewGeometryObserver

- (instancetype) initWithView: (NSView *) view block: (void (^)(NSView *)) block {
    if ((self = [super init]) == nil)
        return nil;
    _view = [view retain];
    _block = [block copy];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    for (NSString *name in @[NSViewFrameDidChangeNotification, NSViewBoundsDidChangeNotification, NSWindowDidResizeNotification])
        [center addObserver: self selector: @selector(_changed:) name: name object: nil];
    _block(view);
    return self;
}

- (void) _changed: (NSNotification *) note {
    id source = [note object];

    if ([source isKindOfClass: [NSView class]] ? ![_view isDescendantOf: source] : [_view window] != source)
        return;
    _block(_view);
}

- (void) dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    [_view release];
    [_block release];
    [super dealloc];
}

@end

@implementation NSView (DarlingGeometryObserver)

- (id) _observerForChangesInGeometryInWindow: (void (^)(NSView *)) block {
    return [[[_NSViewGeometryObserver alloc] initWithView: self block: block] autorelease];
}

@end

static char allowsAnyValidResponderKey, sharingButtonKey;

@interface NSWindow (DarlingSwiftUISupport)
@end

@implementation NSWindow (DarlingSwiftUISupport)

// Derived from the public key and main window state: a window looks active when it is the key or the main window.
- (BOOL) hasKeyAppearance { return [self isKeyWindow]; }
- (BOOL) hasMainAppearance { return [self isMainWindow]; }
- (BOOL) _hasActiveAppearanceIgnoringKeyFocus { return [self isMainWindow] || [self isKeyWindow]; }

- (BOOL) _allowsAnyValidResponder { return storedInteger(self, &allowsAnyValidResponderKey) != 0; }
- (void) _setAllowsAnyValidResponder: (BOOL) flag { storeInteger(self, &allowsAnyValidResponderKey, flag); }
- (BOOL) showsWindowSharingTitlebarButton { return storedInteger(self, &sharingButtonKey) != 0; }
- (void) setShowsWindowSharingTitlebarButton: (BOOL) flag { storeInteger(self, &sharingButtonKey, flag); }

@end

// Private: whether the application should suppress HDR content (macOS 26 posts NSApplicationShouldBeginSuppressing...
// notifications when it should). Nothing posts them here and there is no HDR display path, so the answer is NO.
// Evidence tier: inference (name; the collector saw it sent to Xcode's application object). Test:
// tests/appkit-application-suppress-hdr-content.m
@interface NSApplication (DarlingHDRSuppression)
@end

@implementation NSApplication (DarlingHDRSuppression)

- (BOOL) applicationShouldSuppressHDRContent { return NO; }

@end

static char cautionaryKey, controlEventTargetsKey;

@interface NSButton (DarlingSwiftUISupport)
@end

@implementation NSButton (DarlingSwiftUISupport)

// Public NSButton properties of macOS 10.12.2 and 10.15 (bezelColor, springLoaded) and the private contentView that
// SwiftUI's button sets: stored as set (nil, NO and nil until then). Setting the content view makes it a subview of the
// button (and removes the previous one); nothing here lays it out. Evidence tier for contentView: inference (collector).
// Test: tests/appkit-button-stored-properties.m
static char bezelColorKey, springLoadedKey, contentViewKey;

- (NSColor *) bezelColor { return objc_getAssociatedObject(self, &bezelColorKey); }
- (void) setBezelColor: (NSColor *) color { objc_setAssociatedObject(self, &bezelColorKey, color, OBJC_ASSOCIATION_COPY_NONATOMIC); }
- (BOOL) isSpringLoaded { return storedInteger(self, &springLoadedKey) != 0; }
- (void) setSpringLoaded: (BOOL) flag { storeInteger(self, &springLoadedKey, flag); }

- (NSView *) contentView { return objc_getAssociatedObject(self, &contentViewKey); }
- (void) setContentView: (NSView *) view {
    NSView *old = objc_getAssociatedObject(self, &contentViewKey);

    if (old == view)
        return;
    [old removeFromSuperview];
    objc_setAssociatedObject(self, &contentViewKey, view, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (view != nil)
        [self addSubview: view];
}

- (BOOL) _usesCautionaryAppearanceWhenActionIsDestructive { return storedInteger(self, &cautionaryKey) != 0; }
- (void) _setUsesCautionaryAppearanceWhenActionIsDestructive: (BOOL) flag { storeInteger(self, &cautionaryKey, flag); }

// UIKit-style registrations (the control events are a bit mask). They are kept and removed as UIKit documents (an
// exact target, action and event mask match; a nil target or NULL action matches any); nothing sends the actions.
- (void) addTarget: (id) target action: (SEL) action forControlEvents: (NSUInteger) events {
    NSMutableArray *list = objc_getAssociatedObject(self, &controlEventTargetsKey);

    if (list == nil) {
        list = [NSMutableArray array];
        objc_setAssociatedObject(self, &controlEventTargetsKey, list, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [list addObject: @[[NSValue valueWithNonretainedObject: target], [NSValue valueWithPointer: action], [NSNumber numberWithUnsignedInteger: events]]];
}

- (void) removeTarget: (id) target action: (SEL) action forControlEvents: (NSUInteger) events {
    NSMutableArray *list = objc_getAssociatedObject(self, &controlEventTargetsKey);

    for (NSInteger i = (NSInteger) [list count] - 1; i >= 0; i--) {
        NSArray *entry = [list objectAtIndex: i];
        id entryTarget = [[entry objectAtIndex: 0] nonretainedObjectValue];
        SEL entrySelector = [[entry objectAtIndex: 1] pointerValue];
        NSUInteger entryEvents = [[entry objectAtIndex: 2] unsignedIntegerValue];

        if ((target == nil || entryTarget == target) && (action == NULL || entrySelector == action) && (entryEvents & events) != 0)
            [list removeObjectAtIndex: i];
    }
}

- (NSUInteger) _darlingTargetActionCountForControlEvents: (NSUInteger) events {
    NSUInteger count = 0;

    for (NSArray *entry in objc_getAssociatedObject(self, &controlEventTargetsKey))
        if (([[entry objectAtIndex: 2] unsignedIntegerValue] & events) != 0)
            count++;
    return count;
}

@end

static char contentTypeKey, lineBreakStrategyKey;

@interface NSTextField (DarlingSwiftUISupport)
@end

@implementation NSTextField (DarlingSwiftUISupport)

// Public NSTextField properties (macOS 11 contentType, macOS 10.15 lineBreakStrategy), stored as set (nil and 0 until
// then); the text system here does not use them. Test: tests/appkit-textfield-stored-properties.m
- (NSString *) contentType { return objc_getAssociatedObject(self, &contentTypeKey); }
- (void) setContentType: (NSString *) type { objc_setAssociatedObject(self, &contentTypeKey, type, OBJC_ASSOCIATION_COPY_NONATOMIC); }
- (NSUInteger) lineBreakStrategy { return (NSUInteger) storedInteger(self, &lineBreakStrategyKey); }
- (void) setLineBreakStrategy: (NSUInteger) strategy { storeInteger(self, &lineBreakStrategyKey, (NSInteger) strategy); }

@end
