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

#import "UIFAppKit.h"
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSFont.h>
#include <dlfcn.h>

Class UIFRequireAppKitClass(const char *name) {
    Class cls = objc_lookUpClass(name);

    if (cls == Nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"UIFoundation needs the AppKit class %s, but AppKit is not loaded in this process",
                            name];
    return cls;
}

void *UIFRequireAppKitSymbol(const char *name) {
    void *symbol = dlsym(RTLD_DEFAULT, name);

    if (symbol == NULL)
        [NSException raise: NSInternalInconsistencyException
                    format: @"UIFoundation needs the AppKit symbol %s, but AppKit is not loaded in this process",
                            name];
    return symbol;
}

static const CGFloat UIFSuperscriptFontScale = 0.7;
static const CGFloat UIFSuperscriptShiftPerSize = 0.3;

// Layout needs AppKit at run time anyway (UIFAppKitClass above), and AppKit's helper is the one owner of the rule
// for what a font attribute is: it unwraps a UIFont (a wrapper that only forwards NSFont messages) to its NSFont,
// which layout needs because it caches IMPs of NSFont methods and hands the font to CoreText, and it supplies the
// default font.
// A superscript or subscript run (NSSuperscriptAttributeName, an integer level) is set in a smaller font. The factor is a GUESS
// (rung 6): the documentation says the text is raised or lowered, not by how much it shrinks.
NSFont *UIFFontAttributeInDictionary(NSDictionary *attributes) {
    NSFont *font = ((NSFont * (*)(NSDictionary *)) UIFAppKitSymbol(NSFontAttributeInDictionary))(attributes);
    if ([[attributes objectForKey: NSSuperscriptAttributeName] integerValue] != 0) {
        NSFont *scaled = [UIFAppKitClass(NSFont) fontWithName: [font fontName] size: [font pointSize] * UIFSuperscriptFontScale];
        if (scaled != nil)
            font = scaled;
    }
    return font;
}

// How far the run's baseline sits above the line's baseline: NSBaselineOffsetAttributeName plus the superscript level times a
// share of the run's font size (the shift is a GUESS, rung 6). Negative lowers.
CGFloat UIFBaselineShiftInDictionary(NSDictionary *attributes) {
    CGFloat shift = [[attributes objectForKey: NSBaselineOffsetAttributeName] doubleValue];
    NSInteger level = [[attributes objectForKey: NSSuperscriptAttributeName] integerValue];
    if (level != 0) {
        NSFont *font = ((NSFont * (*)(NSDictionary *)) UIFAppKitSymbol(NSFontAttributeInDictionary))(attributes);
        shift += level * [font pointSize] * UIFSuperscriptShiftPerSize;
    }
    return shift;
}

NSColor *UIFForegroundColorAttributeInDictionary(NSDictionary *attributes) {
    NSColor *color = [attributes objectForKey: NSForegroundColorAttributeName];

    if (color == nil)
        color = [UIFAppKitClass(NSColor) blackColor];

    return color;
}
