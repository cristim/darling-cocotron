// Links AppKit (and so the UIFoundation stand-in). Every CTFontDescriptorRef this CoreText makes is an NSFontDescriptor,
// as every CTFontRef is an NSFont: code that casts one to NSFontDescriptor and sends it a message, as the
// cache's code does with -fontDescriptorWithSymbolicTraits:, must not stop on an unrecognized selector in __NSCFType.
//
// GUESS: that a CTFontDescriptorRef is an NSFontDescriptor is not in the public documentation (needs a real-Mac probe of
// class(CTFontDescriptorRef), isKindOfClass: NSFontDescriptor and of whether the two share a CF type id); this test pins
// what this CoreText does, not what Apple's does.
#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#include <stdlib.h>

static void expect(BOOL c, NSString *m)
{
    if (!c)
    {
        NSLog(@"FAIL: %@", m);
        exit(1);
    }
}

// Holds a dictionary where an NSFontDescriptor holds its attributes, but is none: equality must look at the class.
@interface Lookalike : NSObject
{
    NSDictionary *_attributes;
}
- (id)initWithAttributes:(NSDictionary *)attributes;
@end
@implementation Lookalike
- (id)initWithAttributes:(NSDictionary *)attributes { _attributes = [attributes copy]; return self; }
@end

static BOOL nameIs(CTFontDescriptorRef descriptor, CFStringRef expected)
{
    CFTypeRef name = CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute);
    BOOL same = name != NULL && CFEqual(name, expected);
    if (name != NULL)
        CFRelease(name);
    return same;
}

int main(void)
{
    @autoreleasepool
    {
        CTFontDescriptorRef d = CTFontDescriptorCreateWithNameAndSize(CFSTR("DejaVu Sans"), 14);
        // The first message is the one that stopped Notes: -[__NSCFType fontDescriptorWithSymbolicTraits:].
        NSFontDescriptor *bold = nil;
        @try {
            bold = [(NSFontDescriptor *)d fontDescriptorWithSymbolicTraits:NSFontBoldTrait];
        } @catch (NSException *e) {
            NSLog(@"FAIL: a CTFontDescriptorRef does not answer NSFontDescriptor's message: %@: %@", [e name], [e reason]);
            exit(1);
        }
        expect([(id)d isKindOfClass:[NSFontDescriptor class]], @"a CTFontDescriptorRef is an NSFontDescriptor");
        expect(([bold symbolicTraits] & NSFontBoldTrait) != 0, @"the NSFontDescriptor method result carries the trait");
        expect(CTFontDescriptorGetSymbolicTraits((CTFontDescriptorRef)bold) & kCTFontTraitBold, @"CoreText reads the trait the method wrote");
        expect(nameIs((CTFontDescriptorRef)bold, CFSTR("DejaVu Sans")), @"CoreText reads the name of the NSFontDescriptor-made copy");
        CTFontRef font = CTFontCreateWithFontDescriptor((CTFontDescriptorRef)bold, 0, NULL);
        expect(font != NULL && CTFontGetSize(font) == 14, @"CoreText makes a font from the NSFontDescriptor-made copy");
        CFRelease(font);

        CTFontDescriptorRef c = CTFontDescriptorCreateCopyWithSymbolicTraits(d, kCTFontTraitItalic, kCTFontTraitItalic);
        expect([(id)c isKindOfClass:[NSFontDescriptor class]] && (CTFontDescriptorGetSymbolicTraits(c) & kCTFontTraitItalic),
               @"CoreText copies are NSFontDescriptors too");
        expect(CFGetTypeID(d) == CTFontDescriptorGetTypeID(), @"CF type id of a CoreText descriptor");
        expect(CFGetTypeID(bold) == CTFontDescriptorGetTypeID(), @"CF type id of an NSFontDescriptor");

        NSDictionary *attributes = @{(id)kCTFontNameAttribute: @"DejaVu Sans", (id)kCTFontSizeAttribute: @14.0};
        CTFontDescriptorRef a = CTFontDescriptorCreateWithAttributes((CFDictionaryRef)attributes);
        CTFontDescriptorRef b = CTFontDescriptorCreateWithAttributes((CFDictionaryRef)attributes);
        NSFontDescriptor *viaAppKit = [NSFontDescriptor fontDescriptorWithFontAttributes:attributes];
        expect(CFEqual(a, b) && CFHash(a) == CFHash(b), @"equal attributes, equal descriptors (CF)");
        expect([(id)a isEqual:(id)b] && [(id)a hash] == [(id)b hash], @"equal attributes, equal descriptors (Objective-C)");
        expect(CFEqual(a, viaAppKit) && CFHash(a) == CFHash(viaAppKit), @"made by CoreText or by AppKit, equal attributes are equal descriptors");
        expect(!CFEqual(a, c), @"different attributes, different descriptors");
        Lookalike *lookalike = [[Lookalike alloc] initWithAttributes:attributes];
        expect(![(id)a isEqual:lookalike] && ![viaAppKit isEqual:lookalike], @"an object that is no NSFontDescriptor is not equal to one with the same attributes");
        [lookalike release];

        // The attribute and trait names CoreText and AppKit use must be the same strings, or CoreText cannot read what
        // an NSFontDescriptor method wrote. Two pairs differ today and are left out until a real Mac says which side is
        // right (GUESS, not in the public documentation): the matrix attribute (NSFontMatrixAttribute is
        // "NSFontMatrixAttribute", kCTFontMatrixAttribute is "NSCTFontMatrixAttribute") and the width trait
        // (NSFontWidthTrait is "NSCTFontProportionTrait", kCTFontWidthTrait is "NSCTFontWidthTrait").
        expect(CFEqual(kCTFontNameAttribute, (CFStringRef)NSFontNameAttribute), @"name attribute");
        expect(CFEqual(kCTFontSizeAttribute, (CFStringRef)NSFontSizeAttribute), @"size attribute");
        expect(CFEqual(kCTFontFamilyNameAttribute, (CFStringRef)NSFontFamilyAttribute), @"family attribute");
        expect(CFEqual(kCTFontStyleNameAttribute, (CFStringRef)NSFontFaceAttribute), @"face attribute");
        expect(CFEqual(kCTFontDisplayNameAttribute, (CFStringRef)NSFontVisibleNameAttribute), @"visible name attribute");
        expect(CFEqual(kCTFontVariationAttribute, (CFStringRef)NSFontVariationAttribute), @"variation attribute");
        expect(CFEqual(kCTFontCharacterSetAttribute, (CFStringRef)NSFontCharacterSetAttribute), @"character set attribute");
        expect(CFEqual(kCTFontCascadeListAttribute, (CFStringRef)NSFontCascadeListAttribute), @"cascade list attribute");
        expect(CFEqual(kCTFontTraitsAttribute, (CFStringRef)NSFontTraitsAttribute), @"traits attribute");
        expect(CFEqual(kCTFontFixedAdvanceAttribute, (CFStringRef)NSFontFixedAdvanceAttribute), @"fixed advance attribute");
        expect(CFEqual(kCTFontFeatureSettingsAttribute, (CFStringRef)NSFontFeatureSettingsAttribute), @"feature settings attribute");
        expect(CFEqual(kCTFontSymbolicTrait, (CFStringRef)NSFontSymbolicTrait), @"symbolic trait");
        expect(CFEqual(kCTFontWeightTrait, (CFStringRef)NSFontWeightTrait), @"weight trait");
        expect(CFEqual(kCTFontSlantTrait, (CFStringRef)NSFontSlantTrait), @"slant trait");

        CFRelease(b);
        CFRelease(a);
        CFRelease(c);
        CFRelease(d);
        NSLog(@"coretext-descriptor-is-nsfontdescriptor: ok");
    }
    return 0;
}
