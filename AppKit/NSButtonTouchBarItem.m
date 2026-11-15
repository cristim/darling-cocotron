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

// GUESS (not in the public documentation, not observed on a Mac): a new item is enabled with an empty title, no
// image and no bezel color; the target is not retained (the documentation lists it as a plain Any?, the AppKit
// convention for targets is weak); customizationLabel defaults to the empty string. Nothing here shows the item.

#import <AppKit/NSButtonTouchBarItem.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSImage.h>

@implementation NSButtonTouchBarItem {
    NSString *_title;
    NSImage *_image;
    id _target;
    SEL _action;
    BOOL _enabled;
    NSColor *_bezelColor;
    NSString *_customizationLabel;
}

- (instancetype) initWithIdentifier: (NSTouchBarItemIdentifier) identifier {
    if ((self = [super initWithIdentifier: identifier])) {
        _title = @"";
        _customizationLabel = @"";
        _enabled = YES;
    }
    return self;
}

+ (instancetype) buttonTouchBarItemWithIdentifier: (NSTouchBarItemIdentifier) identifier
                                            title: (NSString *) title
                                            image: (NSImage *) image
                                           target: (id) target
                                           action: (SEL) action {
    NSButtonTouchBarItem *item = [[[self alloc] initWithIdentifier: identifier] autorelease];
    [item setTitle: title];
    [item setImage: image];
    [item setTarget: target];
    [item setAction: action];
    return item;
}

+ (instancetype) buttonTouchBarItemWithIdentifier: (NSTouchBarItemIdentifier) identifier
                                            title: (NSString *) title
                                           target: (id) target
                                           action: (SEL) action {
    return [self buttonTouchBarItemWithIdentifier: identifier title: title image: nil target: target action: action];
}

+ (instancetype) buttonTouchBarItemWithIdentifier: (NSTouchBarItemIdentifier) identifier
                                            image: (NSImage *) image
                                           target: (id) target
                                           action: (SEL) action {
    return [self buttonTouchBarItemWithIdentifier: identifier title: @"" image: image target: target action: action];
}

- (void) dealloc {
    [_title release];
    [_image release];
    [_bezelColor release];
    [_customizationLabel release];
    [super dealloc];
}

- (NSString *) title {
    return _title;
}

- (void) setTitle: (NSString *) title {
    title = [(title ? title : @"") copy];
    [_title release];
    _title = title;
}

- (NSImage *) image {
    return _image;
}

- (void) setImage: (NSImage *) image {
    image = [image retain];
    [_image release];
    _image = image;
}

- (id) target {
    return _target;
}

- (void) setTarget: (id) target {
    _target = target;
}

- (SEL) action {
    return _action;
}

- (void) setAction: (SEL) action {
    _action = action;
}

- (BOOL) isEnabled {
    return _enabled;
}

- (void) setEnabled: (BOOL) enabled {
    _enabled = enabled;
}

- (NSColor *) bezelColor {
    return _bezelColor;
}

- (void) setBezelColor: (NSColor *) color {
    color = [color copy];
    [_bezelColor release];
    _bezelColor = color;
}

- (NSString *) customizationLabel {
    return _customizationLabel;
}

- (void) setCustomizationLabel: (NSString *) label {
    label = [(label ? label : @"") copy];
    [_customizationLabel release];
    _customizationLabel = label;
}

@end
