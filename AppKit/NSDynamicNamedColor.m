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

#import <AppKit/NSColor.h>
#import <AppKit/NSDynamicNamedColor.h>

@implementation NSDynamicNamedColor

- (NSColor *) resolvedColor {
    return nil;
}

- (NSColor *) _resolvedColor {
    NSColor *c = [self resolvedColor];
    if (c != nil && c != self)
        return [c _resolvedColor];
    return self;
}

- (NSColor *) _safeResolved {
    NSColor *c = [self resolvedColor];
    if (c != nil && c != self)
        return c;
    return nil;
}

- (NSColorType) type {
    return NSColorTypeCatalog;
}

- (NSColorSpaceName) colorSpaceName {
    NSColor *c = [self _safeResolved];
    return c != nil ? [c colorSpaceName] : NSNamedColorSpace;
}

- (NSColorSpace *) colorSpace {
    NSColor *c = [self _safeResolved];
    return c != nil ? [c colorSpace] : nil;
}

- (NSInteger) numberOfComponents {
    NSColor *c = [self _safeResolved];
    return c != nil ? [c numberOfComponents] : 0;
}

- (void) getComponents: (CGFloat *) components {
    [[self _safeResolved] getComponents: components];
}

- (void) getWhite: (CGFloat *) white alpha: (CGFloat *) alpha {
    [[self _safeResolved] getWhite: white alpha: alpha];
}

- (void) getRed: (CGFloat *) red
          green: (CGFloat *) green
           blue: (CGFloat *) blue
          alpha: (CGFloat *) alpha
{
    [[self _safeResolved] getRed: red green: green blue: blue alpha: alpha];
}

- (void) getHue: (CGFloat *) hue
     saturation: (CGFloat *) saturation
     brightness: (CGFloat *) brightness
          alpha: (CGFloat *) alpha
{
    [[self _safeResolved] getHue: hue
                      saturation: saturation
                      brightness: brightness
                           alpha: alpha];
}

- (void) getCyan: (CGFloat *) cyan
         magenta: (CGFloat *) magenta
          yellow: (CGFloat *) yellow
           black: (CGFloat *) black
           alpha: (CGFloat *) alpha
{
    [[self _safeResolved] getCyan: cyan
                          magenta: magenta
                           yellow: yellow
                            black: black
                            alpha: alpha];
}

- (CGFloat) redComponent {
    return [[self _safeResolved] redComponent];
}

- (CGFloat) greenComponent {
    return [[self _safeResolved] greenComponent];
}

- (CGFloat) blueComponent {
    return [[self _safeResolved] blueComponent];
}

- (CGFloat) whiteComponent {
    return [[self _safeResolved] whiteComponent];
}

- (CGFloat) hueComponent {
    return [[self _safeResolved] hueComponent];
}

- (CGFloat) saturationComponent {
    return [[self _safeResolved] saturationComponent];
}

- (CGFloat) brightnessComponent {
    return [[self _safeResolved] brightnessComponent];
}

- (CGFloat) cyanComponent {
    return [[self _safeResolved] cyanComponent];
}

- (CGFloat) magentaComponent {
    return [[self _safeResolved] magentaComponent];
}

- (CGFloat) yellowComponent {
    return [[self _safeResolved] yellowComponent];
}

- (CGFloat) blackComponent {
    return [[self _safeResolved] blackComponent];
}

- (CGFloat) alphaComponent {
    NSColor *c = [self _safeResolved];
    return c != nil ? [c alphaComponent] : 1.0;
}

- (NSImage *) patternImage {
    return [[self _safeResolved] patternImage];
}

- (CGColorRef) CGColor {
    return [[self _safeResolved] CGColor];
}

- (NSColor *) colorUsingColorSpace: (NSColorSpace *) space {
    return [[self _safeResolved] colorUsingColorSpace: space];
}

- (NSColor *) colorUsingColorSpaceName: (NSColorSpaceName) colorSpace {
    return [[self _safeResolved] colorUsingColorSpaceName: colorSpace];
}

- (NSColor *) colorUsingColorSpaceName: (NSColorSpaceName) colorSpace
                                device: (NSDictionary<NSString *, id> *) device
{
    return [[self _safeResolved] colorUsingColorSpaceName: colorSpace device: device];
}

- (NSColor *) colorUsingType: (NSColorType) type {
    NSColor *c = [self _safeResolved];
    if (c != nil)
        return [c colorUsingType: type];
    return [super colorUsingType: type];
}

- (NSColor *) colorWithAlphaComponent: (CGFloat) alpha {
    NSColor *c = [self _safeResolved];
    if (c != nil)
        return [c colorWithAlphaComponent: alpha];
    return self;
}

- (void) set {
    [[self _safeResolved] set];
}

- (void) setFill {
    [[self _safeResolved] setFill];
}

- (void) setStroke {
    [[self _safeResolved] setStroke];
}

- (id) forwardingTargetForSelector: (SEL) aSelector {
    NSColor *c = [self _safeResolved];
    if (c != nil && [c respondsToSelector: aSelector])
        return c;
    return [super forwardingTargetForSelector: aSelector];
}

@end
