#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <math.h>
#include <stdio.h>

#define EXPECT(cond, msg) do { if (!(cond)) { printf("FAIL: %s\n", msg); return 1; } } while (0)

// GUESS (not in the public documentation, not observed): the private AppKit functions UIRectIntegralWithScale and
// _NSRecommendedScrollerStyle behave as the public analogs do (CGRectIntegral on a pixel grid; the public
// +[NSScroller preferredScrollerStyle]). Every EXPECT pins that guess. All inputs are exact binary fractions.
static BOOL same(CGRect r, double x, double y, double w, double h) {
    return r.origin.x == x && r.origin.y == y && r.size.width == w && r.size.height == h;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    CGRect (*integral)(CGRect, CGFloat) = dlsym(RTLD_DEFAULT, "UIRectIntegralWithScale");
    NSInteger (*recommended)(void) = dlsym(RTLD_DEFAULT, "_NSRecommendedScrollerStyle");
    EXPECT(integral != NULL, "GUESS: UIRectIntegralWithScale is exported");
    EXPECT(recommended != NULL, "GUESS: _NSRecommendedScrollerStyle is exported");

    CGRect r = CGRectMake(0.25, 0.25, 1.5, 1.5);
    EXPECT(same(integral(r, 1), 0, 0, 2, 2), "GUESS: scale 1 rounds out to whole units (CGRectIntegral)");
    EXPECT(same(integral(r, 2), 0, 0, 2, 2), "GUESS: scale 2 rounds the edges out to halves");
    EXPECT(same(integral(r, 4), 0.25, 0.25, 1.5, 1.5), "GUESS: a rect already on the pixel grid is unchanged");
    EXPECT(same(integral(CGRectMake(0.3125, 0.3125, 0.25, 0.25), 4), 0.25, 0.25, 0.5, 0.5),
           "GUESS: scale 4 rounds the edges out to quarters (min down, max up)");
    EXPECT(same(integral(CGRectMake(-0.25, -0.75, 1, 1), 1), -1, -1, 2, 2), "GUESS: negative origins round down");
    EXPECT(same(integral(CGRectMake(2, 2, -1, -1), 1), 1, 1, 1, 1), "GUESS: a negative size is standardized first");
    EXPECT(same(integral(r, 0), 0, 0, 2, 2) && same(integral(r, -2), 0, 0, 2, 2),
           "GUESS: a scale of 0 or less is treated as 1");
    EXPECT(same(integral(r, NAN), 0, 0, 2, 2), "GUESS: a NaN scale is treated as 1");
    EXPECT(CGRectIsNull(integral(CGRectNull, 2)), "GUESS: the null rect stays null");

    EXPECT(recommended() == [NSScroller preferredScrollerStyle],
           "GUESS: _NSRecommendedScrollerStyle returns +[NSScroller preferredScrollerStyle]");

    [pool drain];
    printf("PASS: UIRectIntegralWithScale, _NSRecommendedScrollerStyle\n");
    return 0;
}
