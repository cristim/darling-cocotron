/*
 This file is part of Darling.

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

// The private symbol image factory, as a category so that it does not touch NSImage.m.

#import <AppKit/NSImage.h>

@interface NSImage (NSImagePrivateSymbols)
+ (instancetype) imageWithPrivateSystemSymbolName: (NSString *) name accessibilityDescription: (NSString *) description;
@end

@implementation NSImage (NSImagePrivateSymbols)

// Not in the public headers (GUESS from the name: the SF Symbols that are private to Apple's applications). There is no
// symbol artwork for either set here, so it makes what the public name makes.
+ (instancetype) imageWithPrivateSystemSymbolName: (NSString *) name accessibilityDescription: (NSString *) description {
    return [self imageWithSystemSymbolName: name accessibilityDescription: description];
}

@end
