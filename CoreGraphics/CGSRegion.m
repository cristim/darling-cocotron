/*
 This file is part of Darling.

 Copyright (C) 2020 Lubos Dolezel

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
#include <CoreGraphics/CoreGraphicsPrivate.h>
#import <Foundation/NSObject.h>
#include <stdio.h>
#include <stdlib.h>

@interface CGSRegion : NSObject {
    CGRect _rect;
}
@property CGRect rect;
@end

@implementation CGSRegion
@synthesize rect = _rect;
@end

CGError CGSNewRegionWithRect(const CGRect *rect, CGSRegionRef *newRegion) {
    CGSRegion *reg = [CGSRegion new];
    reg.rect = *rect;
    *newRegion = (CGSRegionRef) reg;
    return kCGSErrorSuccess;
}

void CGSRegionRelease(CGSRegionRef reg) {
    CGSRegion *r = (CGSRegion *) reg;
    [r release];
}

void CGSRegionRetain(CGSRegionRef reg) {
    CGSRegion *r = (CGSRegion *) reg;
    [r retain];
}

// This is non-standard. We should support non-rectangular regions instead
void CGSRegionToRect(CGSRegionRef reg, CGRect *rect) {
    CGSRegion *r = (CGSRegion *) reg;
    *rect = r.rect;
}

bool CGSRegionIsRectangular(CGSRegionRef reg) {
    return TRUE;
}

// WebKit's CoreGraphicsSPI.h declares CGError CGSReleaseRegion(const CGRegionRef CF_RELEASES_ARGUMENT): the call
// gives up the caller's reference, as CGSRegionRelease does, and returns a CGError. GUESS (not in the public
// documentation, not observed): a NULL region is an illegal argument and is not released.
CGError CGSReleaseRegion(CGSRegionRef reg) {
    if (reg == NULL)
        return kCGErrorIllegalArgument;
    CGSRegionRelease(reg);
    return kCGSErrorSuccess;
}

// GUESS (not in the public documentation, not observed): the prototype is CGError(CGSRegionRef, CGRect *out), the
// out-parameter style of CGSNewRegionWithRect (WebKit's declaration), and the bounds of a rectangular region are
// the rectangle. A NULL region or out pointer is an illegal argument.
CGError CGSGetRegionBounds(CGSRegionRef reg, CGRect *bounds) {
    if (reg == NULL || bounds == NULL)
        return kCGErrorIllegalArgument;
    CGSRegionToRect(reg, bounds);
    return kCGSErrorSuccess;
}

// GUESS (not in the public documentation, not observed): the prototype is
// CGError(CGSRegionRef, CGSRegionRef, CGSRegionRef *out), and the result is a new region the caller releases with
// CGSReleaseRegion. Regions here are rectangles, so the union can only be answered when it is itself a rectangle:
// one rectangle is empty or contains the other, or the two have the same horizontal or vertical extent and
// overlap or touch. Any other union is not representable, and the call aborts with a message that names it instead
// of answering with a larger region.
CGError CGSUnionRegion(CGSRegionRef first, CGSRegionRef second, CGSRegionRef *result) {
    if (first == NULL || second == NULL || result == NULL)
        return kCGErrorIllegalArgument;
    CGRect a, b;
    CGSRegionToRect(first, &a);
    CGSRegionToRect(second, &b);
    CGFloat aMinX = CGRectGetMinX(a), aMaxX = CGRectGetMaxX(a), aMinY = CGRectGetMinY(a), aMaxY = CGRectGetMaxY(a);
    CGFloat bMinX = CGRectGetMinX(b), bMaxX = CGRectGetMaxX(b), bMinY = CGRectGetMinY(b), bMaxY = CGRectGetMaxY(b);
    BOOL sameColumn = aMinX == bMinX && aMaxX == bMaxX && aMinY <= bMaxY && bMinY <= aMaxY;
    BOOL sameRow = aMinY == bMinY && aMaxY == bMaxY && aMinX <= bMaxX && bMinX <= aMaxX;
    CGRect united;
    if (CGRectIsEmpty(a))
        united = b;
    else if (CGRectIsEmpty(b))
        united = a;
    else if (CGRectContainsRect(a, b) || CGRectContainsRect(b, a) || sameColumn || sameRow)
        united = CGRectUnion(a, b);
    else {
        fprintf(stderr, "CoreGraphics: CGSUnionRegion: the union of two rectangles that do not share a full side is "
                        "not a rectangle, and regions are rectangles only in this implementation\n");
        abort();
    }
    return CGSNewRegionWithRect(&united, result);
}
