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

#import <QuartzCore/CATransform3D.h>

#include <math.h>
#include <stdbool.h>

// Private function Freeform imports. Its prototype and meaning are not in the public documentation and no real-Mac
// observation covers it.
// GUESS (not in the public documentation, not observed): the prototype is
//     CATransform3D CATransform3DInterpolate(CATransform3D from, CATransform3D to, CGFloat t);
// and the result is the transform a CABasicAnimation would show at fraction t between from (t = 0) and to (t = 1).
// ARM64 ONLY: on arm64 a 128-byte struct argument is passed by reference, so (from, to, t) and a pointer form of the
// same function look alike in x0, x1, d0; on x86_64 and i386 a struct goes on the stack, where a wrong prototype would
// read garbage. The prototype is unconfirmed, so every other architecture keeps the fail-loud stub below.
// The interpolation is the decomposition one: each matrix is split into translation, scale, skew, perspective and a
// rotation, those are blended (linear, and a slerp for the rotation) and the result is composed again. This follows the
// W3C "CSS Transforms Module Level 2" specification (section 13, "Interpolation of Matrices": decomposing a 3D matrix,
// blending, recomposing; after Graphics Gems II, "unmatrix"), as WebKit
// (Source/WebCore/platform/graphics/transforms/TransformationMatrix.cpp, blend4) does. It is written from the
// specification text for the row-vector convention of CATransform3D, not copied, and departs from it in two places
// (both deliberate, both GUESS about what the real function does):
//   1. The slerp negates the second quaternion when the dot product is negative, so the rotation takes the shortest arc;
//      the specification's slerp does not.
//   2. The rotation matrix is composed for the row-vector convention: its entries are the transpose of the matrix the
//      specification writes for column vectors (the specification's rotationMatrix[0][1] = 2(xy - zw) is m21 here).
//      Decomposition and recomposition use the same placement, so a matrix interpolated with itself comes back.
// Why decomposition was preferred to blending the sixteen entries one by one: that makes a half-way rotation a shrunk one
// (half-way from 0 to 90 degrees about z gives m11 = 0.5 where a rotation has 0.707), which no animation of a rotating
// layer shows.
// Where the guess can be wrong: a matrix the decomposition cannot split (m44 == 0, a non-finite entry, or a singular
// upper 3x3, for instance a scale of 0) is not blended: as css-transforms-1 section 13 says for matrices that cannot be
// decomposed (and WebKit does), the result is `from` for t < 0.5 and `to` otherwise (t = 0.5 gives `to`). t is not clamped,
// so a spring that overshoots extrapolates.

#if defined(__arm64__)

typedef struct {
    double scale[3];       // sx, sy, sz (all negated together when the rotation would be a reflection)
    double skew[3];        // xy, xz, yz
    double translate[3];
    double perspective[4]; // the last column of the matrix after the affine part is factored out
    double quaternion[4];  // x, y, z, w of the rotation
} CADecomposedTransform;

static double dot3(const double a[3], const double b[3]) {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

static void cross3(const double a[3], const double b[3], double out[3]) {
    out[0] = a[1] * b[2] - a[2] * b[1];
    out[1] = a[2] * b[0] - a[0] * b[2];
    out[2] = a[0] * b[1] - a[1] * b[0];
}

static double determinant3(const double r0[3], const double r1[3], const double r2[3]) {
    double c[3];
    cross3(r1, r2, c);
    return dot3(r0, c);
}

// Splits `in` so that in = S * K * R * T * P with the row-vector convention (a point is multiplied on the left, so S acts
// first): S scale, K skew (unit lower triangular), R rotation, T translation, P perspective. false when it cannot.
static bool decompose(CATransform3D in, CADecomposedTransform *d) {
    const CGFloat *flat = &in.m11;
    double a[4][4];
    for (int i = 0; i < 4; i++)
        for (int j = 0; j < 4; j++) {
            a[i][j] = flat[i * 4 + j];
            if (!isfinite(a[i][j]))
                return false;
        }
    if (a[3][3] == 0)
        return false;
    for (int i = 0; i < 4; i++)
        for (int j = 0; j < 4; j++)
            a[i][j] /= a[3][3];

    double row[3][3];
    for (int i = 0; i < 3; i++)
        for (int j = 0; j < 3; j++)
            row[i][j] = a[i][j];
    double det = determinant3(row[0], row[1], row[2]);
    if (det == 0)
        return false;

    // The last column is X * p for the affine part X = S K R T = [[L, 0], [t, 1]], so L * p.xyz = column and
    // p.w = a33 - t . p.xyz. Cramer's rule solves the 3x3 system.
    double column[3] = { a[0][3], a[1][3], a[2][3] };
    double translate[3] = { a[3][0], a[3][1], a[3][2] };
    for (int k = 0; k < 3; k++) {
        double r[3][3];
        for (int i = 0; i < 3; i++)
            for (int j = 0; j < 3; j++)
                r[i][j] = (j == k) ? column[i] : row[i][j];
        d->perspective[k] = determinant3(r[0], r[1], r[2]) / det;
    }
    d->perspective[3] = a[3][3] - dot3(translate, d->perspective);
    for (int k = 0; k < 3; k++)
        d->translate[k] = translate[k];

    // Gram-Schmidt on the rows of L: L = (S K) * R with R orthonormal rows.
    double length;
    length = sqrt(dot3(row[0], row[0]));
    d->scale[0] = length;
    for (int j = 0; j < 3; j++) row[0][j] /= length;

    double xy = dot3(row[0], row[1]);
    for (int j = 0; j < 3; j++) row[1][j] -= xy * row[0][j];
    length = sqrt(dot3(row[1], row[1]));
    d->scale[1] = length;
    for (int j = 0; j < 3; j++) row[1][j] /= length;
    d->skew[0] = xy / d->scale[1];

    double xz = dot3(row[0], row[2]);
    for (int j = 0; j < 3; j++) row[2][j] -= xz * row[0][j];
    double yz = dot3(row[1], row[2]);
    for (int j = 0; j < 3; j++) row[2][j] -= yz * row[1][j];
    length = sqrt(dot3(row[2], row[2]));
    d->scale[2] = length;
    for (int j = 0; j < 3; j++) row[2][j] /= length;
    d->skew[1] = xz / d->scale[2];
    d->skew[2] = yz / d->scale[2];

    // A left-handed R is a rotation times a reflection: negate the scale and R together (S K R is unchanged).
    if (determinant3(row[0], row[1], row[2]) < 0)
        for (int i = 0; i < 3; i++) {
            d->scale[i] = -d->scale[i];
            for (int j = 0; j < 3; j++) row[i][j] = -row[i][j];
        }

    // Quaternion of the rotation. rc is the column-vector form, rc[i][j] = row[j][i].
    double rc[3][3];
    for (int i = 0; i < 3; i++)
        for (int j = 0; j < 3; j++)
            rc[i][j] = row[j][i];
    double trace = rc[0][0] + rc[1][1] + rc[2][2], x, y, z, w, s;
    if (trace > 0) {
        s = sqrt(trace + 1) * 2;
        w = 0.25 * s; x = (rc[2][1] - rc[1][2]) / s; y = (rc[0][2] - rc[2][0]) / s; z = (rc[1][0] - rc[0][1]) / s;
    } else if (rc[0][0] > rc[1][1] && rc[0][0] > rc[2][2]) {
        s = sqrt(1 + rc[0][0] - rc[1][1] - rc[2][2]) * 2;
        w = (rc[2][1] - rc[1][2]) / s; x = 0.25 * s; y = (rc[0][1] + rc[1][0]) / s; z = (rc[0][2] + rc[2][0]) / s;
    } else if (rc[1][1] > rc[2][2]) {
        s = sqrt(1 + rc[1][1] - rc[0][0] - rc[2][2]) * 2;
        w = (rc[0][2] - rc[2][0]) / s; x = (rc[0][1] + rc[1][0]) / s; y = 0.25 * s; z = (rc[1][2] + rc[2][1]) / s;
    } else {
        s = sqrt(1 + rc[2][2] - rc[0][0] - rc[1][1]) * 2;
        w = (rc[1][0] - rc[0][1]) / s; x = (rc[0][2] + rc[2][0]) / s; y = (rc[1][2] + rc[2][1]) / s; z = 0.25 * s;
    }
    d->quaternion[0] = x; d->quaternion[1] = y; d->quaternion[2] = z; d->quaternion[3] = w;
    return true;
}

static CATransform3D recompose(const CADecomposedTransform *d) {
    CATransform3D scale = CATransform3DMakeScale(d->scale[0], d->scale[1], d->scale[2]);

    CATransform3D skew = CATransform3DIdentity;
    skew.m21 = d->skew[0];
    skew.m31 = d->skew[1];
    skew.m32 = d->skew[2];

    double x = d->quaternion[0], y = d->quaternion[1], z = d->quaternion[2], w = d->quaternion[3];
    CATransform3D rotation = CATransform3DIdentity;
    // The transpose of the column-vector rotation matrix of the quaternion.
    rotation.m11 = 1 - 2 * (y * y + z * z); rotation.m21 = 2 * (x * y - z * w); rotation.m31 = 2 * (x * z + y * w);
    rotation.m12 = 2 * (x * y + z * w); rotation.m22 = 1 - 2 * (x * x + z * z); rotation.m32 = 2 * (y * z - x * w);
    rotation.m13 = 2 * (x * z - y * w); rotation.m23 = 2 * (y * z + x * w); rotation.m33 = 1 - 2 * (x * x + y * y);

    CATransform3D translation = CATransform3DMakeTranslation(d->translate[0], d->translate[1], d->translate[2]);

    CATransform3D perspective = CATransform3DIdentity;
    perspective.m14 = d->perspective[0];
    perspective.m24 = d->perspective[1];
    perspective.m34 = d->perspective[2];
    perspective.m44 = d->perspective[3];

    CATransform3D result = CATransform3DConcat(scale, skew);
    result = CATransform3DConcat(result, rotation);
    result = CATransform3DConcat(result, translation);
    return CATransform3DConcat(result, perspective);
}

static void lerpArray(double *out, const double *from, const double *to, int count, double t) {
    for (int i = 0; i < count; i++)
        out[i] = from[i] + (to[i] - from[i]) * t;
}

// Shortest-arc spherical interpolation of two unit quaternions; near-parallel ones are interpolated linearly.
static void slerp(double out[4], const double from[4], const double to[4], double t) {
    double target[4] = { to[0], to[1], to[2], to[3] };
    double cosine = from[0] * to[0] + from[1] * to[1] + from[2] * to[2] + from[3] * to[3];
    if (cosine < 0) {
        cosine = -cosine;
        for (int i = 0; i < 4; i++) target[i] = -target[i];
    }
    double a, b;
    if (cosine > 0.9995) {
        a = 1 - t;
        b = t;
    } else {
        double angle = acos(cosine), sine = sin(angle);
        a = sin((1 - t) * angle) / sine;
        b = sin(t * angle) / sine;
    }
    double length = 0;
    for (int i = 0; i < 4; i++) {
        out[i] = a * from[i] + b * target[i];
        length += out[i] * out[i];
    }
    length = sqrt(length);
    for (int i = 0; i < 4; i++) out[i] /= length;
}

__attribute__((visibility("default"))) CATransform3D CATransform3DInterpolate(CATransform3D from, CATransform3D to, CGFloat t) {
    if (t == 0)
        return from;
    if (t == 1)
        return to;
    CADecomposedTransform a, b, blended;
    if (!decompose(from, &a) || !decompose(to, &b))
        return t < 0.5 ? from : to;
    lerpArray(blended.scale, a.scale, b.scale, 3, t);
    lerpArray(blended.skew, a.skew, b.skew, 3, t);
    lerpArray(blended.translate, a.translate, b.translate, 3, t);
    lerpArray(blended.perspective, a.perspective, b.perspective, 4, t);
    slerp(blended.quaternion, a.quaternion, b.quaternion, t);
    return recompose(&blended);
}

#else

#include <stdio.h>
#include <stdlib.h>

// Not arm64: the prototype is unconfirmed (see above), so a call names the function and aborts.
__attribute__((visibility("default"))) CATransform3D CATransform3DInterpolate(CATransform3D from, CATransform3D to, CGFloat t) {
    fprintf(stderr, "QuartzCore: CATransform3DInterpolate is not implemented on this architecture\n");
    abort();
}

#endif
