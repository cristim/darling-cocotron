#include <CoreText/CoreTextExport.h>
#include <stdio.h>
#include <stdlib.h>

// Private functions that Font Book imports and that no permitted source documents (neither their arguments nor
// what they answer), so a call prints the name and aborts instead of answering with an invented value. The
// prototypes are unknown on purpose: nothing returns. Replace an entry with the implementation when a source
// documents the function (a duplicate definition fails the link).
static void failLoud(const char *name)
{
    fprintf(stderr, "CoreText: %s is not implemented\n", name);
    abort();
}

#define FAIL_LOUD(name) CORETEXT_EXPORT void name(void) { failLoud(#name); }

FAIL_LOUD(CTFontCopyStringForGlyph)
FAIL_LOUD(CTFontDescriptorCopyDownloadableFontAttributesForRequests)
FAIL_LOUD(CTFontDescriptorCopyName)
FAIL_LOUD(CTFontDescriptorIsVisible)
FAIL_LOUD(CTFontGetDefaultAscent)
FAIL_LOUD(CTFontManagerCompareFontDescriptors2)
FAIL_LOUD(CTFontManagerValidateFonts)

// Private functions that Xcode imports. Nothing permitted documents their arguments or results.
FAIL_LOUD(CTFontCopyImageForGlyph)
// STAGE-ONLY (docopen lane, never upstream): the signature of CTRunDrawDecorations is unknown, so this logs the first
// calls with the raw argument registers x0-x3 and draws nothing, to let the program run on while the owner decides.
CORETEXT_EXPORT void CTRunDrawDecorations(unsigned long x0, unsigned long x1, unsigned long x2, unsigned long x3)
{
    static int calls;
    if (++calls <= 20)
        fprintf(stderr, "CoreText: CTRunDrawDecorations(x0=0x%lx x1=0x%lx x2=0x%lx x3=0x%lx) draws nothing (stage-only, call %d)\n",
                x0, x1, x2, x3, calls);
}
