/*
 This file is part of Darling.

 Copyright (C) 2021 Lubos Dolezel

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

#import <AppKit/NSLayoutGuide.h>
#import <AppKit/NSView.h>
#import <Foundation/NSLayoutConstraint.h>

@interface NSView (NSLayoutGuideConstraintOwner)
- (void) nsli_addConstraint: (NSLayoutConstraint *) constraint;
- (void) nsli_removeConstraint: (NSLayoutConstraint *) constraint;
- (void) nsli_constraintDidChange: (NSLayoutConstraint *) constraint;
@end

@implementation NSLayoutGuide

- (instancetype) init {
    self = [super init];
    if (self) {
        _frame = NSZeroRect;
        _owningView = nil;
        _identifier = nil;
    }
    return self;
}

- (void) dealloc {
    [_identifier release];
    [super dealloc];
}

- (instancetype) initWithCoder: (NSCoder *) coder {
    self = [super init];
    if (self) {
        if ([coder allowsKeyedCoding]) {
            _frame = [coder decodeRectForKey: @"NSFrame"];
            _identifier = [[coder decodeObjectForKey: @"NSUserInterfaceItemIdentifier"] copy];
        } else {
            _frame = NSZeroRect;
            _identifier = nil;
        }
        _owningView = nil;
    }
    return self;
}

- (void) encodeWithCoder: (NSCoder *) coder {
    if ([coder allowsKeyedCoding]) {
        [coder encodeRect: _frame forKey: @"NSFrame"];
        [coder encodeObject: _identifier forKey: @"NSUserInterfaceItemIdentifier"];
    }
}

- (NSView *) owningView {
    return _owningView;
}

- (void) setOwningView: (NSView *) view {
    _owningView = view;
}

- (id) nsli_superitem {
    return _owningView;
}

// A constraint that names only a guide is installed on the guide's owning view, which lays out the guide; Foundation sends
// the installation messages to the item itself in that case.
- (void) nsli_addConstraint: (NSLayoutConstraint *) constraint {
    if (_owningView == nil)
        [NSException raise: NSInvalidArgumentException
                    format: @"A layout guide must be added to a view before it is constrained: %@", self];
    [_owningView nsli_addConstraint: constraint];
}

- (void) nsli_removeConstraint: (NSLayoutConstraint *) constraint {
    [_owningView nsli_removeConstraint: constraint];
}

- (void) nsli_constraintDidChange: (NSLayoutConstraint *) constraint {
    [_owningView nsli_constraintDidChange: constraint];
}

// As for a view (NSView (NSViewLayoutState)): Cocotron's layout pass owns no native solver, and a guide may take part
// in a constraint. Apple's constraint code sends both to the item of a constraint (seen as an unrecognized selector
// when a guide was first constrained to a view's edges), not only to views. The two description methods below are as
// for a view: names observed as unrecognized selectors, their behaviour GUESS.
- (id) nsli_layoutEngine {
    return nil;
}

- (BOOL) nsli_isLegalConstraintItem {
    return YES;
}

- (NSString *) nsli_description {
    return [NSString stringWithFormat: @"<%@:%p>", [self className], self];
}

- (BOOL) nsli_descriptionIncludesPointer {
    return YES;
}

- (NSString *) identifier {
    return _identifier;
}

- (void) setIdentifier: (NSString *) identifier {
    if (_identifier != identifier) {
        [_identifier release];
        _identifier = [identifier copy];
    }
}

- (NSRect) frame {
    return _frame;
}

- (void) setFrame: (NSRect) frame {
    _frame = frame;
}

static id anchorForItem(id item, NSString *className, NSLayoutAttribute attribute) {
    Class cls = NSClassFromString(className);
    if (cls == Nil)
        cls = NSClassFromString(@"NSLayoutAnchor");
    if (cls == Nil || ![cls instancesRespondToSelector: @selector(initWithItem:attribute:)])
        return nil;
    return [[[cls alloc] initWithItem: item attribute: attribute] autorelease];
}

- (NSLayoutXAxisAnchor *) leadingAnchor {
    return anchorForItem(self, @"NSLayoutXAxisAnchor", NSLayoutAttributeLeading);
}

- (NSLayoutXAxisAnchor *) trailingAnchor {
    return anchorForItem(self, @"NSLayoutXAxisAnchor", NSLayoutAttributeTrailing);
}

- (NSLayoutXAxisAnchor *) leftAnchor {
    return anchorForItem(self, @"NSLayoutXAxisAnchor", NSLayoutAttributeLeft);
}

- (NSLayoutXAxisAnchor *) rightAnchor {
    return anchorForItem(self, @"NSLayoutXAxisAnchor", NSLayoutAttributeRight);
}

- (NSLayoutYAxisAnchor *) topAnchor {
    return anchorForItem(self, @"NSLayoutYAxisAnchor", NSLayoutAttributeTop);
}

- (NSLayoutYAxisAnchor *) bottomAnchor {
    return anchorForItem(self, @"NSLayoutYAxisAnchor", NSLayoutAttributeBottom);
}

- (NSLayoutDimension *) widthAnchor {
    return anchorForItem(self, @"NSLayoutDimension", NSLayoutAttributeWidth);
}

- (NSLayoutDimension *) heightAnchor {
    return anchorForItem(self, @"NSLayoutDimension", NSLayoutAttributeHeight);
}

- (NSLayoutXAxisAnchor *) centerXAnchor {
    return anchorForItem(self, @"NSLayoutXAxisAnchor", NSLayoutAttributeCenterX);
}

- (NSLayoutYAxisAnchor *) centerYAnchor {
    return anchorForItem(self, @"NSLayoutYAxisAnchor", NSLayoutAttributeCenterY);
}

@end
