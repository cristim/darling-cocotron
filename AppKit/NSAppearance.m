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

#import <AppKit/NSAppearance.h>
#import <AppKit/NSColor.h>

NSString *const NSAppearanceNameAqua = @"NSAppearanceNameAqua";
NSString *const NSAppearanceNameDarkAqua = @"NSAppearanceNameDarkAqua";
NSString *const NSAppearanceNameSystem = @"NSAppearanceNameSystem";
NSString *const NSAppearanceNameTouchBar = @"NSAppearanceNameTouchBar";
NSString *const NSAppearanceNameLightContent = @"NSAppearanceNameLightContent";
NSString *const NSAppearanceNameVibrantDark = @"NSAppearanceNameVibrantDark";
NSString *const NSAppearanceNameVibrantLight = @"NSAppearanceNameVibrantLight";

// GUESS (not in the public documentation, not observed on a Mac): self-named, like every other NSAppearanceName in
// this file. TV imports it; no appearance of this name is created here.
NSString *const NSAppearanceNameFunctionRow = @"NSAppearanceNameFunctionRow";
NSString *const NSAppearanceNameAccessibilityHighContrastAqua =
        @"NSAppearanceNameAccessibilityHighContrastAqua";
NSString *const NSAppearanceNameAccessibilityHighContrastDarkAqua =
        @"NSAppearanceNameAccessibilityHighContrastDarkAqua";
NSString *const NSAppearanceNameAccessibilityHighContrastSystem =
        @"NSAppearanceNameAccessibilityHighContrastSystem";
NSString *const NSAppearanceNameAccessibilityHighContrastVibrantLight =
        @"NSAppearanceNameAccessibilityHighContrastVibrantLight";
NSString *const NSAppearanceNameAccessibilityHighContrastVibrantDark =
        @"NSAppearanceNameAccessibilityHighContrastVibrantDark";

NSString *const NSAppearanceNameControlStrip =
        @"NSAppearanceNameControlStrip"; // Undocumented

static NSAppearance *sCurrentAppearance = nil;

BOOL NSSolariumEnabled(void) {
    return NO;
}

@implementation NSAppearance

// LOCAL EXPERIMENT, never for upstream. QUIRK: -appearanceByApplyingTintColor: answers the receiver (the tint is not
// applied). Not documented. Evidence: inference (weakest tier), SwiftUI sent it while Xcode launched under Darling
// (selector collector, a nil answer is a likely cause of a later crash); the real result is a tinted appearance object,
// which is not observed. Test: tests/appkit-nsappearance-apply-tint.m
- (NSAppearance *) appearanceByApplyingTintColor: (NSColor *) color {
    return self;
}

// DIAGNOSTIC AID, off by default: see NSResponder.m. In collection mode an unimplemented selector answers 0 and is
// listed; otherwise both methods defer to the superclass.
extern BOOL _DarlingCollectingSelectors(void);
extern void _DarlingCollectSelector(id object, SEL selector);

- (NSMethodSignature *) methodSignatureForSelector: (SEL) selector {
    NSMethodSignature *signature = [super methodSignatureForSelector: selector];
    if (signature == nil && _DarlingCollectingSelectors())
        return [NSMethodSignature signatureWithObjCTypes: "q16@0:8"];
    return signature;
}

- (void) forwardInvocation: (NSInvocation *) invocation {
    if (!_DarlingCollectingSelectors()) {
        [super forwardInvocation: invocation];
        return;
    }
    _DarlingCollectSelector(self, [invocation selector]);
    NSInteger zero = 0;
    [invocation setReturnValue: &zero];
}

// QUIRK: the private -tintColor exists and answers the default accent color ([NSColor controlAccentColor]). Not
// documented. Evidence: inference (weakest tier), SwiftUI sent it to an appearance while Xcode launched under Darling
// and the unrecognized-selector exception ended the launch; an NSColor return is assumed from the name and the value
// is chosen as the default system accent, never nil because a caller may assume a color. No macOS observation.
// Test: tests/appkit-nsappearance-tint-color.m
- (NSColor *) tintColor {
    return [NSColor controlAccentColor];
}

// Private: the shared cache's text code asks every appearance whether it is the Touch Bar function row's. Darling has no
// Touch Bar and no function row, so no appearance is: the answer is NO. The name is demand from the guest apps; the
// signature (no argument, a BOOL) is a GUESS from the name (rung 6: nothing public declares it).
- (BOOL) _isFunctionRowAppearance {
    return NO;
}

+ (NSAppearance *) appearanceNamed: (NSAppearanceName) name {
    NSAppearance *appearance = [[NSAppearance alloc] init];
    appearance->_name = [name copy];
    return appearance;
}

static NSString *const NSAppearanceDrawingAppearanceKey = @"NSAppearanceCurrentDrawingAppearance";

+ (NSAppearance *) currentDrawingAppearance {
    NSAppearance *drawing =
            [[[NSThread currentThread] threadDictionary] objectForKey: NSAppearanceDrawingAppearanceKey];
    if (drawing != nil)
        return drawing;
    if (!sCurrentAppearance) {
        sCurrentAppearance = [self appearanceNamed:NSAppearanceNameAqua];
    }
    return sCurrentAppearance;
}

+ (NSAppearance *) currentAppearance {
    return [self currentDrawingAppearance];
}

- (void) performAsCurrentDrawingAppearance: (void (^)(void)) block {
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
    NSAppearance *previous = [[threadDictionary objectForKey: NSAppearanceDrawingAppearanceKey] retain];
    [threadDictionary setObject: self forKey: NSAppearanceDrawingAppearanceKey];
    @try {
        block();
    } @finally {
        if (previous != nil)
            [threadDictionary setObject: previous forKey: NSAppearanceDrawingAppearanceKey];
        else
            [threadDictionary removeObjectForKey: NSAppearanceDrawingAppearanceKey];
        [previous release];
    }
}

+ (void) setCurrentAppearance: (NSAppearance *) appearance {
    if (sCurrentAppearance != appearance) {
        [sCurrentAppearance release];
        sCurrentAppearance = [appearance retain];
    }
}

- (NSAppearanceName) name {
    return _name ? _name : NSAppearanceNameAqua;
}

// How far colorByAdjustingLightnessOfColor:darker: blends towards black or white.
static const CGFloat NSAppearanceLightnessAdjustment = 0.1;

+ (NSColor *) colorByAdjustingLightnessOfColor: (NSColor *) color darker: (BOOL) darker {
    NSColor *target = darker ? [NSColor blackColor] : [NSColor whiteColor];
    NSColor *result = [color blendedColorWithFraction: NSAppearanceLightnessAdjustment
                                              ofColor: target];
    return result ? result : color;
}

- (NSAppearanceName) bestMatchFromAppearancesWithNames: (NSArray *) appearances {
    if ([appearances containsObject: [self name]]) {
        return [self name];
    }
    if ([appearances count] > 0) {
        return [appearances objectAtIndex: 0];
    }
    return nil;
}

- (void) encodeWithCoder: (NSCoder *) aCoder {
    printf("STUB %s\n", __PRETTY_FUNCTION__);
}

- (id) initWithCoder: (NSCoder *) aDecoder {
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return self;
}

+ (BOOL) supportsSecureCoding
{
    return YES;
}

@end
