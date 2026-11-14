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
//  - adaptsToUserAccentColor is YES for the default configuration and for a preferred color (the documentation says a
//    preferred color is used only when the accent color is multicolor) and NO for monochrome and a fixed color;
//  - equivalentContentTintColor is the base color for a color-based configuration and nil for default and monochrome
//    (the documentation says nil when the tint cannot be expressed as a color);
//  - the two shared configurations are singletons; nothing here applies a tint configuration to a control yet.

#import <AppKit/NSColor.h>
#import <AppKit/NSTintConfiguration.h>

typedef NS_ENUM(NSInteger, NSTintConfigurationKind) {
    NSTintConfigurationKindDefault,
    NSTintConfigurationKindMonochrome,
    NSTintConfigurationKindPreferred,
    NSTintConfigurationKindFixed,
};

@implementation NSTintConfiguration {
    NSTintConfigurationKind _kind;
    NSColor *_color;
}

- (instancetype) initWithKind: (NSTintConfigurationKind) kind color: (NSColor *) color {
    if ((self = [super init])) {
        _kind = kind;
        _color = [color copy];
    }
    return self;
}

+ (NSTintConfiguration *) defaultTintConfiguration {
    static NSTintConfiguration *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[NSTintConfiguration alloc] initWithKind: NSTintConfigurationKindDefault color: nil];
    });
    return shared;
}

+ (NSTintConfiguration *) monochromeTintConfiguration {
    static NSTintConfiguration *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[NSTintConfiguration alloc] initWithKind: NSTintConfigurationKindMonochrome color: nil];
    });
    return shared;
}

+ (NSTintConfiguration *) tintConfigurationWithPreferredColor: (NSColor *) color {
    return [[[self alloc] initWithKind: NSTintConfigurationKindPreferred color: color] autorelease];
}

+ (NSTintConfiguration *) tintConfigurationWithFixedColor: (NSColor *) color {
    return [[[self alloc] initWithKind: NSTintConfigurationKindFixed color: color] autorelease];
}

- (void) dealloc {
    [_color release];
    [super dealloc];
}

- (NSColor *) baseTintColor {
    return _color;
}

- (BOOL) adaptsToUserAccentColor {
    return _kind == NSTintConfigurationKindDefault || _kind == NSTintConfigurationKindPreferred;
}

- (NSColor *) equivalentContentTintColor {
    return _color;
}

- (id) copyWithZone: (NSZone *) zone {
    return [self retain];
}

+ (BOOL) supportsSecureCoding {
    return YES;
}

- (void) encodeWithCoder: (NSCoder *) coder {
    [coder encodeInteger: _kind forKey: @"kind"];
    [coder encodeObject: _color forKey: @"color"];
}

- (instancetype) initWithCoder: (NSCoder *) coder {
    NSTintConfigurationKind kind = (NSTintConfigurationKind) [coder decodeIntegerForKey: @"kind"];
    NSColor *color = [coder decodeObjectOfClass: [NSColor class] forKey: @"color"];
    if (kind < NSTintConfigurationKindDefault || kind > NSTintConfigurationKindFixed) {
        [self release];
        return nil;
    }
    return [self initWithKind: kind color: color];
}

@end
