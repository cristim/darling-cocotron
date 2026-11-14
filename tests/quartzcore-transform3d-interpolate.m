#import <QuartzCore/QuartzCore.h>
#include <dlfcn.h>
#include <math.h>
#include <stdio.h>
#include <signal.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

// CATransform3DInterpolate is private, and neither its prototype nor its meaning is documented or observed. Every
// expectation here pins a GUESS: the prototype (from, to, t), the decomposition semantics (a half-way rotation is a
// rotation, not a shrunk matrix), the shortest arc, endpoints returned exactly, no clamping of t, and the discrete
// fallback for a matrix that cannot be split. The expected matrices are built with the public CATransform3D functions,
// not with the decomposition.
typedef CATransform3D (*InterpolateFunction)(CATransform3D, CATransform3D, CGFloat);

static int failures;
#define EXPECT(cond, message)                                                  \
    do {                                                                       \
        if (!(cond)) {                                                         \
            printf("FAIL: GUESS: %s\n", message);                              \
            failures++;                                                        \
        }                                                                      \
    } while (0)

static BOOL near(CATransform3D a, CATransform3D b, double tolerance) {
    const CGFloat *x = &a.m11, *y = &b.m11;
    for (int i = 0; i < 16; i++)
        if (!(fabs(x[i] - y[i]) <= tolerance * fmax(1, fabs(y[i])))) return NO;
    return YES;
}

// Equal as projective transforms: the decomposition divides by m44 (as the specification does), which changes no point it
// maps, so a matrix with m44 != 1 comes back as its m44 = 1 form.
static BOOL nearProjective(CATransform3D a, CATransform3D b, double tolerance) {
    CGFloat *x = &a.m11, *y = &b.m11;
    CGFloat ax = x[15], by = y[15];
    for (int i = 0; i < 16; i++) { x[i] /= ax; y[i] /= by; }
    return near(a, b, tolerance);
}

static BOOL same(CATransform3D a, CATransform3D b) {
    return memcmp(&a, &b, sizeof a) == 0;
}

static double seed = 12345;
static double random01(void) {
    seed = fmod(seed * 1103515245.0 + 12345.0, 2147483648.0);
    return seed / 2147483648.0;
}

// A matrix with every part the decomposition handles: scale, shear, rotation, translation, perspective, and sometimes a
// reflection.
static CATransform3D randomTransform(void) {
    CATransform3D scale = CATransform3DMakeScale(0.5 + 2.5 * random01(), 0.5 + 2.5 * random01(), 0.5 + 2.5 * random01());
    if (random01() < 0.25) scale.m11 = -scale.m11;
    CATransform3D shear = CATransform3DIdentity;
    shear.m21 = random01() - 0.5; shear.m31 = random01() - 0.5; shear.m32 = random01() - 0.5;
    CATransform3D rotation = CATransform3DMakeRotation(6.28 * random01() - 3.14, random01() - 0.5, random01() - 0.5, random01() + 0.1);
    CATransform3D translation = CATransform3DMakeTranslation(100 * random01() - 50, 100 * random01() - 50, 100 * random01() - 50);
    CATransform3D perspective = CATransform3DIdentity;
    perspective.m14 = 0.002 * (random01() - 0.5); perspective.m24 = 0.002 * (random01() - 0.5); perspective.m34 = 0.002 * (random01() - 0.5);
    CATransform3D t = CATransform3DConcat(scale, shear);
    t = CATransform3DConcat(t, rotation);
    t = CATransform3DConcat(t, translation);
    return CATransform3DConcat(t, perspective);
}

int main(void) {
    InterpolateFunction interpolate = (InterpolateFunction)dlsym(RTLD_DEFAULT, "CATransform3DInterpolate");
    if (interpolate == NULL) { printf("FAIL: GUESS: CATransform3DInterpolate is exported\n"); return 1; }
    const CATransform3D identity = CATransform3DIdentity;

#if !defined(__arm64__)
    // Not arm64 (the prototype is unconfirmed there): the function aborts naming itself.
    int fds[2];
    if (pipe(fds) != 0) { printf("FAIL: GUESS: pipe\n"); return 1; }
    fflush(stdout);
    pid_t child = fork();
    if (child == 0) {
        dup2(fds[1], STDERR_FILENO);
        close(fds[0]); close(fds[1]);
        setrlimit(RLIMIT_CORE, &(struct rlimit){ 0, 0 });
        interpolate(identity, identity, 0.5);
        _exit(0);
    }
    close(fds[1]);
    char message[256] = {0};
    ssize_t got = read(fds[0], message, sizeof message - 1);
    close(fds[0]);
    int status = 0;
    waitpid(child, &status, 0);
    EXPECT(WIFSIGNALED(status) && WTERMSIG(status) == SIGABRT, "off arm64 CATransform3DInterpolate aborts");
    EXPECT(got > 0 && strstr(message, "CATransform3DInterpolate") != NULL, "off arm64 the abort message names the function");
    if (failures == 0) printf("PASS: GUESS: CATransform3DInterpolate is fail-loud off arm64\n");
    return failures ? 1 : 0;
#else

    // Endpoints are returned exactly (matrices whose decomposition does not round-trip bit for bit, so a result that
    // went through the decomposition would differ).
    CATransform3D from = randomTransform();
    CATransform3D to = randomTransform();
    EXPECT(same(interpolate(from, to, 0), from), "t = 0 returns from exactly");
    EXPECT(same(interpolate(from, to, 1), to), "t = 1 returns to exactly");

    // Translation and scale blend linearly.
    EXPECT(near(interpolate(identity, CATransform3DMakeTranslation(10, 20, 30), 0.5), CATransform3DMakeTranslation(5, 10, 15), 1e-12),
           "half-way between no translation and (10,20,30) is (5,10,15)");
    EXPECT(near(interpolate(identity, CATransform3DMakeScale(3, 5, 7), 0.5), CATransform3DMakeScale(2, 3, 4), 1e-12),
           "half-way between scale 1 and (3,5,7) is (2,3,4)");
    EXPECT(near(interpolate(identity, CATransform3DMakeTranslation(10, 20, 30), 2), CATransform3DMakeTranslation(20, 40, 60), 1e-12),
           "t is not clamped: t = 2 extrapolates");

    // A half-way rotation is a rotation (component-wise blending would give m11 = 0.5, a shrunk matrix).
    CATransform3D quarter = CATransform3DMakeRotation(M_PI / 2, 0, 0, 1);
    EXPECT(near(interpolate(identity, quarter, 0.5), CATransform3DMakeRotation(M_PI / 4, 0, 0, 1), 1e-12),
           "half-way between 0 and 90 degrees about z is 45 degrees");
    EXPECT(fabs(interpolate(identity, quarter, 0.5).m11 - M_SQRT1_2) < 1e-12, "the half-way rotation keeps unit scale (m11 is 0.707, not 0.5)");
    EXPECT(near(interpolate(identity, CATransform3DMakeRotation(2.0, 1, 1, 0), 0.25), CATransform3DMakeRotation(0.5, 1, 1, 0), 1e-12),
           "a quarter of the way to 2 radians about (1,1,0) is 0.5 radians about it");
    // 270 degrees is 90 degrees the other way: the shortest arc.
    EXPECT(near(interpolate(identity, CATransform3DMakeRotation(3 * M_PI / 2, 0, 0, 1), 0.5), CATransform3DMakeRotation(-M_PI / 4, 0, 0, 1), 1e-9),
           "from 0 to 270 degrees goes the short way: half-way is -45 degrees");

    // Two matrices that differ only by a factor are the same projective transform: the blend is that transform, with m44 = 1.
    CATransform3D m = randomTransform();
    CATransform3D doubled = m;
    CGFloat *entries = &doubled.m11;
    for (int i = 0; i < 16; i++) entries[i] *= 2;
    CATransform3D normalized = m;
    entries = &normalized.m11;
    for (int i = 0; i < 16; i++) entries[i] /= m.m44;
    EXPECT(near(interpolate(m, doubled, 0.5), normalized, 1e-8), "a matrix and its double blend to the matrix scaled so that m44 = 1");

    // The shortest arc, also when the rotations' quaternions point away from each other (the decomposition gives -60 degrees
    // and -170 degrees about x quaternions with a negative dot product): half-way is -115 degrees, not the long way round.
    EXPECT(near(interpolate(CATransform3DMakeRotation(-60 * M_PI / 180, 1, 0, 0), CATransform3DMakeRotation(-170 * M_PI / 180, 1, 0, 0), 0.5),
                CATransform3DMakeRotation(-115 * M_PI / 180, 1, 0, 0), 1e-9),
           "half-way between -60 and -170 degrees about x is -115 degrees (the short way)");

    // The parts compose in the order scale, rotate, translate.
    CATransform3D a = CATransform3DConcat(CATransform3DConcat(CATransform3DMakeScale(2, 2, 2), CATransform3DMakeRotation(0, 0, 0, 1)),
                                          CATransform3DMakeTranslation(10, 0, 0));
    CATransform3D b = CATransform3DConcat(CATransform3DConcat(CATransform3DMakeScale(4, 4, 4), CATransform3DMakeRotation(M_PI / 2, 0, 0, 1)),
                                          CATransform3DMakeTranslation(30, 40, 0));
    CATransform3D expected = CATransform3DConcat(CATransform3DConcat(CATransform3DMakeScale(3, 3, 3), CATransform3DMakeRotation(M_PI / 4, 0, 0, 1)),
                                                 CATransform3DMakeTranslation(20, 20, 0));
    EXPECT(near(interpolate(a, b, 0.5), expected, 1e-9), "scale, rotation and translation blend independently, composed scale first");

    // Shear and perspective.
    CATransform3D shear = CATransform3DIdentity;
    shear.m21 = 1;
    CATransform3D halfShear = CATransform3DIdentity;
    halfShear.m21 = 0.5;
    EXPECT(near(interpolate(identity, shear, 0.5), halfShear, 1e-12), "half-way to a shear of 1 is a shear of 0.5");
    CATransform3D perspective = CATransform3DIdentity;
    perspective.m34 = -1.0 / 1000;
    CATransform3D halfPerspective = CATransform3DIdentity;
    halfPerspective.m34 = -0.5 / 1000;
    EXPECT(near(interpolate(identity, perspective, 0.5), halfPerspective, 1e-12), "half-way to a perspective of -1/1000 is -0.5/1000");

    // Reflections: the same reflection blends to itself; a reflection scale changes linearly.
    EXPECT(near(interpolate(CATransform3DMakeScale(-1, 1, 1), CATransform3DMakeScale(-3, 1, 1), 0.5), CATransform3DMakeScale(-2, 1, 1), 1e-12),
           "half-way between mirrored scales -1 and -3 is -2");
    EXPECT(fabs(interpolate(identity, CATransform3DMakeScale(-1, 1, 1), 0.5).m11) < 1e-9,
           "from identity to a mirror, the mirrored axis passes through zero scale half-way");

    // Near-parallel rotations are blended linearly and must be renormalised: 0 to 2 degrees half-way is exactly 1 degree.
    EXPECT(near(interpolate(identity, CATransform3DMakeRotation(2 * M_PI / 180, 0, 0, 1), 0.5), CATransform3DMakeRotation(M_PI / 180, 0, 0, 1), 1e-12),
           "half-way between 0 and 2 degrees (near-parallel quaternions) is exactly 1 degree");

    // A matrix the decomposition cannot split is not blended: from before the middle, to after it.
    CATransform3D flat = CATransform3DMakeScale(0, 1, 1);
    EXPECT(same(interpolate(flat, identity, 0.25), flat), "a singular matrix at t < 0.5 gives from (discrete)");
    EXPECT(same(interpolate(flat, identity, 0.75), identity), "a singular matrix at t >= 0.5 gives to (discrete)");
    EXPECT(same(interpolate(flat, identity, 0.5), identity), "a singular matrix at t = 0.5 exactly gives to (the boundary belongs to to)");
    EXPECT(same(interpolate(identity, flat, 0.5), flat), "a singular matrix as the target at t = 0.5 gives it (to)");
    // m44 = 0 cannot be normalised: discrete, with no NaN in the result.
    CATransform3D noW = identity;
    noW.m44 = 0;
    EXPECT(same(interpolate(identity, noW, 0.25), identity), "a matrix with m44 = 0 is not blended: t < 0.5 gives from");
    EXPECT(same(interpolate(identity, noW, 0.5), noW), "a matrix with m44 = 0 is not blended: t = 0.5 gives to, unchanged (no NaN)");
    EXPECT(same(interpolate(noW, identity, 0.75), identity), "a matrix with m44 = 0 as the source: t > 0.5 gives to");
    CATransform3D notFinite = identity;
    notFinite.m41 = NAN;
    EXPECT(same(interpolate(identity, notFinite, 0.75), notFinite), "a matrix with NaN is not blended: at t >= 0.5 it gives to");

    // Property: interpolating a matrix with itself returns it, whatever it is made of.
    int bad = 0;
    for (int i = 0; i < 300; i++) {
        CATransform3D m = randomTransform();
        if (!nearProjective(interpolate(m, m, 0.37), m, 1e-8)) bad++;
    }
    EXPECT(bad == 0, "interpolating a random matrix (scale, shear, rotation, translation, perspective, reflection) with itself returns it");

    // Property: the blend of two random matrices is continuous at both ends.
    bad = 0;
    for (int i = 0; i < 100; i++) {
        CATransform3D m = randomTransform(), n = randomTransform();
        if (!nearProjective(interpolate(m, n, 1e-7), m, 1e-4) || !nearProjective(interpolate(m, n, 1 - 1e-7), n, 1e-4)) bad++;
    }
    EXPECT(bad == 0, "the blend of two random matrices is continuous at both ends");

    if (failures == 0) printf("PASS: GUESS: CATransform3DInterpolate blends by decomposition\n");
    return failures ? 1 : 0;
#endif
}
