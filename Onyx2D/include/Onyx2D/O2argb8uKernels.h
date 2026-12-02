/* Pixel kernels of the 8-bit blend paths: four pixels at a time with NEON or SSE2, and the scalar code they must equal bit for bit.
 *
 * A pixel is a 32-bit word of four bytes, the alpha in byte 3 (little-endian ARGB8888, as O2argb8u). Every kernel works on the bytes
 * of a pixel one by one, except the blend of a pixel over another, which reads the alpha of the source for all four.
 *
 * The scalar functions are the reference: they are the code the span writers had, written out per channel, and the test in
 * Onyx2D/tests/argb8u-kernels.c compares each vector kernel with them for every coverage and for random pixels, valid
 * premultiplied ones or not. A vector kernel that does not equal its reference must not be used.
 */
#ifndef O2ARGB8U_KERNELS_H
#define O2ARGB8U_KERNELS_H

#include <stdint.h>
#include <stddef.h>

#if defined(__ARM_NEON) || defined(__aarch64__)
#include <arm_neon.h>
#define O2ARGB8U_NEON 1
#elif defined(__SSE2__)
#include <emmintrin.h>
#define O2ARGB8U_SSE2 1
#endif

static inline uint32_t o2k_byte(uint32_t p, int i) { return (p >> (8 * i)) & 0xFF; }

static inline uint32_t o2k_min255(uint32_t v) { return v > 255 ? 255 : v; }

// (value * coverage) / 256 for each channel, the sum of two such terms clamped to 255 per channel; coverage 256 copies the source.
static inline uint32_t o2k_blend_pixel_scalar(uint32_t s, uint32_t d, uint32_t coverage) {
    if (coverage == 256)
        return s;
    uint32_t inv = 256 - coverage, out = 0;
    for (int i = 0; i < 4; i++)
        out |= o2k_min255(((o2k_byte(s, i) * coverage) >> 8) + ((o2k_byte(d, i) * inv) >> 8)) << (8 * i);
    return out;
}

// The source over the destination, both premultiplied: s + d * (255 - alpha of s) / 255 rounded, clamped to 255 per channel.
static inline uint32_t o2k_over_pixel_scalar(uint32_t s, uint32_t d) {
    uint32_t sa = 255 - o2k_byte(s, 3), out = 0;
    for (int i = 0; i < 4; i++) {
        uint32_t t = o2k_byte(d, i) * sa + 0x80;
        t = (t + (t >> 8)) >> 8;
        out |= o2k_min255(o2k_byte(s, i) + t) << (8 * i);
    }
    return out;
}

static inline void o2k_blend_by_coverage_scalar(const uint32_t *src, uint32_t *dst, uint32_t coverage, size_t n) {
    for (size_t i = 0; i < n; i++)
        dst[i] = o2k_blend_pixel_scalar(src[i], dst[i], coverage);
}

static inline void o2k_blend_solid_by_coverage_scalar(uint32_t src, uint32_t *dst, uint32_t coverage, size_t n) {
    for (size_t i = 0; i < n; i++)
        dst[i] = o2k_blend_pixel_scalar(src, dst[i], coverage);
}

static inline void o2k_over_span_scalar(uint32_t *src, const uint32_t *dst, size_t n) {
    for (size_t i = 0; i < n; i++)
        src[i] = o2k_over_pixel_scalar(src[i], dst[i]);
}

#if O2ARGB8U_NEON

// (v * c) >> 8 for every byte of v, 0 <= c <= 256.
static inline uint8x16_t o2k_mulshr8(uint8x16_t v, uint16_t c) {
    uint16x8_t lo = vmulq_n_u16(vmovl_u8(vget_low_u8(v)), c);
    uint16x8_t hi = vmulq_n_u16(vmovl_u8(vget_high_u8(v)), c);
    return vcombine_u8(vshrn_n_u16(lo, 8), vshrn_n_u16(hi, 8));
}

static inline void o2k_blend_by_coverage(const uint32_t *src, uint32_t *dst, uint32_t coverage, size_t n) {
    size_t i = 0;
    if (coverage == 256) {
        for (; i < n; i++)
            dst[i] = src[i];
        return;
    }
    uint16_t inv = (uint16_t) (256 - coverage);
    for (; i + 4 <= n; i += 4) {
        uint8x16_t s = vld1q_u8((const uint8_t *) (src + i));
        uint8x16_t d = vld1q_u8((const uint8_t *) (dst + i));
        vst1q_u8((uint8_t *) (dst + i), vqaddq_u8(o2k_mulshr8(s, (uint16_t) coverage), o2k_mulshr8(d, inv)));
    }
    o2k_blend_by_coverage_scalar(src + i, dst + i, coverage, n - i);
}

static inline void o2k_blend_solid_by_coverage(uint32_t src, uint32_t *dst, uint32_t coverage, size_t n) {
    size_t i = 0;
    if (coverage == 256) {
        for (; i < n; i++)
            dst[i] = src;
        return;
    }
    uint16_t inv = (uint16_t) (256 - coverage);
    uint8x16_t s = o2k_mulshr8(vreinterpretq_u8_u32(vdupq_n_u32(src)), (uint16_t) coverage);
    for (; i + 4 <= n; i += 4) {
        uint8x16_t d = vld1q_u8((const uint8_t *) (dst + i));
        vst1q_u8((uint8_t *) (dst + i), vqaddq_u8(s, o2k_mulshr8(d, inv)));
    }
    o2k_blend_solid_by_coverage_scalar(src, dst + i, coverage, n - i);
}

static inline void o2k_over_span(uint32_t *src, const uint32_t *dst, size_t n) {
    static const uint8_t alphaIndex[16] = {3, 3, 3, 3, 7, 7, 7, 7, 11, 11, 11, 11, 15, 15, 15, 15};
    const uint8x16_t index = vld1q_u8(alphaIndex);
    size_t i = 0;
    for (; i + 4 <= n; i += 4) {
        uint8x16_t s = vld1q_u8((const uint8_t *) (src + i));
        uint8x16_t d = vld1q_u8((const uint8_t *) (dst + i));
        uint8x16_t sa = vsubq_u8(vdupq_n_u8(255), vqtbl1q_u8(s, index));
        uint16x8_t tlo = vaddq_u16(vmulq_u16(vmovl_u8(vget_low_u8(d)), vmovl_u8(vget_low_u8(sa))), vdupq_n_u16(0x80));
        uint16x8_t thi = vaddq_u16(vmulq_u16(vmovl_u8(vget_high_u8(d)), vmovl_u8(vget_high_u8(sa))), vdupq_n_u16(0x80));
        uint8x16_t r = vcombine_u8(vshrn_n_u16(vsraq_n_u16(tlo, tlo, 8), 8), vshrn_n_u16(vsraq_n_u16(thi, thi, 8), 8));
        vst1q_u8((uint8_t *) (src + i), vqaddq_u8(s, r));
    }
    o2k_over_span_scalar(src + i, dst + i, n - i);
}

#elif O2ARGB8U_SSE2

static inline __m128i o2k_mulshr8_half(__m128i wide, __m128i c) {
    return _mm_srli_epi16(_mm_mullo_epi16(wide, c), 8);
}

static inline __m128i o2k_mulshr8(__m128i v, __m128i c) {
    const __m128i zero = _mm_setzero_si128();
    return _mm_packus_epi16(o2k_mulshr8_half(_mm_unpacklo_epi8(v, zero), c), o2k_mulshr8_half(_mm_unpackhi_epi8(v, zero), c));
}

static inline void o2k_blend_by_coverage(const uint32_t *src, uint32_t *dst, uint32_t coverage, size_t n) {
    size_t i = 0;
    if (coverage == 256) {
        for (; i < n; i++)
            dst[i] = src[i];
        return;
    }
    const __m128i cov = _mm_set1_epi16((short) coverage), inv = _mm_set1_epi16((short) (256 - coverage));
    for (; i + 4 <= n; i += 4) {
        __m128i s = _mm_loadu_si128((const __m128i *) (src + i));
        __m128i d = _mm_loadu_si128((const __m128i *) (dst + i));
        _mm_storeu_si128((__m128i *) (dst + i), _mm_adds_epu8(o2k_mulshr8(s, cov), o2k_mulshr8(d, inv)));
    }
    o2k_blend_by_coverage_scalar(src + i, dst + i, coverage, n - i);
}

static inline void o2k_blend_solid_by_coverage(uint32_t src, uint32_t *dst, uint32_t coverage, size_t n) {
    size_t i = 0;
    if (coverage == 256) {
        for (; i < n; i++)
            dst[i] = src;
        return;
    }
    const __m128i cov = _mm_set1_epi16((short) coverage), inv = _mm_set1_epi16((short) (256 - coverage));
    const __m128i s = o2k_mulshr8(_mm_set1_epi32((int) src), cov);
    for (; i + 4 <= n; i += 4) {
        __m128i d = _mm_loadu_si128((const __m128i *) (dst + i));
        _mm_storeu_si128((__m128i *) (dst + i), _mm_adds_epu8(s, o2k_mulshr8(d, inv)));
    }
    o2k_blend_solid_by_coverage_scalar(src, dst + i, coverage, n - i);
}

// d * (255 - alpha) rounded and divided by 255 for the 8 channels of two pixels, the alpha of each pixel in lanes 3 and 7 of s.
static inline __m128i o2k_over_half(__m128i swide, __m128i dwide) {
    __m128i alpha = _mm_shufflehi_epi16(_mm_shufflelo_epi16(swide, 0xFF), 0xFF);
    __m128i sa = _mm_sub_epi16(_mm_set1_epi16(255), alpha);
    __m128i t = _mm_add_epi16(_mm_mullo_epi16(dwide, sa), _mm_set1_epi16(0x80));
    return _mm_srli_epi16(_mm_add_epi16(t, _mm_srli_epi16(t, 8)), 8);
}

static inline void o2k_over_span(uint32_t *src, const uint32_t *dst, size_t n) {
    const __m128i zero = _mm_setzero_si128();
    size_t i = 0;
    for (; i + 4 <= n; i += 4) {
        __m128i s = _mm_loadu_si128((const __m128i *) (src + i));
        __m128i d = _mm_loadu_si128((const __m128i *) (dst + i));
        __m128i r = _mm_packus_epi16(o2k_over_half(_mm_unpacklo_epi8(s, zero), _mm_unpacklo_epi8(d, zero)),
                                     o2k_over_half(_mm_unpackhi_epi8(s, zero), _mm_unpackhi_epi8(d, zero)));
        _mm_storeu_si128((__m128i *) (src + i), _mm_adds_epu8(s, r));
    }
    o2k_over_span_scalar(src + i, dst + i, n - i);
}

#else

#define o2k_blend_by_coverage o2k_blend_by_coverage_scalar
#define o2k_blend_solid_by_coverage o2k_blend_solid_by_coverage_scalar
#define o2k_over_span o2k_over_span_scalar

#endif

#endif
