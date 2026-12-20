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

// Tint configuration (macOS 11 per Apple's documentation). The members are the ones the documentation lists; the Swift
// initializers init(preferredColor:) and init(fixedColor:) import from the class factories below. Which values hold for the
// default and monochrome configurations is not in the public documentation; the GUESSes are marked in the .m.

#import <Foundation/Foundation.h>

@class NSColor;

@interface NSTintConfiguration : NSObject <NSCopying, NSSecureCoding>

@property(class, readonly, strong) NSTintConfiguration *defaultTintConfiguration;
@property(class, readonly, strong) NSTintConfiguration *monochromeTintConfiguration;

+ (NSTintConfiguration *) tintConfigurationWithPreferredColor: (NSColor *) color;
+ (NSTintConfiguration *) tintConfigurationWithFixedColor: (NSColor *) color;

@property(readonly, strong, nullable) NSColor *baseTintColor;
@property(readonly) BOOL adaptsToUserAccentColor;
@property(readonly, strong, nullable) NSColor *equivalentContentTintColor;

@end
