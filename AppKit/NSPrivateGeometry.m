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

// Private AppKit functions that Maps, VoiceMemos and Photos import. None of them has a public declaration or a
// public description, so every behaviour below is a GUESS (not in the public documentation, not observed on a Mac)
// built from the public analog named in each comment.

#import <AppKit/AppKitExport.h>
#import <AppKit/NSScroller.h>
#import <CoreGraphics/CoreGraphics.h>
#import <math.h>

// GUESS (not in the public documentation): UIRectIntegralWithScale(rect, scale) is CGRectIntegral on the pixel grid
// of `scale`: the smallest rectangle containing `rect` whose edges are multiples of 1/scale. As CGRectIntegral does,
// the rectangle is standardized first and the null rectangle is returned unchanged. A scale of 0 or less (or NaN) is
// treated as 1 (GUESS).
APPKIT_EXPORT CGRect UIRectIntegralWithScale(CGRect rect, CGFloat scale) {
    if (CGRectIsNull(rect)) {
        return rect;
    }
    if (!(scale > 0)) {
        scale = 1;
    }
    CGFloat minX = fmin(rect.origin.x, rect.origin.x + rect.size.width);
    CGFloat maxX = fmax(rect.origin.x, rect.origin.x + rect.size.width);
    CGFloat minY = fmin(rect.origin.y, rect.origin.y + rect.size.height);
    CGFloat maxY = fmax(rect.origin.y, rect.origin.y + rect.size.height);
    minX = floor(minX * scale) / scale;
    minY = floor(minY * scale) / scale;
    maxX = ceil(maxX * scale) / scale;
    maxY = ceil(maxY * scale) / scale;
    return CGRectMake(minX, minY, maxX - minX, maxY - minY);
}

// GUESS (not in the public documentation): the private twin of the public +[NSScroller preferredScrollerStyle].
APPKIT_EXPORT NSInteger _NSRecommendedScrollerStyle(void) {
    return [NSScroller preferredScrollerStyle];
}
