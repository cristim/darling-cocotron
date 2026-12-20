#include <dlfcn.h>
#include <float.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

// CGRectStandardize returns "a rectangle that represents the source rectangle, but with positive width and height
// values. Returns a null rectangle if rect is a null rectangle"
// (https://developer.apple.com/documentation/coregraphics/cgrectstandardize(_:)). FindMy, Freeform, Journal and TV
// bind it at launch. The edge cases (-0, NaN, CGRectNull, CGRectInfinite) are what a real Mac returned in probe 11
// section 3 (macOS 26.1). The function is found through dlsym so one binary runs against a library without and with
// it; struct Rect has the layout (four doubles) and calling convention of CGRect on arm64.
struct Rect { double x, y, w, h; };
typedef struct Rect (*StandardizeFn)(struct Rect);

static StandardizeFn standardize;
static int failed;

static void expect(struct Rect in, struct Rect want, const char *what) {
    struct Rect got = standardize(in);
    // memcmp: -0 and +0 compare equal as doubles, but the sign of a zero extent is part of the observed result
    if (memcmp(&got, &want, sizeof got) != 0) {
        printf("FAIL: %s: got (%g, %g, %g, %g) want (%g, %g, %g, %g)\n", what, got.x, got.y, got.w, got.h, want.x,
               want.y, want.w, want.h);
        failed = 1;
    }
}

int main(void) {
    standardize = (StandardizeFn) dlsym(RTLD_DEFAULT, "CGRectStandardize");
    if (standardize == NULL) { printf("FAIL: CGRectStandardize is exported\n"); return 1; }
    double inf = INFINITY;

    expect((struct Rect){1, 2, 3, 4}, (struct Rect){1, 2, 3, 4}, "a rectangle with positive extents is unchanged");
    expect((struct Rect){10, 20, -3, -4}, (struct Rect){7, 16, 3, 4}, "negative width and height move the origin and flip");
    expect((struct Rect){10, 20, -3, 4}, (struct Rect){7, 20, 3, 4}, "negative width moves only the x origin");
    expect((struct Rect){10, 20, 3, -4}, (struct Rect){10, 16, 3, 4}, "negative height moves only the y origin");
    expect((struct Rect){-5, -5, -1, -1}, (struct Rect){-6, -6, 1, 1}, "negative origin and negative extents");
    expect((struct Rect){5, 6, 0, 0}, (struct Rect){5, 6, 0, 0}, "an empty rectangle is unchanged");
    expect((struct Rect){1, 2, -0.0, 4}, (struct Rect){1, 2, 0.0, 4}, "a width of -0 comes back as +0");
    expect((struct Rect){1, 2, 3, -0.0}, (struct Rect){1, 2, 3, 0.0}, "a height of -0 comes back as +0");
    expect((struct Rect){inf, inf, 0, 0}, (struct Rect){inf, inf, 0, 0}, "CGRectNull comes back as CGRectNull");
    expect((struct Rect){-DBL_MAX / 2, -DBL_MAX / 2, DBL_MAX, DBL_MAX},
           (struct Rect){-DBL_MAX / 2, -DBL_MAX / 2, DBL_MAX, DBL_MAX}, "CGRectInfinite comes back unchanged");

    struct Rect nan_width = standardize((struct Rect){1, 2, NAN, 4});
    if (!isnan(nan_width.w) || signbit(nan_width.w) || nan_width.x != 1 || nan_width.y != 2 || nan_width.h != 4) {
        printf("FAIL: a NaN width stays NaN with the sign clear and the origin is untouched\n");
        failed = 1;
    }
    // GUESS, not in the public documentation: probe 11 passed a positive NaN only. A NaN with the sign bit SET comes
    // back NaN with the sign clear (fabs), in the width and in the height, and the origin is untouched
    struct Rect neg_nan = standardize((struct Rect){1, 2, -NAN, 4});
    struct Rect neg_nan_h = standardize((struct Rect){1, 2, 3, -NAN});
    if (!signbit(-NAN)) { printf("FAIL: test setup: -NAN has the sign bit set\n"); failed = 1; }
    if (!isnan(neg_nan.w) || signbit(neg_nan.w) || neg_nan.x != 1 || neg_nan.y != 2 || neg_nan.h != 4) {
        printf("FAIL: GUESS: a negative NaN width comes back NaN with the sign clear and the origin untouched\n");
        failed = 1;
    }
    if (!isnan(neg_nan_h.h) || signbit(neg_nan_h.h) || neg_nan_h.x != 1 || neg_nan_h.y != 2 || neg_nan_h.w != 3) {
        printf("FAIL: GUESS: a negative NaN height comes back NaN with the sign clear and the origin untouched\n");
        failed = 1;
    }
    // GUESS, not in the public documentation: an infinite origin with a negative extent is not CGRectNull; the
    // extents are made positive and the infinite origin is unchanged by the sum
    expect((struct Rect){inf, inf, -3, -4}, (struct Rect){inf, inf, 3, 4},
           "GUESS: an infinite origin with negative extents gets positive extents");

    struct Rect once = standardize((struct Rect){10, 20, -3, -4});
    expect(once, once, "standardizing twice changes nothing");

    if (failed) return 1;
    printf("PASS: CGRectStandardize\n");
    return 0;
}
