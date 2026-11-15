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
// gives up the caller's reference, as CGSRegionRelease does, and returns a CGError. Observed on a real Mac (macOS
// 26.1, stubs_f1_probe1.c section regions): releasing a region returns 0, and releasing NULL returns 0 too (so it is
// not an error, and nothing is released).
CGError CGSReleaseRegion(CGSRegionRef reg) {
    if (reg != NULL)
        CGSRegionRelease(reg);
    return kCGSErrorSuccess;
}

// Observed on a real Mac (same probe, and stubs_f1_probe3.txt): the bounds of a region made by CGSNewRegionWithRect
// are its rectangle and the call returns 0; for a NULL region it also returns 0 AND changes the out rectangle. GUESS
// (not in the public documentation, not observed): the new value of that rectangle is the zero rectangle (probe 4
// asks for it); the prototype is CGError(CGSRegionRef, CGRect *out), the out-parameter style of CGSNewRegionWithRect
// (WebKit's declaration); a NULL out pointer is an illegal argument.
CGError CGSGetRegionBounds(CGSRegionRef reg, CGRect *bounds) {
    if (bounds == NULL)
        return kCGErrorIllegalArgument;
    if (reg != NULL)
        CGSRegionToRect(reg, bounds);
    else
        *bounds = CGRectZero;
    return kCGSErrorSuccess;
}

// Observed on a real Mac (same probe): CGSUnionRegion(a, b, &out) returns 0 and a new region for every pair tried;
// the bounds of the result were the bounding box of the two rectangles (touching same-width pair (0,0,10,10) and
// (0,10,10,5): (0,0,10,15); separate pair with (20,20,5,5): (0,0,25,25); partly overlapping pair with (5,5,10,10):
// (0,0,15,15)). GUESS (not in the public documentation, not observed): the prototype is
// CGError(CGSRegionRef, CGSRegionRef, CGSRegionRef *out) (the probe called it so), and a NULL argument is an
// illegal argument. LOUD DEVIATION: regions here are rectangles, so the union is answered only when it is itself a
// rectangle (one rectangle is empty or contains the other, or the two have the same horizontal or vertical extent
// and overlap or touch). For the separate and the partly overlapping pairs the Mac answers with a non-rectangular
// region whose bounds are the bounding box; this implementation aborts with a message that names the call rather
// than answer with a region that covers more than the union.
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
