// Links CoreText without AppKit. _CTFontDescriptorSetConcreteClass makes CoreText create every descriptor from then on
// as an instance of the registered class, the way _CTFontSetConcreteClass does for fonts. A descriptor made before
// the registration stays a plain CF object and is still read. A second, different class raises.
//
// GUESS: that a CTFontDescriptorRef is an NSFontDescriptor is not in the public documentation (needs a real-Mac probe of
// class(CTFontDescriptorRef) and isKindOfClass: NSFontDescriptor); this test pins what this CoreText does, not Apple's.
#import <CoreText/CoreText.h>
#import <CoreText/KTFont.h>
#import <Foundation/Foundation.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

extern bool CTFontDescriptorIsValid(CTFontDescriptorRef descriptor);

// Stands for NSFontDescriptor. _decoy sits where a plain CF descriptor keeps its attributes (the third word), so a
// CoreText that reads an instance as a plain descriptor gets the wrong name instead of crashing.
@interface ConcreteDescriptor : NSObject
{
    NSDictionary *_attributes;
    NSDictionary *_decoy;
}
@end

@implementation ConcreteDescriptor
- (id)initWithFontAttributes:(NSDictionary *)attributes
{
    _attributes = [attributes copy];
    _decoy = [@{(id)kCTFontNameAttribute: @"Decoy"} retain];
    return self;
}
- (NSDictionary *)fontAttributes { return _attributes; }
- (CFTypeID)_cfTypeID { return CTFontDescriptorGetTypeID(); }
- (BOOL)isEqual:(id)other
{
    return other == self || ([other isKindOfClass:[ConcreteDescriptor class]] && [_attributes isEqual:((ConcreteDescriptor *)other)->_attributes]);
}
- (NSUInteger)hash { return [_attributes hash]; }
@end

@interface OtherDescriptor : ConcreteDescriptor
@end
@implementation OtherDescriptor
@end

static BOOL isConcrete(CTFontDescriptorRef descriptor) { return [(id)descriptor isMemberOfClass:[ConcreteDescriptor class]]; }

static BOOL nameIs(CTFontDescriptorRef descriptor, CFStringRef expected)
{
    CFTypeRef name = CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute);
    BOOL same = name != NULL && CFEqual(name, expected);
    if (name != NULL)
        CFRelease(name);
    return same;
}

static BOOL raises(void (^block)(void))
{
    @try { block(); }
    @catch (NSException *e) { return YES; }
    return NO;
}

int main(void)
{
    @autoreleasepool
    {
        CTFontDescriptorRef early = CTFontDescriptorCreateWithNameAndSize(CFSTR("TestFont"), 14);
        CTFontDescriptorRef earlyToo = CTFontDescriptorCreateWithNameAndSize(CFSTR("TestFont"), 14);
        expect(!isConcrete(early), @"no class is registered yet, the descriptor is a plain CF object");

        expect(raises(^{ _CTFontDescriptorSetConcreteClass(Nil); }), @"registering Nil raises");
        _CTFontDescriptorSetConcreteClass([ConcreteDescriptor class]);
        _CTFontDescriptorSetConcreteClass([ConcreteDescriptor class]);
        expect(raises(^{ _CTFontDescriptorSetConcreteClass([OtherDescriptor class]); }), @"a second, different class raises");

        // Registered late: what was made before keeps working.
        expect(!isConcrete(early) && CFGetTypeID(early) == CTFontDescriptorGetTypeID(), @"the early descriptor is still a plain CF descriptor");
        expect(nameIs(early, CFSTR("TestFont")), @"the early descriptor is read");
        expect(CFEqual(early, earlyToo) && CFHash(early) == CFHash(earlyToo), @"early descriptors with equal attributes are equal");
        expect(CTFontDescriptorIsValid(early), @"the early descriptor is valid");

        CTFontDescriptorRef late = CTFontDescriptorCreateWithNameAndSize(CFSTR("TestFont"), 14);
        expect(isConcrete(late), @"a descriptor made after the registration is an instance of the registered class");
        expect(CFGetTypeID(late) == CTFontDescriptorGetTypeID(), @"it has the CF type of descriptors");
        expect(nameIs(late, CFSTR("TestFont")), @"CoreText reads the attributes through the object, not from where a plain descriptor keeps them");
        expect(CTFontDescriptorIsValid(late), @"an instance of the registered class is a valid descriptor");

        CFDictionaryRef all = CTFontDescriptorCopyAttributes(late);
        expect(all != NULL && CFDictionaryGetCount(all) == 2, @"all attributes read back");
        CFRelease(all);

        CTFontDescriptorRef bold = CTFontDescriptorCreateCopyWithSymbolicTraits(late, kCTFontTraitBold, kCTFontTraitBold);
        expect(isConcrete(bold) && CTFontDescriptorGetSymbolicTraits(bold) == kCTFontTraitBold && nameIs(bold, CFSTR("TestFont")),
               @"a copy of a registered-class descriptor is one too, with the traits and the name");
        CTFontDescriptorRef boldFromEarly = CTFontDescriptorCreateCopyWithSymbolicTraits(early, kCTFontTraitBold, kCTFontTraitBold);
        expect(isConcrete(boldFromEarly) && CTFontDescriptorGetSymbolicTraits(boldFromEarly) == kCTFontTraitBold && nameIs(boldFromEarly, CFSTR("TestFont")),
               @"a copy of an early plain descriptor is made after the registration, so it is one too");

        CTFontDescriptorRef lateToo = CTFontDescriptorCreateWithNameAndSize(CFSTR("TestFont"), 14);
        CTFontDescriptorRef other = CTFontDescriptorCreateWithNameAndSize(CFSTR("TestFont"), 15);
        expect(CFEqual(late, lateToo) && CFHash(late) == CFHash(lateToo), @"equal attributes, equal descriptors (-isEqual: and -hash)");
        expect(!CFEqual(late, other), @"different attributes, different descriptors");

        CFRelease(other);
        CFRelease(lateToo);
        CFRelease(boldFromEarly);
        CFRelease(bold);
        CFRelease(late);
        CFRelease(earlyToo);
        CFRelease(early);
        NSLog(@"coretext-font-descriptor-concrete-class: ok");
    }
    return 0;
}
