/* Copyright (c) 2007 Christopher J. W. Lloyd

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

#import <CoreGraphics/CGColorSpace.h>
#include <stdio.h>
#include <stdlib.h>
#import <Onyx2D/O2ColorSpace.h>
#import <Onyx2D/O2DataProvider.h>
#include <string.h>

const CFStringRef kCGColorSpaceDisplayP3 = CFSTR("kCGColorSpaceDisplayP3");
const CFStringRef kCGColorSpaceExtendedDisplayP3 =
        CFSTR("kCGColorSpaceExtendedDisplayP3");
const CFStringRef kCGColorSpaceLinearDisplayP3 =
        CFSTR("kCGColorSpaceLinearDisplayP3");
const CFStringRef kCGColorSpaceExtendedLinearDisplayP3 =
        CFSTR("kCGColorSpaceExtendedLinearDisplayP3");
const CFStringRef kCGColorSpaceGenericGray = CFSTR("kCGColorSpaceGenericGray");
const CFStringRef kCGColorSpaceGenericRGB = CFSTR("kCGColorSpaceGenericRGB");
const CFStringRef kCGColorSpaceGenericCMYK = CFSTR("kCGColorSpaceGenericCMYK");
const CFStringRef kCGColorSpaceGenericRGBLinear =
        CFSTR("kCGColorSpaceGenericRGBLinear");
const CFStringRef kCGColorSpaceAdobeRGB1998 =
        CFSTR("kCGColorSpaceAdobeRGB1998");
const CFStringRef kCGColorSpaceSRGB = CFSTR("kCGColorSpaceSRGB");
const CFStringRef kCGColorSpaceGenericGrayGamma2_2 =
        CFSTR("kCGColorSpaceGenericGrayGamma2_2");
const CFStringRef kCGColorSpaceGenericXYZ = CFSTR("kCGColorSpaceGenericXYZ");
const CFStringRef kCGColorSpaceGenericLab = CFSTR("kCGColorSpaceGenericLab");
const CFStringRef kCGColorSpaceACESCGLinear =
        CFSTR("kCGColorSpaceACESCGLinear");
const CFStringRef kCGColorSpaceITUR_709 = CFSTR("kCGColorSpaceITUR_709");
const CFStringRef kCGColorSpaceITUR_2020 = CFSTR("kCGColorSpaceITUR_2020");
const CFStringRef kCGColorSpaceITUR_2100_PQ = CFSTR("kCGColorSpaceITUR_2100_PQ");
// Value observed on macOS 26.1 (probe 12, section 1): the name. Onyx2D cannot create a space from it yet.
const CFStringRef kCGColorSpaceITUR_2100_HLG = CFSTR("kCGColorSpaceITUR_2100_HLG");
const CFStringRef kCGColorSpaceROMMRGB = CFSTR("kCGColorSpaceROMMRGB");
const CFStringRef kCGColorSpaceDCIP3 = CFSTR("kCGColorSpaceDCIP3");
const CFStringRef kCGColorSpaceExtendedSRGB =
        CFSTR("kCGColorSpaceExtendedSRGB");
const CFStringRef kCGColorSpaceLinearSRGB = CFSTR("kCGColorSpaceLinearSRGB");
const CFStringRef kCGColorSpaceExtendedLinearSRGB =
        CFSTR("kCGColorSpaceExtendedLinearSRGB");
const CFStringRef kCGColorSpaceExtendedGray =
        CFSTR("kCGColorSpaceExtendedGray");
const CFStringRef kCGColorSpaceLinearGray = CFSTR("kCGColorSpaceLinearGray");
const CFStringRef kCGColorSpaceExtendedLinearGray =
        CFSTR("kCGColorSpaceExtendedLinearGray");
const CFStringRef kCGColorSpaceExtendedLinearITUR_2020 =
        CFSTR("kCGColorSpaceExtendedLinearITUR_2020");

CGColorSpaceRef CGColorSpaceRetain(CGColorSpaceRef colorSpace) {
    return (CGColorSpaceRef)O2ColorSpaceRetain((O2ColorSpaceRef)colorSpace);
}

void CGColorSpaceRelease(CGColorSpaceRef colorSpace) {
    O2ColorSpaceRelease((O2ColorSpaceRef)colorSpace);
}

CGColorSpaceRef CGColorSpaceCreateDeviceRGB() {
    return (CGColorSpaceRef)O2ColorSpaceCreateDeviceRGB();
}

CGColorSpaceRef CGColorSpaceCreateDeviceGray() {
    return (CGColorSpaceRef)O2ColorSpaceCreateDeviceGray();
}

CGColorSpaceRef CGColorSpaceCreateDeviceCMYK() {
    return (CGColorSpaceRef)O2ColorSpaceCreateDeviceCMYK();
}

CGColorSpaceRef CGColorSpaceCreatePattern(CGColorSpaceRef baseSpace) {
    return (CGColorSpaceRef)O2ColorSpaceCreatePattern((O2ColorSpaceRef)baseSpace);
}

CGColorSpaceRef CGColorSpaceCreateLab(const CGFloat *whitePoint, const CGFloat *blackPoint, const CGFloat *range) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(CFSTR("kCGColorSpaceGenericLab"));
    if (space == NULL) {
        space = CGColorSpaceCreateDeviceRGB();
    }
    return space;
}

CGColorSpaceModel CGColorSpaceGetModel(CGColorSpaceRef self) {
    return (CGColorSpaceModel)O2ColorSpaceGetModel((O2ColorSpaceRef)self);
}

// Private; WebKit's CoreGraphicsSPI.h declares bool CGColorSpaceEqualToColorSpace(CGColorSpaceRef, CGColorSpaceRef).
// GUESS (not in the public documentation, not observed): two spaces are equal when they are the same object, or
// when both are plain Onyx2D spaces (a device space or a named one) of the same model with the same name or both
// without a name. Spaces of any other class (indexed, DeviceN) carry parameters Onyx2D cannot compare, so two
// different objects of those are reported as not equal rather than guessed equal. Two NULLs are equal, a NULL
// and a space are not.
bool CGColorSpaceEqualToColorSpace(CGColorSpaceRef first, CGColorSpaceRef second) {
    if (first == second)
        return true;
    if (first == NULL || second == NULL)
        return false;
    O2ColorSpaceRef a = (O2ColorSpaceRef)first, b = (O2ColorSpaceRef)second;
    if ([a class] != [O2ColorSpace class] || [b class] != [O2ColorSpace class])
        return false;
    if (O2ColorSpaceGetModel(a) != O2ColorSpaceGetModel(b))
        return false;
    CFStringRef nameA = O2ColorSpaceGetName(a), nameB = O2ColorSpaceGetName(b);
    if (nameA == NULL || nameB == NULL)
        return nameA == nameB;
    return CFEqual(nameA, nameB);
}

// Private. GUESS (not in the public documentation, not observed): the prototype is
// CGColorSpaceModel(CGColorSpaceRef) and, for a space whose colors are process colors (gray, RGB, CMYK, Lab), the
// process color model is the model of the space. For an indexed, DeviceN or pattern space the answer would be the
// model of an underlying space this call cannot know, so it aborts with a message that names the function.
// NULL answers kCGColorSpaceModelUnknown.
CGColorSpaceModel CGColorSpaceGetProcessColorModel(CGColorSpaceRef space) {
    if (space == NULL)
        return kCGColorSpaceModelUnknown;
    CGColorSpaceModel model = CGColorSpaceGetModel(space);
    switch (model) {
    case kCGColorSpaceModelMonochrome:
    case kCGColorSpaceModelRGB:
    case kCGColorSpaceModelCMYK:
    case kCGColorSpaceModelLab:
        return model;
    default:
        fprintf(stderr, "CoreGraphics: CGColorSpaceGetProcessColorModel is not implemented for an indexed, DeviceN or "
                        "pattern color space\n");
        abort();
    }
}

size_t CGColorSpaceGetNumberOfComponents(CGColorSpaceRef self) {
    return O2ColorSpaceGetNumberOfComponents((O2ColorSpaceRef)self);
}

CGColorSpaceRef CGColorSpaceCreateWithName(CFStringRef name) {
    return (CGColorSpaceRef) O2ColorSpaceCreateWithName(name);
}

CFStringRef CGColorSpaceGetName(CGColorSpaceRef colorSpace) {
    return O2ColorSpaceGetName((O2ColorSpaceRef)colorSpace);
}

CFStringRef CGColorSpaceCopyName(CGColorSpaceRef colorSpace) {
    CFStringRef name = CGColorSpaceGetName(colorSpace);
    if (name != NULL)
        CFRetain(name);
    return name;
}

typedef struct {
    const CFStringRef *name;
    const CFStringRef *extended;
    const CFStringRef *extendedLinear;
} CGColorSpaceRangeForms;

static const CGColorSpaceRangeForms rangeForms[] = {
    {&kCGColorSpaceSRGB, &kCGColorSpaceExtendedSRGB, &kCGColorSpaceExtendedLinearSRGB},
    {&kCGColorSpaceExtendedSRGB, &kCGColorSpaceExtendedSRGB, &kCGColorSpaceExtendedLinearSRGB},
    {&kCGColorSpaceLinearSRGB, &kCGColorSpaceExtendedLinearSRGB, &kCGColorSpaceExtendedLinearSRGB},
    {&kCGColorSpaceExtendedLinearSRGB, &kCGColorSpaceExtendedLinearSRGB, &kCGColorSpaceExtendedLinearSRGB},
    {&kCGColorSpaceDisplayP3, &kCGColorSpaceExtendedDisplayP3, &kCGColorSpaceExtendedLinearDisplayP3},
    {&kCGColorSpaceExtendedDisplayP3, &kCGColorSpaceExtendedDisplayP3, &kCGColorSpaceExtendedLinearDisplayP3},
    {&kCGColorSpaceLinearDisplayP3, &kCGColorSpaceExtendedLinearDisplayP3, &kCGColorSpaceExtendedLinearDisplayP3},
    {&kCGColorSpaceExtendedLinearDisplayP3, &kCGColorSpaceExtendedLinearDisplayP3, &kCGColorSpaceExtendedLinearDisplayP3},
    {&kCGColorSpaceExtendedLinearITUR_2020, &kCGColorSpaceExtendedLinearITUR_2020, &kCGColorSpaceExtendedLinearITUR_2020},
};

static const CGColorSpaceRangeForms *rangeFormsForSpace(CGColorSpaceRef space) {
    CFStringRef name = CGColorSpaceGetName(space);
    if (name == NULL)
        return NULL;
    for (size_t i = 0; i < sizeof(rangeForms) / sizeof(rangeForms[0]); i++) {
        if (CFEqual(name, *rangeForms[i].name))
            return &rangeForms[i];
    }
    return NULL;
}

CGColorSpaceRef CGColorSpaceCreateExtended(CGColorSpaceRef space) {
    const CGColorSpaceRangeForms *forms = rangeFormsForSpace(space);
    return forms ? CGColorSpaceCreateWithName(*forms->extended) : NULL;
}

CGColorSpaceRef CGColorSpaceCreateExtendedLinearized(CGColorSpaceRef space) {
    const CGColorSpaceRangeForms *forms = rangeFormsForSpace(space);
    return forms ? CGColorSpaceCreateWithName(*forms->extendedLinear) : NULL;
}

bool CGColorSpaceUsesExtendedRange(CGColorSpaceRef space) {
    const CGColorSpaceRangeForms *forms = rangeFormsForSpace(space);
    return forms != NULL && forms->name == forms->extended;
}

// ICC based, indexed and property list color spaces. The call contracts are public documentation (ICC data that is
// not a profile, or an alternate that is missing, gives NULL; the indexed table has m * (lastIndex + 1) bytes). What
// is NOT in the public documentation, a GUESS:
//  - A profile is accepted when it has the ICC header (at least 128 bytes, 'acsp' at offset 36) and a data color
//    space of RGB, GRAY or CMYK (public ICC specification, header layout). A Lab profile gives NULL: Onyx2D has no
//    Lab space it can describe.
//  - Rendering ignores the profile and uses the device primaries of the model (the first use says so on stderr),
//    so a wide-gamut profile is drawn desaturated. Only the model and the profile bytes are kept.
//  - CGColorSpaceCreateICCBased falls back to the alternate space ("in case the ICC profile is not supported")
//    when the profile is invalid or its component count differs from nComponents.
//  - CGColorSpaceCopyICCData answers NULL for every space not made from ICC data (the documented NULL case), where a
//    real Mac answers data for named spaces too.
//  - The property list of a named space is its name, of an ICC space its profile data, of an indexed space a
//    dictionary with the keys kCGIndexedBaseColorSpaceKey, kCGLastIndexKey (a CFNumber) and
//    kCGIndexedColorTableKey (a CFData), which are the literal key strings WebKit's CoreIPCCGColorSpace.mm uses; a
//    device, DeviceN or pattern space gives NULL. A property list of any other shape (the extended range
//    dictionary of ICC data, other dictionaries) gives NULL from CGColorSpaceCreateWithPropertyList.
@interface CGICCColorSpace : O2ColorSpace {
    CFDataRef _profile;
}
- (CFDataRef)profile;
@end

@implementation CGICCColorSpace
- (instancetype)initWithModel:(O2ColorSpaceModel)model profile:(CFDataRef)profile {
    _type = model;
    _isPlatformRGB = NO;
    _profile = CFRetain(profile);
    return self;
}
- (CFDataRef)profile { return _profile; }
- (void)dealloc {
    CFRelease(_profile);
    [super dealloc];
}
@end

static bool iccModelOfProfile(CFDataRef profile, O2ColorSpaceModel *model, size_t *components) {
    if (profile == NULL || CFDataGetLength(profile) < 128)
        return false;
    const UInt8 *b = CFDataGetBytePtr(profile);
    if (memcmp(b + 36, "acsp", 4) != 0)
        return false;
    if (memcmp(b + 16, "RGB ", 4) == 0) { *model = kO2ColorSpaceModelRGB; *components = 3; return true; }
    if (memcmp(b + 16, "GRAY", 4) == 0) { *model = kO2ColorSpaceModelMonochrome; *components = 1; return true; }
    if (memcmp(b + 16, "CMYK", 4) == 0) { *model = kO2ColorSpaceModelCMYK; *components = 4; return true; }
    return false;
}

static CGColorSpaceRef iccSpace(CFDataRef profile, size_t wantComponents) {
    O2ColorSpaceModel model; size_t components;
    if (!iccModelOfProfile(profile, &model, &components) || (wantComponents != 0 && components != wantComponents))
        return NULL;
    static int reported;
    if (!__atomic_exchange_n(&reported, 1, __ATOMIC_RELAXED))
        fprintf(stderr, "CoreGraphics: ICC profiles are not applied; colors use the device primaries of the profile's "
                        "model (GUESS: not in the public documentation)\n");
    return (CGColorSpaceRef)[[CGICCColorSpace alloc] initWithModel:model profile:profile];
}

CGColorSpaceRef CGColorSpaceCreateWithICCData(CFTypeRef data) {
    if (data == NULL)
        return NULL;
    if (CFGetTypeID(data) == CFDataGetTypeID())
        return iccSpace((CFDataRef)data, 0);
    if ([(id)data isKindOfClass:[O2DataProvider class]]) {
        CFDataRef copy = CGDataProviderCopyData((CGDataProviderRef)data);
        CGColorSpaceRef space = iccSpace(copy, 0);
        if (copy != NULL)
            CFRelease(copy);
        return space;
    }
    return NULL;
}

CGColorSpaceRef CGColorSpaceCreateICCBased(size_t nComponents, const CGFloat *range, CGDataProviderRef profile, CGColorSpaceRef alternate) {
    if (alternate == NULL || (nComponents != 1 && nComponents != 3 && nComponents != 4))
        return NULL;
    CFDataRef data = profile != NULL ? CGDataProviderCopyData(profile) : NULL;
    CGColorSpaceRef space = data != NULL ? iccSpace(data, nComponents) : NULL;
    if (data != NULL)
        CFRelease(data);
    if (space != NULL)
        return space;
    return CGColorSpaceGetNumberOfComponents(alternate) == nComponents ? CGColorSpaceRetain(alternate) : NULL;
}

CFDataRef CGColorSpaceCopyICCData(CGColorSpaceRef space) {
    if (space == NULL || ![(id)space isKindOfClass:[CGICCColorSpace class]])
        return NULL;
    return CFDataCreateCopy(NULL, [(CGICCColorSpace *)space profile]);
}

CGColorSpaceRef CGColorSpaceCreateIndexed(CGColorSpaceRef baseSpace, size_t lastIndex, const unsigned char *colorTable) {
    if (baseSpace == NULL || colorTable == NULL || lastIndex > 255)
        return NULL;
    CGColorSpaceModel model = CGColorSpaceGetModel(baseSpace);
    if (model == kCGColorSpaceModelPattern || model == kCGColorSpaceModelIndexed)
        return NULL;
    return (CGColorSpaceRef)[[O2ColorSpace_indexed alloc] initWithColorSpace:(O2ColorSpaceRef)baseSpace hival:lastIndex bytes:colorTable];
}

static CFStringRef const kIndexedBaseKey = CFSTR("kCGIndexedBaseColorSpaceKey");
static CFStringRef const kLastIndexKey = CFSTR("kCGLastIndexKey");
static CFStringRef const kColorTableKey = CFSTR("kCGIndexedColorTableKey");

CFPropertyListRef CGColorSpaceCopyPropertyList(CGColorSpaceRef space) {
    if (space == NULL)
        return NULL;
    if ([(id)space isKindOfClass:[CGICCColorSpace class]])
        return CFDataCreateCopy(NULL, [(CGICCColorSpace *)space profile]);
    if ([(id)space isKindOfClass:[O2ColorSpace_indexed class]]) {
        O2ColorSpace_indexed *indexed = (O2ColorSpace_indexed *)space;
        CFPropertyListRef base = CGColorSpaceCopyPropertyList((CGColorSpaceRef)[indexed baseColorSpace]);
        if (base == NULL)
            return NULL;
        SInt16 last = (SInt16)[indexed hival];
        CFNumberRef lastNumber = CFNumberCreate(NULL, kCFNumberSInt16Type, &last);
        size_t length = O2ColorSpaceGetNumberOfComponents([indexed baseColorSpace]) * ([indexed hival] + 1);
        CFDataRef table = CFDataCreate(NULL, [indexed paletteBytes], (CFIndex)length);
        const void *keys[] = { kIndexedBaseKey, kLastIndexKey, kColorTableKey };
        const void *values[] = { base, lastNumber, table };
        CFDictionaryRef plist = CFDictionaryCreate(NULL, keys, values, 3, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        CFRelease(base); CFRelease(lastNumber); CFRelease(table);
        return plist;
    }
    if ([(id)space class] == [O2ColorSpace class]) {
        CFStringRef name = CGColorSpaceGetName(space);
        return name != NULL ? CFRetain(name) : NULL;
    }
    return NULL;
}

// The property list of an indexed space nests its base space's list, and a base can never be an indexed space, so a
// valid list is at most two levels deep; anything deeper is refused before it can exhaust the stack (the list may
// come from another process).
static const int kMaxPropertyListDepth = 2;

static CGColorSpaceRef spaceFromPropertyList(CFPropertyListRef plist, int depth) {
    if (plist == NULL || depth >= kMaxPropertyListDepth)
        return NULL;
    CFTypeID type = CFGetTypeID(plist);
    if (type == CFStringGetTypeID())
        return CGColorSpaceCreateWithName((CFStringRef)plist);
    if (type == CFDataGetTypeID())
        return CGColorSpaceCreateWithICCData(plist);
    if (type != CFDictionaryGetTypeID())
        return NULL;
    CFTypeRef base = CFDictionaryGetValue(plist, kIndexedBaseKey);
    CFTypeRef last = CFDictionaryGetValue(plist, kLastIndexKey);
    CFTypeRef table = CFDictionaryGetValue(plist, kColorTableKey);
    if (base == NULL || last == NULL || table == NULL || CFGetTypeID(last) != CFNumberGetTypeID() || CFGetTypeID(table) != CFDataGetTypeID())
        return NULL;
    SInt32 lastIndex;
    if (!CFNumberGetValue(last, kCFNumberSInt32Type, &lastIndex) || lastIndex < 0 || lastIndex > 255)
        return NULL;
    CGColorSpaceRef baseSpace = spaceFromPropertyList(base, depth + 1);
    if (baseSpace == NULL)
        return NULL;
    CGColorSpaceRef result = NULL;
    if ((size_t)CFDataGetLength(table) == CGColorSpaceGetNumberOfComponents(baseSpace) * ((size_t)lastIndex + 1))
        result = CGColorSpaceCreateIndexed(baseSpace, (size_t)lastIndex, CFDataGetBytePtr(table));
    CGColorSpaceRelease(baseSpace);
    return result;
}

CGColorSpaceRef CGColorSpaceCreateWithPropertyList(CFPropertyListRef plist) {
    return spaceFromPropertyList(plist, 0);
}
