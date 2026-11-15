/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted,free of charge,to any person obtaining a copy of
this software and associated documentation files (the "Software"),to deal in the
Software without restriction,including without limitation the rights to
use,copy,modify,merge,publish,distribute,sublicense,and/or sell copies of the
Software,and to permit persons to whom the Software is furnished to do
so,subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS",WITHOUT WARRANTY OF ANY KIND,EXPRESS OR
IMPLIED,INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,DAMAGES OR OTHER LIABILITY,WHETHER IN
AN ACTION OF CONTRACT,TORT OR OTHERWISE,ARISING FROM,OUT OF OR IN CONNECTION
WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#include <limits.h>
#include <stdio.h>

#import "CGConversions.h"
#import "CGGradientPrivate.h"
#import <CoreGraphics/CGContext.h>
#import <CoreGraphics/CGFunction.h>
#import <CoreGraphics/CGGradient.h>
#import <CoreGraphics/CGShading.h>
#import <CoreGraphics/CoreGraphicsPrivate.h>
#import <Onyx2D/O2Context.h>
#import <Onyx2D/O2GraphicsState.h>
#import <Onyx2D/O2MutablePath.h>
#import <Onyx2D/O2PDFContext.h>
#import <Onyx2D/O2BitmapContext.h>
#include <stdint.h>
#include <stdlib.h>

CGContextRef CGContextRetain(CGContextRef context) {
    return (CGContextRef)O2ContextRetain((O2ContextRef)context);
}

void CGContextRelease(CGContextRef context) {
    O2ContextRelease((O2ContextRef)context);
}

void CGContextSetAllowsAntialiasing(CGContextRef context, bool yesOrNo) {
    O2ContextSetAllowsAntialiasing((O2ContextRef)context, yesOrNo);
}

bool CGContextGetAllowsAntialiasing(CGContextRef context) {
    return O2ContextGetAllowsAntialiasing((O2ContextRef)context);
}

void CGContextBeginTransparencyLayer(CGContextRef context,
                                     CFDictionaryRef unused)
{
    O2ContextBeginTransparencyLayer((O2ContextRef)context, (NSDictionary *) unused);
}

// The rectangle only bounds the layer, a hint to the renderer; the layer's contents do not depend on it.
void CGContextBeginTransparencyLayerWithRect(CGContextRef context, CGRect rect,
                                             CFDictionaryRef auxiliaryInfo)
{
    (void) rect;
    CGContextBeginTransparencyLayer(context, auxiliaryInfo);
}

void CGContextEndTransparencyLayer(CGContextRef context) {
    O2ContextEndTransparencyLayer((O2ContextRef)context);
}

bool CGContextIsPathEmpty(CGContextRef context) {
    return O2ContextIsPathEmpty((O2ContextRef)context);
}

CGPoint CGContextGetPathCurrentPoint(CGContextRef context) {
    return O2ContextGetPathCurrentPoint((O2ContextRef)context);
}

CGRect CGContextGetPathBoundingBox(CGContextRef context) {
    return O2ContextGetPathBoundingBox((O2ContextRef)context);
}

bool CGContextSupportsGlobalAlpha(CGContextRef context) {
    return O2ContextSupportsGlobalAlpha((O2ContextRef)context);
}

bool CGContextIsBitmapContext(CGContextRef context) {
    return O2ContextIsBitmapContext((O2ContextRef)context);
}

bool CGContextPathContainsPoint(CGContextRef context, CGPoint point,
                                CGPathDrawingMode pathMode)
{
    return O2ContextPathContainsPoint((O2ContextRef)context, point, (O2PathDrawingMode)pathMode);
}

void CGContextBeginPath(CGContextRef context) {
    O2ContextBeginPath((O2ContextRef)context);
}

void CGContextClosePath(CGContextRef context) {
    O2ContextClosePath((O2ContextRef)context);
}

void CGContextMoveToPoint(CGContextRef context, CGFloat x, CGFloat y) {
    O2ContextMoveToPoint((O2ContextRef)context, x, y);
}

void CGContextAddLineToPoint(CGContextRef context, CGFloat x, CGFloat y) {
    O2ContextAddLineToPoint((O2ContextRef)context, x, y);
}

void CGContextAddCurveToPoint(CGContextRef context, CGFloat cx1, CGFloat cy1,
                              CGFloat cx2, CGFloat cy2, CGFloat x, CGFloat y)
{
    O2ContextAddCurveToPoint((O2ContextRef)context, cx1, cy1, cx2, cy2, x, y);
}

void CGContextAddQuadCurveToPoint(CGContextRef context, CGFloat cx1,
                                  CGFloat cy1, CGFloat x, CGFloat y)
{
    O2ContextAddQuadCurveToPoint((O2ContextRef)context, cx1, cy1, x, y);
}

void CGContextAddLines(CGContextRef context, const CGPoint *points,
                       unsigned count)
{
    O2ContextAddLines((O2ContextRef)context, points, count);
}

void CGContextAddRect(CGContextRef context, CGRect rect) {
    O2ContextAddRect((O2ContextRef)context, rect);
}

void CGContextAddRects(CGContextRef context, const CGRect *rects,
                       unsigned count)
{
    O2ContextAddRects((O2ContextRef)context, rects, count);
}

void CGContextAddArc(CGContextRef context, CGFloat x, CGFloat y, CGFloat radius,
                     CGFloat startRadian, CGFloat endRadian, bool clockwise)
{
    O2ContextAddArc((O2ContextRef)context, x, y, radius, startRadian, endRadian, clockwise);
}

void CGContextAddArcToPoint(CGContextRef context, CGFloat x1, CGFloat y1,
                            CGFloat x2, CGFloat y2, CGFloat radius)
{
    O2ContextAddArcToPoint((O2ContextRef)context, x1, y1, x2, y2, radius);
}

void CGContextAddEllipseInRect(CGContextRef context, CGRect rect) {
    O2ContextAddEllipseInRect((O2ContextRef)context, rect);
}

void CGContextAddPath(CGContextRef context, CGPathRef path) {
    O2ContextAddPath((O2ContextRef)context, (O2PathRef)path);
}

void CGContextReplacePathWithStrokedPath(CGContextRef context) {
    O2ContextReplacePathWithStrokedPath((O2ContextRef)context);
}

CGPathRef CGContextCopyPath(CGContextRef context) {
    return (CGPathRef)O2ContextCopyPath((O2ContextRef)context);
}

void CGContextSaveGState(CGContextRef context) {
    O2ContextSaveGState((O2ContextRef)context);
}

void CGContextRestoreGState(CGContextRef context) {
    O2ContextRestoreGState((O2ContextRef)context);
}

CGAffineTransform
CGContextGetUserSpaceToDeviceSpaceTransform(CGContextRef context)
{
    return CGAffineTransformFromO2(
            O2ContextGetUserSpaceToDeviceSpaceTransform((O2ContextRef)context));
}

CGAffineTransform CGContextGetCTM(CGContextRef context) {
    return CGAffineTransformFromO2(O2ContextGetCTM((O2ContextRef)context));
}

CGRect CGContextGetClipBoundingBox(CGContextRef context) {
    return O2ContextGetClipBoundingBox((O2ContextRef)context);
}

CGAffineTransform CGContextGetTextMatrix(CGContextRef context) {
    return CGAffineTransformFromO2(O2ContextGetTextMatrix((O2ContextRef)context));
}

CGInterpolationQuality CGContextGetInterpolationQuality(CGContextRef context) {
    return O2ContextGetInterpolationQuality((O2ContextRef)context);
}

CGPoint CGContextGetTextPosition(CGContextRef context) {
    return O2ContextGetTextPosition((O2ContextRef)context);
}

CGPoint CGContextConvertPointToDeviceSpace(CGContextRef context, CGPoint point)
{
    return O2ContextConvertPointToDeviceSpace((O2ContextRef)context, point);
}

CGPoint CGContextConvertPointToUserSpace(CGContextRef context, CGPoint point) {
    return O2ContextConvertPointToUserSpace((O2ContextRef)context, point);
}

CGSize CGContextConvertSizeToDeviceSpace(CGContextRef context, CGSize size) {
    return O2ContextConvertSizeToDeviceSpace((O2ContextRef)context, size);
}

CGSize CGContextConvertSizeToUserSpace(CGContextRef context, CGSize size) {
    return O2ContextConvertSizeToUserSpace((O2ContextRef)context, size);
}

CGRect CGContextConvertRectToDeviceSpace(CGContextRef context, CGRect rect) {
    return O2ContextConvertRectToDeviceSpace((O2ContextRef)context, rect);
}

CGRect CGContextConvertRectToUserSpace(CGContextRef context, CGRect rect) {
    return O2ContextConvertRectToUserSpace((O2ContextRef)context, rect);
}

void CGContextSetCTM(CGContextRef context, CGAffineTransform matrix) {
    O2ContextSetCTM((O2ContextRef)context, O2AffineTransformFromCG(matrix));
}

void CGContextConcatCTM(CGContextRef context, CGAffineTransform matrix) {
    O2ContextConcatCTM((O2ContextRef)context, O2AffineTransformFromCG(matrix));
}

void CGContextTranslateCTM(CGContextRef context, CGFloat tx, CGFloat ty) {
    O2ContextTranslateCTM((O2ContextRef)context, tx, ty);
}

void CGContextScaleCTM(CGContextRef context, CGFloat scalex, CGFloat scaley) {
    O2ContextScaleCTM((O2ContextRef)context, scalex, scaley);
}

void CGContextRotateCTM(CGContextRef context, CGFloat radians) {
    O2ContextRotateCTM((O2ContextRef)context, radians);
}

void CGContextClip(CGContextRef context) {
    O2ContextClip((O2ContextRef)context);
}

void CGContextEOClip(CGContextRef context) {
    O2ContextEOClip((O2ContextRef)context);
}

void CGContextClipToMask(CGContextRef context, CGRect rect, CGImageRef image) {
    O2ContextClipToMask((O2ContextRef)context, rect, (O2ImageRef)image);
}

void CGContextClipToRect(CGContextRef context, CGRect rect) {
    O2ContextClipToRect((O2ContextRef)context, rect);
}

void CGContextClipToRects(CGContextRef context, const CGRect *rects,
                          unsigned count)
{
    O2ContextClipToRects((O2ContextRef)context, rects, count);
}

void CGContextSetStrokeColorSpace(CGContextRef context,
                                  CGColorSpaceRef colorSpace)
{
    O2ContextSetStrokeColorSpace((O2ContextRef)context, (O2ColorSpaceRef)colorSpace);
}

void CGContextSetFillColorSpace(CGContextRef context,
                                CGColorSpaceRef colorSpace)
{
    O2ContextSetFillColorSpace((O2ContextRef)context, (O2ColorSpaceRef)colorSpace);
}

void CGContextSetStrokeColor(CGContextRef context, const CGFloat *components) {
    O2ContextSetStrokeColor((O2ContextRef)context, components);
}

void CGContextSetStrokeColorWithColor(CGContextRef context, CGColorRef color) {
    O2ContextSetStrokeColorWithColor((O2ContextRef)context, (O2ColorRef)color);
}

void CGContextSetGrayStrokeColor(CGContextRef context, CGFloat gray,
                                 CGFloat alpha)
{
    O2ContextSetGrayStrokeColor((O2ContextRef)context, gray, alpha);
}

void CGContextSetRGBStrokeColor(CGContextRef context, CGFloat r, CGFloat g,
                                CGFloat b, CGFloat alpha)
{
    O2ContextSetRGBStrokeColor((O2ContextRef)context, r, g, b, alpha);
}

void CGContextSetCMYKStrokeColor(CGContextRef context, CGFloat c, CGFloat m,
                                 CGFloat y, CGFloat k, CGFloat alpha)
{
    O2ContextSetCMYKStrokeColor((O2ContextRef)context, c, m, y, k, alpha);
}

void CGContextSetFillColor(CGContextRef context, const CGFloat *components) {
    O2ContextSetFillColor((O2ContextRef)context, components);
}

void CGContextSetFillColorWithColor(CGContextRef context, CGColorRef color) {
    O2ContextSetFillColorWithColor((O2ContextRef)context, (O2ColorRef)color);
}

void CGContextSetGrayFillColor(CGContextRef context, CGFloat gray,
                               CGFloat alpha)
{
    O2ContextSetGrayFillColor((O2ContextRef)context, gray, alpha);
}

void CGContextSetRGBFillColor(CGContextRef context, CGFloat r, CGFloat g,
                              CGFloat b, CGFloat alpha)
{
    O2ContextSetRGBFillColor((O2ContextRef)context, r, g, b, alpha);
}

void CGContextSetCMYKFillColor(CGContextRef context, CGFloat c, CGFloat m,
                               CGFloat y, CGFloat k, CGFloat alpha)
{
    O2ContextSetCMYKFillColor((O2ContextRef)context, c, m, y, k, alpha);
}

void CGContextSetAlpha(CGContextRef context, CGFloat alpha) {
    O2ContextSetAlpha((O2ContextRef)context, alpha);
}

void CGContextSetPatternPhase(CGContextRef context, CGSize phase) {
    O2ContextSetPatternPhase((O2ContextRef)context, phase);
}

void CGContextSetStrokePattern(CGContextRef context, CGPatternRef pattern,
                               const CGFloat *components)
{
    O2ContextSetStrokePattern((O2ContextRef)context, (O2PatternRef)pattern, components);
}

void CGContextSetFillPattern(CGContextRef context, CGPatternRef pattern,
                             const CGFloat *components)
{
    O2ContextSetFillPattern((O2ContextRef)context, (O2PatternRef)pattern, components);
}

void CGContextSetTextMatrix(CGContextRef context, CGAffineTransform matrix) {
    O2ContextSetTextMatrix((O2ContextRef)context, O2AffineTransformFromCG(matrix));
}

void CGContextSetTextPosition(CGContextRef context, CGFloat x, CGFloat y) {
    O2ContextSetTextPosition((O2ContextRef)context, x, y);
}

void CGContextSetCharacterSpacing(CGContextRef context, CGFloat spacing) {
    O2ContextSetCharacterSpacing((O2ContextRef)context, spacing);
}

void CGContextSetTextDrawingMode(CGContextRef context,
                                 CGTextDrawingMode textMode)
{
    O2ContextSetTextDrawingMode((O2ContextRef)context, textMode);
}

void CGContextSetFont(CGContextRef context, CGFontRef font) {
    O2ContextSetFont((O2ContextRef)context, (O2FontRef)font);
}

void CGContextSetFontSize(CGContextRef context, CGFloat size) {
    O2ContextSetFontSize((O2ContextRef)context, size);
}

void CGContextSelectFont(CGContextRef context, const char *name, CGFloat size,
                         CGTextEncoding encoding)
{
    O2ContextSelectFont((O2ContextRef)context, name, size, encoding);
}

void CGContextSetShouldSmoothFonts(CGContextRef context, bool yesOrNo) {
    O2ContextSetShouldSmoothFonts((O2ContextRef)context, yesOrNo);
}

bool CGContextGetShouldSmoothFonts(CGContextRef context) {
    return O2ContextGetShouldSmoothFonts((O2ContextRef)context);
}

void CGContextSetLineWidth(CGContextRef context, CGFloat width) {
    O2ContextSetLineWidth((O2ContextRef)context, width);
}

void CGContextSetLineCap(CGContextRef context, CGLineCap lineCap) {
    O2ContextSetLineCap((O2ContextRef)context, lineCap);
}

void CGContextSetLineJoin(CGContextRef context, CGLineJoin lineJoin) {
    O2ContextSetLineJoin((O2ContextRef)context, lineJoin);
}

void CGContextSetMiterLimit(CGContextRef context, CGFloat miterLimit) {
    O2ContextSetMiterLimit((O2ContextRef)context, miterLimit);
}

void CGContextSetLineDash(CGContextRef context, CGFloat phase,
                          const CGFloat *lengths, unsigned count)
{
    O2ContextSetLineDash((O2ContextRef)context, phase, lengths, count);
}

// Private: how many dash lengths the current line dash pattern has. The prototype, size_t(CGContextRef), is the
// one OpenJDK's CGGlyphImages.m calls it with; the meaning is by the name and by CGContextSetLineDash, whose
// documentation says that a NULL lengths array or a zero count turns dashing off, so that is a count of 0
// (Onyx2D keeps the caller's count in that case, which is why the lengths array is checked). The pattern is part
// of the graphics state, so a CGContextRestoreGState brings the saved count back.
size_t CGContextGetLineDashCount(CGContextRef context) {
    if (context == NULL)
        return 0;
    O2GState *state = O2ContextCurrentGState((O2ContextRef)context);
    return state->_dashLengths != NULL ? state->_dashLengthsCount : 0;
}

// Private (Calendar). Observed on macOS 26.1 (probe 11, section 4, darling_probe11.txt lines 58-65): the dash
// phase is written to the first buffer and the dash lengths to the second, as many as CGContextGetLineDashCount
// reports; a context with no dash writes phase 0 and no lengths. The probe passed (context, buffer, buffer, count, 0)
// and the function returned a 64-bit value the Mac session masked, so the return value's meaning is UNKNOWN and this
// returns nothing; whether the real function reads a capacity argument is also unknown, so this writes exactly the
// count the context holds. GUESS: a NULL buffer is skipped, a NULL context writes nothing.
void CGContextGetLineDashPattern(CGContextRef context, CGFloat *phase, CGFloat *lengths) {
    if (context == NULL)
        return;
    O2GState *state = O2ContextCurrentGState((O2ContextRef)context);
    if (phase != NULL)
        *phase = state->_dashPhase;
    if (lengths != NULL && state->_dashLengths != NULL) {
        for (size_t i = 0; i < state->_dashLengthsCount; i++)
            lengths[i] = state->_dashLengths[i];
    }
}

// Private: the alpha that CGContextSetAlpha set on the current graphics state, so a CGContextRestoreGState brings
// the saved one back. The prototype, CGFloat(CGContextRef), is a GUESS (not in the public documentation, not
// observed) by the name and by CGContextSetAlpha, whose pair it is; WebKit's CoreGraphicsSPI.h declares the same
// shape for CGGStateGetAlpha. GUESS: a NULL context answers 0, as CGContextGetLineDashCount does.
CGFloat CGContextGetAlpha(CGContextRef context) {
    if (context == NULL)
        return 0;
    return O2GStateAlpha(O2ContextCurrentGState((O2ContextRef)context));
}

// Private: the kind of context. The enumerators and their order are the ones WebKit's CoreGraphicsSPI.h declares
// for CGContextType (Unknown 0, PDF 1, PostScript 2, Window 3, Bitmap 4, GL 5, DisplayList 6, KSeparation 7,
// IOSurface 8). GUESS (not in the public documentation, not observed): a PDF context answers PDF, any other
// Onyx2D bitmap context (every window and layer backing here) answers Bitmap, and everything else, and NULL,
// answers Unknown, which WebKit also handles. Window, GL, DisplayList and IOSurface are never answered.
typedef enum { kGuessedContextTypeUnknown = 0, kGuessedContextTypePDF = 1, kGuessedContextTypeBitmap = 4 } CGGuessedContextType;

int CGContextGetType(CGContextRef context) {
    id object = (id)context;
    if ([object isKindOfClass: [O2PDFContext class]])
        return kGuessedContextTypePDF;
    if ([object isKindOfClass: [O2BitmapContext class]])
        return kGuessedContextTypeBitmap;
    return kGuessedContextTypeUnknown;
}

void CGContextSetRenderingIntent(CGContextRef context,
                                 CGColorRenderingIntent renderingIntent)
{
    O2ContextSetRenderingIntent((O2ContextRef)context, renderingIntent);
}

void CGContextSetBlendMode(CGContextRef context, CGBlendMode blendMode) {
    O2ContextSetBlendMode((O2ContextRef)context, blendMode);
}

void CGContextSetFlatness(CGContextRef context, CGFloat flatness) {
    O2ContextSetFlatness((O2ContextRef)context, flatness);
}

void CGContextSetInterpolationQuality(CGContextRef context,
                                      CGInterpolationQuality quality)
{
    O2ContextSetInterpolationQuality((O2ContextRef)context, quality);
}

void CGContextSetShadowWithColor(CGContextRef context, CGSize offset,
                                 CGFloat blur, CGColorRef color)
{
    O2ContextSetShadowWithColor((O2ContextRef)context, offset, blur, (O2ColorRef)color);
}

void CGContextSetShadow(CGContextRef context, CGSize offset, CGFloat blur) {
    O2ContextSetShadow((O2ContextRef)context, offset, blur);
}

void CGContextSetShouldAntialias(CGContextRef context, bool yesOrNo) {
    O2ContextSetShouldAntialias((O2ContextRef)context, yesOrNo);
}

void CGContextStrokeLineSegments(CGContextRef context, const CGPoint *points,
                                 unsigned count)
{
    O2ContextStrokeLineSegments((O2ContextRef)context, points, count);
}

void CGContextStrokeRect(CGContextRef context, CGRect rect) {
    O2ContextStrokeRect((O2ContextRef)context, rect);
}

void CGContextStrokeRectWithWidth(CGContextRef context, CGRect rect,
                                  CGFloat width)
{
    O2ContextStrokeRectWithWidth((O2ContextRef)context, rect, width);
}

void CGContextStrokeEllipseInRect(CGContextRef context, CGRect rect) {
    O2ContextStrokeEllipseInRect((O2ContextRef)context, rect);
}

void CGContextFillRect(CGContextRef context, CGRect rect) {
    O2ContextFillRect((O2ContextRef)context, rect);
}

void CGContextFillRects(CGContextRef context, const CGRect *rects,
                        unsigned count)
{
    O2ContextFillRects((O2ContextRef)context, rects, count);
}

void CGContextFillEllipseInRect(CGContextRef context, CGRect rect) {
    O2ContextFillEllipseInRect((O2ContextRef)context, rect);
}

void CGContextDrawPath(CGContextRef context, CGPathDrawingMode pathMode) {
    O2ContextDrawPath((O2ContextRef)context, pathMode);
}

void CGContextStrokePath(CGContextRef context) {
    O2ContextStrokePath((O2ContextRef)context);
}

void CGContextFillPath(CGContextRef context) {
    O2ContextFillPath((O2ContextRef)context);
}

void CGContextEOFillPath(CGContextRef context) {
    O2ContextEOFillPath((O2ContextRef)context);
}

void CGContextClearRect(CGContextRef context, CGRect rect) {
    O2ContextClearRect((O2ContextRef)context, rect);
}

void CGContextShowGlyphs(CGContextRef context, const CGGlyph *glyphs,
                         unsigned count)
{
    O2ContextShowGlyphs((O2ContextRef)context, glyphs, count);
}

void CGContextShowGlyphsAtPoint(CGContextRef context, CGFloat x, CGFloat y,
                                const CGGlyph *glyphs, unsigned count)
{
    O2ContextShowGlyphsAtPoint((O2ContextRef)context, x, y, glyphs, count);
}

void CGContextShowGlyphsWithAdvances(CGContextRef context,
                                     const CGGlyph *glyphs,
                                     const CGSize *advances, unsigned count)
{
    O2ContextShowGlyphsWithAdvances((O2ContextRef)context, glyphs, advances, count);
}

void CGContextShowText(CGContextRef context, const char *text, unsigned count) {
    O2ContextShowText((O2ContextRef)context, text, count);
}

void CGContextShowTextAtPoint(CGContextRef context, CGFloat x, CGFloat y,
                              const char *text, unsigned count)
{
    O2ContextShowTextAtPoint((O2ContextRef)context, x, y, text, count);
}

void CGContextDrawShading(CGContextRef context, CGShadingRef shading) {
    O2ContextDrawShading((O2ContextRef)context, (O2ShadingRef)shading);
}

void CGContextDrawImage(CGContextRef context, CGRect rect, CGImageRef image) {
    O2ContextDrawImage((O2ContextRef)context, rect, (O2ImageRef)image);
}

void CGContextDrawLayerAtPoint(CGContextRef context, CGPoint point,
                               CGLayerRef layer)
{
    O2ContextDrawLayerAtPoint((O2ContextRef)context, point, (O2LayerRef)layer);
}

void CGContextDrawLayerInRect(CGContextRef context, CGRect rect,
                              CGLayerRef layer)
{
    O2ContextDrawLayerInRect((O2ContextRef)context, rect, (O2LayerRef)layer);
}

void CGContextDrawPDFPage(CGContextRef context, CGPDFPageRef page) {
    O2ContextDrawPDFPage((O2ContextRef)context, (O2PDFPageRef)page);
}

void CGContextFlush(CGContextRef context) {
    O2ContextFlush((O2ContextRef)context);
}

void CGContextSynchronize(CGContextRef context) {
    O2ContextSynchronize((O2ContextRef)context);
}

void CGContextBeginPage(CGContextRef context, const CGRect *mediaBox) {
    O2ContextBeginPage((O2ContextRef)context, mediaBox);
}

void CGContextEndPage(CGContextRef context) {
    O2ContextEndPage((O2ContextRef)context);
}

/// temporary hacks

void CGContextResetClip(CGContextRef context) {
    O2ContextResetClip((O2ContextRef)context);
}

void CGContextCopyBits(CGContextRef context, CGRect rect, CGPoint point,
                       int gState)
{
    O2ContextCopyBits((O2ContextRef)context, rect, point, gState);
}

CFDataRef CGContextCaptureBitmap(CGContextRef context, CGRect rect) {
    return (CFDataRef) O2ContextCaptureBitmap((O2ContextRef)context, rect);
}

void CGContextSetAllowsFontSmoothing(CGContextRef context,
                                     bool allowsFontSmoothing)
{
    O2ContextSetAllowsFontSmoothing((O2ContextRef) context,
                                    allowsFontSmoothing);
}

bool CGContextGetAllowsFontSmoothing(CGContextRef context) {
    return O2ContextGetAllowsFontSmoothing((O2ContextRef) context);
}

void CGContextSetFontSmoothingStyle(CGContextRef context, uint32_t style) {
    O2ContextSetFontSmoothingStyle((O2ContextRef) context, style);
}

uint32_t CGContextGetFontSmoothingStyle(CGContextRef context) {
    return O2ContextGetFontSmoothingStyle((O2ContextRef) context);
}

// Private. Calendar imports it. The prototype, void (CGContextRef, CGColorRef), is the one Mozilla's
// gfx/2d/CGTextDrawing.h:21 (gecko-dev revision 137940f2af78) calls through dlsym; its use there: the color is the
// background that font smoothing assumes the text is drawn on. A real Mac returns for a color and for a NULL color
// (macOS 26.1, probe 11 section 5, darling_probe11.txt lines 68-70). The call is accepted and has no effect: Onyx2D
// has no subpixel text antialiasing that would use the color, and no public getter can observe it. Not observed,
// GUESS: a NULL context is tolerated (other CoreGraphics context functions crash on one).
void CGContextSetFontSmoothingBackgroundColor(CGContextRef context, CGColorRef color) {
}

void CGContextSetAllowsFontSubpixelQuantization(
        CGContextRef context, bool allowsFontSubpixelQuantization)
{
    O2ContextSetAllowsFontSubpixelQuantization((O2ContextRef) context,
                                               allowsFontSubpixelQuantization);
}

void CGContextSetShouldSubpixelQuantizeFonts(CGContextRef context,
                                             bool shouldSubpixelQuantizeFonts)
{
    O2ContextSetShouldSubpixelQuantizeFonts((O2ContextRef) context,
                                            shouldSubpixelQuantizeFonts);
}

void CGContextSetAllowsFontSubpixelPositioning(
        CGContextRef context, bool allowsFontSubpixelPositioning)
{
    O2ContextSetAllowsFontSubpixelPositioning((O2ContextRef) context,
                                              allowsFontSubpixelPositioning);
}

void CGContextSetShouldSubpixelPositionFonts(CGContextRef context,
                                             bool shouldSubpixelPositionFonts)
{
    O2ContextSetShouldSubpixelPositionFonts((O2ContextRef) context,
                                            shouldSubpixelPositionFonts);
}

/* The shading samples the stops through a CGFunction of position. */
static void CGGradientEvaluate(void *info, const CGFloat *in, CGFloat *out) {
    CGGradientColorAtLocation((CGGradientRef)info, in[0], out);
}

static CGShadingRef CGGradientCreateShading(CGGradientRef gradient,
                                             CGPoint startPoint,
                                             CGFloat startRadius,
                                             CGPoint endPoint,
                                             CGFloat endRadius,
                                             bool isRadial,
                                             CGGradientDrawingOptions options) {
    CGFloat domain[] = { 0.0, 1.0 };
    CGFloat range[2 * CGGradientMaximumComponents];
    CGFunctionCallbacks callbacks;
    CGFunctionRef function;
    CGShadingRef shading;
    size_t i, numberOfComponents = gradient->numberOfComponents;

    /* One 0...1 range pair per output component, as CGFunctionCreate expects. */
    for (i = 0; i < numberOfComponents; i++) {
        range[2 * i] = 0.0;
        range[2 * i + 1] = 1.0;
    }

    memset(&callbacks, 0, sizeof(callbacks));
    callbacks.evaluate = CGGradientEvaluate;

    function = CGFunctionCreate((void *)gradient, 1, domain, numberOfComponents,
                               range, &callbacks);
    if (function == NULL) {
        NSLog(@"CGContextDraw%sGradient, could not create the colour function",
              isRadial ? "Radial" : "Linear");
        return NULL;
    }

    if (isRadial)
        shading = CGShadingCreateRadial(
                gradient->colorSpace, startPoint, startRadius, endPoint,
                endRadius, function,
                (options & kCGGradientDrawsBeforeStartLocation) != 0,
                (options & kCGGradientDrawsAfterEndLocation) != 0);
    else
        shading = CGShadingCreateAxial(
                gradient->colorSpace, startPoint, endPoint, function,
                (options & kCGGradientDrawsBeforeStartLocation) != 0,
                (options & kCGGradientDrawsAfterEndLocation) != 0);

    /* The function keeps the gradient pointer unretained (O2FunctionInit), so a
     * deferred shading must not outlive the gradient; both callers release it before returning. */
    CGFunctionRelease(function);
    return shading;
}

void CGContextDrawLinearGradient(CGContextRef c,
                                 CGGradientRef gradient, CGPoint startPoint, CGPoint endPoint,
                                 CGGradientDrawingOptions options)
{
    CGShadingRef shading;

    if (c == NULL || gradient == NULL)
        return;

    shading = CGGradientCreateShading(gradient, startPoint, 0.0, endPoint, 0.0,
                                      false, options);
    if (shading == NULL)
        return;

    CGContextDrawShading(c, shading);
    CGShadingRelease(shading);
}

void CGContextDrawRadialGradient(CGContextRef c,
                                 CGGradientRef gradient, CGPoint startCenter, CGFloat startRadius,
                                 CGPoint endCenter, CGFloat endRadius, CGGradientDrawingOptions options)
{
    CGShadingRef shading;

    if (c == NULL || gradient == NULL)
        return;

    shading = CGGradientCreateShading(gradient, startCenter, startRadius,
                                      endCenter, endRadius, true, options);
    if (shading == NULL)
        return;

    CGContextDrawShading(c, shading);
    CGShadingRelease(shading);
}

void CGContextDrawTiledImage(CGContextRef c, CGRect rect, CGImageRef image)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
}

void CGContextShowGlyphsAtPositions(CGContextRef context,
                                    const CGGlyph *glyphs,
                                    const CGPoint *positions, size_t count)
{
    if (context == NULL || glyphs == NULL || positions == NULL || count == 0 ||
        count > UINT_MAX || count > SIZE_MAX / sizeof(CGSize))
        return;

    CGSize *advances = malloc(count * sizeof(*advances));
    if (advances == NULL)
        return;
    size_t i;

    for (i = 0; i + 1 < count; i++) {
        advances[i].width = positions[i + 1].x - positions[i].x;
        advances[i].height = positions[i + 1].y - positions[i].y;
    }

    // Deliberate approximation: positions do not carry the last glyph's own
    // advance, so the text position ends at positions[count - 1], not past it.
    advances[count - 1] = CGSizeMake(0, 0);

    // positions[0] shifts the whole run, so it cannot become an advance. It is
    // in text space like the advances, hence the text matrix.
    CGPoint origin = CGContextGetTextPosition(context);
    CGSize offset = CGSizeApplyAffineTransform(
            CGSizeMake(positions[0].x, positions[0].y),
            CGContextGetTextMatrix(context));

    CGContextSetTextPosition(context, origin.x + offset.width,
                             origin.y + offset.height);
    CGContextShowGlyphsWithAdvances(context, glyphs, advances,
                                    (unsigned) count);
    free(advances);
}

// GUESS (not in the public documentation): there is no EDR display path, so the target headroom cannot be set. The
// Swift signature returns Bool and a caller must already handle false for a context that cannot do HDR; the
// first call says so on stderr.
bool CGContextSetEDRTargetHeadroom(CGContextRef context, float headroom) {
    static int reported;
    if (!__atomic_exchange_n(&reported, 1, __ATOMIC_RELAXED))
        fprintf(stderr, "CoreGraphics: CGContextSetEDRTargetHeadroom: there is no EDR display, the target headroom "
                        "is not set (GUESS: not in the public documentation)\n");
    return false;
}
