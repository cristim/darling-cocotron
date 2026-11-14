/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Developers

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

#import <QuartzCore/CABackdropLayer.h>

// Archive keys and -initWithLayer: copying go through key-value coding over these names. The archive keys are made up (GUESS).
static NSArray *CABackdropValueKeys(void) {
    return @[ @"windowServerAware", @"enabled", @"allowsSubstituteColor", @"allowsGroupBlending", @"allowsInPlaceFiltering",
              @"disablesOccludedBackdropBlurs", @"ignoresOffscreenGroups", @"ignoresScreenClip", @"scale", @"bleedAmount" ];
}

@implementation CABackdropLayer

- (void) _setBackdropDefaults {
    _enabled = YES;
    _scale = 1;
}

- init {
    self = [super init];
    if (self != nil)
        [self _setBackdropDefaults];
    return self;
}

@synthesize windowServerAware = _windowServerAware;
@synthesize enabled = _enabled;
@synthesize allowsSubstituteColor = _allowsSubstituteColor;
@synthesize allowsGroupBlending = _allowsGroupBlending;
@synthesize allowsInPlaceFiltering = _allowsInPlaceFiltering;
@synthesize disablesOccludedBackdropBlurs = _disablesOccludedBackdropBlurs;
@synthesize ignoresOffscreenGroups = _ignoresOffscreenGroups;
@synthesize ignoresScreenClip = _ignoresScreenClip;
@synthesize scale = _scale;
@synthesize bleedAmount = _bleedAmount;

- initWithLayer: (id) layer {
    self = [super initWithLayer: layer];
    if (self == nil)
        return nil;
    [self _setBackdropDefaults];
    if ([layer isKindOfClass: [CABackdropLayer class]])
        for (NSString *key in CABackdropValueKeys())
            [self setValue: [layer valueForKey: key] forKey: key];
    return self;
}

- (void) encodeWithCoder: (NSCoder *) coder {
    [super encodeWithCoder: coder];
    for (NSString *key in CABackdropValueKeys())
        [coder encodeObject: [self valueForKey: key] forKey: key];
}

- initWithCoder: (NSCoder *) coder {
    self = [super initWithCoder: coder];
    if (self == nil)
        return nil;
    [self _setBackdropDefaults];
    // Every value is a number or a boolean: an archive that holds anything else under a key is rejected, not stored.
    for (NSString *key in CABackdropValueKeys()) {
        id value = [coder decodeObjectOfClass: [NSNumber class] forKey: key];
        if (value != nil && ![value isKindOfClass: [NSNumber class]])
            [NSException raise: NSInvalidUnarchiveOperationException
                        format: @"CABackdropLayer value for %@ is not a number: %@", key, value];
        if (value != nil)
            [self setValue: value forKey: key];
    }
    return self;
}

@end
