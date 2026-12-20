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

// macOS 26 background extension view, with the members Apple's documentation lists. GUESS (not in the public
// documentation): here it only keeps the content view filling the bounds; it extends no background and has no
// safe-area behaviour.

#import <AppKit/NSView.h>

@interface NSBackgroundExtensionView : NSView

@property(strong, nullable) NSView *contentView;
@property BOOL automaticallyPlacesContentView;

@end
