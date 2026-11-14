/* Copyright (c) 2009 Christopher J. W. Lloyd <cjwl@objc.net>

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files(the "Software"), to deal in the
Software without restriction, including without limitation the rights to use,
copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the
Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <CoreGraphics/CGPDFContext.h>
#import <Onyx2D/O2PDFContext.h>

#include <CoreFoundation/CFString.h>
#include <stdio.h>
#include <stdlib.h>
#include <CoreFoundation/CFDictionary.h>

const CFStringRef kCGPDFContextTitle = CFSTR("kCGPDFContextTitle");
const CFStringRef kCGPDFContextAuthor = CFSTR("kCGPDFContextAuthor");
const CFStringRef kCGPDFContextCreator = CFSTR("kCGPDFContextCreator");
const CFStringRef kCGPDFContextKeywords = CFSTR("kCGPDFContextKeywords");
const CFStringRef kCGPDFContextMediaBox = CFSTR("MediaBox");
const CFStringRef kCGPDFContextOwnerPassword = CFSTR("kCGPDFContextOwnerPassword");
const CFStringRef kCGPDFContextUserPassword = CFSTR("kCGPDFContextUserPassword");
const CFStringRef kCGPDFContextEncryptionKeyLength = CFSTR("kCGPDFContextEncryptionKeyLength");
const CFStringRef kCGPDFContextCropBox = CFSTR("CropBox");
const CFStringRef kCGPDFContextBleedBox = CFSTR("BleedBox");
const CFStringRef kCGPDFContextTrimBox = CFSTR("TrimBox");
const CFStringRef kCGPDFContextArtBox = CFSTR("ArtBox");

CGContextRef CGPDFContextCreate(CGDataConsumerRef consumer,
                                const CGRect *mediaBox,
                                CFDictionaryRef auxiliaryInfo)
{
    if (auxiliaryInfo &&
        (CFDictionaryContainsKey(auxiliaryInfo, kCGPDFContextOwnerPassword) ||
         CFDictionaryContainsKey(auxiliaryInfo, kCGPDFContextUserPassword) ||
         CFDictionaryContainsKey(auxiliaryInfo, kCGPDFContextEncryptionKeyLength)))
        return NULL;

    NSDictionary *info = (NSDictionary *)auxiliaryInfo;
    const CFStringRef publicKeys[] = {kCGPDFContextTitle, kCGPDFContextAuthor, kCGPDFContextCreator};
    const NSString *backendKeys[] = {kO2PDFContextTitle, kO2PDFContextAuthor, kO2PDFContextCreator};
    NSMutableDictionary *translated = nil;
    for (unsigned i = 0; i < 3; i++) {
        id value = [info objectForKey:(id)publicKeys[i]];
        if (value) {
            if (!translated)
                translated = [[info mutableCopy] autorelease];
            [translated setObject:value forKey:(id)backendKeys[i]];
        }
    }
    if (translated)
        info = translated;
    return (CGContextRef)[[O2PDFContext alloc]
            initWithConsumer: (O2DataConsumer*)consumer
                    mediaBox: mediaBox
               auxiliaryInfo: info];
}

// GUESS (not in the public documentation): the context writes to the file the URL names, which is created (or
// truncated) at once; a file that cannot be created gives NULL (documented). A URL that is not a file URL is refused by
// the data consumer (O2DataConsumerCreateWithURL), so it also gives NULL. A NULL media box means 612 x 792.
CGContextRef CGPDFContextCreateWithURL(CFURLRef url, const CGRect *mediaBox, CFDictionaryRef auxiliaryInfo) {
    if (url == NULL)
        return NULL;
    CGDataConsumerRef consumer = CGDataConsumerCreateWithURL(url);
    if (consumer == NULL)
        return NULL;
    CGContextRef context = CGPDFContextCreate(consumer, mediaBox, auxiliaryInfo);
    CGDataConsumerRelease(consumer);
    return context;
}

// One rule for a call whose effect the PDF writer cannot produce: abort naming the function when a VISIBLE or
// interactive effect would be lost (CGPDFContextSetURLForRect, a link a reader clicks); write one note to stderr when only
// accessibility metadata is lost (the tag calls below: the PDF is still valid and reads the same).
// GUESS (not in the public documentation): tagged PDF structure is accessibility metadata. The PDF writer has no
// structure tree, so the tags are accepted and the PDF stays untagged; the first call says so on stderr (rule above).
static void noteTagsDropped(const char *name) {
    static int reported;
    if (!__atomic_exchange_n(&reported, 1, __ATOMIC_RELAXED))
        fprintf(stderr, "CoreGraphics: %s accepted; tagged PDF structure is not written, the PDF is untagged "
                        "(GUESS: not in the public documentation)\n", name);
}

void CGPDFContextBeginTag(CGContextRef context, CGPDFTagType tagType, CFDictionaryRef tagProperties) {
    noteTagsDropped("CGPDFContextBeginTag");
}

void CGPDFContextEndTag(CGContextRef context) {
    noteTagsDropped("CGPDFContextEndTag");
}

// A link is interactive content the reader of the PDF clicks and the PDF writer has no link annotations: by the rule
// above the call aborts naming itself (the prototype is documented; the effect is not implemented).
void CGPDFContextSetURLForRect(CGContextRef context, CFURLRef url, CGRect rect) {
    fprintf(stderr, "CoreGraphics: CGPDFContextSetURLForRect is not implemented (the PDF writer has no link annotations)\n");
    abort();
}

COREGRAPHICS_EXPORT void CGPDFContextClose(CGContextRef self) {
    [self close];
}

void CGPDFContextBeginPage(CGContextRef self, CFDictionaryRef pageInfo) {
    [(O2PDFContext *)self beginPDFPage:(NSDictionary *)pageInfo];
}

void CGPDFContextEndPage(CGContextRef self) {
    O2ContextEndPage((O2ContextRef)self);
}
