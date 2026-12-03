/* Copyright (c) 2008 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <CoreText/CTFont.h>
#import <CoreText/CoreText.h>
#import <CoreText/KTFont.h>
#import "KTCoreTextInternal.h"
#import <Foundation/NSException.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <objc/runtime.h>
#include <CoreFoundation/CFRuntime.h>
#import <Onyx2D/O2Font_freetype.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>

#ifdef DARLING
#define __linux__
#endif
#import <ft2build.h>
#import FT_FREETYPE_H
#import FT_OUTLINE_H
#ifdef DARLING
#undef __linux__
#endif

const CFStringRef kCTFontCopyrightNameKey = CFSTR("CTFontCopyrightName");
const CFStringRef kCTFontFamilyNameKey = CFSTR("CTFontFamilyName");
const CFStringRef kCTFontSubFamilyNameKey = CFSTR("CTFontSubFamilyName");
const CFStringRef kCTFontStyleNameKey = CFSTR("CTFontSubFamilyName");
const CFStringRef kCTFontUniqueNameKey = CFSTR("CTFontUniqueName");
const CFStringRef kCTFontFullNameKey = CFSTR("CTFontFullName");
const CFStringRef kCTFontVersionNameKey = CFSTR("CTFontVersionName");
const CFStringRef kCTFontPostScriptNameKey = CFSTR("CTFontPostScriptName");
const CFStringRef kCTFontTrademarkNameKey = CFSTR("CTFontTrademarkName");
const CFStringRef kCTFontManufacturerNameKey = CFSTR("CTFontManufacturerName");
const CFStringRef kCTFontDesignerNameKey = CFSTR("CTFontDesignerName");
const CFStringRef kCTFontDescriptionNameKey = CFSTR("CTFontDescriptionName");
const CFStringRef kCTFontVendorURLNameKey = CFSTR("CTFontVendorURLName");
const CFStringRef kCTFontDesignerURLNameKey = CFSTR("CTFontDesignerURLName");
const CFStringRef kCTFontLicenseNameKey = CFSTR("CTFontLicenseNameName");
const CFStringRef kCTFontLicenseURLNameKey = CFSTR("CTFontLicenseURLName");
const CFStringRef kCTFontSampleTextNameKey = CFSTR("CTFontSampleTextName");
const CFStringRef kCTFontPostScriptCIDNameKey = CFSTR("CTFontPostScriptCIDName");

const CFStringRef kCTFontVariationAxisIdentifierKey = CFSTR("NSCTVariationAxisIdentifier");
const CFStringRef kCTFontVariationAxisMinimumValueKey = CFSTR("NSCTVariationAxisMinimumValue");
const CFStringRef kCTFontVariationAxisMaximumValueKey = CFSTR("NSCTVariationAxisMaximumValue");
const CFStringRef kCTFontVariationAxisDefaultValueKey = CFSTR("NSCTVariationAxisDefaultValue");
const CFStringRef kCTFontVariationAxisNameKey = CFSTR("NSCTVariationAxisName");
const CFStringRef kCTFontVariationAxisHiddenKey = CFSTR("NSCTVariationAxisHidden");

const CFStringRef kCTFontFeatureTypeIdentifierKey = CFSTR("CTFeatureTypeIdentifier");
const CFStringRef kCTFontFeatureTypeNameKey = CFSTR("CTFeatureTypeName");
const CFStringRef kCTFontFeatureTypeExclusiveKey = CFSTR("CTFeatureTypeExclusive");
const CFStringRef kCTFontFeatureTypeSelectorsKey = CFSTR("CTFeatureTypeSelectors");
const CFStringRef kCTFontFeatureSelectorIdentifierKey = CFSTR("CTFeatureSelectorIdentifier");
const CFStringRef kCTFontFeatureSelectorNameKey = CFSTR("CTFeatureSelectorName");
const CFStringRef kCTFontFeatureSelectorDefaultKey = CFSTR("CTFeatureSelectorDefault");
const CFStringRef kCTFontFeatureSelectorSettingKey = CFSTR("CTFeatureSelectorSetting");
const CFStringRef kCTFontFeatureSampleTextKey = CFSTR("CTFeatureSampleText");
const CFStringRef kCTFontFeatureTooltipTextKey = CFSTR("CTFeatureTooltipText");

// A function this CoreText does not implement stops by name instead of answering with a placeholder that looks like
// an answer: the next crash names its cause.
static void notImplemented(const char *function) __attribute__((noreturn));
static void notImplemented(const char *function) {
    fprintf(stderr, "CoreText: %s is not implemented by Cocotron CoreText\n", function);
    abort();
}

static Class fontClass;
static BOOL fontCreated;
static pthread_mutex_t fontClassLock = PTHREAD_MUTEX_INITIALIZER;
static char fontCascadeKey;

// A font that CoreText makes where a class named NSCTFont describes CTFont (the shared cache's UIFoundation has one,
// toll-free bridged) is a CF object holding its state itself, so that class's methods, which call the CTFont
// functions with self, find it. Any other font is an object of the registered class (AppKit's NSFont) or of KTFont,
// and is asked for its state with -cgFont and -pointSize.
struct __CTFont {
    CFRuntimeBase base;
    CGFontRef cgFont;
    CGFloat size;
    CFArrayRef cascade;
    CFTypeRef client;
};

static void finalizeFont(CFTypeRef value) {
    struct __CTFont *font = (struct __CTFont *)value;
    CGFontRelease(font->cgFont);
    // The pointer is cleared before the release: the object's own dealloc may reach this font again.
    CFTypeRef client = font->client;
    font->client = NULL;
    if (client != NULL)
        CFRelease(client);
    if (font->cascade != NULL)
        CFRelease(font->cascade);
}

// Two fonts are equal when they are the same face at the same size; Cocotron makes a new CGFont for every request,
// so the faces are compared by PostScript name.
static Boolean equalFonts(CFTypeRef a, CFTypeRef b) {
    const struct __CTFont *x = a, *y = b;
    if (x->size != y->size)
        return false;
    CFStringRef nameX = CGFontCopyPostScriptName(x->cgFont), nameY = CGFontCopyPostScriptName(y->cgFont);
    Boolean equal = nameX != NULL && nameY != NULL && CFEqual(nameX, nameY);
    if (nameX != NULL) CFRelease(nameX);
    if (nameY != NULL) CFRelease(nameY);
    return equal;
}

static CFHashCode hashFont(CFTypeRef value) {
    const struct __CTFont *font = value;
    CFStringRef name = CGFontCopyPostScriptName(font->cgFont);
    CFHashCode hash = (name != NULL ? CFHash(name) : 0) ^ (CFHashCode)font->size;
    if (name != NULL) CFRelease(name);
    return hash;
}

static const CFRuntimeClass fontCFClass = {
    0, "CTFont", NULL, NULL, finalizeFont, equalFonts, hashFont, NULL, NULL,
};
static CFTypeID fontType;
static Class bridgeClass;
static pthread_once_t fontTypeOnce = PTHREAD_ONCE_INIT;

// Decided once, at the first font or CTFontGetTypeID. The class is defined by UIFoundation, which every AppKit process
// has loaded before any font is made, and a process that dlopens UIFoundation later would get fonts of two classes
// if the choice were repeated: the fonts made before keep KTFont (or the registered class), which is the safe side.
static void registerFontType(void) {
    fontType = _CFRuntimeRegisterClass(&fontCFClass);
    // A registered concrete class (plain Darling: NSFont, from the UIFoundation stand-in or AppKit) decides the class
    // of every font, so there is nothing to bridge; the cache's UIFoundation registers none.
    pthread_mutex_lock(&fontClassLock);
    BOOL registered = fontClass != Nil;
    pthread_mutex_unlock(&fontClassLock);
    if (!registered && KTCoreTextBridgeType(fontType, "NSCTFont"))
        bridgeClass = objc_getClass("NSCTFont");
}

static BOOL isStateFont(CTFontRef font) {
    pthread_once(&fontTypeOnce, registerFontType);
    return bridgeClass != Nil && object_getClass((id)font) == bridgeClass;
}

// An instance of the bridge class that this CoreText did not make was made by another CoreText and keeps its state
// in its own layout. Reading it as ours would read garbage.
static const struct __CTFont *stateOf(CTFontRef font) {
    if (CFGetTypeID(font) != fontType) {
        NSLog(@"CoreText: a font of class %s was not created by this CoreText", object_getClassName((id)font));
        abort();
    }
    return (const struct __CTFont *)font;
}

static NSArray *fontCascade(CTFontRef font) {
    if (isStateFont(font)) {
        const struct __CTFont *state = stateOf(font);
        return state->cascade != NULL ? (NSArray *)state->cascade : nil;
    }
    return objc_getAssociatedObject((id)font, &fontCascadeKey);
}

static void setFontCascade(CTFontRef font, NSArray *cascade) {
    if (font == NULL || ![cascade isKindOfClass:[NSArray class]])
        return;
    if (isStateFont(font)) {
        struct __CTFont *state = (struct __CTFont *)stateOf(font);
        CFArrayRef copy = (CFArrayRef)[cascade copy];
        if (state->cascade != NULL)
            CFRelease(state->cascade);
        state->cascade = copy;
        return;
    }
    objc_setAssociatedObject((id)font, &fontCascadeKey, cascade, OBJC_ASSOCIATION_COPY);
}

void _CTFontSetConcreteClass(Class newClass) {
    pthread_mutex_lock(&fontClassLock);
    BOOL conflict = fontCreated || (fontClass != Nil && fontClass != newClass);
    if (!conflict)
        fontClass = newClass;
    pthread_mutex_unlock(&fontClassLock);
    if (conflict)
        [NSException raise: NSInternalInconsistencyException
                    format: @"_CTFontSetConcreteClass(%@): CoreText already creates %@ fonts",
                            newClass, fontClass ?: [KTFont class]];
}

// Every CTFontCreate* function ends here, so all fonts share one class: the registered one, else the bridge class
// where there is one, else KTFont.
static CTFontRef createFont(CGFontRef cgFont, CGFloat size) {
    if (cgFont == NULL)
        return NULL;
    pthread_mutex_lock(&fontClassLock);
    fontCreated = YES;
    Class cls = fontClass;
    pthread_mutex_unlock(&fontClassLock);
    pthread_once(&fontTypeOnce, registerFontType);
    if (cls == Nil && bridgeClass != Nil) {
        struct __CTFont *font = (struct __CTFont *)_CFRuntimeCreateInstance(
                kCFAllocatorDefault, fontType, sizeof(*font) - sizeof(CFRuntimeBase), NULL);
        if (font == NULL)
            return NULL;
        font->cgFont = CGFontRetain(cgFont);
        font->size = size;
        return (CTFontRef)font;
    }
    return (CTFontRef)[[(cls ?: [KTFont class]) alloc] initWithFont: cgFont size: size];
}

static CGFontRef graphicsFont(CTFontRef font) {
    return isStateFont(font) ? stateOf(font)->cgFont : [(id) font cgFont];
}

static CGFloat fontSize(CTFontRef font) {
    return isStateFont(font) ? stateOf(font)->size : [(id) font pointSize];
}

// Converts a length in font units to points at the font's size.
static CGFloat scaled(CTFontRef font, CGFloat units) {
    int unitsPerEm = CGFontGetUnitsPerEm(graphicsFont(font));
    return unitsPerEm > 0 ? units / unitsPerEm * fontSize(font) : 0;
}

// FreeType keeps the pixel size and the glyph slot on the face, and every CTFont made from a CGFont
// shares that face. Code that sets a size or loads a glyph holds @synchronized on the CGFont,
// the lock O2Font_freetype holds while it rasterizes, for as long as it needs the size or the slot.
static FT_Face faceForFont(CTFontRef font) {
    return [(O2Font_freetype *) graphicsFont(font) face];
}

CTFontRef CTFontCreateWithName(CFStringRef name, CGFloat size, const CGAffineTransform *matrix)
{
    CGFontRef cgFont = CGFontCreateWithFontName(name);
    if (!cgFont) {
        cgFont = CGFontCreateWithFontName(CFSTR("Helvetica"));
    }
    if (!cgFont) {
        cgFont = CGFontCreateWithFontName(CFSTR(""));
    }
    CTFontRef result = createFont(cgFont, size > 0.0 ? size : 12.0);
    CGFontRelease(cgFont);
    return result;
}

CTFontRef CTFontCreateWithNameAndOptions(CFStringRef name, CGFloat size,
                                         const CGAffineTransform *matrix,
                                         CTFontOptions options)
{
    return CTFontCreateWithName(name, size, matrix);
}

CTFontRef CTFontCreateWithFontDescriptor(CTFontDescriptorRef descriptor, CGFloat size,
                                         const CGAffineTransform *matrix)
{
    CFStringRef name = NULL;
    NSDictionary *attributes = (NSDictionary *)KTCoreTextDescriptorAttributes(descriptor);
    if (descriptor) {
        name = (CFStringRef)[attributes objectForKey:(id)kCTFontNameAttribute];
        if (!name) {
            name = (CFStringRef)[attributes objectForKey:(id)kCTFontFamilyNameAttribute];
        }
        if (size <= 0.0) {
            NSNumber *sizeNum = [attributes objectForKey:(id)kCTFontSizeAttribute];
            if (sizeNum) {
                size = [sizeNum doubleValue];
            }
        }
    }
    CTFontRef result = CTFontCreateWithName(name ?: CFSTR("Helvetica"), size, matrix);
    setFontCascade(result, [attributes objectForKey:(id)kCTFontCascadeListAttribute]);
    return result;
}

CTFontRef CTFontCreateWithFontDescriptorAndOptions(CTFontDescriptorRef descriptor, CGFloat size,
                                                   const CGAffineTransform *matrix,
                                                   CTFontOptions options)
{
    return CTFontCreateWithFontDescriptor(descriptor, size, matrix);
}

// Every UI font type is answered from the system font machinery here: the one system face, a bold face for
// the emphasized and alert-header types, a fixed-pitch face for the user fixed-pitch type. A size of 0 takes
// the default size of the type: 13 regular, 11 small, 9 mini (the control sizes of -[NSFont
// systemFontSizeForControlSize:]), 10 for labels and tool tips, 12 for menus, fixed pitch and the rest
// (GUESS: no public source lists the per-type defaults). The language is not used: one face serves all.
// A type outside the enumeration has no font, so NULL.
CTFontRef CTFontCreateUIFontForLanguage(CTFontUIFontType uiFontType,
                                        CGFloat size, CFStringRef language)
{
    CGFloat defaultSize = 12.0;
    bool bold = false;
    CFStringRef regular = CFSTR("San Francisco");
    CFStringRef boldName = CFSTR("San Francisco Bold");

    switch (uiFontType) {
    case kCTFontUIFontSystem:
    case kCTFontUIFontViews:
    case kCTFontUIFontApplication:
    case kCTFontUIFontMessage:
    case kCTFontUIFontUser:
    case kCTFontUIFontPushButton:
    case kCTFontUIFontControlContent:
    case kCTFontUIFontSystemDetail:
    case kCTFontUIFontToolbar:
        defaultSize = 13.0;
        break;
    case kCTFontUIFontEmphasizedSystem:
    case kCTFontUIFontEmphasizedSystemDetail:
    case kCTFontUIFontAlertHeader:
        defaultSize = 13.0;
        bold = true;
        break;
    case kCTFontUIFontSmallSystem:
    case kCTFontUIFontSmallToolbar:
        defaultSize = 11.0;
        break;
    case kCTFontUIFontSmallEmphasizedSystem:
        defaultSize = 11.0;
        bold = true;
        break;
    case kCTFontUIFontMiniSystem:
        defaultSize = 9.0;
        break;
    case kCTFontUIFontMiniEmphasizedSystem:
        defaultSize = 9.0;
        bold = true;
        break;
    case kCTFontUIFontLabel:
    case kCTFontUIFontToolTip:
        defaultSize = 10.0;
        break;
    case kCTFontUIFontUserFixedPitch:
        regular = boldName = CFSTR("Courier New");
        break;
    case kCTFontUIFontMenuTitle:
    case kCTFontUIFontMenuItem:
    case kCTFontUIFontMenuItemMark:
    case kCTFontUIFontMenuItemCmdKey:
    case kCTFontUIFontWindowTitle:
    case kCTFontUIFontUtilityWindowTitle:
    case kCTFontUIFontPalette:
        break;
    default:
        return NULL;
    }

    CGFontRef cgFont = NULL;
    if (bold) {
        cgFont = CGFontCreateWithFontName(boldName);   // no bold face installed: the regular face answers
    }
    if (cgFont == NULL) {
        cgFont = CGFontCreateWithFontName(regular);
    }
    if (cgFont == NULL) {
        return NULL;
    }
    CTFontRef result = createFont(cgFont, size > 0.0 ? size : defaultSize);
    CGFontRelease(cgFont);
    return result;
}

CTFontRef CTFontCreateCopyWithAttributes(CTFontRef font, CGFloat size,
                                         const CGAffineTransform *matrix,
                                         CTFontDescriptorRef attributes)
{
    if (!font) return nil;
    if (size <= 0.0) {
        size = CTFontGetSize(font);
    }
    CTFontRef result = createFont(graphicsFont(font), size);
    NSArray *cascade = [(NSDictionary *)KTCoreTextDescriptorAttributes(attributes) objectForKey:(id)kCTFontCascadeListAttribute];
    setFontCascade(result, cascade ?: fontCascade(font));
    return result;
}

CTFontRef CTFontCreateCopyWithSymbolicTraits(CTFontRef font, CGFloat size,
                                             const CGAffineTransform *matrix,
                                             CTFontSymbolicTraits symTraitValue, 
                                             CTFontSymbolicTraits symTraitMask)
{
    // NULL is the documented answer when there is no font with the traits; this CoreText looks no variant up.
    return NULL;
}

CTFontRef CTFontCreateCopyWithFamily(CTFontRef font, CGFloat size,
                                     const CGAffineTransform *matrix, CFStringRef family)
{
    // NULL is the documented answer when there is no such font in the family; this CoreText looks no family up.
    return NULL;
}

CTFontRef CTFontCreateForString(CTFontRef currentFont, CFStringRef string, CFRange range)
{
    return CTFontCreateForStringWithLanguage(currentFont, string, range, NULL);
}

CTFontRef CTFontCreateForStringWithLanguage(CTFontRef currentFont, CFStringRef string,
                                            CFRange range, CFStringRef language)
{
    if (currentFont == NULL || string == NULL || range.location < 0 ||
        range.length < 0 || range.location > CFStringGetLength(string) ||
        range.length > CFStringGetLength(string) - range.location)
        return NULL;
    if (range.length == 0)
        return (CTFontRef)CFRetain(currentFont);
    if ((size_t)range.length > SIZE_MAX / sizeof(uint32_t))
        return NULL;

    UniChar *characters = calloc((size_t)range.length, sizeof(*characters));
    uint32_t *codePoints = calloc((size_t)range.length, sizeof(*codePoints));
    if (characters == NULL || codePoints == NULL) {
        free(characters);
        free(codePoints);
        return NULL;
    }
    CFStringGetCharacters(string, range, characters);
    FT_Face baseFace = faceForFont(currentFont);
    bool covered = baseFace != NULL;
    size_t count = 0;
    for (CFIndex i = 0; i < range.length; i++) {
        uint32_t scalar = characters[i];
        if (scalar >= 0xD800 && scalar <= 0xDBFF && i + 1 < range.length &&
            characters[i + 1] >= 0xDC00 && characters[i + 1] <= 0xDFFF) {
            scalar = 0x10000 + ((scalar - 0xD800) << 10) +
                    (characters[++i] - 0xDC00);
        } else if (scalar >= 0xD800 && scalar <= 0xDFFF) {
            free(characters);
            free(codePoints);
            return NULL;
        }
        codePoints[count++] = scalar;
        FT_UInt glyph = baseFace != NULL ? FT_Get_Char_Index(baseFace, scalar) : 0;
        if (glyph == 0 || glyph > UINT16_MAX)
            covered = false;
    }
    free(characters);
    if (covered) {
        free(codePoints);
        return (CTFontRef)CFRetain(currentFont);
    }

    // Explicit descriptors are tried in caller-supplied order. Do not recurse
    // through their own cascade lists: each candidate must itself cover input.
    for (id descriptor in fontCascade(currentFont)) {
        if (!KTCoreTextIsDescriptor((CFTypeRef)descriptor))
            continue;
        CTFontRef candidate = CTFontCreateWithFontDescriptor(
                (CTFontDescriptorRef)descriptor, CTFontGetSize(currentFont), NULL);
        if (candidate == NULL)
            continue;
        FT_Face face = faceForFont(candidate);
        bool candidateCovers = face != NULL;
        for (size_t i = 0; candidateCovers && i < count; i++) {
            FT_UInt glyph = FT_Get_Char_Index(face, codePoints[i]);
            candidateCovers = glyph != 0 && glyph <= UINT16_MAX;
        }
        if (candidateCovers) {
            free(codePoints);
            return candidate;
        }
        CFRelease(candidate);
    }

    // Fontconfig supplies system defaults when no explicit language is given.
    O2FontRef substitute = O2FontCreateWithCodePointCoverage(codePoints, count,
            baseFace, language != NULL ? [(NSString *)language UTF8String] : NULL);
    free(codePoints);
    if (substitute == nil)
        return NULL;
    CTFontRef result = createFont((CGFontRef)substitute, CTFontGetSize(currentFont));
    O2FontRelease(substitute);
    return result;
}

CFStringRef KTFontStyleNameForTraits(uint32_t traits)
{
    BOOL bold = (traits & kCTFontTraitBold) != 0;
    BOOL italic = (traits & kCTFontTraitItalic) != 0;
    if (bold && italic)
        return CFSTR("Bold Italic");
    if (bold)
        return CFSTR("Bold");
    if (italic)
        return CFSTR("Italic");
    return CFSTR("Regular");
}

CFStringRef KTFontCopyStyleNameFromCString(const char *name)
{
    if (name == NULL)
        return NULL;
    CFStringRef style = CFStringCreateWithCString(kCFAllocatorDefault, name, kCFStringEncodingUTF8);
    return style != NULL ? style : CFStringCreateWithCString(kCFAllocatorDefault, name, kCFStringEncodingISOLatin1);
}

CFStringRef KTFontCopyStyleName(CTFontRef font)
{
    FT_Face face = faceForFont(font);
    if (face == NULL)
        return NULL;
    CFStringRef style = KTFontCopyStyleNameFromCString(face->style_name);
    if (style != NULL)
        return style;
    return CFRetain(KTFontStyleNameForTraits(CTFontGetSymbolicTraits(font)));
}

CTFontDescriptorRef CTFontCopyFontDescriptor(CTFontRef font)
{
    CFMutableDictionaryRef attributes = CFDictionaryCreateMutable(kCFAllocatorDefault, 0, &kCFTypeDictionaryKeyCallBacks,
                                                                  &kCFTypeDictionaryValueCallBacks);
    CFStringRef names[] = {CTFontCopyPostScriptName(font), CTFontCopyFamilyName(font), CTFontCopyDisplayName(font)};
    CFStringRef keys[] = {kCTFontNameAttribute, kCTFontFamilyNameAttribute, kCTFontDisplayNameAttribute};
    for (int i = 0; i < 3; i++) {
        if (names[i] != NULL) {
            CFDictionarySetValue(attributes, keys[i], names[i]);
            CFRelease(names[i]);
        }
    }
    // No style without a face: its traits would be an empty answer dressed as "Regular".
    CFStringRef style = KTFontCopyStyleName(font);
    if (style != NULL) {
        CFDictionarySetValue(attributes, kCTFontStyleNameAttribute, style);
        CFRelease(style);
    }
    double size = fontSize(font);
    CFNumberRef sizeNumber = CFNumberCreate(kCFAllocatorDefault, kCFNumberDoubleType, &size);
    CFDictionarySetValue(attributes, kCTFontSizeAttribute, sizeNumber);
    CFRelease(sizeNumber);
    NSArray *cascade = fontCascade(font);
    if (cascade != nil)
        CFDictionarySetValue(attributes, kCTFontCascadeListAttribute, cascade);
    CTFontDescriptorRef descriptor = CTFontDescriptorCreateWithAttributes(attributes);
    CFRelease(attributes);
    return descriptor;
}

CFTypeRef CTFontCopyAttribute(CTFontRef font, CFStringRef attribute)
{
    if (!font || !attribute) return nil;
    if (CFEqual(attribute, kCTFontCascadeListAttribute))
        return (CFTypeRef)[fontCascade(font) copy];
    if (CFEqual(attribute, kCTFontNameAttribute)) {
        return CTFontCopyName(font, kCTFontFullNameKey);
    }
    if (CFEqual(attribute, kCTFontFamilyNameAttribute)) {
        return CTFontCopyFamilyName(font);
    }
    if (CFEqual(attribute, kCTFontPostScriptNameAttribute) || CFEqual(attribute, kCTFontPostScriptNameKey)) {
        return CTFontCopyPostScriptName(font);
    }
    if (CFEqual(attribute, kCTFontSizeAttribute)) {
        CGFloat size = CTFontGetSize(font);
        return (CFTypeRef)[[NSNumber numberWithDouble:size] retain];
    }
    return nil;
}

CGFloat CTFontGetSize(CTFontRef self) {
    return fontSize(self);
}

CGAffineTransform CTFontGetMatrix(CTFontRef font)
{
    return CGAffineTransformIdentity;
}

// From the face's style flags and its fixed pitch flag; the other traits (condensed, vertical and the like) are not
// derived here.
CTFontSymbolicTraits CTFontGetSymbolicTraits(CTFontRef font)
{
    FT_Face face = faceForFont(font);
    CTFontSymbolicTraits traits = 0;
    if (face == NULL)
        return traits;
    if (face->style_flags & FT_STYLE_FLAG_ITALIC)
        traits |= kCTFontTraitItalic;
    if (face->style_flags & FT_STYLE_FLAG_BOLD)
        traits |= kCTFontTraitBold;
    if (FT_IS_FIXED_WIDTH(face))
        traits |= kCTFontTraitMonoSpace;
    return traits;
}

// The symbolic traits and neutral normalized weight, width and slant (0): this CoreText derives no more.
CFDictionaryRef CTFontCopyTraits(CTFontRef font)
{
    uint32_t symbolic = CTFontGetSymbolicTraits(font);
    double zero = 0;
    CFNumberRef symbolicNumber = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &symbolic);
    CFNumberRef zeroNumber = CFNumberCreate(kCFAllocatorDefault, kCFNumberDoubleType, &zero);
    const void *keys[] = {kCTFontSymbolicTrait, kCTFontWeightTrait, kCTFontWidthTrait, kCTFontSlantTrait};
    const void *values[] = {symbolicNumber, zeroNumber, zeroNumber, zeroNumber};
    CFDictionaryRef traits = CFDictionaryCreate(kCFAllocatorDefault, keys, values, 4, &kCFTypeDictionaryKeyCallBacks,
                                                &kCFTypeDictionaryValueCallBacks);
    CFRelease(symbolicNumber);
    CFRelease(zeroNumber);
    return traits;
}

CFArrayRef CTFontCopyDefaultCascadeListForLanguages(CTFontRef font, CFArrayRef languagePrefList)
{
    notImplemented(__func__);
}

CFStringRef CTFontCopyPostScriptName(CTFontRef self)
{
    CGFontRef cgFont = graphicsFont(self);
    CFStringRef name = cgFont ? CGFontCopyPostScriptName(cgFont) : NULL;
    if (!name && cgFont)
        name = CGFontCopyFullName(cgFont);
    return name;
}

CFStringRef CTFontCopyFamilyName(CTFontRef self)
{
    if (self == NULL) return NULL;
    FT_Face face = faceForFont(self);
    if (face != NULL && face->family_name != NULL) {
        return CFStringCreateWithCString(kCFAllocatorDefault, face->family_name, kCFStringEncodingUTF8);
    }
    CGFontRef cgFont = graphicsFont(self);
    CFStringRef fullName = cgFont ? CGFontCopyFullName(cgFont) : NULL;
    if (fullName != NULL) {
        // Fallback: extract base family name if formatted as "Family-Style" (e.g. "Helvetica-Bold" -> "Helvetica")
        CFRange dashRange = CFStringFind(fullName, CFSTR("-"), 0);
        if (dashRange.location != kCFNotFound && dashRange.location > 0) {
            CFStringRef family = CFStringCreateWithSubstring(kCFAllocatorDefault, fullName, CFRangeMake(0, dashRange.location));
            CFRelease(fullName);
            return family;
        }
        return fullName;
    }
    return NULL;
}

CFStringRef CTFontCopyFullName(CTFontRef self) {
    return CGFontCopyFullName(graphicsFont(self));
}

CFStringRef CTFontCopyDisplayName(CTFontRef self)
{
    return CTFontCopyFullName(self);
}

CFStringRef _Nullable CTFontCopyName(CTFontRef font, CFStringRef nameKey)
{
    if (CFEqual(nameKey, kCTFontPostScriptNameKey))
        return CTFontCopyPostScriptName(font);
    if (CFEqual(nameKey, kCTFontFamilyNameKey))
        return CTFontCopyFamilyName(font);
    return CTFontCopyFullName(font);
}

CFStringRef CTFontCopyLocalizedName(CTFontRef font, CFStringRef nameKey,
                                    CFStringRef  _Nullable *actualLanguage)
{
    // Only the canonical name is available and its language is unknown; callers
    // such as Chromium read *actualLanguage whenever it is non-NULL.
    if (actualLanguage) *actualLanguage = NULL;
    if (!font || !nameKey) return NULL;
    return CTFontCopyName(font, nameKey);
}

CFCharacterSetRef CTFontCopyCharacterSet(CTFontRef font)
{
    if (!font) return NULL;
    CGFontRef cgFont = graphicsFont(font);
    if (![(id)cgFont isKindOfClass:[O2Font_freetype class]]) return NULL;
    FT_Face face = [(O2Font_freetype *)cgFont face];
    if (!face || !face->charmap || face->charmap->encoding != FT_ENCODING_UNICODE)
        return NULL;
    NSCharacterSet *set = O2FontGetCoveredCharacterSet((O2FontRef)cgFont);
    return set ? CFCharacterSetCreateCopy(kCFAllocatorDefault, (CFCharacterSetRef)set) : NULL;
}

CFStringEncoding CTFontGetStringEncoding(CTFontRef font)
{
    notImplemented(__func__);
}

CFArrayRef CTFontCopySupportedLanguages(CTFontRef font)
{
    notImplemented(__func__);
}

CGFloat CTFontGetAscent(CTFontRef self) {
    return scaled(self, CGFontGetAscent(graphicsFont(self)));
}

// CoreGraphics reports the descent as negative, CoreText as positive.
CGFloat CTFontGetDescent(CTFontRef self) {
    return -scaled(self, CGFontGetDescent(graphicsFont(self)));
}

CGFloat CTFontGetLeading(CTFontRef self) {
    return scaled(self, CGFontGetLeading(graphicsFont(self)));
}

unsigned int CTFontGetUnitsPerEm(CTFontRef font)
{
    int units = CGFontGetUnitsPerEm(graphicsFont(font));
    return units > 0 ? (unsigned int)units : 0;
}

CFIndex CTFontGetGlyphCount(CTFontRef font) {
    return CGFontGetNumberOfGlyphs(graphicsFont(font));
}

CGRect CTFontGetBoundingBox(CTFontRef self) {
    CGRect box = CGFontGetFontBBox(graphicsFont(self));
    return CGRectMake(scaled(self, box.origin.x), scaled(self, box.origin.y),
                      scaled(self, box.size.width), scaled(self, box.size.height));
}

CGFloat CTFontGetUnderlinePosition(CTFontRef self) {
    return scaled(self, faceForFont(self)->underline_position);
}

CGFloat CTFontGetUnderlineThickness(CTFontRef self) {
    return scaled(self, faceForFont(self)->underline_thickness);
}

CGFloat CTFontGetSlantAngle(CTFontRef self) {
    return CGFontGetItalicAngle(graphicsFont(self));
}

CGFloat CTFontGetCapHeight(CTFontRef self) {
    return scaled(self, CGFontGetCapHeight(graphicsFont(self)));
}

CGFloat CTFontGetXHeight(CTFontRef self) {
    return scaled(self, CGFontGetXHeight(graphicsFont(self)));
}

typedef struct {
    CGMutablePathRef path;
    const CGAffineTransform *matrix;
    BOOL contourOpen;
} GlyphPathBuilder;

static int glyphPathMoveTo(const FT_Vector *to, void *user) {
    GlyphPathBuilder *builder = user;

    if (builder->contourOpen)
        CGPathCloseSubpath(builder->path);
    CGPathMoveToPoint(builder->path, builder->matrix, to->x, to->y);
    builder->contourOpen = YES;
    return 0;
}

static int glyphPathLineTo(const FT_Vector *to, void *user) {
    GlyphPathBuilder *builder = user;

    CGPathAddLineToPoint(builder->path, builder->matrix, to->x, to->y);
    return 0;
}

static int glyphPathConicTo(const FT_Vector *control, const FT_Vector *to, void *user) {
    GlyphPathBuilder *builder = user;

    CGPathAddQuadCurveToPoint(builder->path, builder->matrix, control->x, control->y,
                              to->x, to->y);
    return 0;
}

static int glyphPathCubicTo(const FT_Vector *control1, const FT_Vector *control2,
                            const FT_Vector *to, void *user)
{
    GlyphPathBuilder *builder = user;

    CGPathAddCurveToPoint(builder->path, builder->matrix, control1->x, control1->y,
                          control2->x, control2->y, to->x, to->y);
    return 0;
}

CGPathRef CTFontCreatePathForGlyph(CTFontRef self, CGGlyph glyph,
                                   CGAffineTransform *xform)
{
    FT_Face face = faceForFont(self);

    @synchronized((id) graphicsFont(self)) {
        // Unscaled outlines are in font units, so the shared face's size is left alone.
        if (FT_Load_Glyph(face, glyph, FT_LOAD_NO_SCALE) != 0 ||
            face->glyph->format != FT_GLYPH_FORMAT_OUTLINE)
            return NULL;

        CGFloat unit = scaled(self, 1);
        CGAffineTransform matrix = CGAffineTransformMakeScale(unit, unit);
        if (xform != NULL)
            matrix = CGAffineTransformConcat(matrix, *xform);

        GlyphPathBuilder builder = {CGPathCreateMutable(), &matrix, NO};
        const FT_Outline_Funcs funcs = {glyphPathMoveTo, glyphPathLineTo, glyphPathConicTo,
                                        glyphPathCubicTo, 0, 0};

        if (FT_Outline_Decompose(&face->glyph->outline, &funcs, &builder) != 0) {
            CGPathRelease(builder.path);
            return NULL;
        }
        if (builder.contourOpen)
            CGPathCloseSubpath(builder.path);
        return builder.path;
    }
}

CFStringRef CTFontCopyNameForGlyph(CTFontRef font, CGGlyph glyph)
{
    if (!font) return NULL;
    CGFontRef cgFont = graphicsFont(font);
    if (![(id)cgFont isKindOfClass:[O2Font_freetype class]] ||
        glyph >= CGFontGetNumberOfGlyphs(cgFont))
        return NULL;
    return CGFontCopyGlyphNameForGlyph(cgFont, glyph);
}

CGGlyph CTFontGetGlyphWithName(CTFontRef font, CFStringRef glyphName)
{
    if (!font || !glyphName) return CGNullGlyph;
    CGFontRef cgFont = graphicsFont(font);
    return cgFont ? CGFontGetGlyphWithGlyphName(cgFont, glyphName) : CGNullGlyph;
}

// The glyph boxes in points, from the face's unscaled metrics; the vertical orientation is not distinguished.
CGRect CTFontGetBoundingRectsForGlyphs(CTFontRef font, CTFontOrientation orientation,
                                       const CGGlyph *glyphs, CGRect *boundingRects,
                                       CFIndex count)
{
    FT_Face face = faceForFont(font);
    CGRect all = CGRectNull;
    for (CFIndex i = 0; i < count; i++) {
        CGRect box = CGRectZero;
        if (face != NULL && FT_Load_Glyph(face, glyphs[i], FT_LOAD_NO_SCALE) == 0) {
            const FT_Glyph_Metrics *m = &face->glyph->metrics;
            box = CGRectMake(scaled(font, m->horiBearingX), scaled(font, m->horiBearingY - m->height),
                             scaled(font, m->width), scaled(font, m->height));
        }
        if (boundingRects != NULL)
            boundingRects[i] = box;
        all = CGRectUnion(all, box);
    }
    return CGRectIsNull(all) ? CGRectZero : all;
}

// The advances of the glyphs of one font at one size and orientation, as a table indexed by glyph that is filled as glyphs are asked
// for. Text layout asks for one glyph per call and for the same few hundred glyphs at every frame, so a hit has to cost a handful of
// loads: no lock, no dictionary, no boxed numbers.
@interface KTAdvanceTables : NSObject {
@public
    unsigned long long keys[16];
    float *tables[16];
    int count;
}
@end

@implementation KTAdvanceTables
- (void) dealloc {
    for (int i = 0; i < count; i++)
        free(tables[i]);
    [super dealloc];
}
@end

static float *advanceTableForFont(id fontObject, unsigned long long key) {
    static const void *cacheKey = &cacheKey;
    KTAdvanceTables *tables = objc_getAssociatedObject(fontObject, cacheKey);
    if (tables == nil) {
        @synchronized(fontObject) {
            tables = objc_getAssociatedObject(fontObject, cacheKey);
            if (tables == nil) {
                tables = [[[KTAdvanceTables alloc] init] autorelease];
                objc_setAssociatedObject(fontObject, cacheKey, tables, OBJC_ASSOCIATION_RETAIN);
            }
        }
    }
    int count = __atomic_load_n(&tables->count, __ATOMIC_ACQUIRE);
    for (int i = 0; i < count; i++)
        if (tables->keys[i] == key)
            return tables->tables[i];
    float *table = NULL;
    @synchronized(fontObject) {
        for (int i = 0; i < tables->count; i++)
            if (tables->keys[i] == key)
                return tables->tables[i];
        if (tables->count < 16) {
            table = malloc(65536 * sizeof(float) * 2);
            memset(table, 0xFF, 65536 * sizeof(float) * 2); // all NaN: not loaded yet
            tables->keys[tables->count] = key;
            tables->tables[tables->count] = table;
            __atomic_store_n(&tables->count, tables->count + 1, __ATOMIC_RELEASE);
        }
    }
    return table;
}

double CTFontGetAdvancesForGlyphs(CTFontRef font, CTFontOrientation orientation,
                                const CGGlyph *glyphs, CGSize *advances,
                                CFIndex count)
{
    // Vertical text reads the font's vhea/vmtx advance (FreeType synthesizes one when a font has
    // none) and returns it in .width, with .height 0. GUESS: WebKit's Font::platformWidthForGlyph
    // asks for kCTFontOrientationVertical and uses advance.width as the advance along the line.
    // NEEDS-REAL-MAC: the field, and the sign (FreeType's is positive).
    bool vertical = orientation == kCTFontOrientationVertical;
    FT_Int32 flags = vertical ? FT_LOAD_DEFAULT | FT_LOAD_VERTICAL_LAYOUT : FT_LOAD_DEFAULT;
    double sum = 0;
    id fontObject = (id) graphicsFont(font);
    CGFloat size = fontSize(font);
    // Loading a glyph through FreeType, hinting included, costs far more than the lookup: the advances are kept per font, size and
    // orientation.
    float *entries = advanceTableForFont(fontObject, (((unsigned long long) (size * 64.0)) << 1) | (vertical ? 1ULL : 0ULL));
    FT_Face face = NULL;

    for (CFIndex i = 0; i < count; i++) {
        CGSize advance;
        float *entry = entries != NULL ? entries + 2 * (size_t) glyphs[i] : NULL;
        float cachedWidth = entry != NULL ? __atomic_load_n(&entry[0], __ATOMIC_ACQUIRE) : NAN;
        if (!isnan(cachedWidth)) {
            advance = CGSizeMake(cachedWidth, entry[1]);
        } else {
            @synchronized(fontObject) {
                if (face == NULL)
                    face = faceForFont(font);
                // The face is shared by every size of the font: its size is set whenever the lock is taken.
                FT_Set_Pixel_Sizes(face, size, size);
                FT_Load_Glyph(face, glyphs[i], flags);
                advance = vertical ? CGSizeMake(face->glyph->advance.y / 64.0, 0)
                                   : CGSizeMake(face->glyph->advance.x / 64.0, face->glyph->advance.y / 64.0);
            }
            if (entry != NULL) {
                entry[1] = (float) advance.height;
                __atomic_store_n(&entry[0], (float) advance.width, __ATOMIC_RELEASE);
            }
        }
        if (advances != NULL)
            advances[i] = advance;
        sum += advance.width;
    }
    return sum;
}

// Signature: rung 1, the open WebKit SPI header (CoreTextSPI.h) and how WebKit calls it (FontCoreText.cpp, where it
// replaces CTFontGetAdvancesForGlyphs for one glyph). Semantics: GUESS (rung 6), inferred from the name and that use:
// every entry of advances gets the advance of its own glyph, not a running sum. Approximation: the rendering style
// (antialiasing, subpixel positioning and quantization flags) is ignored, so advances are those of
// CTFontGetAdvancesForGlyphs. NEEDS-REAL-MAC: whether a style changes the advances.
void CTFontGetUnsummedAdvancesForGlyphsAndStyle(CTFontRef font, CTFontOrientation orientation,
                                                CGFontRenderingStyle style, const CGGlyph *glyphs,
                                                CGSize *advances, CFIndex count)
{
    CTFontGetAdvancesForGlyphs(font, orientation, glyphs, advances, count);
}

// Optical bounds are the glyph bounding boxes here: no optical adjustment is applied.
CGRect CTFontGetOpticalBoundsForGlyphs(CTFontRef font, const CGGlyph *glyphs,
                                       CGRect *boundingRects, CFIndex count,
                                       CFOptionFlags options)
{
    return CTFontGetBoundingRectsForGlyphs(font, kCTFontOrientationDefault, glyphs, boundingRects, count);
}

// Horizontal layout only: no glyph is translated for vertical use.
void CTFontGetVerticalTranslationsForGlyphs(CTFontRef font, const CGGlyph *glyphs,
                                            CGSize *translations, CFIndex count)
{
    for (CFIndex i = 0; i < count; i++)
        translations[i] = CGSizeZero;
}

CFArrayRef CTFontCopyVariationAxes(CTFontRef font)
{
    // NULL is the documented answer for a font without variation axes; a variable face stops here by name.
    FT_Face face = faceForFont(font);
    if (face != NULL && FT_HAS_MULTIPLE_MASTERS(face))
        notImplemented(__func__);
    return NULL;
}

CFDictionaryRef CTFontCopyVariation(CTFontRef font)
{
    // NULL is the documented answer for a font without variation axes; a variable face stops here by name.
    FT_Face face = faceForFont(font);
    if (face != NULL && FT_HAS_MULTIPLE_MASTERS(face))
        notImplemented(__func__);
    return NULL;
}

CFArrayRef CTFontCopyFeatures(CTFontRef font)
{
    notImplemented(__func__);
}

CFArrayRef CTFontCopyFeatureSettings(CTFontRef font)
{
    notImplemented(__func__);
}

// GUESS: private SPI, signature unverified (the arguments are ignored). false is the safe answer: this font has no
// such feature setting.
CORETEXT_EXPORT bool CTFontHasFeatureSettingWithTypeAndSelector(CTFontRef font, int type, int selector)
{
    return false;
}

bool CTFontGetGlyphsForCharacters(CTFontRef font, const UniChar *characters,
                                  CGGlyph *glyphs, CFIndex count)
{
    if (count < 0)
        return false;
    if (count == 0)
        return true;
    if (font == NULL || characters == NULL || glyphs == NULL)
        return false;

    FT_Face face = faceForFont(font);
    bool convertedAll = true;
    for (CFIndex i = 0; i < count; i++) {
        uint32_t codePoint = characters[i];
        bool paired = codePoint >= 0xD800 && codePoint <= 0xDBFF &&
                i + 1 < count && characters[i + 1] >= 0xDC00 &&
                characters[i + 1] <= 0xDFFF;
        if (paired)
            codePoint = 0x10000 + ((codePoint - 0xD800) << 10) +
                    (characters[i + 1] - 0xDC00);

        // Unpaired surrogates are not Unicode scalar values.
        FT_UInt glyph = face != NULL &&
                !(codePoint >= 0xD800 && codePoint <= 0xDFFF)
                ? FT_Get_Char_Index(face, codePoint) : 0;
        glyphs[i] = glyph <= UINT16_MAX ? (CGGlyph)glyph : 0;
        if (glyphs[i] == 0)
            convertedAll = false;
        // Preserve UTF-16 indexing: the low surrogate has no separate glyph.
        if (paired)
            glyphs[++i] = 0;
    }
    return convertedAll;
}

void CTFontDrawGlyphs(CTFontRef font, const CGGlyph *glyphs, const CGPoint *positions,
                      size_t count, CGContextRef context)
{
    if (font == NULL || glyphs == NULL || positions == NULL || count == 0 ||
        context == NULL)
        return;

    CGFontRef graphicsFont = CTFontCopyGraphicsFont(font, NULL);
    if (graphicsFont == NULL)
        return;
    CGContextSetFont(context, graphicsFont);
    CGContextSetFontSize(context, CTFontGetSize(font));
    CGContextShowGlyphsAtPositions(context, glyphs, positions, count);
    CGFontRelease(graphicsFont);
}

void CTFontDrawGlyphsWithAdvances(CTFontRef font, const CGGlyph *glyphs,
                                  const CGSize *advances, size_t count,
                                  CGContextRef context)
{
    CGFontRef cgFont = graphicsFont(font);
    if (cgFont == NULL || context == NULL || count == 0)
        return;
    CGContextSetFont(context, cgFont);
    CGContextSetFontSize(context, CTFontGetSize(font));
    CGContextShowGlyphsWithAdvances(context, glyphs, advances, count);
}

bool CTFontShouldAntiAlias(CTFontRef font)
{
    return true;
}

CFIndex CTFontGetLigatureCaretPositions(CTFontRef font, CGGlyph glyph, CGFloat *positions,
                                        CFIndex maxPositions)
{
    // 0 is the documented answer for a glyph without ligature carets; the face's caret data is not read.
    return 0;
}

CGFontRef CTFontCopyGraphicsFont(CTFontRef font, CTFontDescriptorRef _Nullable *attributes)
{
    if (attributes) *attributes = NULL;
    if (!font) return NULL;
    CGFontRef cgFont = graphicsFont(font);
    return cgFont ? CGFontRetain(cgFont) : NULL;
}

CTFontRef
CTFontCreateWithGraphicsFont(CGFontRef cgFont, CGFloat size,
                             CGAffineTransform *xform,
                             CTFontDescriptorRef attributes)
{
    CTFontRef result = createFont(cgFont, size);
    setFontCascade(result, [(NSDictionary *)KTCoreTextDescriptorAttributes(attributes) objectForKey:(id)kCTFontCascadeListAttribute]);
    return result;
}

ATSFontRef CTFontGetPlatformFont(CTFontRef font, CTFontDescriptorRef  _Nullable *attributes)
{
    notImplemented(__func__);
}

CTFontRef CTFontCreateWithPlatformFont(ATSFontRef platformFont, CGFloat size,
                                       const CGAffineTransform *matrix,
                                       CTFontDescriptorRef attributes)
{
    notImplemented(__func__);
}

CTFontRef CTFontCreateWithQuickdrawInstance(ConstStr255Param name, int16_t identifier,
                                            uint8_t style, CGFloat size)
{
    notImplemented(__func__);
}

CFArrayRef CTFontCopyAvailableTables(CTFontRef font, CTFontTableOptions options)
{
    if (!font || (options & ~kCTFontTableOptionExcludeSynthetic)) return nil;
    CGFontRef cgFont = graphicsFont(font);
    if (!cgFont) return nil;
    return CGFontCopyTableTags(cgFont);
}

CFDataRef CTFontCopyTable(CTFontRef font, CTFontTableTag table, CTFontTableOptions options)
{
    if (!font || (options & ~kCTFontTableOptionExcludeSynthetic)) return nil;
    CGFontRef cgFont = graphicsFont(font);
    if (!cgFont) return nil;
    return CGFontCopyTableForTag(cgFont, (uint32_t)table);
}

CFTypeID CTFontGetTypeID(void)
{
    pthread_once(&fontTypeOnce, registerFontType);
    return bridgeClass != Nil ? fontType : (CFTypeID)[KTFont self];
}

uint32_t CTGetCoreTextVersion(void)
{
    return 0x000C0000;
}

// An object that the font's class keeps in the font: the bridge class stores its own object here. The font retains it,
// as its owner may release its own reference at once (a stored object that is not retained dangles, and the cache's
// code then crashes in the runtime on a stale pointer). The signatures (a font and one object) and the retain are a
// GUESS from the names, found by observation of that crash, no Apple code read. Only fonts that hold their state
// themselves (the bridged class) have room for it; any other font stops here by name.
//
// Threading: one lock guards every font's client slot. Get answers the object retained and autoreleased into the
// caller's pool, so a Set from another thread that releases it cannot free it under the reader; the pointer is valid
// until the caller's pool drains, not only until the next Set.
static pthread_mutex_t clientLock = PTHREAD_MUTEX_INITIALIZER;

static struct __CTFont *clientFont(CTFontRef font, const char *name) {
    if (font == NULL || !isStateFont(font)) {
        fprintf(stderr, "CoreText: %s needs a font made by this CoreText as a bridged class\n", name);
        abort();
    }
    return (struct __CTFont *)stateOf(font);
}

void *CTFontGetClientObject(CTFontRef font)
{
    struct __CTFont *state = clientFont(font, "CTFontGetClientObject");
    pthread_mutex_lock(&clientLock);
    CFTypeRef client = state->client;
    if (client != NULL)
        CFRetain(client);
    pthread_mutex_unlock(&clientLock);
    return client != NULL ? (void *)CFAutorelease(client) : NULL;
}

void CTFontSetClientObject(CTFontRef font, void *object)
{
    struct __CTFont *state = clientFont(font, "CTFontSetClientObject");
    if (object != NULL)
        CFRetain(object);     // before the old one is released: setting the same object must not free it
    pthread_mutex_lock(&clientLock);
    CFTypeRef old = state->client;
    state->client = object;
    pthread_mutex_unlock(&clientLock);
    if (old != NULL)
        CFRelease(old);
}

// Questions that the cache's NSCTFont asks of every font. None of this CoreText's fonts is marked as a system UI
// font, a text-style font, the emoji font or the last-resort font, so the answer is no until the UI font model
// records which fonts it made for those. Signatures are a GUESS from the names (a font in, a boolean or a 32-bit
// value out); the physical traits are the font's traits, as there is no synthesized style here.
bool CTFontIsSystemUIFont(CTFontRef font) { return false; }
bool CTFontIsTextStyleFont(CTFontRef font) { return false; }
bool CTFontIsAppleColorEmoji(CTFontRef font) { return false; }
bool CTFontIsLastResort(CTFontRef font) { return false; }
uint32_t CTFontGetUIFontType(CTFontRef font) { return (uint32_t)kCTFontUIFontNone; }
uint32_t CTFontGetPhysicalSymbolicTraits(CTFontRef font) { return CTFontGetSymbolicTraits(font); }

// Whether the font has a table of the tag: the same lookup CTFontCopyTable makes. Signature a GUESS from the name.
bool CTFontHasTable(CTFontRef font, CTFontTableTag tag)
{
    CFDataRef table = CTFontCopyTable(font, tag, kCTFontTableOptionNoOptions);
    if (table == NULL)
        return false;
    CFRelease(table);
    return true;
}

// No font of this CoreText is vertical: its layout is horizontal only. Signature a GUESS from the name.
bool CTFontIsVertical(CTFontRef font) { return false; }

// The widest advance of any glyph of the face, in points, from the face's metrics; horizontal layout only, so no
// vertical advance. The signature (a font in, a size out) is a GUESS from the name and from the AppKit counterpart
// -[NSFont maximumAdvancement] (rung 6: nothing public declares it).
CGSize CTFontGetMaximumAdvance(CTFontRef font)
{
    FT_Face face = faceForFont(font);
    if (face == NULL)
        return CGSizeZero;
    return CGSizeMake(scaled(font, face->max_advance_width), 0);
}

// Ported from upstream darling-cocotron commit 8b2ac25ef (CoreText SwiftUI SPIs), which this base predates; adapted to
// this base's helpers (CTFontCopyTraits instead of fontTraits, no ktFont). Upstream's comments and tests are kept in
// spirit: the values are placeholders, NEEDS-REAL-MAC for each. Test: tests/coretext-swiftui-font-spis.m

CGFloat CTFontGetWeight(CTFontRef font)
{
    if (font == NULL)
        return 0.0;
    CGFloat weight = 0.0;
    CFDictionaryRef traits = CTFontCopyTraits(font);
    if (traits != NULL) {
        CFNumberRef value = CFDictionaryGetValue(traits, kCTFontWeightTrait);
        if (value != NULL && CFGetTypeID(value) == CFNumberGetTypeID())
            CFNumberGetValue(value, kCFNumberCGFloatType, &weight);
        CFRelease(traits);
    }
    return weight;
}

CFCharacterSetRef CTFontCopySystemUIFontExcessiveLineHeightCharacterSet(void)
{
    return CFCharacterSetCreateWithCharactersInRange(kCFAllocatorDefault, CFRangeMake(0, 0));
}

CFStringRef CTFontCopyTallestTextStyleLanguageForString(CFStringRef string)
{
    (void) string;
    return NULL;
}

bool CTFontGetLanguageAwareOutsets(CTFontRef font, CGFloat *left, CGFloat *top, CGFloat *right, CGFloat *bottom)
{
    (void) font;
    if (left != NULL)
        *left = 0.0;
    if (top != NULL)
        *top = 0.0;
    if (right != NULL)
        *right = 0.0;
    if (bottom != NULL)
        *bottom = 0.0;
    return false;
}

bool CTFontGetClippingMetrics(CTFontRef font, CGFloat *ascent, CGFloat *descent)
{
    if (font == NULL)
        return false;
    if (ascent != NULL)
        *ascent = CTFontGetAscent(font);
    if (descent != NULL)
        *descent = CTFontGetDescent(font);
    return false;
}
