#import <CoreGraphics/CGPDFDictionary.h>
#import <Onyx2D/O2PDFArray.h>
#import <Onyx2D/O2PDFDictionary.h>
#import <Onyx2D/O2PDFStream.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

bool CGPDFDictionaryGetName(CGPDFDictionaryRef dict, const char *key, const char **value) {
    const char *name;
    bool found = [(O2PDFDictionary *)dict getNameForKey:key value:&name];
    if (found && value) *value = name;
    return found;
}

bool CGPDFDictionaryGetString(CGPDFDictionaryRef dict, const char *key, CGPDFStringRef *value) {
    O2PDFString *string;
    bool found = [(O2PDFDictionary *)dict getStringForKey:key value:&string];
    if (found && value) *value = (CGPDFStringRef)string;
    return found;
}

// GetDictionary, GetNumber, GetStream and CGPDFStreamCopyData follow the public documentation (a false result leaves
// *value untouched, a number is an integer or a real object, the data is a new object the caller releases). What is
// NOT in the public documentation, a GUESS: a NULL `value` still reports whether the key matched, a NULL dictionary or
// stream gives false or NULL instead of undefined behaviour, and a stream whose filters end in DCTDecode or JPXDecode
// after other filters is not handled (it aborts naming the function rather than return bytes of a wrong format).
bool CGPDFDictionaryGetDictionary(CGPDFDictionaryRef dict, const char *key, CGPDFDictionaryRef *value) {
    if (dict == NULL || key == NULL)
        return false;
    O2PDFDictionary *found;
    bool ok = [(O2PDFDictionary *)dict getDictionaryForKey:key value:&found];
    if (ok && value) *value = (CGPDFDictionaryRef)found;
    return ok;
}

bool CGPDFDictionaryGetNumber(CGPDFDictionaryRef dict, const char *key, CGPDFReal *value) {
    if (dict == NULL || key == NULL)
        return false;
    O2PDFReal number;
    bool ok = [(O2PDFDictionary *)dict getNumberForKey:key value:&number];
    if (ok && value) *value = number;
    return ok;
}

bool CGPDFDictionaryGetStream(CGPDFDictionaryRef dict, const char *key, CGPDFStreamRef *value) {
    if (dict == NULL || key == NULL)
        return false;
    O2PDFStream *stream;
    bool ok = [(O2PDFDictionary *)dict getStreamForKey:key value:&stream];
    if (ok && value) *value = (CGPDFStreamRef)stream;
    return ok;
}

CFDataRef CGPDFStreamCopyData(CGPDFStreamRef stream, CGPDFDataFormat *format) {
    if (stream == NULL)
        return NULL;
    O2PDFStream *object = (O2PDFStream *)stream;
    O2PDFDictionary *dictionary = [object dictionary];
    const char *name = NULL, *last = NULL;
    NSUInteger filterCount = 0;
    O2PDFArray *filters;
    if ([dictionary getNameForKey:"Filter" value:&name]) {
        last = name;
        filterCount = 1;
    } else if ([dictionary getArrayForKey:"Filter" value:&filters]) {
        filterCount = [filters count];
        if (filterCount > 0 && ![filters getNameAtIndex:filterCount - 1 value:&last])
            last = NULL;
    }
    CGPDFDataFormat kind = CGPDFDataFormatRaw;
    if (last != NULL && (strcmp(last, "DCTDecode") == 0 || strcmp(last, "DCT") == 0))
        kind = CGPDFDataFormatJPEGEncoded;
    else if (last != NULL && strcmp(last, "JPXDecode") == 0)
        kind = CGPDFDataFormatJPEG2000;
    NSData *data;
    if (kind != CGPDFDataFormatRaw) {
        if (filterCount != 1) {
            fprintf(stderr, "CoreGraphics: CGPDFStreamCopyData is not implemented for a filter chain that ends in an image "
                            "filter after other filters (GUESS: not in the public documentation)\n");
            abort();
        }
        data = [object mutableData];
    } else {
        data = [object data];
    }
    if (data == nil)
        return NULL;
    if (format)
        *format = kind;
    return (CFDataRef)[[NSData alloc] initWithData:data];
}
