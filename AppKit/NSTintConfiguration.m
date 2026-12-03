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

#import <AppKit/NSTintConfiguration.h>
#import <AppKit/NSColor.h>

enum {
    TintKindDefault = 0,
    TintKindMonochrome = 1,
    TintKindPreferredColor = 2,
    TintKindFixedColor = 3,
};

// Public API (macOS 11). The documentation does not say what the equivalent content tint color of the default and
// monochrome configurations is, nor how the objects encode; QUIRK, inference tier: both have no single color (nil)
// and the preferred and fixed configurations answer their base color; the archive holds the kind and the color
// under the keys "NSKind" and "NSBaseColor". Instances are immutable, so -copy answers the receiver.
// Test: tests/appkit-tint-configuration.m
@implementation NSTintConfiguration

@synthesize baseTintColor = _baseColor;

+ (BOOL) supportsSecureCoding {
    return YES;
}

+ (NSTintConfiguration *) configurationOfKind: (NSInteger) kind color: (NSColor *) color {
    NSTintConfiguration *configuration = [[self alloc] init];

    configuration->_kind = kind;
    configuration->_baseColor = [color copy];
    return [configuration autorelease];
}

+ (NSTintConfiguration *) defaultTintConfiguration {
    static NSTintConfiguration *configuration;
    static dispatch_once_t once;

    dispatch_once(&once, ^{
        configuration = [[self configurationOfKind: TintKindDefault color: nil] retain];
    });
    return configuration;
}

+ (NSTintConfiguration *) monochromeTintConfiguration {
    static NSTintConfiguration *configuration;
    static dispatch_once_t once;

    dispatch_once(&once, ^{
        configuration = [[self configurationOfKind: TintKindMonochrome color: nil] retain];
    });
    return configuration;
}

+ (instancetype) tintConfigurationWithPreferredColor: (NSColor *) color {
    return [self configurationOfKind: TintKindPreferredColor color: color];
}

+ (instancetype) tintConfigurationWithFixedColor: (NSColor *) color {
    return [self configurationOfKind: TintKindFixedColor color: color];
}

- (void) dealloc {
    [_baseColor release];
    [super dealloc];
}

- (NSColor *) equivalentContentTintColor {
    return _baseColor;
}

- (BOOL) adaptsToUserAccentColor {
    return _kind == TintKindDefault || _kind == TintKindPreferredColor;
}

- (id) copyWithZone: (NSZone *) zone {
    return [self retain];
}

- (instancetype) initWithCoder: (NSCoder *) coder {
    if ((self = [super init]) == nil)
        return nil;
    if (![coder allowsKeyedCoding]) {
        [self release];
        return nil;
    }
    _kind = [coder decodeIntegerForKey: @"NSKind"];
    _baseColor = [[coder decodeObjectOfClass: [NSColor class] forKey: @"NSBaseColor"] retain];
    return self;
}

- (void) encodeWithCoder: (NSCoder *) coder {
    if (![coder allowsKeyedCoding])
        return;
    [coder encodeInteger: _kind forKey: @"NSKind"];
    if (_baseColor != nil)
        [coder encodeObject: _baseColor forKey: @"NSBaseColor"];
}

- (BOOL) isEqual: (id) other {
    if (other == self)
        return YES;
    if (![other isKindOfClass: [NSTintConfiguration class]])
        return NO;

    NSTintConfiguration *tint = other;

    return tint->_kind == _kind && (tint->_baseColor == _baseColor || [tint->_baseColor isEqual: _baseColor]);
}

- (NSUInteger) hash {
    return (NSUInteger) _kind ^ [_baseColor hash];
}

@end
