#ifndef COREGRAPHICS_CGPDFSTREAM_H
#define COREGRAPHICS_CGPDFSTREAM_H

#include <CoreFoundation/CFData.h>
#include <CoreGraphics/CoreGraphicsExport.h>

typedef struct CGPDFStream *CGPDFStreamRef;

typedef CF_ENUM(int32_t, CGPDFDataFormat) {
	CGPDFDataFormatRaw,
	CGPDFDataFormatJPEGEncoded,
	CGPDFDataFormatJPEG2000
};

COREGRAPHICS_EXPORT CFDataRef CGPDFStreamCopyData(CGPDFStreamRef stream, CGPDFDataFormat *format) CF_RETURNS_RETAINED;

#endif
