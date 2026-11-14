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

// The parameters of a PDF export, with the members Apple's documentation lists. orientation uses this tree's
// NSPrintingOrientation, which has the values of the documented NSPaperOrientation (portrait 0, landscape 1).
// Defaults are not in the public documentation (GUESS, see the .m).

#import <AppKit/NSPrintInfo.h>
#import <Foundation/Foundation.h>

@interface NSPDFInfo : NSObject <NSCopying, NSCoding>

@property(copy, nullable) NSURL *URL;
@property(getter=isFileExtensionHidden) BOOL fileExtensionHidden;
@property(copy) NSArray<NSString *> *tagNames;
@property NSPrintingOrientation orientation;
@property NSSize paperSize;
@property(readonly, strong) NSMutableDictionary *attributes;

@end
