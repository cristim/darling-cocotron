/*
 * This file is part of Darling.
 *
 * Copyright (C) 2024 Darling Developers
 *
 * Darling is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * Darling is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with Darling.  If not, see <http://www.gnu.org/licenses/>.
 */

#import <AppKit/NSImageView.h>
#import <AppKit/NSView.h>

@interface NSScrubberArrangedView : NSView
@end

@interface NSScrubberItemView : NSScrubberArrangedView
@end

@interface NSScrubberTextItemView : NSScrubberItemView
@end

// An item view that shows an image, with the members Apple's documentation lists. GUESS (not in the public
// documentation): the image view is created with the item view, fills its bounds, and image and imageAlignment
// forward to it.
@interface NSScrubberImageItemView : NSScrubberItemView

@property(readonly, strong) NSImageView *imageView;
@property(strong, nullable) NSImage *image;
@property NSImageAlignment imageAlignment;

@end
