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

#import <AppKit/NSFontDescriptor.h>

// Names UIKit declares for the same font machinery. Applications built against UIKit for Mac bind them to AppKit,
// so AppKit has to export them (UIKit's own headers declare them; AppKit's do not).
//
// Every value is what a real Mac holds (probe a1, macOS 26.1: our own client program reading the exported symbols
// with dlsym; the UIKit documentation names the constants but gives no value, see
// https://developer.apple.com/documentation/uikit/uifont/weight). The nine weights equal what a real Mac holds for
// the NSFontWeight constants, bit for bit: single-precision values widened to double, hence the f suffix (this tree's
// own NSFontWeight values are fixed separately). Six strings equal their NSFont...
// counterparts; UIFontDescriptorTextStyleAttribute has none here and holds NSCTFontUIUsageAttribute.
APPKIT_EXPORT const CGFloat UIFontWeightUltraLight;
APPKIT_EXPORT const CGFloat UIFontWeightThin;
APPKIT_EXPORT const CGFloat UIFontWeightLight;
APPKIT_EXPORT const CGFloat UIFontWeightRegular;
APPKIT_EXPORT const CGFloat UIFontWeightMedium;
APPKIT_EXPORT const CGFloat UIFontWeightSemibold;
APPKIT_EXPORT const CGFloat UIFontWeightBold;
APPKIT_EXPORT const CGFloat UIFontWeightHeavy;
APPKIT_EXPORT const CGFloat UIFontWeightBlack;

const CGFloat UIFontWeightUltraLight = -0.8f;
const CGFloat UIFontWeightThin = -0.6f;
const CGFloat UIFontWeightLight = -0.4f;
const CGFloat UIFontWeightRegular = 0.0f;
const CGFloat UIFontWeightMedium = 0.23f;
const CGFloat UIFontWeightSemibold = 0.3f;
const CGFloat UIFontWeightBold = 0.4f;
const CGFloat UIFontWeightHeavy = 0.56f;
const CGFloat UIFontWeightBlack = 0.62f;

APPKIT_EXPORT NSFontDescriptorAttributeName const UIFontDescriptorTraitsAttribute;
APPKIT_EXPORT NSFontDescriptorAttributeName const UIFontDescriptorFeatureSettingsAttribute;
APPKIT_EXPORT NSFontDescriptorAttributeName const UIFontDescriptorTextStyleAttribute;
APPKIT_EXPORT NSFontDescriptorFeatureKey const UIFontFeatureTypeIdentifierKey;
APPKIT_EXPORT NSFontDescriptorFeatureKey const UIFontFeatureSelectorIdentifierKey;
APPKIT_EXPORT NSFontDescriptorTraitKey const UIFontWeightTrait;
APPKIT_EXPORT NSFontDescriptorSystemDesign const UIFontDescriptorSystemDesignSerif;
APPKIT_EXPORT NSFontDescriptorSystemDesign const UIFontDescriptorSystemDesignRounded;

// GUESS, not in the public documentation: the strings of the six remaining documented UIFontDescriptor attribute
// names (face, visibleName, matrix, characterSet, cascadeList, fixedAdvance). The UIKit documentation lists them
// (https://developer.apple.com/documentation/uikit/uifontdescriptor/attributename) without values. No app was seen
// importing them. Every attribute name a real Mac was probed for (traits, featureSettings, family, name, size) holds
// the string of its NSFont... counterpart; only textStyle differs, and it has no counterpart here. So each of these
// six is given the string of its counterpart. Probe stubs_f7_uifont.c asks a real Mac.
APPKIT_EXPORT NSFontDescriptorAttributeName const UIFontDescriptorFaceAttribute;
APPKIT_EXPORT NSFontDescriptorAttributeName const UIFontDescriptorVisibleNameAttribute;
APPKIT_EXPORT NSFontDescriptorAttributeName const UIFontDescriptorMatrixAttribute;
APPKIT_EXPORT NSFontDescriptorAttributeName const UIFontDescriptorCharacterSetAttribute;
APPKIT_EXPORT NSFontDescriptorAttributeName const UIFontDescriptorCascadeListAttribute;
APPKIT_EXPORT NSFontDescriptorAttributeName const UIFontDescriptorFixedAdvanceAttribute;

NSFontDescriptorAttributeName const UIFontDescriptorTraitsAttribute = @"NSCTFontTraitsAttribute";
NSFontDescriptorAttributeName const UIFontDescriptorFeatureSettingsAttribute = @"NSCTFontFeatureSettingsAttribute";
NSFontDescriptorAttributeName const UIFontDescriptorTextStyleAttribute = @"NSCTFontUIUsageAttribute";
NSFontDescriptorFeatureKey const UIFontFeatureTypeIdentifierKey = @"CTFeatureTypeIdentifier";
NSFontDescriptorFeatureKey const UIFontFeatureSelectorIdentifierKey = @"CTFeatureSelectorIdentifier";
NSFontDescriptorTraitKey const UIFontWeightTrait = @"NSCTFontWeightTrait";
NSFontDescriptorSystemDesign const UIFontDescriptorSystemDesignSerif = @"NSCTFontUIFontDesignSerif";
NSFontDescriptorSystemDesign const UIFontDescriptorSystemDesignRounded = @"NSCTFontUIFontDesignRounded";

NSFontDescriptorAttributeName const UIFontDescriptorFaceAttribute = @"NSFontFaceAttribute";
NSFontDescriptorAttributeName const UIFontDescriptorVisibleNameAttribute = @"NSFontVisibleNameAttribute";
NSFontDescriptorAttributeName const UIFontDescriptorMatrixAttribute = @"NSFontMatrixAttribute";
NSFontDescriptorAttributeName const UIFontDescriptorCharacterSetAttribute = @"NSCTFontCharacterSetAttribute";
NSFontDescriptorAttributeName const UIFontDescriptorCascadeListAttribute = @"NSCTFontCascadeListAttribute";
NSFontDescriptorAttributeName const UIFontDescriptorFixedAdvanceAttribute = @"NSCTFontFixedAdvanceAttribute";
