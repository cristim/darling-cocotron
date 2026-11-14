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

// GUESS (not in the public documentation, not observed on a Mac), all of it:
//  - the raw values of the display mode (automatic 0, hidden 1, visible 2) and of the automatic-mode options;
//  - a new indicator is in automatic mode, and automatic mode draws like visible mode: a solid bar, with no blink and
//    no effects view (the documentation says the system manages automatic mode, which this tree cannot do);
//  - the default color is +[NSColor textInsertionPointColor]; setting a nil color restores it.
// automaticModeOptions and effectsViewInserter are stored and never used: nothing here draws a dictation glow.

#import <AppKit/NSColor.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSTextInsertionIndicator.h>

@implementation NSTextInsertionIndicator {
    NSTextInsertionIndicatorDisplayMode _displayMode;
    NSTextInsertionIndicatorAutomaticModeOptions _automaticModeOptions;
    NSColor *_color;
    void (^_effectsViewInserter)(NSView *);
}

- (instancetype) initWithFrame: (NSRect) frame {
    if ((self = [super initWithFrame: frame])) {
        _displayMode = NSTextInsertionIndicatorDisplayModeAutomatic;
        _color = [[NSColor textInsertionPointColor] copy];
    }
    return self;
}

- (void) dealloc {
    [_color release];
    [_effectsViewInserter release];
    [super dealloc];
}

- (NSTextInsertionIndicatorDisplayMode) displayMode {
    return _displayMode;
}

- (void) setDisplayMode: (NSTextInsertionIndicatorDisplayMode) mode {
    _displayMode = mode;
    [self setNeedsDisplay: YES];
}

- (NSTextInsertionIndicatorAutomaticModeOptions) automaticModeOptions {
    return _automaticModeOptions;
}

- (void) setAutomaticModeOptions: (NSTextInsertionIndicatorAutomaticModeOptions) options {
    _automaticModeOptions = options;
}

- (NSColor *) color {
    return _color;
}

- (void) setColor: (NSColor *) color {
    color = [(color ? color : [NSColor textInsertionPointColor]) copy];
    [_color release];
    _color = color;
    [self setNeedsDisplay: YES];
}

- (void (^)(NSView *)) effectsViewInserter {
    return _effectsViewInserter;
}

- (void) setEffectsViewInserter: (void (^)(NSView *)) inserter {
    inserter = [inserter copy];
    [_effectsViewInserter release];
    _effectsViewInserter = inserter;
}

- (BOOL) isOpaque {
    return NO;
}

- (void) drawRect: (NSRect) rect {
    if (_displayMode != NSTextInsertionIndicatorDisplayModeHidden) {
        [_color setFill];
        NSRectFill([self bounds]);
    }
}

@end
