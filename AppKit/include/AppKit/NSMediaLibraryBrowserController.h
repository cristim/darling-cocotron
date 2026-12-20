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

// The Media Library Browser panel controller, with the members Apple's documentation lists. The MediaLibrary
// framework does not exist on Darling, so this controller only stores state: showing the panel raises (see the .m).
// The Library raw values are not in the public documentation (GUESS).

#import <Foundation/Foundation.h>

typedef NS_OPTIONS(NSUInteger, NSMediaLibrary) {
    NSMediaLibraryAudio = 1 << 0,
    NSMediaLibraryImage = 1 << 1,
    NSMediaLibraryMovie = 1 << 2,
} NS_SWIFT_NAME(NSMediaLibraryBrowserController.Library);

@interface NSMediaLibraryBrowserController : NSObject

@property(class, readonly, strong) NSMediaLibraryBrowserController *sharedMediaLibraryBrowserController NS_SWIFT_NAME(shared);

@property NSRect frame;
@property(getter=isVisible) BOOL visible;
@property NSMediaLibrary mediaLibraries;

- (IBAction) togglePanel: (id) sender;

@end
