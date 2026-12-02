/* Compares the vector kernels of O2argb8uKernels.h with their scalar references.
 *
 *   cc -O2 -I Onyx2D/include/Onyx2D Onyx2D/tests/argb8u-kernels.c -o argb8u-kernels && ./argb8u-kernels
 *
 * Prints OK and exits 0 when every kernel equals its reference for all coverages 0 to 256, for lengths 0 to 40 at every
 * alignment of the data, on random pixels (valid premultiplied or not) and on the extremes. With -DNO_LIBC it makes no libc calls,
 * so it can be built freestanding for another architecture and run under an emulator.
 */
#include "O2argb8uKernels.h"

#ifdef NO_LIBC
static long sys3(long n, long a, long b, long c) {
#if defined(__x86_64__)
    long r;
    __asm__ volatile("syscall" : "=a"(r) : "a"(n), "D"(a), "S"(b), "d"(c) : "rcx", "r11", "memory");
    return r;
#else
    return -1;
#endif
}
static void out(const char *s) {
    long n = 0;
    while (s[n]) n++;
    sys3(1, 1, (long) s, n);
}
static void quit(int code) { for (;;) sys3(231, code, 0, 0); }
#else
#include <stdio.h>
#include <stdlib.h>
static void out(const char *s) { fputs(s, stdout); }
static void quit(int code) { exit(code); }
#endif

static uint64_t rng = 0x9E3779B97F4A7C15ull;
static uint32_t next32(void) {
    rng ^= rng << 13; rng ^= rng >> 7; rng ^= rng << 17;
    return (uint32_t) (rng >> 16);
}
static uint32_t pixel(int mode) {
    switch (mode) {
    case 0: return next32();
    case 1: { // valid premultiplied
        uint32_t a = next32() & 0xFF, p = 0;
        for (int i = 0; i < 3; i++) p |= (a ? next32() % (a + 1) : 0) << (8 * i);
        return p | a << 24;
    }
    case 2: { // extremes
        static const uint32_t e[] = {0, 0xFFFFFFFF, 0xFF000000, 0x00FFFFFF, 0x80808080, 0x01010101, 0xFEFEFEFE, 0xFF00FF00};
        return e[next32() % 8];
    }
    default: return next32();
    }
}

#define MAXN 48
static int failures;
static void fail(const char *what) { if (failures++ < 10) { out("MISMATCH: "); out(what); out("\n"); } }

int main(void) {
    uint32_t srcBuf[MAXN + 8], dstBuf[MAXN + 8], ref[MAXN + 8], vec[MAXN + 8];
    for (int mode = 0; mode < 3; mode++)
        for (uint32_t coverage = 0; coverage <= 256; coverage++)
            for (size_t n = 0; n <= 40; n++)
                for (size_t off = 0; off < 4; off++) {
                    uint32_t *src = srcBuf + off, *dst = dstBuf + off;
                    for (size_t i = 0; i < n; i++) { src[i] = pixel(mode); dst[i] = pixel(mode); }

                    for (size_t i = 0; i < n; i++) ref[i] = dst[i], vec[i] = dst[i];
                    o2k_blend_by_coverage_scalar(src, ref, coverage, n);
                    o2k_blend_by_coverage(src, vec, coverage, n);
                    for (size_t i = 0; i < n; i++) if (ref[i] != vec[i]) { fail("blend_by_coverage"); break; }

                    for (size_t i = 0; i < n; i++) ref[i] = dst[i], vec[i] = dst[i];
                    uint32_t solid = pixel(mode);
                    o2k_blend_solid_by_coverage_scalar(solid, ref, coverage, n);
                    o2k_blend_solid_by_coverage(solid, vec, coverage, n);
                    for (size_t i = 0; i < n; i++) if (ref[i] != vec[i]) { fail("blend_solid_by_coverage"); break; }

                    if (coverage == 0) { // the over kernel has no coverage: once per length and mode
                        for (size_t i = 0; i < n; i++) ref[i] = src[i], vec[i] = src[i];
                        o2k_over_span_scalar(ref, dst, n);
                        o2k_over_span(vec, dst, n);
                        for (size_t i = 0; i < n; i++) if (ref[i] != vec[i]) { fail("over_span"); break; }
                    }
                }
    // every pair of channel values for the over kernel, which has the rounding to get right
    for (uint32_t a = 0; a < 256; a++)
        for (uint32_t d = 0; d < 256; d++) {
            uint32_t s[4], r[4], dd[4];
            for (int i = 0; i < 4; i++) { s[i] = (a * 0x01010101u & 0x00FFFFFFu) | (a << 24); dd[i] = d * 0x01010101u; r[i] = s[i]; }
            o2k_over_span(s, dd, 4);
            o2k_over_span_scalar(r, dd, 4);
            for (int i = 0; i < 4; i++) if (s[i] != r[i]) { fail("over_span exhaustive"); a = d = 256; break; }
        }
    if (failures) { out("FAILED\n"); quit(1); }
    out("OK\n");
    quit(0);
    return 0;
}

#ifdef NO_LIBC
void _start(void) { main(); }
#endif
