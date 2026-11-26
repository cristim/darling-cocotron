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

#import <AppKit/NSMenuToolbarItem.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSToolbar.h>

// Holds the menu and indicator flag; NSToolbarItemView opens the menu on click
// when action == NULL.
@implementation NSMenuToolbarItem
@synthesize showsIndicator = _showsIndicator;

- (instancetype) initWithItemIdentifier: (NSToolbarItemIdentifier) identifier {
    self = [super initWithItemIdentifier: identifier];
    if (self != nil)
        _showsIndicator = YES;
    return self;
}

// GUESS, not in the public documentation: the menu is made on first read, so every way of building the item (including a nib,
// which never calls the initialiser above) answers a non-nil menu, as the documented non-optional type says.
- (NSMenu *) menu {
    @synchronized(self) {
        if (_menu == nil)
            _menu = [[NSMenu alloc] initWithTitle: @""];
        return _menu;
    }
}

- (void) setMenu: (NSMenu *) menu {
    @synchronized(self) {
        if (menu != _menu) {
            [_menu release];
            _menu = [menu retain];
        }
    }
}

// NSToolbarItem copies with NSCopyObject, which shares _menu without retaining it.
- (id) copyWithZone: (NSZone *) zone {
    NSMenuToolbarItem *copy = [super copyWithZone: zone];
    copy->_menu = [_menu retain];
    return copy;
}

- (void) validate {
    if ([self action] == NULL)
        return;
    [super validate];
}

- (void) dealloc {
    [_menu release];
    [super dealloc];
}

@end
