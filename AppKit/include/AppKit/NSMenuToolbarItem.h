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

#import <AppKit/NSToolbarItem.h>

@class NSMenu;

// A toolbar item that shows a menu; subclasses of it are expected (the class
// and its metaclass are imported by applications).
@interface NSMenuToolbarItem : NSToolbarItem {
    NSMenu *_menu;
    BOOL _showsIndicator;
}

// The documentation declares the menu as non-optional. GUESS, not in the public documentation: an item that was given no menu (or nil)
// answers a fresh empty menu, never nil.
@property(retain) NSMenu *menu;
// GUESS, not in the public documentation: YES by default (GNUstep's choice; the documentation gives no default).
@property BOOL showsIndicator;

@end
