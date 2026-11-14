#import <CoreGraphics/CGPSConverter.h>
#include <stdio.h>

// No PostScript interpreter is available here. The documented failure results are the answer: CGPSConverterCreate
// gives NULL ("a converter could not be created"), and conversion, abort and the converting query give false.
// Whether a converter is available is exactly what an application probes with Create, so the answer is not an
// abort; the first call says so on stderr. GUESS (not in the public documentation): that NULL is also the right
// answer for a caller that passes valid callbacks; the documentation only describes NULL as the failure result.
static void notePostScriptUnavailable(const char *name) {
    static int reported;
    if (!__atomic_exchange_n(&reported, 1, __ATOMIC_RELAXED))
        fprintf(stderr, "CoreGraphics: %s: PostScript conversion is not available (GUESS: not in the public "
                        "documentation)\n", name);
}

CGPSConverterRef CGPSConverterCreate(void *info, const CGPSConverterCallbacks *callbacks, CFDictionaryRef options) {
    notePostScriptUnavailable("CGPSConverterCreate");
    return NULL;
}

bool CGPSConverterConvert(CGPSConverterRef converter, CGDataProviderRef provider, CGDataConsumerRef consumer, CFDictionaryRef options) {
    notePostScriptUnavailable("CGPSConverterConvert");
    return false;
}

bool CGPSConverterAbort(CGPSConverterRef converter) {
    return false;
}

bool CGPSConverterIsConverting(CGPSConverterRef converter) {
    return false;
}
