#include <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

// CGSReleaseRegion, CGSGetRegionBounds and CGSUnionRegion (TV imports them) on Cocotron's rectangle-only regions.
// Messages starting 'observed on a real Mac' pin results the Mac gave (macOS 26.1, stubs_f1_probe1.c section regions);
// messages with GUESS pin behaviour that is not in the public documentation and was not observed. CGSNewRegionWithRect
// and CGSReleaseRegion have a declaration in WebKit's CoreGraphicsSPI.h. The abort for a union that is not a
// rectangle is a LOUD DEVIATION: the Mac returned a region whose bounds are the bounding box for those pairs.
typedef int (*NewFn)(const CGRect *, void **);
typedef int (*ReleaseFn)(void *);
typedef int (*BoundsFn)(void *, CGRect *);
typedef int (*UnionFn)(void *, void *, void **);

static int failures;
#define EXPECT(condition, message) \
    do { if (!(condition)) { printf("FAIL: %s\n", message); failures++; } } while (0)

static NewFn newRegion; static ReleaseFn releaseRegion; static BoundsFn bounds; static UnionFn unionRegions;

// Union of the rectangles a and b: returns the bounds of the result region, or sets *aborted when the call aborted.
static int unite(CGRect a, CGRect b, CGRect *out, int *aborted) {
    void *ra = NULL, *rb = NULL, *ru = NULL;
    newRegion(&a, &ra); newRegion(&b, &rb);
    fflush(stdout);
    int fds[2];
    if (aborted != NULL) {
        pipe(fds);
        pid_t child = fork();
        if (child == 0) {
            dup2(fds[1], STDERR_FILENO); close(fds[0]); close(fds[1]);
            setrlimit(RLIMIT_CORE, &(struct rlimit){ 0, 0 });
            unionRegions(ra, rb, &ru);
            _exit(0);
        }
        close(fds[1]);
        char message[256] = {0}; size_t length = 0; ssize_t got;
        while ((got = read(fds[0], message + length, sizeof message - 1 - length)) > 0) length += (size_t) got;
        close(fds[0]);
        int status = 0; waitpid(child, &status, 0);
        *aborted = WIFSIGNALED(status) && WTERMSIG(status) == SIGABRT && strstr(message, "CGSUnionRegion") != NULL;
        releaseRegion(ra); releaseRegion(rb);
        return -1;
    }
    int result = unionRegions(ra, rb, &ru);
    if (result == 0) bounds(ru, out);
    if (ru != NULL) releaseRegion(ru);
    releaseRegion(ra); releaseRegion(rb);
    return result;
}

static int same(CGRect x, CGRect y) { return x.origin.x == y.origin.x && x.origin.y == y.origin.y && x.size.width == y.size.width && x.size.height == y.size.height; }

int main(void) {
    newRegion = (NewFn) dlsym(RTLD_DEFAULT, "CGSNewRegionWithRect");
    releaseRegion = (ReleaseFn) dlsym(RTLD_DEFAULT, "CGSReleaseRegion");
    bounds = (BoundsFn) dlsym(RTLD_DEFAULT, "CGSGetRegionBounds");
    unionRegions = (UnionFn) dlsym(RTLD_DEFAULT, "CGSUnionRegion");
    if (!newRegion || !releaseRegion || !bounds || !unionRegions) { printf("FAIL: the region functions are exported\n"); return 1; }

    CGRect r = CGRectMake(10, 20, 30, 40), got = CGRectZero;
    void *region = NULL;
    EXPECT(newRegion(&r, &region) == 0 && region != NULL, "a region is created");
    EXPECT(bounds(region, &got) == 0, "observed on a real Mac: getting the bounds of a region returns 0");
    EXPECT(same(got, r), "observed on a real Mac: the bounds of a region made from a rectangle are that rectangle");
    CGRect untouched = CGRectMake(1, 2, 3, 4); got = untouched;
    EXPECT(bounds(NULL, &got) == 0, "observed on a real Mac: the bounds of a NULL region return 0");
    EXPECT(!same(got, untouched), "observed on a real Mac (stubs_f1_probe3.txt): the bounds of a NULL region change the out rectangle");
    EXPECT(same(got, CGRectZero), "GUESS (not in the public documentation, not observed): the new rectangle is the zero rectangle");
    EXPECT(bounds(region, NULL) == kCGErrorIllegalArgument, "GUESS: a NULL out rectangle is an illegal argument");
    EXPECT(releaseRegion(region) == 0, "observed on a real Mac: releasing a region returns 0");
    EXPECT(releaseRegion(NULL) == 0, "observed on a real Mac: releasing NULL returns 0");

    CGRect united = CGRectZero;
    EXPECT(unite(CGRectMake(0, 0, 10, 10), CGRectMake(0, 10, 10, 5), &united, NULL) == 0 && same(united, CGRectMake(0, 0, 10, 15)),
           "observed on a real Mac: two rectangles with the same width that touch unite into their bounding box");
    EXPECT(unite(CGRectMake(0, 0, 10, 10), CGRectMake(5, 0, 10, 10), &united, NULL) == 0 && same(united, CGRectMake(0, 0, 15, 10)),
           "GUESS: two rectangles with the same height that overlap unite into one rectangle");
    EXPECT(unite(CGRectMake(0, 0, 10, 10), CGRectMake(2, 3, 4, 4), &united, NULL) == 0 && same(united, CGRectMake(0, 0, 10, 10)),
           "GUESS: a rectangle that contains the other is the union");
    EXPECT(unite(CGRectMake(0, 0, 0, 0), CGRectMake(2, 3, 4, 4), &united, NULL) == 0 && same(united, CGRectMake(2, 3, 4, 4)),
           "GUESS: the union with an empty rectangle is the other rectangle");
    int aborted = 0;
    unite(CGRectMake(0, 0, 10, 10), CGRectMake(20, 20, 5, 5), NULL, &aborted);
    EXPECT(aborted, "GUESS, LOUD DEVIATION (the Mac returns a bounding-box region, (0,0,25,25) observed): the union of two separate rectangles is not a rectangle and aborts, naming CGSUnionRegion");
    aborted = 0;
    unite(CGRectMake(0, 0, 10, 10), CGRectMake(0, 11, 10, 5), NULL, &aborted);
    EXPECT(aborted, "GUESS, LOUD DEVIATION: two rectangles of the same width with a gap between them abort");
    // Both orders of every gap, so that neither half of the overlap test of either axis can be dropped.
    struct { CGRect a, b; const char *what; } gaps[] = {
        { {{0, 11}, {10, 5}}, {{0, 0}, {10, 10}}, "same width, the first above the second with a gap" },
        { {{0, 0}, {10, 10}}, {{11, 0}, {5, 10}}, "same height, the second to the right with a gap" },
        { {{11, 0}, {5, 10}}, {{0, 0}, {10, 10}}, "same height, the first to the right with a gap" },
    };
    for (size_t i = 0; i < sizeof gaps / sizeof gaps[0]; i++) {
        aborted = 0;
        unite(gaps[i].a, gaps[i].b, NULL, &aborted);
        char message[128];
        snprintf(message, sizeof message, "GUESS, LOUD DEVIATION: two rectangles of %s abort", gaps[i].what);
        EXPECT(aborted, message);
    }
    aborted = 0;
    unite(CGRectMake(0, 0, 10, 10), CGRectMake(5, 5, 10, 10), NULL, &aborted);
    EXPECT(aborted, "GUESS, LOUD DEVIATION (the Mac returns the bounding box (0,0,15,15), observed): two partly overlapping rectangles that do not share a full side abort");

    void *one = NULL, *out = NULL;
    newRegion(&r, &one);
    EXPECT(unionRegions(NULL, one, &out) == kCGErrorIllegalArgument, "GUESS: a NULL first region is an illegal argument");
    EXPECT(unionRegions(one, NULL, &out) == kCGErrorIllegalArgument, "GUESS: a NULL second region is an illegal argument");
    EXPECT(unionRegions(one, one, NULL) == kCGErrorIllegalArgument, "GUESS: a NULL result pointer is an illegal argument");
    releaseRegion(one);

    if (failures == 0) printf("PASS: the region guesses\n");
    return failures ? 1 : 0;
}
