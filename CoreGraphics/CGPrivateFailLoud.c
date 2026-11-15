/*
 This file is part of Darling.

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#include <CoreGraphics/CoreGraphicsExport.h>
#include <stdio.h>
#include <stdlib.h>

// Private functions that stock applications import at launch. No permitted source documents their arguments or
// results, so a call prints the name and aborts instead of answering with an invented value. They have no
// prototype anywhere: a caller built against the macOS SDK brings its own.
#define CG_FAIL_LOUD(name) \
    COREGRAPHICS_EXPORT void name(void) { \
        fprintf(stderr, "CoreGraphics: " #name " is not implemented\n"); \
        abort(); \
    }

CG_FAIL_LOUD(CGBitmapContextCreateWithDictionary)  // ColorSync Utility
// Observed on a real Mac (macOS 26.1, stubs_f1_probe1.c section spaces): the arrays differ per mask and per run,
// not by Mozilla's mask bits: masks 1, 2, 4 and 0 gave empty arrays, 5 gave 3 numbers, 7 gave 8 and 0xffff gave 20
// (SInt64, duplicates occur), identifiers of live window server state. No implicit space reproduces that.
CG_FAIL_LOUD(CGSCopySpaces)                        // QuickTime Player

// The window server (CGS) calls QuickTime Player, TV and ColorSync Utility import.
CG_FAIL_LOUD(CGSSetHotKey)                        // no-op would collide with upstream Cocotron's X11 hot key grabs
CG_FAIL_LOUD(CGSSetHotKeyEnabled)
CG_FAIL_LOUD(CGSRemoveHotKey)
CG_FAIL_LOUD(CGSSetWindowCaptureExcludeShape)     // a privacy request must not be dropped silently
CG_FAIL_LOUD(CGSSpaceCreate)                      // no public caller constrains the prototype
CG_FAIL_LOUD(CGSSpaceDestroy)
CG_FAIL_LOUD(CGSIsZoomed)
CG_FAIL_LOUD(CGSOffsetRegion)
CG_FAIL_LOUD(CGSCopySpecifiedWindowShape)
CG_FAIL_LOUD(CGSInputModifierKeyState)
CG_FAIL_LOUD(CGSSetCursorFromData)
CG_FAIL_LOUD(CGSSetSystemDefinedCursor)
CG_FAIL_LOUD(CGSSetEventCapture)
CG_FAIL_LOUD(CGSCaptureWindowsContentsToRectWithOptions)

// Other private or SPI functions ColorSync Utility, TV, Freeform, Photos and iPhone Mirroring import.
CG_FAIL_LOUD(CGImageGetData)
CG_FAIL_LOUD(CGContextGetInterpolationQualityRange)
CG_FAIL_LOUD(CGContextSetInterpolationQualityRange)
CG_FAIL_LOUD(CGContextDrawPDFPageInRect2)
CG_FAIL_LOUD(CGColorTransformCreate)
CG_FAIL_LOUD(CGColorTransformRelease)
CG_FAIL_LOUD(CGColorTransformGetColorSpace)
CG_FAIL_LOUD(CGColorTransformConvertImage)
CG_FAIL_LOUD(CGColorTransformCreateCodeFragment)
CG_FAIL_LOUD(CGColorCodeFragmentRelease)
CG_FAIL_LOUD(CGColorCodeFragmentGetTextureData)
CG_FAIL_LOUD(CGColorSpaceCopyColorSyncProfile)
CG_FAIL_LOUD(CGColorSpaceGetType)
CG_FAIL_LOUD(CGColorSpaceConcatenate)
CG_FAIL_LOUD(CGColorSpaceCopyICCProfileDescription)
CG_FAIL_LOUD(CGImageCreateCopyWithRenderingIntent)
CG_FAIL_LOUD(CGEventSetWindowLocation)
CG_FAIL_LOUD(CGPDFDocumentCopyOutputIntents)
CG_FAIL_LOUD(CGFontGetParserFont)                  // Font Book
