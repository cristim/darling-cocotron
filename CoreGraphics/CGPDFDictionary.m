#import <CoreGraphics/CGPDFDictionary.h>
#import <Onyx2D/O2PDFArray.h>
#import <Onyx2D/O2PDFDictionary.h>
#import <Onyx2D/O2PDFFilter.h>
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
// stream gives false or NULL instead of undefined behaviour, and a stream whose last filter is DCTDecode or JPXDecode is
// returned with the filters before it applied and that one left undone.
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
        // The filters before the image filter run as O2PDFStream's own decoding would run them.
        data = [object mutableData];
        O2PDFArray *parameterArray = nil;
        if (filterCount > 1 && ![dictionary getArrayForKey:"DecodeParms" value:&parameterArray])
            parameterArray = nil;
        for (NSUInteger i = 0; i + 1 < filterCount && data != nil; i++) {
            const char *filterName;
            O2PDFDictionary *parameters = nil;
            if (![filters getNameAtIndex:i value:&filterName])
                return NULL;
            if (![parameterArray getDictionaryAtIndex:i value:&parameters])
                parameters = nil;
            size_t bytesPerRow = 0;
            data = [O2PDFFilter decodeWithName:filterName data:data parameters:parameters bytesPerRow:&bytesPerRow];
        }
    } else {
        data = [object data];
    }
    if (data == nil)
        return NULL;
    if (format)
        *format = kind;
    return (CFDataRef)[[NSData alloc] initWithData:data];
}
